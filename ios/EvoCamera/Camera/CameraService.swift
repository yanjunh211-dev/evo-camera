import AVFoundation
import Combine
import CoreImage
import UIKit

/// 相机硬件：打开 / 切换镜头、变焦、对焦、曝光、闪光灯、拍照。
/// 只管硬件，不管滤镜和构图；每一帧画面通过 onVideoFrame 交给 FramePipeline。
final class CameraService: NSObject, ObservableObject {
    enum CameraError: LocalizedError {
        case noCamera, notAuthorized, captureFailed
        var errorDescription: String? {
            switch self {
            case .noCamera: return "No camera available"
            case .notAuthorized: return "Camera access denied"
            case .captureFailed: return "Capture failed"
            }
        }
    }

    // MARK: 给界面用（主线程）
    @Published private(set) var isRunning = false
    @Published private(set) var position: AVCaptureDevice.Position = .back
    /// 当前变焦（用户看到的倍数：1 = 主摄）
    @Published private(set) var zoom: CGFloat = 1
    /// 镜头按钮（比如 0.5、1、2、5）
    @Published private(set) var lensStops: [CGFloat] = [1]
    @Published private(set) var hasFlash = false
    @Published private(set) var authorized: Bool?
    @Published private(set) var info = ""
    /// 这个镜头支持的像素档位（比如 [12, 24, 48]；前置可能只有 [12]）
    @Published private(set) var photoTiers: [Int] = [12]

    let session = AVCaptureSession()
    /// 相机画面回调（在 videoQueue 上）
    var onVideoFrame: ((CVPixelBuffer, CMTime) -> Void)?
    var onAudioSample: ((CMSampleBuffer) -> Void)?
    /// 重新配置相机（换镜头、前后切换、拍照/录像切换）开始和结束时调用，用来做模糊过渡
    var onReconfigure: ((_ begin: Bool) -> Void)?
    let videoQueue = DispatchQueue(label: "evo.camera.video", qos: .userInteractive)

    private let sessionQueue = DispatchQueue(label: "evo.camera.session")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var device: AVCaptureDevice?
    /// 硬件 zoom 因子 / 用户倍数（超广角设备上 1× 对应硬件 2.0）
    private var zoomScale: CGFloat = 1
    private var mode: CaptureMode = .photo
    private var currentPosition: AVCaptureDevice.Position = .back
    private var configured = false
    private var photoDelegates: [Int64: PhotoDelegate] = [:]
    private let orientationFixPending = Locked(false)
    /// 让画面在竖屏界面里摆正要转的角度（只在 sessionQueue 上读写）。
    /// 大多数镜头是 90°，但 iPhone 17 起的前置（方形传感器）装的方向不同，竖拿是 0°，
    /// 所以不能写死，要问系统（RotationCoordinator）。
    private var portraitAngle: CGFloat = 90 { didSet { portraitAngleSnapshot.set(portraitAngle) } }
    /// 给相机线程读的副本
    private let portraitAngleSnapshot = Locked<CGFloat>(90)
    /// 用来问系统"竖屏界面下该转多少度"的隐形预览层和观察（主线程）
    weak var rotationHost: CALayer?
    private var rotationLayer: AVCaptureVideoPreviewLayer?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    static let maxUserZoom: CGFloat = 25
    /// 用户选的像素档位（sessionQueue 上读写）
    private var wantedTier = PhotoTier.defaultTier
    /// 正在双指变焦 / 最近一次要的倍数（sessionQueue）
    private var pinching = false
    private var userZoom: CGFloat = 1

    // MARK: 启动

    func start(mode: CaptureMode) {
        Task {
            var granted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                granted = await AVCaptureDevice.requestAccess(for: .video)
            }
            await MainActor.run { self.authorized = granted }
            guard granted else { return }
            sessionQueue.async {
                if !self.configured { self.configure(position: .back, mode: mode) }
                if !self.session.isRunning { self.session.startRunning() }
                let running = self.session.isRunning
                DispatchQueue.main.async { self.isRunning = running }
            }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    private func pickDevice(_ position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] = position == .back
            ? [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
            : [.builtInTrueDepthCamera, .builtInWideAngleCamera]
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: position).devices
        for t in types { if let d = found.first(where: { $0.deviceType == t }) { return d } }
        return found.first
    }

