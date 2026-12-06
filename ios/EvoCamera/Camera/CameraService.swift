import AVFoundation
import Combine
import CoreImage
import UIKit

/// 相机硬件：打开 / 切换镜头、变焦、对焦、曝光、闪光灯、拍照。
/// 只管硬件，不管滤镜和构图；每一帧画面通过 onVideoFrame 交给 FramePipeline。
final class CameraService: NSObject, ObservableObject {
    enum CameraError: Error { case captureFailed }

    // MARK: 给界面用（主线程）
    @Published private(set) var position: AVCaptureDevice.Position = .back
    /// 当前变焦（用户看到的倍数：1 = 主摄）
    @Published private(set) var zoom: CGFloat = 1
    /// 镜头按钮（比如 0.5、1、2、5）
    @Published private(set) var lensStops: [CGFloat] = [1]
    @Published private(set) var hasFlash = false
    /// 能变焦到的最大倍数（变焦转盘的刻度范围）
    @Published private(set) var maxZoom: CGFloat = 1
    /// 点按对焦被系统取消了（画面变化很大，回到自动对焦），界面收起对焦框
    let focusReset = PassthroughSubject<Void, Never>()
    /// 上一张照片实际的像素（设置里显示，让用户知道系统真正给了多少）
    @Published private(set) var lastPhotoInfo = ""
    /// 这台手机的主摄能拍 4800 万像素（才显示 48MP 开关）
    @Published private(set) var maxResAvailable = false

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
    /// 前 / 后摄像头各自竖屏要转的角度，开机时就问好。翻转前后摄像头时直接按对的角度配置，
    /// 不会先按旧角度出几帧横着的画面、再重新配置一次转回来（那样会横一下、卡一下）
    private let knownAngles = Locked<[AVCaptureDevice.Position: CGFloat]>([:])
    /// 用来问系统"竖屏界面下该转多少度"的隐形预览层和观察（主线程）
    weak var rotationHost: CALayer?
    private var rotationLayer: AVCaptureVideoPreviewLayer?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    static let maxUserZoom: CGFloat = 25
    /// 后置主摄（1×）的等效焦距（毫米），变焦转盘上的数字从它算。
    /// 按 4:3 画面的视角、对角线换算成 35mm 等效；支持的 iPhone 主摄只有 24 和 26 两种，取近的那个。
    static let mainFocalLength: CGFloat = {
        guard let d = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else { return 24 }
        let fov = d.formats.filter { f in
            let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return abs(Int(s.width) * 3 - Int(s.height) * 4) <= 8
        }.map { Double($0.videoFieldOfView) }.max() ?? 0
        guard fov > 30, fov < 120 else { return 24 }
        return 17.31 / tan(fov / 2 * .pi / 180) < 25 ? 24 : 26
    }()
    /// 正在双指变焦 / 最近一次要的倍数（sessionQueue）
    private var pinching = false
    private var userZoom: CGFloat = 1
    /// 48MP 模式（用户在设置里开）：后置改用单个物理镜头，每颗都能拍 4800 万像素，
    /// 但换镜头要关掉一颗、启动另一颗（停约 0.3 秒），而且 48MP 格式最高 30 帧。
    /// 关着时用系统的多摄虚拟镜头：几颗镜头同时开着，换镜头、变焦完全不停，60 帧。
    private var maxRes = false
    /// 后置现在是不是在用单个物理镜头（48MP 模式）
    private var usingLenses = false
    /// 能拍满像素的硬件倍数（镜头本身的倍数）；不在这些倍数上就是数码放大，拍 1200 万
    private var nativeFactors: [CGFloat] = [1]
    /// 换镜头时让新镜头画面直接接上（沿用曝光白平衡、不显示启动黑帧）
    private let handoff = LensHandoff()

    override init() {
        super.init()
        handoff.onSettled = { [weak self] d in
            self?.sessionQueue.async { LensHandoff.resumeAuto(d) }
        }
        NotificationCenter.default.addObserver(forName: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil, queue: nil) { [weak self] note in
            guard let d = note.object as? AVCaptureDevice else { return }
            self?.sessionQueue.async { self?.resetFocus(d) }
        }
    }

    // MARK: 启动

