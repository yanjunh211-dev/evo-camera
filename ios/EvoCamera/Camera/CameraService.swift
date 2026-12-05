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
    /// 上一张照片实际的像素（设置里显示，让用户知道系统真正给了多少）
    @Published private(set) var lastPhotoInfo = ""

    let session = AVCaptureSession()
    /// 相机画面回调（在 videoQueue 上）
    var onVideoFrame: ((CVPixelBuffer, CMTime) -> Void)?
    var onAudioSample: ((CMSampleBuffer) -> Void)?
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
                if !self.configured {
                    self.configure(position: .back, mode: mode)
                    if mode == .video { self.startAudio() }
                }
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

    /// 选 4:3 取景格式：先看系统允许拍的最高像素（不写死，新系统 / 新机型开放更高就自动用上），
    /// 再优先能跑 60 帧的（取景更丝滑），最后选宽度接近 1920 的
    private func pickPhotoFormat(_ d: AVCaptureDevice) -> AVCaptureDevice.Format? {
        let candidates = d.formats.filter { f in
            let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let ratio = CGFloat(dim.width) / CGFloat(dim.height)
            // 不限像素编码：新机型的 4800 万像素拍照可能只挂在 10 位等格式上（取景输出统一转成 420f）
            return abs(ratio - 4.0 / 3) < 0.01 && dim.width >= 1440
                && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 }
        }
        func is420f(_ f: AVCaptureDevice.Format) -> Bool {
            CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        }
        func supports60(_ f: AVCaptureDevice.Format) -> Bool { f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 } }
        func maxPhoto(_ f: AVCaptureDevice.Format) -> Int { f.supportedMaxPhotoDimensions.map { Int($0.width) * Int($0.height) }.max() ?? 0 }
        return candidates.max { a, b in
            let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription), db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            if maxPhoto(a) != maxPhoto(b) { return maxPhoto(a) < maxPhoto(b) }
            if supports60(a) != supports60(b) { return !supports60(a) }
            if is420f(a) != is420f(b) { return !is420f(a) }
            return abs(Int(da.width) - 1920) > abs(Int(db.width) - 1920)
        }
    }

    /// 在 sessionQueue 上调用
    private func configure(position: AVCaptureDevice.Position, mode: CaptureMode) {
        configureSession(position: position, mode: mode)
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
        // 不开防抖：防抖会让取景延后，而且拍照 / 录像切换时改防抖会让摄像头重新配置（卡一下）
        if let c = videoOutput.connection(with: .video), c.isVideoStabilizationSupported {
            c.preferredVideoStabilizationMode = .off
        }
    }

    private func configureSession(position: AVCaptureDevice.Position, mode: CaptureMode) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        guard let d = pickDevice(position) else { return }
        if let old = videoInput { session.removeInput(old); videoInput = nil }
        guard let input = try? AVCaptureDeviceInput(device: d), session.canAddInput(input) else { return }

        // 拍照和录像共用同一个 4:3 画面格式：录像时由画面流水线裁成 9:16。
        // 这样切换拍照 / 录像不用重新配置摄像头，不会卡。
        session.sessionPreset = .inputPriority
        session.addInput(input)
        videoInput = input
        device = d

        if let fmt = pickPhotoFormat(d) {
            if (try? d.lockForConfiguration()) != nil {
                d.activeFormat = fmt
                d.unlockForConfiguration()
            }
        } else {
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
        // 拍照分辨率：系统允许的最高（用户 2026-12-05 决定：按苹果规则来，不写死）
        let dims = d.activeFormat.supportedMaxPhotoDimensions
        if let best = dims.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
            photoOutput.maxPhotoDimensions = best
        }

        // 变焦：超广角设备上硬件 zoom 1.0 = 0.5×
        let switchOver = d.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
        let hasUltra = d.deviceType == .builtInTripleCamera || d.deviceType == .builtInDualWideCamera
        zoomScale = hasUltra ? (switchOver.first ?? 2) : 1
        var stops: [CGFloat] = []
        if hasUltra { stops.append(0.5) }
        stops.append(1)
        if position == .back { stops.append(2) }
        if d.deviceType == .builtInTripleCamera || d.deviceType == .builtInDualCamera, let tele = switchOver.last {
            let t = (tele / zoomScale * 10).rounded() / 10
            if t > 2.4 {
                stops.append(t)
                // 和苹果相机一样：长焦是 4800 万像素的（比如 iPhone 17 Pro 的 4×），再加一个 2 倍档（8×）
                if let tele = AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back),
                   tele.formats.contains(where: { f in f.supportedMaxPhotoDimensions.contains { Int($0.width) * Int($0.height) > 36_000_000 } }) {
                    stops.append(t * 2)
                }
            }
        }
        let flash = d.hasFlash
        self.mode = mode
        self.currentPosition = position
        configured = true
        applyZoom(1, ramp: false)
        // 诊断：这个摄像头所有格式里系统允许的最高拍照尺寸（不论比例、编码），以及当前格式的编码
        func fourCC(_ f: AVCaptureDevice.Format) -> String {
            let t = CMFormatDescriptionGetMediaSubType(f.formatDescription)
            return String(bytes: [24, 16, 8, 0].map { UInt8((t >> $0) & 0xFF) }, encoding: .ascii) ?? "?"
        }
        let allMax = d.formats.flatMap { f in f.supportedMaxPhotoDimensions.map { (f, $0) } }
            .max { Int($0.1.width) * Int($0.1.height) < Int($1.1.width) * Int($1.1.height) }
        let allMaxDesc = allMax.map { m in
            let fd = CMVideoFormatDescriptionGetDimensions(m.0.formatDescription)
            return " · 所有格式最高 \(m.1.width)×\(m.1.height)（\(fd.width)×\(fd.height) \(fourCC(m.0))）"
        } ?? ""
        // 诊断：各个物理镜头（全部格式 / 多机位可用格式）的最高拍照像素，看能不能用多机位模式拿 48MP
        func mp(_ x: CMVideoDimensions?) -> String {
            guard let x else { return "-" }
            return "\(Int((Double(x.width) * Double(x.height) / 1_000_000).rounded()))"
        }
        func lensMax(_ t: AVCaptureDevice.DeviceType) -> String {
            guard let dev = AVCaptureDevice.default(t, for: .video, position: .back) else { return "无" }
            let area = { (x: CMVideoDimensions) in Int(x.width) * Int(x.height) }
            let all = dev.formats.flatMap(\.supportedMaxPhotoDimensions).max { area($0) < area($1) }
            let multi = dev.formats.filter(\.isMultiCamSupported).flatMap(\.supportedMaxPhotoDimensions).max { area($0) < area($1) }
            return "\(mp(all))/\(mp(multi))"
        }
        let lensDiag = "\n镜头最高MP(全部/多机位)：超广 \(lensMax(.builtInUltraWideCamera)) 主 \(lensMax(.builtInWideAngleCamera)) 长焦 \(lensMax(.builtInTelephotoCamera)) · 多机位支持 \(AVCaptureMultiCamSession.isMultiCamSupported ? "是" : "否")"
        let desc = "\(d.localizedName) · \(CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription).width)×\(CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription).height) · 最高可拍 \(photoOutput.maxPhotoDimensions.width)×\(photoOutput.maxPhotoDimensions.height) (\(Int((Double(photoOutput.maxPhotoDimensions.width) * Double(photoOutput.maxPhotoDimensions.height) / 1_000_000).rounded()))MP) \(fourCC(d.activeFormat))\(allMaxDesc)\(lensDiag)"
        DispatchQueue.main.async {
            self.position = position
            self.lensStops = stops
            self.hasFlash = flash
            self.zoom = 1
            self.info = desc
        }
    }

    /// 拍照 / 录像切换：画面不动（同一套摄像头设置），只开关麦克风。
    /// 麦克风放在单独的录音会话里，开关它不会打断取景画面。
    func switchMode(_ mode: CaptureMode) {
        sessionQueue.async {
            guard self.configured, mode != self.mode else { return }
            self.mode = mode
        }
        if mode == .video { startAudio() } else { stopAudio() }
    }

    // MARK: 录音（单独的会话，录像模式才开，拍照模式不弹麦克风权限）

    private let audioSession = AVCaptureSession()
    private let audioQueue = DispatchQueue(label: "evo.camera.audio")

    private func startAudio() {
        audioQueue.async {
            if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
                let sem = DispatchSemaphore(value: 0)
                AVCaptureDevice.requestAccess(for: .audio) { _ in sem.signal() }
                sem.wait()
            }
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
            if self.audioInput == nil {
                self.audioSession.beginConfiguration()
                if let mic = AVCaptureDevice.default(for: .audio), let ai = try? AVCaptureDeviceInput(device: mic),
                   self.audioSession.canAddInput(ai) {
                    self.audioSession.addInput(ai); self.audioInput = ai
                }
                if self.audioSession.canAddOutput(self.audioOutput) {
                    self.audioOutput.setSampleBufferDelegate(self, queue: self.videoQueue)
                    self.audioSession.addOutput(self.audioOutput)
                }
                self.audioSession.commitConfiguration()
            }
            if !self.audioSession.isRunning { self.audioSession.startRunning() }
        }
    }

    private func stopAudio() {
        audioQueue.async {
            if self.audioSession.isRunning { self.audioSession.stopRunning() }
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

    // MARK: 变焦

    /// 设置变焦（用户倍数）。ramp：镜头按钮平滑过渡
    func setZoom(_ z: CGFloat, ramp: Bool = false) {
        sessionQueue.async { self.applyZoom(z, ramp: ramp) }
    }

    private func applyZoom(_ z: CGFloat, ramp: Bool) {
        guard let d = device else { return }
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
            settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
            // 最高画质优先：系统只有在这一档才肯出最高像素（.speed 会降到 1200 万）
            settings.photoQualityPrioritization = .quality
            if self.photoOutput.supportedFlashModes.contains(flash.avMode) { settings.flashMode = flash.avMode }
            let id = settings.uniqueID
            let delegate = PhotoDelegate { [weak self] result in
                self?.sessionQueue.async { self?.photoDelegates[id] = nil }
                if case .success(let img) = result {
                    let w = Int(img.extent.width), h = Int(img.extent.height)
                    let mp = Int((Double(w * h) / 1_000_000).rounded())
                    DispatchQueue.main.async { self?.lastPhotoInfo = "\(w)×\(h) · \(mp)MP" }
                }
                completion(result)
            }
            self.photoDelegates[id] = delegate
            self.photoOutput.capturePhoto(with: settings, delegate: delegate)
        }
    }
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