    /// 选 4:3 的取景格式：优先能拍最高像素的（4800 万像素往往只在大尺寸格式里才有，所以不限宽度上限），
    /// 其次能跑 60 帧的（取景更丝滑），再看宽度接近 1920
    private func pickPhotoFormat(_ d: AVCaptureDevice) -> AVCaptureDevice.Format? {
        let candidates = d.formats.filter { f in
            let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let ratio = CGFloat(dim.width) / CGFloat(dim.height)
            let sub = CMFormatDescriptionGetMediaSubType(f.formatDescription)
            return abs(ratio - 4.0 / 3) < 0.01 && dim.width >= 1440
                && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 }
                && (sub == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || sub == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange)
        }
        func maxPhoto(_ f: AVCaptureDevice.Format) -> Int32 { f.supportedMaxPhotoDimensions.map { $0.width * $0.height }.max() ?? 0 }
        func supports60(_ f: AVCaptureDevice.Format) -> Bool { f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 } }
        return candidates.max { a, b in
            let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription), db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            if maxPhoto(a) != maxPhoto(b) { return maxPhoto(a) < maxPhoto(b) }
            if supports60(a) != supports60(b) { return !supports60(a) }
            return abs(Int(da.width) - 1920) > abs(Int(db.width) - 1920)
        }
    }

    /// 在 sessionQueue 上调用
    private func configure(position: AVCaptureDevice.Position, mode: CaptureMode, zoom: CGFloat = 1) {
        let animated = configured
        if animated { onReconfigure?(true) }
        defer { if animated { onReconfigure?(false) } }
        configureSession(position: position, mode: mode, zoom: zoom)
        // 方向和防抖要在配置提交之后再设：切换前后镜头时，新的画面连接要提交后才建立好，
        // 提前设会落空，前置画面就会是横的。
        applyConnectionSettings(position: position, mode: mode)
        if let d = device { DispatchQueue.main.async { self.watchRotation(for: d) } }
    }

    /// 主线程：为当前镜头建 RotationCoordinator，拿"竖屏界面下画面要转多少度"，变了就重新设置
    private func watchRotation(for d: AVCaptureDevice) {
        if rotationLayer == nil {
            let layer = AVCaptureVideoPreviewLayer(sessionWithNoConnection: session)
            layer.opacity = 0
            layer.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
            rotationHost?.addSublayer(layer)
            rotationLayer = layer
        }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: d, previewLayer: rotationLayer)
        rotationCoordinator = coordinator
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            self?.sessionQueue.async {
                guard let self, angle != self.portraitAngle else { return }
                self.portraitAngle = angle
                self.applyConnectionSettings(position: self.currentPosition, mode: self.mode)
            }
        }
    }

    /// 画面统一转成竖屏；前置镜像（和照镜子一样）；录像防抖
    private func applyConnectionSettings(position: AVCaptureDevice.Position, mode: CaptureMode) {
        for output in [videoOutput as AVCaptureOutput, photoOutput] {
            guard let c = output.connection(with: .video) else { continue }
            if c.isVideoMirroringSupported {
                c.automaticallyAdjustsVideoMirroring = false
                c.isVideoMirrored = position == .front
            }
            if c.isVideoRotationAngleSupported(portraitAngle) { c.videoRotationAngle = portraitAngle }
        }
        guard let c = videoOutput.connection(with: .video), let d = device else { return }
        // 取景和录像用的是同一路画面，防抖算法会让画面延后。电影级防抖延迟接近 1 秒，
        // 所以录像只用"低延迟防抖"（不增加延迟，画面稍微裁一点）；不支持就不防抖。
        var stab: AVCaptureVideoStabilizationMode = .off
        if mode == .video, #available(iOS 26.0, *), d.activeFormat.isVideoStabilizationModeSupported(.lowLatency) {
            stab = .lowLatency
        }
        if c.isVideoStabilizationSupported { c.preferredVideoStabilizationMode = stab }
    }

    private func configureSession(position: AVCaptureDevice.Position, mode: CaptureMode, zoom: CGFloat) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // 后置拍照：直接用单个物理镜头（广角 / 超广角 / 长焦）。
        // 系统的"多摄虚拟镜头"不开放 4800 万像素拍照，只能拍 1200 万，所以拍照模式不用它。
        let lens = position == .back && mode == .photo ? lensFor(zoom: zoom) : nil
        guard let d = lens?.device ?? pickDevice(position) else { return }
        if let old = videoInput { session.removeInput(old); videoInput = nil }
        guard let input = try? AVCaptureDeviceInput(device: d), session.canAddInput(input) else { return }

        if mode == .photo {
            session.sessionPreset = .inputPriority
        } else {
            session.sessionPreset = session.canSetSessionPreset(.hd1920x1080) ? .hd1920x1080 : .high
        }
        session.addInput(input)
        videoInput = input
        device = d

        if mode == .photo, let fmt = pickPhotoFormat(d) {
            if (try? d.lockForConfiguration()) != nil {
                d.activeFormat = fmt
                d.unlockForConfiguration()
            }
        } else if mode == .photo {
            session.sessionPreset = .photo
        }
        setSmoothFrameRate(d)

        if !session.outputs.contains(videoOutput), session.canAddOutput(videoOutput) {
            // 直接用相机原生的 YUV 格式，省掉每帧转 BGRA 的开销（Core Image 和 Vision 都能直接读）
            videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
            session.addOutput(videoOutput)
        }
        if !session.outputs.contains(photoOutput), session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
        }
        photoOutput.maxPhotoQualityPrioritization = .quality
        // 拍照分辨率上限设成这个镜头的最高像素，每次拍照再按用户选的档位取（见 photoDimensions）
        let dims = d.activeFormat.supportedMaxPhotoDimensions
        if let best = dims.max(by: { $0.width * $0.height < $1.width * $1.height }) {
            photoOutput.maxPhotoDimensions = best
        }
        // 24MP：系统自带的 24MP 要开"延迟处理"才真的出 24MP，所以我们用 48MP 拍再缩小到 24MP（见 capturePhoto）
        var tierSet = Set(dims.map { PhotoTier.tier(of: $0) }).subtracting([24])
        if tierSet.contains(48) { tierSet.insert(24) }
        let tiers = tierSet.sorted()

        // 录像模式才要麦克风（拍照模式不弹麦克风权限）
        if mode == .video {
            if audioInput == nil, let mic = AVCaptureDevice.default(for: .audio), let ai = try? AVCaptureDeviceInput(device: mic), session.canAddInput(ai) {
                session.addInput(ai); audioInput = ai
            }
            if !session.outputs.contains(audioOutput), session.canAddOutput(audioOutput) {
                audioOutput.setSampleBufferDelegate(self, queue: videoQueue)
                session.addOutput(audioOutput)
            }
        } else {
            if let ai = audioInput { session.removeInput(ai); audioInput = nil }
            if session.outputs.contains(audioOutput) { session.removeOutput(audioOutput) }
        }

        var stops: [CGFloat] = []
        if let lens {
            // 物理镜头：硬件 zoom 1.0 = 这个镜头自己的倍数（超广角 0.5、长焦比如 4 或 5）
            zoomScale = 1 / lens.base
            let l = backLenses()
            if l.ultra != nil { stops.append(0.5) }
            stops += [1, 2]
            if let t = l.tele, l.teleX > 2.4 {
                stops.append(l.teleX)
                // 和苹果相机一样：长焦是 4800 万像素的（比如 iPhone 17 Pro 的 4×），再加一个 2 倍裁切档（8×）
                let tele48 = t.formats.contains { f in f.supportedMaxPhotoDimensions.contains { PhotoTier.tier(of: $0) == 48 } }
                if tele48 { stops.append(l.teleX * 2) }
            }
        } else {
            // 虚拟多摄（录像）：超广角设备上硬件 zoom 1.0 = 0.5×
            let switchOver = d.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
            let hasUltra = d.deviceType == .builtInTripleCamera || d.deviceType == .builtInDualWideCamera
            zoomScale = hasUltra ? (switchOver.first ?? 2) : 1
            if hasUltra { stops.append(0.5) }
            stops.append(1)
            if position == .back { stops.append(2) }
            if d.deviceType == .builtInTripleCamera || d.deviceType == .builtInDualCamera, let tele = switchOver.last {
                let t = (tele / zoomScale * 10).rounded() / 10
                if t > 2.4 { stops.append(t) }
            }
        }
        let flash = d.hasFlash
        self.mode = mode
        self.currentPosition = position
        configured = true
        applyZoom(zoom, ramp: false)
        let desc = "\(d.localizedName) · \(CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription).width)×\(CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription).height) · photo \(photoOutput.maxPhotoDimensions.width)×\(photoOutput.maxPhotoDimensions.height)"
        DispatchQueue.main.async {
            self.position = position
            self.lensStops = stops
            self.hasFlash = flash
            self.info = desc
            self.photoTiers = tiers.isEmpty ? [12] : tiers
        }
    }

    func switchMode(_ mode: CaptureMode) {
        sessionQueue.async {
            guard self.configured, mode != self.mode else { return }
            if mode == .video, AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                let sem = DispatchSemaphore(value: 0)
                AVCaptureDevice.requestAccess(for: .audio) { _ in sem.signal() }
                sem.wait()
            }
            self.configure(position: self.currentPosition, mode: mode)
        }
    }

    func flip() {
        sessionQueue.async {
            self.configure(position: self.currentPosition == .back ? .front : .back, mode: self.mode)
        }
    }

    /// 取景帧率：能 60 帧就 60 帧（更丝滑），光线暗时允许降到 30 帧，保证曝光够
    private func setSmoothFrameRate(_ d: AVCaptureDevice) {
        let maxRate = d.activeFormat.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        let fast = maxRate >= 60 ? 60 : 30
        guard (try? d.lockForConfiguration()) != nil else { return }
        d.activeVideoMinFrameDuration = CMTime(value: 1, timescale: CMTimeScale(fast))
        d.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
        d.unlockForConfiguration()
    }

    /// 设置像素档位（12 / 24 / 48）
    func setPhotoTier(_ mp: Int) {
        sessionQueue.async { self.wantedTier = mp }
    }

    /// 这次拍照用的尺寸：用户选的档位里最大的；这台手机没有这一档就用不超过它的最高档
    /// 返回拍摄尺寸和拍完要缩小的比例（24MP = 用 48MP 拍再缩小）
    private func photoDimensions() -> (dims: CMVideoDimensions, scale: CGFloat) {
        let dims = (device?.activeFormat.supportedMaxPhotoDimensions ?? [])
            .filter { $0.width * $0.height <= photoOutput.maxPhotoDimensions.width * photoOutput.maxPhotoDimensions.height }
            .filter { PhotoTier.tier(of: $0) != 24 }
        let area = { (d: CMVideoDimensions) in Int(d.width) * Int(d.height) }
        if wantedTier == 24, let big = dims.first(where: { PhotoTier.tier(of: $0) == 48 }) {
            return (big, (24.0 / 48.0).squareRoot())
        }
        let fit = dims.filter { PhotoTier.tier(of: $0) <= wantedTier }.max { area($0) < area($1) }
        return (fit ?? dims.min { area($0) < area($1) } ?? photoOutput.maxPhotoDimensions, 1)
    }

    // MARK: 物理镜头（后置拍照用）

    private struct BackLenses {
        var ultra: AVCaptureDevice?, wide: AVCaptureDevice?, tele: AVCaptureDevice?
        /// 长焦是几倍（相对广角）
        var teleX: CGFloat = 0
    }
    private var cachedLenses: BackLenses?

    private func backLenses() -> BackLenses {
        if let c = cachedLenses { return c }
        var l = BackLenses()
        l.ultra = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
        l.wide = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        l.tele = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back)
        if l.tele != nil {
            // 长焦倍数：从系统多摄的切换点算（三摄 [2, 8] → 4×；双摄 [2] → 2×）
            if let tri = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
                let s = tri.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
                if s.count >= 2 { l.teleX = s[1] / s[0] }
            } else if let dual = AVCaptureDevice.default(.builtInDualCamera, for: .video, position: .back),
                      let s = dual.virtualDeviceSwitchOverVideoZoomFactors.first {
                l.teleX = CGFloat(truncating: s)
            }
            l.teleX = (l.teleX * 10).rounded() / 10
            if l.teleX < 1.5 { l.tele = nil }
        }
        cachedLenses = l
        return l
    }

    /// 某个倍数该用哪个物理镜头，以及这个镜头本身是几倍
    private func lensFor(zoom z: CGFloat) -> (device: AVCaptureDevice, base: CGFloat)? {
        let l = backLenses()
        guard let wide = l.wide else { return nil }
        if z < 0.95, let u = l.ultra { return (u, 0.5) }
        if let t = l.tele, z >= l.teleX - 0.05 { return (t, l.teleX) }
        return (wide, 1)
    }

    // MARK: 变焦

    /// 设置变焦（用户倍数）。ramp：镜头按钮平滑过渡
    func setZoom(_ z: CGFloat, ramp: Bool = false) {
        sessionQueue.async { self.applyZoom(z, ramp: ramp) }
    }

    /// 双指变焦开始 / 结束。捏的过程中尽量不换镜头（用数码放大顶着，避免一捏一卡），
    /// 松手后再换到这个倍数该用的镜头；只有当前镜头够不着（比如往 0.5× 缩）才马上换。
    func setPinching(_ on: Bool) {
        sessionQueue.async {
            self.pinching = on
            if !on { self.applyZoom(self.userZoom, ramp: false) }
        }
    }

    private func applyZoom(_ z: CGFloat, ramp: Bool) {
        guard let d = device else { return }
        // 后置拍照用的是单个物理镜头：倍数跨过镜头分界（比如 0.5→1、2→5）就换镜头
        userZoom = z
        if configured, mode == .photo, currentPosition == .back,
           let lens = lensFor(zoom: clamp(z, backLenses().ultra != nil ? 0.5 : 1, CameraService.maxUserZoom)),
           lens.device.uniqueID != d.uniqueID {
            // 捏的过程中，当前镜头还能放大到这个倍数就先不换（数码放大），松手再换
            let reachable = z * zoomScale >= d.minAvailableVideoZoomFactor
            if !(pinching && reachable) {
                configure(position: .back, mode: .photo, zoom: z)
                return
            }
        }
        let lo = d.minAvailableVideoZoomFactor
        let hi = min(d.maxAvailableVideoZoomFactor, CameraService.maxUserZoom * zoomScale)
        let factor = clamp(z * zoomScale, lo, hi)
        guard (try? d.lockForConfiguration()) != nil else { return }
        if ramp { d.ramp(toVideoZoomFactor: factor, withRate: 8) } else { d.videoZoomFactor = factor }
        d.unlockForConfiguration()
        let user = factor / zoomScale
        DispatchQueue.main.async { self.zoom = user }
    }

    // MARK: 对焦 / 曝光

    /// 点对焦。point：竖屏取景画面里的位置（0–1，左上原点，整幅画面坐标）
    func focus(at point: CGPoint) {
        sessionQueue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            // 竖屏画面坐标 → 传感器坐标（按传感器装的方向反转回去）
            let x = self.currentPosition == .front ? 1 - point.x : point.x, y = point.y
            let p: CGPoint
            switch Int(self.portraitAngle) {
            case 0: p = CGPoint(x: x, y: y)
            case 180: p = CGPoint(x: 1 - x, y: 1 - y)
            case 270: p = CGPoint(x: 1 - y, y: x)
            default: p = CGPoint(x: y, y: 1 - x)
            }
            if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = p; d.focusMode = .autoFocus }
            if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = p; d.exposureMode = .autoExpose }
            d.isSubjectAreaChangeMonitoringEnabled = true
            d.unlockForConfiguration()
        }
    }

    /// 曝光补偿（EV）
    func setExposureBias(_ ev: Double) {
        sessionQueue.async {
            guard let d = self.device, (try? d.lockForConfiguration()) != nil else { return }
            let v = clamp(Float(ev), d.minExposureTargetBias, d.maxExposureTargetBias)
            d.setExposureTargetBias(v, completionHandler: nil)
            d.unlockForConfiguration()
        }
    }

    // MARK: 拍照

    /// 拍一张（竖屏、已镜像的高清原图）
    func capturePhoto(flash: FlashMode, completion: @escaping (Result<CIImage, Error>) -> Void) {
        sessionQueue.async {
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            let (dims, scale) = self.photoDimensions()
            settings.maxPhotoDimensions = dims
            settings.photoQualityPrioritization = .balanced
            if self.photoOutput.supportedFlashModes.contains(flash.avMode) { settings.flashMode = flash.avMode }
            let id = settings.uniqueID
            let delegate = PhotoDelegate { [weak self] result in
                self?.sessionQueue.async { self?.photoDelegates[id] = nil }
                if scale < 1, case .success(let img) = result {
                    completion(.success(img.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale, kCIInputAspectRatioKey: 1])))
                } else {
                    completion(result)
                }
            }
            self.photoDelegates[id] = delegate
            self.photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }

    /// 当前画面的宽高比（宽 / 高，竖屏）
    var frameAspect: CGFloat { mode == .photo ? 3.0 / 4 : 9.0 / 16 }
}

extension CameraService: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === audioOutput { onAudioSample?(sampleBuffer); return }
        // 保险：万一某次切换后画面连接没转成竖屏（前置曾出现过横的画面），马上补设一次
        if connection.videoRotationAngle != portraitAngleSnapshot.get(), !orientationFixPending.get() {
            orientationFixPending.set(true)
            sessionQueue.async {
                self.applyConnectionSettings(position: self.currentPosition, mode: self.mode)
                self.orientationFixPending.set(false)
            }
        }
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        onVideoFrame?(pb, CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let done: (Result<CIImage, Error>) -> Void
    init(done: @escaping (Result<CIImage, Error>) -> Void) { self.done = done }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error { done(.failure(error)); return }
        guard let data = photo.fileDataRepresentation(),
              let img = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            done(.failure(CameraService.CameraError.captureFailed)); return
        }
        done(.success(img))
    }
}