    func start(mode: CaptureMode) {
        Task {
            var granted = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                granted = await AVCaptureDevice.requestAccess(for: .video)
            }
            guard granted else { return }
            sessionQueue.async {
                if !self.configured {
                    self.configure(position: .back, mode: mode)
                    if mode == .video { self.startAudio() }
                }
                if !self.session.isRunning { self.session.startRunning() }
                // 前置镜头趁现在先准备好（建输入、设格式），翻转时只剩真正换镜头那一步
                _ = self.unit(for: .front)
            }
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
    /// 再优先能跑 60 帧的（取景更丝滑），最后选宽度接近 1920 的。
    /// smooth：60 帧优先于最高像素（多摄虚拟镜头用）
    private func pickPhotoFormat(_ d: AVCaptureDevice, smooth: Bool = false) -> AVCaptureDevice.Format? {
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
            if smooth, supports60(a) != supports60(b) { return !supports60(a) }
            if maxPhoto(a) != maxPhoto(b) { return maxPhoto(a) < maxPhoto(b) }
            if supports60(a) != supports60(b) { return !supports60(a) }
            if is420f(a) != is420f(b) { return !is420f(a) }
            return abs(Int(da.width) - 1920) > abs(Int(db.width) - 1920)
        }
    }

    /// 在 sessionQueue 上调用
    private func configure(position: AVCaptureDevice.Position, mode: CaptureMode) {
        if let a = knownAngles.get()[position] { portraitAngle = a }
        configureSession(position: position, mode: mode)
        // 方向等在配置里已经设过；万一新连接要提交后才生效（前置曾出现过横的画面），这里再补一次。
        // 已经对了就什么都不改，不会多一次重新配置。
        applyConnectionSettings()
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
            // 顺便把前后两边的角度都问好，翻转时用
            for pos in [AVCaptureDevice.Position.back, .front] {
                guard let dev = pickDevice(pos) else { continue }
                let a = AVCaptureDevice.RotationCoordinator(device: dev, previewLayer: layer).videoRotationAngleForHorizonLevelPreview
                knownAngles.update { $0[pos] = a }
            }
        }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: d, previewLayer: rotationLayer)
        rotationCoordinator = coordinator
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            let pos = d.position
            self?.knownAngles.update { $0[pos] = angle }
            self?.sessionQueue.async {
                guard let self, angle != self.portraitAngle else { return }
                self.portraitAngle = angle
                self.applyConnectionSettings()
            }
        }
    }

    /// 画面统一转成竖屏；前置镜像（和照镜子一样）；不开防抖。
    /// 每一项都先比较再改：改这些会让摄像头重新配置（画面停一下），值没变就不能碰。
    private func applyConnectionSettings() {
        let angle = portraitAngle, mirrored = currentPosition == .front
        for output in [videoOutput as AVCaptureOutput, photoOutput] {
            guard let c = output.connection(with: .video) else { continue }
            if c.isVideoMirroringSupported {
                if c.automaticallyAdjustsVideoMirroring { c.automaticallyAdjustsVideoMirroring = false }
                if c.isVideoMirrored != mirrored { c.isVideoMirrored = mirrored }
            }
            if c.videoRotationAngle != angle, c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
        }
        // 不开防抖：防抖会让取景延后
        if let c = videoOutput.connection(with: .video), c.isVideoStabilizationSupported,
           c.preferredVideoStabilizationMode != .off {
            c.preferredVideoStabilizationMode = .off
        }
    }

    private func configureSession(position: AVCaptureDevice.Position, mode: CaptureMode) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // 48MP 模式下后置用单个物理镜头（换镜头见 switchLens），否则用多摄虚拟镜头（pickDevice）。
        // 先拿掉旧镜头，再去准备物理镜头，免得在虚拟镜头还开着时改它下面的镜头。
        let oldDevice = videoInput?.device
        if let old = videoInput { session.removeInput(old); videoInput = nil }
        let lens = position == .back && maxRes ? backLenses().first { $0.base == 1 } : nil
        let unit = lens == nil ? unit(for: position) : nil
        guard let d = lens?.device ?? unit?.device, let input = lens?.input ?? unit?.input,
              session.canAddInput(input) else { return }
        // 新镜头刚启动的黑帧不显示，屏幕停在上一帧直到新画面接上
        if let oldDevice, oldDevice.uniqueID != d.uniqueID { handoff.begin(from: oldDevice, to: d, carry: false) }

        // 拍照和录像共用同一个 4:3 画面格式：录像时由画面流水线裁成 9:16。
        // 这样切换拍照 / 录像不用重新配置摄像头，不会卡。
        session.sessionPreset = .inputPriority
        // 色域自己定（每颗镜头准备时设成 P3），换镜头时系统就不会再去改镜头的色域
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        session.addInput(input)
        videoInput = input
        device = d
        currentPosition = position
        usingLenses = lens != nil

        if let unit, !unit.prepared { session.sessionPreset = .photo }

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
        if photoOutput.maxPhotoQualityPrioritization != .quality { photoOutput.maxPhotoQualityPrioritization = .quality }
        // 拍照分辨率：系统允许的最高（用户 2026-12-05 决定：按苹果规则来，不写死）
        updateMaxPhotoDimensions(for: d)
        // 方向、镜像跟这次配置一起提交，不再单独重新配置一次
        applyConnectionSettings()

        // 变焦档位（和苹果相机一样）：.5 / 1 / 2 / 长焦 / 长焦×2（长焦是 4800 万像素时）
        zoomScale = 1
        nativeFactors = [1]
        var stops: [CGFloat] = [1]
        if usingLenses {
            let lenses = backLenses()
            if lenses.contains(where: { $0.base < 1 }) { stops.insert(0.5, at: 0) }
            stops.append(2)
            if let tele = lenses.first(where: { $0.base > 1.5 }) {
                stops.append(tele.base)
                if tele.is48 { stops.append(tele.base * 2) }
            }
        } else if position == .back {
            // 多摄虚拟镜头：有超广角时硬件 zoom 1.0 = 0.5×；切换点就是各镜头本身的倍数
            let switchOver = d.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
            let hasUltra = d.deviceType == .builtInTripleCamera || d.deviceType == .builtInDualWideCamera
            zoomScale = hasUltra ? (switchOver.first ?? 2) : 1
            nativeFactors = [1] + switchOver
            if hasUltra { stops.insert(0.5, at: 0) }
            stops.append(2)
            if d.deviceType == .builtInTripleCamera || d.deviceType == .builtInDualCamera, let tele = switchOver.last {
                let t = (tele / zoomScale * 10).rounded() / 10
                if t > 2.4 {
                    stops.append(t)
                    if teleShoots48 { stops.append(t * 2) }
                }
            }
        }
        let can48 = mainShoots48
        // 最大倍数：48MP 模式看长焦镜头能放多大，否则看当前镜头
        let reach = usingLenses ? (backLenses().last.map { $0.device.maxAvailableVideoZoomFactor * $0.base } ?? 1)
            : d.maxAvailableVideoZoomFactor / zoomScale
        let maxZ = min(CameraService.maxUserZoom, reach)
        let flash = d.hasFlash
        self.mode = mode
        configured = true
        applyZoom(1, ramp: false)
        DispatchQueue.main.async {
            self.position = position
            self.lensStops = stops
            self.hasFlash = flash
            self.zoom = 1
            self.maxZoom = maxZ
            self.maxResAvailable = can48
        }
    }

    /// 48MP 开关（设置里）。换了就重新配置后置镜头
    func setMaxResolution(_ on: Bool) {
        sessionQueue.async {
            guard on != self.maxRes else { return }
            self.maxRes = on
            // 用过单个物理镜头后，多摄虚拟镜头下面的镜头格式被改过，回去时重新准备一次
            if !on { self.units[.back] = nil }
            if self.configured, self.currentPosition == .back { self.configure(position: .back, mode: self.mode) }
        }
    }

    /// 主摄 / 长焦能不能拍 4800 万像素（只查一次）
    private lazy var mainShoots48 = Self.shoots48(.builtInWideAngleCamera)
    private lazy var teleShoots48 = Self.shoots48(.builtInTelephotoCamera)

    /// 某颗后置物理镜头能不能拍 4800 万像素
    private static func shoots48(_ type: AVCaptureDevice.DeviceType) -> Bool {
        AVCaptureDevice.default(type, for: .video, position: .back)?.formats.contains { f in
            f.supportedMaxPhotoDimensions.contains { Int($0.width) * Int($0.height) > 36_000_000 }
        } ?? false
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

    /// 前置 / 后置（多摄虚拟镜头）各一套：设备、输入、格式第一次用时就准备好（镜头没在用时设格式不影响取景），
    /// 之后翻转前后摄像头直接拿来用，配置里只剩换输入这一步
    private struct CameraUnit {
        let device: AVCaptureDevice
        let input: AVCaptureDeviceInput
        /// 格式设好了（找不到合适格式时退回系统的拍照预设）
        let prepared: Bool
    }
    private var units: [AVCaptureDevice.Position: CameraUnit] = [:]

    private func unit(for position: AVCaptureDevice.Position) -> CameraUnit? {
        if let u = units[position] { return u }
        guard let d = pickDevice(position), let input = try? AVCaptureDeviceInput(device: d) else { return nil }
        let u = CameraUnit(device: d, input: input, prepared: prepare(d, smooth: position == .back))
        units[position] = u
        return u
    }

    /// 给镜头设好取景格式（4:3、最高拍照像素）、P3 广色域和帧率：
    /// 能 60 帧就 60 帧（更丝滑），光线暗时允许降到 30 帧，保证曝光够
    private func prepare(_ d: AVCaptureDevice, smooth: Bool = false) -> Bool {
        guard let fmt = pickPhotoFormat(d, smooth: smooth), (try? d.lockForConfiguration()) != nil else { return false }
        d.activeFormat = fmt
        if fmt.supportedColorSpaces.contains(.P3_D65) { d.activeColorSpace = .P3_D65 }
        let maxRate = fmt.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        d.activeVideoMinFrameDuration = CMTime(value: 1, timescale: maxRate >= 60 ? 60 : 30)
        d.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
        d.unlockForConfiguration()
        return true
    }

    /// 拍照分辨率：这颗镜头系统允许的最高（用户 2026-12-05 决定：按苹果规则来，不写死）。没变就不改
    private func updateMaxPhotoDimensions(for d: AVCaptureDevice) {
        guard let best = d.activeFormat.supportedMaxPhotoDimensions
            .max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) else { return }
        let cur = photoOutput.maxPhotoDimensions
        if best.width != cur.width || best.height != cur.height { photoOutput.maxPhotoDimensions = best }
    }

    // MARK: 后置物理镜头（提前准备好，换镜头只换输入）

    private final class Lens {
        let device: AVCaptureDevice
        /// 这颗镜头本身是几倍（超广角 0.5、主摄 1、长焦比如 4）
        let base: CGFloat
        let input: AVCaptureDeviceInput
        let is48: Bool
        init(device: AVCaptureDevice, base: CGFloat, input: AVCaptureDeviceInput, is48: Bool) {
            self.device = device; self.base = base; self.input = input; self.is48 = is48
        }
    }
    private var cachedLenses: [Lens]?

    /// 后置三颗镜头。第一次调用时把每颗的输入、取景格式、帧率都设好，之后换镜头不用再设
    private func backLenses() -> [Lens] {
        if let c = cachedLenses { return c }
        var teleX: CGFloat = 0
        if let tri = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back) {
            let s = tri.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) }
            if s.count >= 2 { teleX = s[1] / s[0] }
        } else if let dual = AVCaptureDevice.default(.builtInDualCamera, for: .video, position: .back),
                  let s = dual.virtualDeviceSwitchOverVideoZoomFactors.first {
            teleX = CGFloat(truncating: s)
        }
        teleX = (teleX * 10).rounded() / 10
        var out: [Lens] = []
        for (type, base) in [(AVCaptureDevice.DeviceType.builtInUltraWideCamera, CGFloat(0.5)),
                             (.builtInWideAngleCamera, 1), (.builtInTelephotoCamera, teleX)] {
            guard base > 0, let d = AVCaptureDevice.default(type, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: d) else { continue }
            _ = prepare(d)
            let is48 = d.activeFormat.supportedMaxPhotoDimensions.contains { Int($0.width) * Int($0.height) > 36_000_000 }
            out.append(Lens(device: d, base: base, input: input, is48: is48))
        }
        if out.contains(where: { $0.base == 1 }) == false { out = [] }
        cachedLenses = out
        return out
    }

    /// 某个倍数该用哪颗镜头
    private func lensFor(zoom z: CGFloat) -> Lens? {
        let l = backLenses()
        if z < 0.95, let u = l.first(where: { $0.base < 1 }) { return u }
        if let t = l.first(where: { $0.base > 1.5 }), z >= t.base - 0.05 { return t }
        return l.first { $0.base == 1 }
    }

    /// 换镜头：只把输入换成另一颗（格式、帧率、色域早就设好了），输出、录音都不动，
    /// 新画面连接的方向跟换镜头放在同一次配置里提交，摄像头只重新配置一次。
    /// 新镜头沿用旧镜头的曝光和白平衡，出第一帧正常画面前屏幕停在旧镜头最后一帧（见 LensHandoff）。
    private func switchLens(to lens: Lens, zoom z: CGFloat) {
        guard let old = videoInput, old !== lens.input else { return }
        let d = lens.device
        // 先把新镜头的倍数调好，接上时画面大小一致
        if (try? d.lockForConfiguration()) != nil {
            d.videoZoomFactor = clamp(z / lens.base, d.minAvailableVideoZoomFactor, d.maxAvailableVideoZoomFactor)
            d.unlockForConfiguration()
        }
        handoff.begin(from: old.device, to: d)
        session.beginConfiguration()
        session.removeInput(old)
        guard session.canAddInput(lens.input) else {
            session.addInput(old)
            session.commitConfiguration()
            handoff.cancel(d)
            return
        }
        session.addInput(lens.input)
        videoInput = lens.input
        device = d
        zoomScale = 1 / lens.base
        updateMaxPhotoDimensions(for: d)
        applyConnectionSettings()
        session.commitConfiguration()
        applyConnectionSettings()
        let flash = d.hasFlash
        DispatchQueue.main.async {
            self.hasFlash = flash
            self.watchRotation(for: d)
        }
    }

    /// 双指变焦开始 / 结束。捏的过程中尽量不换镜头（当前镜头数码放大顶着），松手后再换到合适的镜头；
    /// 只有当前镜头够不着（比如往 0.5× 缩）才马上换。
    func setPinching(_ on: Bool) {
        sessionQueue.async {
            self.pinching = on
            if !on { self.applyZoom(self.userZoom, ramp: false) }
        }
    }

    // MARK: 变焦

    /// 设置变焦（用户倍数）。ramp：镜头按钮平滑过渡
    func setZoom(_ z: CGFloat, ramp: Bool = false) {
        sessionQueue.async { self.applyZoom(z, ramp: ramp) }
    }

    private func applyZoom(_ z: CGFloat, ramp: Bool) {
        userZoom = z
        if configured, usingLenses, let d = device, let target = lensFor(zoom: max(z, 0.5)),
           target.device.uniqueID != d.uniqueID {
            let reachable = z * zoomScale >= d.minAvailableVideoZoomFactor
            if !(pinching && reachable) { switchLens(to: target, zoom: z) }
        }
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

    /// 系统发现画面变化很大（点按对焦后转去拍别的了）：回到画面中心的连续自动对焦 / 测光
    private func resetFocus(_ d: AVCaptureDevice) {
        guard d.uniqueID == device?.uniqueID, (try? d.lockForConfiguration()) != nil else { return }
        let center = CGPoint(x: 0.5, y: 0.5)
        if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = center }
        if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
        if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = center }
        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
        d.isSubjectAreaChangeMonitoringEnabled = false
        d.unlockForConfiguration()
        DispatchQueue.main.async { self.focusReset.send() }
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
            // 镜头原生倍数（0.5×、1×、4×）拍满像素；数码放大（2×、8×）时拍 1200 万（和苹果相机一样，放大后满像素没意义还偏暗）
            let zf = self.device?.videoZoomFactor ?? 1
            let native = self.nativeFactors.contains { abs($0 - zf) <= $0 * 0.02 }
            let dims = self.device?.activeFormat.supportedMaxPhotoDimensions ?? []
            let twelve = dims.filter { Int($0.width) * Int($0.height) < 16_000_000 }.max { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }
            settings.maxPhotoDimensions = native ? self.photoOutput.maxPhotoDimensions : (twelve ?? self.photoOutput.maxPhotoDimensions)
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
        // 保险：万一某次切换后画面连接没转成竖屏，马上补设一次；转向不对的帧不显示（屏幕停在上一帧，不会横一下）
        let wanted = portraitAngleSnapshot.get()
        if connection.videoRotationAngle != wanted, connection.isVideoRotationAngleSupported(wanted) {
            if !orientationFixPending.get() {
                orientationFixPending.set(true)
                sessionQueue.async {
                    self.applyConnectionSettings()
                    self.orientationFixPending.set(false)
                }
            }
            return
        }
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer), handoff.accept(pb, from: connection) else { return }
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
