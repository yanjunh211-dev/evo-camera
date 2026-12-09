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
    /// 当前镜头能录的格式（录像右上角的选择），和正在用 / 要用的那个
    @Published private(set) var videoOptions: [VideoFormat] = []
    @Published private(set) var videoFormat: VideoFormat?
    /// 现在的镜头和格式能拍实况照片（才显示实况开关）
    @Published private(set) var liveSupported = false

    let session = AVCaptureSession()
    /// 相机画面回调（在 videoQueue 上）
    var onVideoFrame: ((CVPixelBuffer, CMTime) -> Void)?
    var onAudioSample: ((CMSampleBuffer) -> Void)?
    /// 切换（前后镜头、拍照 / 录像、录像格式、实况）开始 true / 配置做完 false：取景做模糊过渡（用户 2026-12-09 要的）
    var onTransition: ((Bool) -> Void)?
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
    /// 后置单颗镜头能拍的最高像素（百万，往下取整：4800 万像素传感器是 48）。
    /// 比平时多摄虚拟镜头给的约 1200 万高，设置里才显示"最高像素"开关
    static let lensMaxMP: Int = {
        var best = 0
        for type in [AVCaptureDevice.DeviceType.builtInUltraWideCamera, .builtInWideAngleCamera, .builtInTelephotoCamera] {
            guard let d = AVCaptureDevice.default(type, for: .video, position: .back) else { continue }
            for f in d.formats { for dim in f.supportedMaxPhotoDimensions { best = max(best, Int(dim.width) * Int(dim.height)) } }
        }
        return best / 1_000_000
    }()
    static var maxResAvailable: Bool { lensMaxMP > 16 }
    /// 正在双指变焦 / 最近一次要的倍数（sessionQueue）
    private var pinching = false
    private var userZoom: CGFloat = 1
    /// 最高像素模式（用户在设置里开，只在拍照时用）：后置改用单个物理镜头，每颗都拍它自己的最高像素（比如 4800 万），
    /// 但换镜头要关掉一颗、启动另一颗（停约 0.3 秒），而且最高像素格式一般只有 30 帧。
    /// 关着时（和录像时）用系统的多摄虚拟镜头：几颗镜头同时开着，换镜头、变焦完全不停，60 帧。
    private var maxRes = false
    /// 后置现在是不是在用单个物理镜头（最高像素模式）
    private var usingLenses = false
    /// 后置镜头的格式最后是谁设的。多摄虚拟镜头和单个物理镜头其实是同几颗镜头，
    /// 一边改了格式，换到另一边时要重新设一次
    private enum BackFormatOwner { case none, virtual, lenses }
    private var backFormatOwner = BackFormatOwner.none
    /// 用户选的录像格式（id，空 = 自动选最好的）/ 各镜头能录的格式（sessionQueue）
    private var preferredVideo = ""
    private var videoOptionCache: [String: [VideoFormat]] = [:]
    /// 曝光补偿 / 手动白平衡色温（nil = 自动），换镜头后在新镜头上重新设（sessionQueue）
    private var exposureBias: Float = 0
    private var manualKelvin: Float?
    /// 镜头现在用的是拍照格式（4:3）。录像时能用拍照格式直接出就不换格式，拍照输出也一直接着，切换拍照 / 录像不卡
    private var photoFormatActive = true
    /// 用户开了实况（sessionQueue）。实况拍摄本身在镜头支持时一直开着，这个只决定要不要问麦克风权限
    private var livePhoto = false
    /// 能拍满像素的硬件倍数（镜头本身的倍数）；不在这些倍数上就是数码放大，拍 1200 万
    private var nativeFactors: [CGFloat] = [1]
    /// 换镜头时让新镜头画面直接接上（沿用曝光白平衡、不显示启动黑帧）
    private let handoff = LensHandoff()
    /// 每颗镜头哪些格式能拍实况（开机试出来的，见 LiveFormats）
    private var liveFormatCache: [String: Set<String>] = [:]
    /// 麦克风的"声音数据输出"会不会让实况拍不了（开机试过才知道，nil = 还没试过）。
    /// 会的话拍照时只接麦克风输入（实况的声音从它来），声音数据输出只在录像模式接
    private var audioOutputBlocksLive: Bool? = LiveFormats.audioOutputBlocksLive
    /// 后置所有格式都试不出实况、但"照片"预设能拍：开着实况拍照时改用照片预设
    private var livePhotoPreset = LiveFormats.photoPresetWorks
    /// 切换时画面停了多久（隐藏诊断页用）
    private let gapMeter = FrameGapMeter()
    /// 开机试实况的结果（诊断页用）
    private var liveProbeNote = "not probed this launch"
    /// 多摄虚拟镜头换镜头、画面尺寸变化（诊断页用）
    private var constituentObservation: NSKeyValueObservation?
    private let cameraEvents = Locked<[String]>([])
    private var lastFrameDims = CMVideoDimensions(width: 0, height: 0)
    private let launchTime = CACurrentMediaTime()

    override init() {
        super.init()
        handoff.onSettled = { [weak self] d in
            self?.sessionQueue.async {
                guard let self else { return }
                LensHandoff.resumeAuto(d, whiteBalance: self.manualKelvin == nil)
                self.applyWhiteBalance(d)
            }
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
                if !self.configured { self.configure(position: .back, mode: mode) }
                if !self.session.isRunning { self.session.startRunning() }
                // 前置镜头趁现在先准备好（建输入、设格式），翻转时只剩真正换镜头那一步
                _ = self.unit(for: .front)
                // 录像、实况要声音：摄像头权限之后再问麦克风
                if self.mode == .video || self.livePhoto { self.ensureMic() }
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

    /// 能当拍照取景用的格式：4:3、够大、能跑 30 帧。
    /// 不限像素编码：新机型的 4800 万像素拍照可能只挂在 10 位等格式上（取景输出统一转成 420f）
    private func photoCandidates(_ d: AVCaptureDevice) -> [AVCaptureDevice.Format] {
        d.formats.filter { f in
            let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let ratio = CGFloat(dim.width) / CGFloat(dim.height)
            return abs(ratio - 4.0 / 3) < 0.01 && dim.width >= 1440
                && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 30 }
        }
    }

    /// 这颗镜头能拍实况的格式（开机试过才知道，没试过是 nil）
    private func liveFormats(for d: AVCaptureDevice) -> Set<String>? {
        if let c = liveFormatCache[d.uniqueID] { return c }
        guard let saved = LiveFormats.load(for: d) else { return nil }
        liveFormatCache[d.uniqueID] = saved
        return saved
    }

    /// 选 4:3 取景格式。
    /// smooth（后置多摄虚拟镜头，平时拍照、录像都用它）：
    ///   1. 开了实况时，能拍实况的优先（不然实况拍不了）
    ///   2. 能直接出用户选的录像格式的优先：拍照 ↔ 录像不用换传感器模式，切换不卡
    ///   3. 能拍实况的优先（开关实况时不用换格式）
    ///   4. 能跑 60 帧的（取景更丝滑）→ 拍照像素高的 → 8 位 YUV → 宽度接近 1920
    /// 否则（前置、最高像素模式的单颗镜头）：拍照像素最高优先，再 60 帧、能出录像格式。
    private func pickPhotoFormat(_ d: AVCaptureDevice, smooth: Bool = false) -> AVCaptureDevice.Format? {
        let candidates = photoCandidates(d)
        let liveSet = liveFormats(for: d)
        func live(_ f: AVCaptureDevice.Format) -> Bool { liveSet?.contains(LiveFormats.signature(f)) ?? false }
        func is420f(_ f: AVCaptureDevice.Format) -> Bool {
            CMFormatDescriptionGetMediaSubType(f.formatDescription) == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        }
        func supports60(_ f: AVCaptureDevice.Format) -> Bool { f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 60 } }
        func maxPhoto(_ f: AVCaptureDevice.Format) -> Int { f.supportedMaxPhotoDimensions.map { Int($0.width) * Int($0.height) }.max() ?? 0 }
        let video = resolvedVideo(videoOptions(of: d))
        // 按同分辨率最高那档帧率挑：选 30 / 60 都落在同一个格式上，换帧率不换格式
        let anchor = video.map { anchorVideo($0, on: d) }
        func records(_ f: AVCaptureDevice.Format) -> Bool {
            guard let v = video, let a = anchor else { return false }
            return Self.format(f, canRecord: a) && Self.format(f, canRecord: v)
        }
        return candidates.max { a, b in
            let da = CMVideoFormatDescriptionGetDimensions(a.formatDescription), db = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
            if smooth {
                if livePhoto, live(a) != live(b) { return !live(a) }
                if records(a) != records(b) { return !records(a) }
                if supports60(a) != supports60(b) { return !supports60(a) }
                if live(a) != live(b) { return !live(a) }
                if maxPhoto(a) != maxPhoto(b) { return maxPhoto(a) < maxPhoto(b) }
            } else {
                if maxPhoto(a) != maxPhoto(b) { return maxPhoto(a) < maxPhoto(b) }
                if supports60(a) != supports60(b) { return !supports60(a) }
                if records(a) != records(b) { return !records(a) }
                if live(a) != live(b) { return !live(a) }
            }
            if is420f(a) != is420f(b) { return !is420f(a) }
            return abs(Int(da.width) - 1920) > abs(Int(db.width) - 1920)
        }
    }

    /// 同一分辨率里不超过 60 帧的最高一档（24 / 30 → 60）。挑格式时按它挑，换帧率时格式不用变
    private func anchorVideo(_ v: VideoFormat, on d: AVCaptureDevice) -> VideoFormat {
        guard v.fps <= 60 else { return v }
        return videoOptions(of: d).filter { $0.height == v.height && $0.fps >= v.fps && $0.fps <= 60 }
            .max { $0.fps < $1.fps } ?? v
    }

    private static func format(_ f: AVCaptureDevice.Format, supports fps: Int) -> Bool {
        let r = Double(fps)
        return f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= r + 0.01 && $0.maxFrameRate >= r - 0.01 }
    }

    /// 设不了格式时用系统预设（在 beginConfiguration 里）。照片预设默认 15–30 帧，暗处取景会掉到 15 帧：固定 30 帧
    private func usePreset(_ d: AVCaptureDevice) {
        session.sessionPreset = mode == .video ? .high : .photo
        guard mode == .photo, (try? d.lockForConfiguration()) != nil else { return }
        // 色域和平时一样用 P3（预设不会帮我们设），颜色才和不开实况时一致
        if d.activeFormat.supportedColorSpaces.contains(.P3_D65), d.activeColorSpace != .P3_D65 { d.activeColorSpace = .P3_D65 }
        let thirty = CMTime(value: 1, timescale: 30)
        if d.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.maxFrameRate >= 29.9 }) {
            d.activeVideoMinFrameDuration = thirty
            d.activeVideoMaxFrameDuration = thirty
        }
        d.unlockForConfiguration()
    }

    /// 开着实况、后置格式都拍不了实况、照片预设能拍：拍照用照片预设
    private func usesLivePreset(_ d: AVCaptureDevice) -> Bool {
        livePhoto && livePhotoPreset && d.position == .back && !usingLenses && (liveFormats(for: d)?.isEmpty ?? true)
    }

    /// 4:3 的拍照格式能不能直接出这个录像格式：竖拍 9:16 是把 4:3 画面左右裁掉一点（横向用满传感器），
    /// 所以画面宽度要不小于录像的长边，帧率也要够
    private static func format(_ f: AVCaptureDevice.Format, canRecord v: VideoFormat) -> Bool {
        let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let fps = Double(v.fps)
        return Int(s.width) >= v.width
            && f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= fps + 0.01 && $0.maxFrameRate >= fps - 0.01 }
    }

    /// 在 sessionQueue 上调用
    private func configure(position: AVCaptureDevice.Position, mode: CaptureMode) {
        if let a = knownAngles.get()[position] { portraitAngle = a }
        configureSession(position: position, mode: mode)
        // 第一次启动：相机还没开始取景，趁现在试出哪些格式能拍实况（设格式不会让画面停），再按结果重新选格式
        if !session.isRunning, position == .back, !usingLenses, let d = device, session.outputs.contains(photoOutput),
           liveFormats(for: d) == nil || (audioInput != nil && audioOutputBlocksLive == nil) {
            probeLiveFormats(d)
        }
        // 方向等在配置里已经设过；万一新连接要提交后才生效（前置曾出现过横的画面），这里再补一次。
        // 已经对了就什么都不改，不会多一次重新配置。
        applyConnectionSettings()
        if let d = device { DispatchQueue.main.async { self.watchRotation(for: d) } }
    }

    private func probeLiveFormats(_ d: AVCaptureDevice) {
        liveProbeNote = ""
        // 先把声音数据输出拿掉，免得它挡住实况、试不出格式
        if session.outputs.contains(audioOutput) {
            session.beginConfiguration()
            session.removeOutput(audioOutput)
            session.commitConfiguration()
        }
        // 1. 每个拍照格式试一下
        if liveFormats(for: d) == nil {
            let found = LiveFormats.probe(d, candidates: photoCandidates(d), output: photoOutput, session: session)
            liveFormatCache[d.uniqueID] = found
            // 一个都没试出来可能是这台手机 / 这个系统的时机问题：不记住，下次启动再试
            if !found.isEmpty { LiveFormats.save(found, for: d) }
            liveProbeNote = "formats \(found.count)"
            // 都不行：试试"照片"预设（苹果示例就是这么开实况的）
            if found.isEmpty {
                session.beginConfiguration()
                session.sessionPreset = .photo
                syncBufferDimensions()
                session.commitConfiguration()
                livePhotoPreset = photoOutput.isLivePhotoCaptureSupported
                LiveFormats.photoPresetWorks = livePhotoPreset
                liveProbeNote += " · photo preset \(livePhotoPreset)"
            }
        }
        // 2. 在能拍实况的格式上，看声音数据输出接着会不会让实况拍不了
        if audioInput != nil, audioOutputBlocksLive == nil {
            let set = liveFormats(for: d) ?? []
            if let f = photoCandidates(d).first(where: { set.contains(LiveFormats.signature($0)) }),
               (try? d.lockForConfiguration()) != nil {
                d.activeFormat = f
                d.unlockForConfiguration()
            }
            let without = photoOutput.isLivePhotoCaptureSupported
            session.beginConfiguration()
            if session.canAddOutput(audioOutput) {
                audioOutput.setSampleBufferDelegate(self, queue: videoQueue)
                session.addOutput(audioOutput)
            }
            session.commitConfiguration()
            let with = photoOutput.isLivePhotoCaptureSupported
            session.beginConfiguration()
            if session.outputs.contains(audioOutput) { session.removeOutput(audioOutput) }
            session.commitConfiguration()
            if with { audioOutputBlocksLive = false } else if without { audioOutputBlocksLive = true }
            if let b = audioOutputBlocksLive { LiveFormats.audioOutputBlocksLive = b }
            liveProbeNote += " · live without audio out \(without) · with \(with)"
        }
        session.beginConfiguration()
        if session.sessionPreset != .inputPriority { session.sessionPreset = .inputPriority }
        if !applyModeFormat(d, smooth: true, force: true) { usePreset(d) }
        syncAudioOutput()
        syncPhotoOutput(for: d)
        session.commitConfiguration()
        applyZoom(userZoom, ramp: false)
        applyExposureBias(d)
        applyWhiteBalance(d)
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
        self.mode = mode

        // 最高像素模式拍照时后置用单个物理镜头（换镜头见 switchLens），否则用多摄虚拟镜头（pickDevice）。
        // 先拿掉旧镜头，再去准备物理镜头，免得在虚拟镜头还开着时改它下面的镜头。
        let oldDevice = videoInput?.device
        if let old = videoInput { session.removeInput(old); videoInput = nil }
        let wantLenses = position == .back && lensModeWanted(mode)
        if wantLenses { prepareLenses(force: backFormatOwner == .virtual) }
        let lens = wantLenses ? usableLenses.first { $0.base == 1 } : nil
        let unit = lens == nil ? unit(for: position) : nil
        guard let d = lens?.device ?? unit?.device, let input = lens?.input ?? unit?.input,
              session.canAddInput(input) else { return }
        // 新镜头刚启动的黑帧不显示，屏幕停在上一帧直到新画面接上
        if let oldDevice, oldDevice.uniqueID != d.uniqueID { handoff.begin(from: oldDevice, to: d, carry: false) }

        // 拍照用 4:3 最高像素格式，录像用选好的分辨率和帧率（16:9，竖着就是 9:16）
        session.sessionPreset = .inputPriority
        // 色域自己定（每颗镜头准备时设成 P3），换镜头时系统就不会再去改镜头的色域
        session.automaticallyConfiguresCaptureDeviceForWideColor = false
        session.addInput(input)
        videoInput = input
        device = d
        currentPosition = position
        usingLenses = lens != nil

        if let unit {
            let force = position == .back && backFormatOwner == .lenses
            if !applyModeFormat(unit.device, smooth: position == .back, force: force) {
                usePreset(unit.device)
            }
        }
        if position == .back { backFormatOwner = usingLenses ? .lenses : .virtual }

        if !session.outputs.contains(videoOutput), session.canAddOutput(videoOutput) {
            // 直接用相机原生的 YUV 格式，省掉每帧转 BGRA 的开销（Core Image 和 Vision 都能直接读）
            videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            videoOutput.alwaysDiscardsLateVideoFrames = true
            videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
            session.addOutput(videoOutput)
        }
        // 已经有麦克风权限就趁这次配置接上（只接一次）
        attachMic(inConfiguration: true)
        syncAudioOutput()
        syncPhotoOutput(for: d)
        // 方向、镜像跟这次配置一起提交，不再单独重新配置一次
        applyConnectionSettings()

        // 变焦档位（和苹果相机一样）：.5 / 1 / 2 / 长焦 / 长焦×2（长焦是 4800 万像素时）
        zoomScale = 1
        nativeFactors = [1]
        var stops: [CGFloat] = [1]
        if usingLenses {
            let lenses = usableLenses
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
        let maxZ = maxUserZoom(d)
        let flash = d.hasFlash
        configured = true
        applyZoom(1, ramp: false)
        applyExposureBias(d)
        applyWhiteBalance(d)
        publishVideoOptions()
        DispatchQueue.main.async {
            self.position = position
            self.lensStops = stops
            self.hasFlash = flash
            self.zoom = 1
            self.maxZoom = maxZ
        }
    }

    /// 最大倍数：最高像素模式看长焦镜头能放多大，否则看当前镜头（录像格式不同，能放大的倍数也不同）
    private func maxUserZoom(_ d: AVCaptureDevice) -> CGFloat {
        let reach = usingLenses ? (usableLenses.last.map { $0.device.maxAvailableVideoZoomFactor * $0.base } ?? 1)
            : d.maxAvailableVideoZoomFactor / zoomScale
        return min(CameraService.maxUserZoom, reach)
    }

    /// 拍照输出只在拍照模式接上：录像用的高帧率格式不一定能拍照，接着反而可能让配置失败
    private var wantsPhotoOutput: Bool { mode == .photo || photoFormatActive }

    /// 取景画面大小。照片预设（实况）下系统默认会在"屏幕大小"和完整大小之间来回切（1320×1760 ↔ 1440×1920），
    /// 切的那一下取景忽然变大再缩回（用户 2026-12-09 遇到）：照片预设时固定成屏幕大小。
    /// 不能固定成完整大小：build 52 那样做实况就拍不了了（4032×3024 的取景画面太大）。其他时候交给系统（录像要完整大小）
    private func syncBufferDimensions() {
        if session.sessionPreset == .photo {
            if videoOutput.automaticallyConfiguresOutputBufferDimensions { videoOutput.automaticallyConfiguresOutputBufferDimensions = false }
            if !videoOutput.deliversPreviewSizedOutputBuffers { videoOutput.deliversPreviewSizedOutputBuffers = true }
        } else if !videoOutput.automaticallyConfiguresOutputBufferDimensions {
            videoOutput.automaticallyConfiguresOutputBufferDimensions = true
        }
    }

    private func syncPhotoOutput(for d: AVCaptureDevice) {
        syncBufferDimensions()
        let has = session.outputs.contains(photoOutput)
        guard wantsPhotoOutput else {
            if has { session.removeOutput(photoOutput) }
            DispatchQueue.main.async { self.liveSupported = false }
            return
        }
        if !has, session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        if photoOutput.maxPhotoQualityPrioritization != .quality { photoOutput.maxPhotoQualityPrioritization = .quality }
        // 拍照分辨率：系统允许的最高（用户 2026-12-05 决定：按苹果规则来，不写死）
        updateMaxPhotoDimensions(for: d)
        syncLivePhoto()
    }

    /// 实况拍摄：镜头和格式支持就一直开着，只在配置时设（运行中打开 / 关掉要重新配置会话，画面会停一下）。
    /// 拍不拍成实况由每次拍照决定（见 capturePhoto），用户开关实况不碰会话
    private func syncLivePhoto() {
        let supported = photoOutput.isLivePhotoCaptureSupported
        if photoOutput.isLivePhotoCaptureEnabled != supported { photoOutput.isLivePhotoCaptureEnabled = supported }
        // 按钮按"这颗镜头能不能拍实况"显示：现在的格式不支持、但有别的格式支持时也显示，打开实况就换到那个格式
        let other = currentPosition == .back && !usingLenses
            && (livePhotoPreset || device.flatMap { liveFormats(for: $0) }.map { !$0.isEmpty } == true)
        DispatchQueue.main.async { self.liveSupported = supported || other }
    }

    /// 实况开关：只记下来，画面不停。打开时要声音，没问过就问一次麦克风权限
    func setLivePhoto(_ on: Bool) {
        sessionQueue.async {
            guard on != self.livePhoto else { return }
            self.livePhoto = on
            guard self.configured else { return }
            if on { self.ensureMic() }
            self.withTransition { self.applyLiveFormat(on) }
        }
    }

    private func applyLiveFormat(_ on: Bool) {
        do {
            // 现在的格式拍不了实况（比如为了录像格式选的那个）：换到能拍实况的格式，只有这种情况会停一下
            guard self.mode == .photo, !self.usingLenses, let d = self.device else { return }
            if on, !self.photoOutput.isLivePhotoCaptureSupported,
               self.usesLivePreset(d) || self.pickPhotoFormat(d, smooth: self.currentPosition == .back) != d.activeFormat {
                self.reformat()
            } else if !on, self.session.sessionPreset == .photo {
                // 关掉实况：从照片预设换回平时的格式
                self.reformat()
            }
        }
    }

    /// 最高像素开关（设置里，这台手机拍得比平时高才有）。拍照时换了就重新配置后置镜头
    func setMaxResolution(_ on: Bool) {
        sessionQueue.async {
            let on = on && Self.maxResAvailable
            guard on != self.maxRes else { return }
            self.maxRes = on
            if self.configured, self.currentPosition == .back, self.mode == .photo {
                self.withTransition { self.configure(position: .back, mode: .photo) }
            }
        }
    }

    /// 长焦能不能拍 4800 万像素（只查一次，决定有没有长焦×2 这一档）
    private lazy var teleShoots48 = Self.shoots48(.builtInTelephotoCamera)

    /// 某颗后置物理镜头能不能拍 4800 万像素
    private static func shoots48(_ type: AVCaptureDevice.DeviceType) -> Bool {
        AVCaptureDevice.default(type, for: .video, position: .back)?.formats.contains { f in
            f.supportedMaxPhotoDimensions.contains { Int($0.width) * Int($0.height) > 36_000_000 }
        } ?? false
    }

    /// 拍照 / 录像切换：镜头不换。拍照格式能直接出录像格式时只改帧率，否则换格式；
    /// 要用单个物理镜头时（最高像素拍照、只有主摄才有的帧率）重新配置一次。麦克风一直接着，不用开关
    func switchMode(_ mode: CaptureMode) {
        sessionQueue.async {
            guard self.configured, mode != self.mode else { self.mode = mode; return }
            self.mode = mode
            self.withTransition { self.measuredFormatChange(mode == .video ? "photo→video" : "video→photo") }
            if mode == .video { self.ensureMic() }
        }
    }

    /// 录像格式（录像右上角选的；空 = 自动选最好的）。录像模式下马上换
    func setVideoFormat(_ id: String) {
        sessionQueue.async {
            self.preferredVideo = id
            self.publishVideoOptions()
            if self.configured, self.mode == .video { self.withTransition { self.measuredFormatChange("video format \(id)") } }
        }
    }

    /// 切换时取景先模糊、换好后新画面再清晰（sessionQueue）
    private func withTransition(_ work: () -> Void) {
        let show = session.isRunning
        if show { onTransition?(true) }
        work()
        if show { onTransition?(false) }
    }

    /// 换格式，同时记下换了什么、画面停了多久（隐藏诊断页用）
    private func measuredFormatChange(_ what: String) {
        let before = CameraDiagnostics.label(device)
        gapMeter.mark()
        applyFormatChange()
        gapMeter.describe("\(what): \(before) → \(CameraDiagnostics.label(device))")
    }

    /// 模式或录像格式变了：要用（或正在用）单颗物理镜头就重新配置后置，否则镜头不换、只换格式
    private func applyFormatChange() {
        if currentPosition == .back, usingLenses || lensModeWanted(mode) {
            configure(position: .back, mode: mode)
        } else {
            reformat()
        }
    }

    /// 后置用单颗物理镜头的时候：拍照开了最高像素，或者录像选的格式只有单颗镜头才有（比如 4K 120 帧，多摄虚拟镜头不提供）
    private func lensModeWanted(_ mode: CaptureMode) -> Bool {
        if mode == .photo { return maxRes }
        guard let v = resolvedVideo(backVideoOptions()) else { return false }
        return !virtualVideoOptions().contains(v)
    }

    /// 镜头不换，按现在的模式重新设格式（拍照 ↔ 录像、换录像格式）
    private func reformat() {
        guard let d = device, !usingLenses else { return }
        let target = modeFormat(d, smooth: currentPosition == .back)
        let wantsPhoto = mode == .photo || (target?.photo ?? true)
        if let t = target, t.format == d.activeFormat, wantsPhoto == session.outputs.contains(photoOutput),
           wantsAudioOutput == session.outputs.contains(audioOutput), session.sessionPreset == .inputPriority {
            // 格式不变：只改帧率，不碰会话（不会停）
            photoFormatActive = t.photo
            _ = setFormat(d, t.format, fastest: t.fastest, slowest: t.slowest, force: false)
            if wantsPhotoOutput { updateMaxPhotoDimensions(for: d) }
        } else {
            // 要换格式 / 接上或拿掉拍照输出：放在同一次配置里提交（实况开关跟着格式一起设），只停一次
            session.beginConfiguration()
            if target != nil, session.sessionPreset != .inputPriority { session.sessionPreset = .inputPriority }
            let ok = applyModeFormat(d, smooth: currentPosition == .back, force: false)
            if !ok { usePreset(d) }
            syncAudioOutput()
            syncPhotoOutput(for: d)
            applyConnectionSettings()
            session.commitConfiguration()
            applyConnectionSettings()
        }
        // 换格式后倍数、曝光补偿、白平衡重新设一遍；不同格式能放大的倍数也不同
        applyZoom(userZoom, ramp: false)
        applyExposureBias(d)
        applyWhiteBalance(d)
        let maxZ = maxUserZoom(d)
        DispatchQueue.main.async { self.maxZoom = maxZ }
    }

    // MARK: 格式

    /// 按现在的模式给（虚拟 / 前置）镜头设格式：拍照 4:3 最高像素，录像用选好的分辨率帧率。设不了返回 false
    private func applyModeFormat(_ d: AVCaptureDevice, smooth: Bool, force: Bool) -> Bool {
        guard let t = modeFormat(d, smooth: smooth) else { photoFormatActive = true; return false }
        photoFormatActive = t.photo
        return setFormat(d, t.format, fastest: t.fastest, slowest: t.slowest, force: force)
    }

    /// 某个模式要用的格式和帧率范围；photo：是不是 4:3 拍照格式（拍照输出能一直接着）
    private struct ModeFormat {
        let format: AVCaptureDevice.Format
        let fastest: Int
        let slowest: Int
        let photo: Bool
    }

    private func modeFormat(_ d: AVCaptureDevice, smooth: Bool) -> ModeFormat? {
        // 开着实况、只有照片预设能拍实况：不设格式（调用的地方改用照片预设）
        if mode == .photo, usesLivePreset(d) { return nil }
        let photoFormat = pickPhotoFormat(d, smooth: smooth)
        if mode == .video, let v = resolvedVideo(videoOptions(of: d)) {
            // 录像固定帧率。拍照格式本身就能出这个录像格式时格式不换，只改帧率（不用重新配置，切换不卡）
            if let pf = photoFormat, Self.format(pf, canRecord: v) { return ModeFormat(format: pf, fastest: v.fps, slowest: v.fps, photo: true) }
            // 同一分辨率的 24 / 30 / 60 帧用同一个硬件格式（能跑到最高那档的），换帧率不换传感器模式
            let anchor = anchorVideo(v, on: d)
            if let f = Self.deviceFormat(for: anchor, on: d), Self.format(f, supports: v.fps) {
                return ModeFormat(format: f, fastest: v.fps, slowest: v.fps, photo: false)
            }
            if let f = Self.deviceFormat(for: v, on: d) { return ModeFormat(format: f, fastest: v.fps, slowest: v.fps, photo: false) }
        }
        guard let pf = photoFormat else { return nil }
        // 拍照：能 60 帧就 60 帧（更丝滑），光线暗时允许降到 30 帧，保证曝光够
        let maxRate = pf.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        // 用户 2026-12-07：不开实况时取景固定 60 帧（暗处也不降到 30；拍出来的照片曝光由拍照另算）
        let rate = maxRate >= 60 ? 60 : 30
        return ModeFormat(format: pf, fastest: rate, slowest: rate, photo: true)
    }

    /// 这颗镜头能录哪些格式（查一次记住）
    private func videoOptions(of d: AVCaptureDevice) -> [VideoFormat] {
        if let c = videoOptionCache[d.uniqueID] { return c }
        let o = VideoFormat.all.filter { Self.deviceFormat(for: $0, on: d) != nil }
        videoOptionCache[d.uniqueID] = o
        return o
    }

    /// 用户选的格式；这颗镜头不支持就退到同分辨率里帧率最接近的，再不行用最好的
    private func resolvedVideo(_ options: [VideoFormat]) -> VideoFormat? {
        if let p = VideoFormat(id: preferredVideo) {
            if options.contains(p) { return p }
            if let same = options.filter({ $0.height == p.height && $0.fps <= p.fps }).max(by: { $0.fps < $1.fps }) { return same }
        }
        return VideoFormat.best(of: options)
    }

    /// 后置多摄虚拟镜头能录的格式
    private func virtualVideoOptions() -> [VideoFormat] {
        (units[.back]?.device ?? pickDevice(.back)).map { videoOptions(of: $0) } ?? []
    }

    /// 后置能录的格式：多摄虚拟镜头的，加上只有主摄单独用时才有的（比如 120 帧）
    private func backVideoOptions() -> [VideoFormat] {
        let virtual = virtualVideoOptions()
        let wide = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back).map { videoOptions(of: $0) } ?? []
        return VideoFormat.all.filter { virtual.contains($0) || wide.contains($0) }
    }

    /// 告诉界面当前镜头（前置 / 后置）能录的格式和选中的那个
    private func publishVideoOptions() {
        let options = currentPosition == .back ? backVideoOptions()
            : ((units[.front]?.device ?? pickDevice(.front)).map { videoOptions(of: $0) } ?? [])
        let chosen = resolvedVideo(options)
        DispatchQueue.main.async {
            self.videoOptions = options
            self.videoFormat = chosen
        }
    }

    /// 镜头上对应某个录像格式的硬件格式：16:9、尺寸一样、能跑这个帧率。优先 8 位 YUV（取景输出就是它，不用转换）
    private static func deviceFormat(for v: VideoFormat, on d: AVCaptureDevice) -> AVCaptureDevice.Format? {
        let fps = Double(v.fps)
        let fits = d.formats.filter { f in
            let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return Int(s.width) == v.width && Int(s.height) == v.height
                && f.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= fps + 0.01 && $0.maxFrameRate >= fps - 0.01 }
        }
        func rank(_ f: AVCaptureDevice.Format) -> Int {
            switch CMFormatDescriptionGetMediaSubType(f.formatDescription) {
            case kCVPixelFormatType_420YpCbCr8BiPlanarFullRange: return 2
            case kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange: return 1
            default: return 0
            }
        }
        return fits.max { rank($0) < rank($1) }
    }

    // MARK: 麦克风（和画面在同一个会话里：录像的声音、实况照片的声音都从这里来）

    /// 要声音的时候（录像、实况，sessionQueue）：没问过就问一次麦克风权限，同意了就接上。
    /// 接上以后一直接着，之后切换拍照 / 录像、开关实况都不用再改会话，画面不停
    private func ensureMic() {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            attachMic(inConfiguration: false)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { ok in
                if ok { self.sessionQueue.async { self.attachMic(inConfiguration: false) } }
            }
        default:
            break
        }
    }

    /// 有权限就把麦克风接进会话（只接一次）。inConfiguration：已经在 beginConfiguration 里
    private func attachMic(inConfiguration: Bool) {
        guard audioInput == nil, AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
              let mic = AVCaptureDevice.default(for: .audio), let input = try? AVCaptureDeviceInput(device: mic) else { return }
        // 声音设置自己定：别的 App 在放的音乐照常放（不打断），蓝牙耳机照常出声
        session.automaticallyConfiguresApplicationAudioSession = false
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playAndRecord, mode: .videoRecording, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        try? audio.setActive(true)
        if !inConfiguration { session.beginConfiguration() }
        if session.canAddInput(input) { session.addInput(input); audioInput = input }
        if !inConfiguration { syncAudioOutput() }
        if !inConfiguration { session.commitConfiguration() }
    }

    /// 录像的声音数据输出：录像模式接；拍照时只有确定它不挡实况才接（接着切到录像就不用改会话）
    private var wantsAudioOutput: Bool { audioInput != nil && (mode == .video || audioOutputBlocksLive == false) }

    /// 在 beginConfiguration 里调用
    private func syncAudioOutput() {
        let has = session.outputs.contains(audioOutput)
        if wantsAudioOutput, !has, session.canAddOutput(audioOutput) {
            audioOutput.setSampleBufferDelegate(self, queue: videoQueue)
            session.addOutput(audioOutput)
        } else if !wantsAudioOutput, has {
            session.removeOutput(audioOutput)
        }
    }

    func flip() {
        sessionQueue.async {
            self.withTransition { self.configure(position: self.currentPosition == .back ? .front : .back, mode: self.mode) }
        }
    }

    /// 前置 / 后置（多摄虚拟镜头）各一套：设备、输入、拍照格式第一次用时就准备好（镜头没在用时设格式不影响取景），
    /// 之后翻转前后摄像头直接拿来用，配置里只剩换输入这一步
    private struct CameraUnit {
        let device: AVCaptureDevice
        let input: AVCaptureDeviceInput
    }
    private var units: [AVCaptureDevice.Position: CameraUnit] = [:]

    private func unit(for position: AVCaptureDevice.Position) -> CameraUnit? {
        if let u = units[position] { return u }
        guard let d = pickDevice(position), let input = try? AVCaptureDeviceInput(device: d) else { return nil }
        prepare(d, smooth: position == .back)
        if position == .back { restrictLensSwitching(d) }
        let u = CameraUnit(device: d, input: input)
        units[position] = u
        return u
    }

    /// 多摄虚拟镜头只在变焦时换镜头。系统默认靠近拍摄时会自己换到超广角（微距），
    /// 那一下画面会忽然变大再缩回去（用户 2026-12-09 实况时遇到）。换镜头的事件记到诊断页
    private func restrictLensSwitching(_ d: AVCaptureDevice) {
        guard d.isVirtualDevice, (try? d.lockForConfiguration()) != nil else { return }
        d.setPrimaryConstituentDeviceSwitchingBehavior(.restricted, restrictedSwitchingBehaviorConditions: .videoZoomChanged)
        d.unlockForConfiguration()
        let start = CACurrentMediaTime()
        constituentObservation = d.observe(\.activePrimaryConstituent, options: [.new]) { [weak self] dev, _ in
            let name = dev.activePrimaryConstituent?.deviceType.rawValue.replacingOccurrences(of: "AVCaptureDeviceTypeBuiltIn", with: "") ?? "-"
            let line = String(format: "%.1fs lens → %@ (zoom %.2f)", CACurrentMediaTime() - start, name, Double(dev.videoZoomFactor))
            self?.cameraEvents.update { e in e.append(line); if e.count > 8 { e.removeFirst() } }
        }
    }

    /// 给镜头设好拍照格式（4:3、最高拍照像素）、P3 广色域和帧率：
    /// 能 60 帧就 60 帧（更丝滑），光线暗时允许降到 30 帧，保证曝光够
    @discardableResult
    private func prepare(_ d: AVCaptureDevice, smooth: Bool = false, force: Bool = false) -> Bool {
        guard let fmt = pickPhotoFormat(d, smooth: smooth) else { return false }
        let maxRate = fmt.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 30
        let rate = maxRate >= 60 ? 60 : 30
        return setFormat(d, fmt, fastest: rate, slowest: rate, force: force)
    }

    /// 设格式、P3 和帧率范围。值没变就不碰（改格式摄像头要重新配置，画面会停一下），force 时一定重设
    private func setFormat(_ d: AVCaptureDevice, _ fmt: AVCaptureDevice.Format, fastest: Int, slowest: Int, force: Bool) -> Bool {
        guard (try? d.lockForConfiguration()) != nil else { return false }
        defer { d.unlockForConfiguration() }
        // 正在取景的这颗镜头
        let live = session.isRunning && d.uniqueID == device?.uniqueID
        let changing = force || d.activeFormat != fmt
        if changing {
            // 传感器换模式时可能先出几帧黑的：不显示，屏幕停在上一帧（已按新比例重画）直到新画面接上
            if live { handoff.begin(reformatting: d, to: fmt) }
            d.activeFormat = fmt
        }
        if fmt.supportedColorSpaces.contains(.P3_D65), d.activeColorSpace != .P3_D65 { d.activeColorSpace = .P3_D65 }
        let minD = CMTime(value: 1, timescale: CMTimeScale(fastest)), maxD = CMTime(value: 1, timescale: CMTimeScale(slowest))
        // 帧率变快、最长曝光被缩短（比如拍照 60/30 帧在室内跑在 30 帧，录像固定 60 帧）：记下现在的亮度，改完按它补
        let oldSeconds = d.exposureDuration.seconds, oldISO = d.iso
        let keepBright = live && !changing && d.exposureMode == .continuousAutoExposure && d.exposureDuration > maxD
        // 一直保持 最短 ≤ 最长：要变慢（比如 24 帧）先放宽最长，再改最短
        if minD > d.activeVideoMaxFrameDuration {
            d.activeVideoMaxFrameDuration = maxD
            d.activeVideoMinFrameDuration = minD
        } else {
            if force || d.activeVideoMinFrameDuration != minD { d.activeVideoMinFrameDuration = minD }
            if force || d.activeVideoMaxFrameDuration != maxD { d.activeVideoMaxFrameDuration = maxD }
        }
        if keepBright { keepBrightness(d, seconds: oldSeconds, iso: oldISO, shutter: maxD) }
        return true
    }

    /// 快门被帧率限制变短时，按原来的亮度把 ISO 提上去先手动设好（不然画面会一下暗了再慢慢亮回来），
    /// 生效后交回自动曝光，从这个值接着调（在 lockForConfiguration 里调用）
    private func keepBrightness(_ d: AVCaptureDevice, seconds: Double, iso: Float, shutter: CMTime) {
        let f = d.activeFormat
        guard d.isExposureModeSupported(.custom), seconds > 0, iso > 0 else { return }
        let s = clamp(shutter.seconds, f.minExposureDuration.seconds, f.maxExposureDuration.seconds)
        let newISO = clamp(iso * Float(seconds / s), f.minISO, f.maxISO)
        guard s > 0, newISO.isFinite else { return }
        d.setExposureModeCustom(duration: CMTime(seconds: s, preferredTimescale: 1_000_000_000), iso: newISO) { [weak self] _ in
            self?.sessionQueue.async { LensHandoff.resumeAuto(d, whiteBalance: false) }
        }
    }

    /// 拍照分辨率：这颗镜头系统允许的最高（用户 2026-12-05 决定：按苹果规则来，不写死）。没变就不改
    private func updateMaxPhotoDimensions(for d: AVCaptureDevice) {
        guard session.outputs.contains(photoOutput), let best = d.activeFormat.supportedMaxPhotoDimensions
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
    /// 这个模式下能用的物理镜头（录像时，不支持选好的格式的镜头不用）
    private var usableLenses: [Lens] = []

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
            prepare(d)
            let is48 = d.activeFormat.supportedMaxPhotoDimensions.contains { Int($0.width) * Int($0.height) > 36_000_000 }
            out.append(Lens(device: d, base: base, input: input, is48: is48))
        }
        if out.contains(where: { $0.base == 1 }) == false { out = [] }
        cachedLenses = out
        return out
    }

    /// 某个倍数该用哪颗镜头
    /// 给几颗物理镜头设好这个模式要的格式（拍照：最高像素；录像：选好的格式），记下哪几颗能用
    private func prepareLenses(force: Bool) {
        let video = mode == .video ? resolvedVideo(backVideoOptions()) : nil
        photoFormatActive = video == nil
        var usable: [Lens] = []
        for l in backLenses() {
            let ok: Bool
            if let v = video {
                ok = Self.deviceFormat(for: v, on: l.device).map { setFormat(l.device, $0, fastest: v.fps, slowest: v.fps, force: force) } ?? false
            } else {
                ok = prepare(l.device, force: force)
            }
            if ok { usable.append(l) }
        }
        usableLenses = usable.contains { $0.base == 1 } ? usable : []
    }

    private func lensFor(zoom z: CGFloat) -> Lens? {
        let l = usableLenses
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
        if session.outputs.contains(photoOutput) { syncLivePhoto() }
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
            self.exposureBias = Float(ev)
            if let d = self.device { self.applyExposureBias(d) }
        }
    }

    private func applyExposureBias(_ d: AVCaptureDevice) {
        guard (try? d.lockForConfiguration()) != nil else { return }
        let v = clamp(exposureBias, d.minExposureTargetBias, d.maxExposureTargetBias)
        if d.exposureTargetBias != v { d.setExposureTargetBias(v, completionHandler: nil) }
        d.unlockForConfiguration()
    }

    // MARK: 白平衡

    /// 手动白平衡：色温（K），nil = 自动
    func setWhiteBalance(_ kelvin: Double?) {
        sessionQueue.async {
            self.manualKelvin = kelvin.map { Float($0) }
            if let d = self.device { self.applyWhiteBalance(d) }
        }
    }

    /// 自动白平衡现在估计的色温（打开白平衡滑杆时从这里开始），回调在主线程
    func currentKelvin(_ done: @escaping (Double) -> Void) {
        sessionQueue.async {
            guard let d = self.device else { return }
            let k = d.temperatureAndTintValues(for: d.clamped(d.deviceWhiteBalanceGains)).temperature
            guard k.isFinite else { return }
            DispatchQueue.main.async { done(Double(k)) }
        }
    }

    private func applyWhiteBalance(_ d: AVCaptureDevice) {
        guard (try? d.lockForConfiguration()) != nil else { return }
        defer { d.unlockForConfiguration() }
        if let k = manualKelvin, d.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            let gains = d.deviceWhiteBalanceGains(for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(temperature: k, tint: 0))
            d.setWhiteBalanceModeLocked(with: d.clamped(gains), completionHandler: nil)
        } else if d.whiteBalanceMode != .continuousAutoWhiteBalance, d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
            d.whiteBalanceMode = .continuousAutoWhiteBalance
        }
    }

    // MARK: 诊断（设置里长按版本号，平时看不到）

    /// 现在的镜头、格式、实况状态、上次切换停了多久、这颗镜头所有 4:3 格式（回调在主线程）
    func diagnosticReport(_ done: @escaping (String) -> Void) {
        sessionQueue.async {
            var lines: [String] = []
            let d = self.device
            let type = d?.deviceType.rawValue.replacingOccurrences(of: "AVCaptureDeviceTypeBuiltIn", with: "") ?? "-"
            lines.append("camera: \(type)\(self.usingLenses ? " (single lens)" : "") · \(self.mode == .video ? "video" : "photo") · now \(CameraDiagnostics.label(d))")
            lines.append("live: supported \(self.photoOutput.isLivePhotoCaptureSupported) · enabled \(self.photoOutput.isLivePhotoCaptureEnabled) · setting \(self.livePhoto) · mic \(self.audioInput != nil)")
            lines.append("live probe: \(self.liveProbeNote) · audio blocks \(self.audioOutputBlocksLive.map(String.init) ?? "?") · preset \(self.session.sessionPreset.rawValue.replacingOccurrences(of: "AVCaptureSessionPreset", with: "")) · audio out \(self.session.outputs.contains(self.audioOutput))")
            lines.append("last switch: \(self.gapMeter.summary)")
            lines.append("last video: \(VideoRecorder.lastStats.get())")
            lines.append("lens switching: \(d.map { $0.isVirtualDevice ? String(describing: $0.activePrimaryConstituentDeviceSwitchingBehavior.rawValue) : "-" } ?? "-") (1 auto · 2 restricted · 3 locked)")
            lines.append("events: " + self.cameraEvents.get().joined(separator: " | "))
            if let d {
                let video = self.resolvedVideo(self.videoOptions(of: d))
                lines.append("4:3 formats (size · max fps · photo · live · can record \(video?.id ?? "-")):")
                let formats = self.photoCandidates(d).sorted { a, b in
                    let sa = CMVideoFormatDescriptionGetDimensions(a.formatDescription), sb = CMVideoFormatDescriptionGetDimensions(b.formatDescription)
                    if sa.width != sb.width { return sa.width > sb.width }
                    return (a.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0) > (b.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0)
                }
                lines += CameraDiagnostics.formatLines(formats, live: self.liveFormats(for: d),
                                                       canRecord: { f in video.map { Self.format(f, canRecord: $0) } ?? false },
                                                       active: d.activeFormat)
            }
            let text = lines.joined(separator: "\n")
            DispatchQueue.main.async { done(text) }
        }
    }

    // MARK: 拍照

    /// 拍一张（竖屏、已镜像的高清原图）。live：拍成实况（另外录前后约 3 秒的短片）。
    /// taken：照片本身拍好了（实况的短片还要再录一会儿，这时已经可以拍下一张）
    func capturePhoto(flash: FlashMode, live: Bool, taken: @escaping () -> Void,
                      completion: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        sessionQueue.async {
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            // 镜头原生倍数（0.5×、1×、4×）拍满像素；数码放大（2×、8×）时拍 1200 万（和苹果相机一样，放大后满像素没意义还偏暗）
            let zf = self.device?.videoZoomFactor ?? 1
            let native = self.nativeFactors.contains { abs($0 - zf) <= $0 * 0.02 }
            let dims = self.device?.activeFormat.supportedMaxPhotoDimensions ?? []
            let twelve = dims.filter { Int($0.width) * Int($0.height) < 16_000_000 }.max { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }
            settings.maxPhotoDimensions = native ? self.photoOutput.maxPhotoDimensions : (twelve ?? self.photoOutput.maxPhotoDimensions)
            // 实况：短片写到临时文件；实况照片最高按 1200 万像素拍（系统的实况不支持 4800 万）
            if live, self.photoOutput.isLivePhotoCaptureEnabled {
                settings.livePhotoMovieFileURL = FileManager.default.temporaryDirectory.appendingPathComponent("evo-live-\(UUID().uuidString).mov")
                if let twelve { settings.maxPhotoDimensions = twelve }
            }
            // 最高画质优先：系统只有在这一档才肯出最高像素（.speed 会降到 1200 万）
            settings.photoQualityPrioritization = .quality
            if self.photoOutput.supportedFlashModes.contains(flash.avMode) { settings.flashMode = flash.avMode }
            let id = settings.uniqueID
            let delegate = PhotoDelegate(taken: taken) { [weak self] result in
                self?.sessionQueue.async { self?.photoDelegates[id] = nil }
                if case .success(let shot) = result {
                    let w = Int(shot.image.extent.width), h = Int(shot.image.extent.height)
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
        gapMeter.frame()
        if let fd = CMSampleBufferGetFormatDescription(sampleBuffer) {
            let dims = CMVideoFormatDescriptionGetDimensions(fd)
            if dims.width != lastFrameDims.width || dims.height != lastFrameDims.height {
                lastFrameDims = dims
                let line = String(format: "%.1fs frame %dx%d", CACurrentMediaTime() - launchTime, dims.width, dims.height)
                cameraEvents.update { e in e.append(line); if e.count > 8 { e.removeFirst() } }
            }
        }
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

/// 拍到的照片：高清原图，实况时还有那段短片和照片在短片里的时间点
struct CapturedPhoto {
    let image: CIImage
    let liveMovie: URL?
    let liveStillTime: CMTime
}

/// 一次拍照的回调：照片（和实况短片）都好了，在整次拍摄结束时一起交出去
private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let taken: () -> Void
    private let done: (Result<CapturedPhoto, Error>) -> Void
    private var image: CIImage?
    private var movie: URL?
    private var stillTime = CMTime.zero
    private var failure: Error?
    init(taken: @escaping () -> Void, done: @escaping (Result<CapturedPhoto, Error>) -> Void) {
        self.taken = taken
        self.done = done
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        taken()
        if let error { failure = error; return }
        guard let data = photo.fileDataRepresentation(),
              let img = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            failure = CameraService.CameraError.captureFailed; return
        }
        image = img
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL,
                     duration: CMTime, photoDisplayTime: CMTime, resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        // 短片出错就只存照片
        guard error == nil else { return }
        movie = outputFileURL
        stillTime = photoDisplayTime
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        if let image {
            done(.success(CapturedPhoto(image: image, liveMovie: movie, liveStillTime: stillTime)))
        } else {
            done(.failure(failure ?? error ?? CameraService.CameraError.captureFailed))
        }
    }
}
