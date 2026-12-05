import AVFoundation
import Combine
import CoreImage
import Metal
import PhotosUI
import SwiftUI

/// 拍摄过的照片 / 视频（只在这次打开 App 期间保留，原件已经存进系统相册）
struct CapturedItem: Identifiable {
    let id = UUID()
    let image: UIImage
    let videoURL: URL?
}

/// 工具栏点开的调节条
enum ToolPanel: Equatable { case none, ev, wb, filter }

/// 把各模块串起来：相机硬件、渲染流水线、AI 构图、陀螺仪、存相册。界面只和它打交道。
@MainActor
final class CameraStore: ObservableObject {
    // MARK: 模块
    let camera = CameraService()
    let composition = CompositionController()
    let motion = MotionManager()
    let pipeline: FramePipeline
    let preview: PreviewMetalView
    private let context: CIContext
    private let processor: PhotoProcessor

    // MARK: 拍摄设置
    @Published var captureMode: CaptureMode = .photo { didSet { captureModeChanged(oldValue) } }
    @Published var flash: FlashMode = .off
    @Published var timer: Int = 0
    @Published var ratio: FrameRatio = .r3x4 { didSet { pushRenderState() } }
    @Published var ev: Double = 0 { didSet { camera.setExposureBias(ev) } }
    @Published var wb: Double = 0 { didSet { pushRenderState() } }
    @Published var params = FilterParams.natural { didSet { pushRenderState() } }
    @Published var presetIndex = 0
    /// 打开相机默认不开 AI 构图（用户 2026-12-01 的要求），点工具栏"构图"开关
    @Published var aiOn = false { didSet { syncAI() } }
    @Published var autoShoot = false { didSet { composition.autoShoot = autoShoot } }
    @Published var openPanel: ToolPanel = .none

    // MARK: 状态
    @Published private(set) var countdown: Int?
    @Published private(set) var isRecording = false
    @Published private(set) var recordSeconds = 0
    @Published private(set) var isCapturing = false
    @Published private(set) var shutterBlink = false
    @Published private(set) var gallery: [CapturedItem] = []
    @Published var toast: String?
    @Published var reviewIndex: Int?

    private var settings: AppSettings?
    private var bag = Set<AnyCancellable>()
    private var countdownTask: Task<Void, Never>?
    private var recordTimer: Timer?
    private var toastTask: Task<Void, Never>?

    init() {
        let device = MTLCreateSystemDefaultDevice()!
        context = CIContext(mtlDevice: device, options: [.cacheIntermediates: false, .highQualityDownsample: true, .name: "evo"])
        preview = PreviewMetalView(device: device, context: context)
        let detector = SubjectDetector(context: context)
        pipeline = FramePipeline(context: context, preview: preview, detector: detector)
        processor = PhotoProcessor(context: context)

        camera.rotationHost = preview.layer
        let pipeline = self.pipeline
        camera.onVideoFrame = { @Sendable pb, t in pipeline.process(pb, time: t) }
        camera.onAudioSample = { @Sendable sb in pipeline.processAudio(sb) }
        camera.onReconfigure = { @Sendable begin in if begin { pipeline.beginTransition() } else { pipeline.endTransition() } }
        detector.onResult = { [weak self] r in self?.composition.ingest(r) }
        composition.onCropChange = { [weak self] c in self?.pipeline.state.update { $0.aiCrop = c } }
        composition.onStartTracking = { @Sendable r in detector.startTracking(r) }
        composition.onStopTracking = { detector.stopTracking() }
        composition.onAutoShoot = { [weak self] in self?.shutter() }

        motion.$tilt.sink { [weak self] t in self?.composition.tilt = t.map { CGFloat($0) } }.store(in: &bag)
        camera.$position.sink { [weak self] _ in Task { @MainActor in self?.syncAI() } }.store(in: &bag)
        pushRenderState()
    }

    func attach(settings: AppSettings) {
        self.settings = settings
        composition.autoZoom = settings.aiAutoZoom
        settings.$aiAutoZoom.sink { [weak self] v in self?.composition.autoZoom = v }.store(in: &bag)
        settings.$photoMP.sink { [weak self] v in self?.camera.setPhotoTier(v) }.store(in: &bag)
        camera.start(mode: captureMode)
        motion.start()
    }

    var tr: Tr { settings?.tr ?? Tr(.en) }

    // MARK: 设置同步

    /// 显示比例：拍照按画幅，录像固定 9:16
    var displayAspect: CGFloat { captureMode == .video ? 9.0 / 16 : ratio.value }

    /// AI 构图可用：拍照模式 + 后置镜头（前置和录像时隐藏）
    var aiAvailable: Bool { captureMode == .photo && camera.position == .back }

    private func pushRenderState() {
        let p = params, w = wb, a = displayAspect
        pipeline.state.update { s in s.params = p; s.wb = w; s.aspect = a }
    }

    private func syncAI() {
        let on = aiOn && aiAvailable
        pipeline.detector.enabled = on
        composition.setEnabled(on)
        if !on { pipeline.state.update { $0.aiCrop = .identity } }
    }

    private func captureModeChanged(_ old: CaptureMode) {
        guard old != captureMode else { return }
        if isRecording { stopRecording() }
        openPanel = .none
        camera.switchMode(captureMode)
        pushRenderState()
        syncAI()
    }

    func selectPreset(_ i: Int) {
        guard FilterPreset.all.indices.contains(i) else { return }
        presetIndex = i
        params = FilterPreset.all[i].params
    }

    /// 滤镜按钮上的小橙点：用了滤镜或调过参数
    var filterActive: Bool { presetIndex != 0 || !params.isNeutral }

    // MARK: 操作

    func toggleAI() {
        aiOn.toggle()
        showToast(tr(aiOn ? "modeAuto" : "modeOffToast"))
    }

    func cycleFlash() {
        flash = flash.next
        showToast(tr(["flash_off", "flash_auto", "flash_on"][flash.rawValue]))
    }

    func cycleTimer() {
        timer = timer == 0 ? 3 : timer == 3 ? 10 : 0
        showToast(timer == 0 ? tr("timerOff") : tr.format("timerOn", timer))
    }

    func cycleRatio() {
        ratio = ratio.next
        composition.resetFraming()
    }

    func flip() {
        Haptics.tap()
        camera.flip()
    }

    func togglePanel(_ p: ToolPanel) { openPanel = openPanel == p ? .none : p }

    /// 点取景画面：先收起调节条；AI 构图开着就是点选主体，否则对焦
    func tapViewfinder(at p: CGPoint) {
        if openPanel != .none { openPanel = .none; return }
        if composition.enabled { composition.tap(at: p); return }
        // 显示坐标 → 整幅画面坐标
        let st = pipeline.state.get()
        let r = st.viewRect(frameAspect: pipeline.lastFrameAspect.get())
        camera.focus(at: CGPoint(x: r.minX + p.x * r.width, y: r.minY + p.y * r.height))
    }

    // MARK: 快门

    func shutter() {
        if captureMode == .video { isRecording ? stopRecording() : startRecording(); return }
        if countdown != nil { countdownTask?.cancel(); countdown = nil; return }
        guard !isCapturing else { return }
        if timer > 0 {
            countdownTask = Task { [weak self] in
                guard let self else { return }
                for n in stride(from: self.timer, to: 0, by: -1) {
                    self.countdown = n
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if Task.isCancelled { return }
                }
                self.countdown = nil
                self.takePhoto()
            }
        } else {
            takePhoto()
        }
    }

    private func takePhoto() {
        isCapturing = true
        shutterBlink = true
        Task { try? await Task.sleep(nanoseconds: 120_000_000); self.shutterBlink = false }
        let state = pipeline.state.get()
        let orientation = motion.photoOrientation(front: camera.position == .front)
        let processor = self.processor
        camera.capturePhoto(flash: flash) { @Sendable [weak self] result in
            switch result {
            case .success(let img):
                let out = processor.process(img, state: state, orientation: orientation)
                Task { @MainActor in
                    guard let self else { return }
                    self.isCapturing = false
                    guard let out else { self.showToast(self.tr("saveFail")); return }
                    self.gallery.append(CapturedItem(image: out.preview, videoURL: nil))
                    do { try await PhotoLibrary.savePhoto(out.data) } catch { self.showToast(self.tr("noPhotoPerm")) }
                }
            case .failure:
                Task { @MainActor in
                    guard let self else { return }
                    self.isCapturing = false
                    self.showToast(self.tr("saveFail"))
                }
            }
        }
    }

    // MARK: 录像

    private func startRecording() {
        let aspect = pipeline.lastFrameAspect.get()
        // 录像用整幅画面（9:16，竖屏 1080×1920）
        let size = aspect < 1 ? CGSize(width: 1080, height: 1080 / aspect) : CGSize(width: 1920, height: 1920 / aspect)
        let audio = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        do {
            let r = try VideoRecorder(size: size, transform: motion.videoTransform(front: camera.position == .front), withAudio: audio)
            pipeline.recorder.set(r)
            isRecording = true
            recordSeconds = 0
            recordTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.recordSeconds += 1 }
            }
            Haptics.tap()
        } catch {
            showToast(tr("noRecord"))
        }
    }

    private func stopRecording() {
        recordTimer?.invalidate(); recordTimer = nil
        isRecording = false
        guard let r = pipeline.recorder.get() else { return }
        pipeline.recorder.set(nil)
        camera.videoQueue.async {
            r.finish { url in
                Task { @MainActor [weak self] in
                    guard let self, let url else { return }
                    let thumb = Self.videoThumbnail(url) ?? UIImage()
                    self.gallery.append(CapturedItem(image: thumb, videoURL: url))
                    do { try await PhotoLibrary.saveVideo(url) } catch { self.showToast(self.tr("noPhotoPerm")) }
                }
            }
        }
    }

    private static func videoThumbnail(_ url: URL) -> UIImage? {
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = true
        guard let cg = try? gen.copyCGImage(at: .zero, actualTime: nil) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: 导入

    func importPhoto(_ item: PhotosPickerItem) {
        showToast(tr("importing"))
        let params = self.params, processor = self.processor
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let img = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
                showToast(tr("importFail")); return
            }
            let out = await Task.detached { processor.processImport(img, params: params) }.value
            guard let out else { showToast(tr("importFail")); return }
            gallery.append(CapturedItem(image: out.preview, videoURL: nil))
            do { try await PhotoLibrary.savePhoto(out.data) } catch { showToast(tr("noPhotoPerm")) }
            reviewIndex = gallery.count - 1
        }
    }

    // MARK: 提示

    func showToast(_ msg: String) {
        toast = msg
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if !Task.isCancelled { self?.toast = nil }
        }
    }
}
