import CoreImage
import CoreVideo
import CoreMedia
import QuartzCore

/// 每一帧画面的流水线（相机线程）：
/// 相机原始画面 → 送给 AI 识别（限速）→ 调色 → 裁剪（画幅 + AI 放大）→ 显示到屏幕 / 写进录像
final class FramePipeline {
    let context: CIContext
    let preview: PreviewMetalView
    let detector: SubjectDetector
    let state = Locked(RenderState())
    let recorder = Locked<VideoRecorder?>(nil)
    /// 当前整幅画面的宽高比（竖屏）
    let lastFrameAspect = Locked<CGFloat>(3.0 / 4)
    /// 最近一帧相机画面：切换拍照 / 录像时按新的取景比例马上重画一次（见 redisplay）
    private let lastFrame = Locked<CVPixelBuffer?>(nil)
    /// 录像时上一次刷新取景的时间（秒）
    private let lastShown = Locked<Double>(-1)

    /// 切换时的模糊过渡（相机线程）。相机换模式时会停约 0.3 秒，而且它自己的画面缓冲会被回收（重画它会闪黑），
    /// 所以开始时先把最后一帧复制一份自己留着：停顿期间一直在这份复制上慢慢加深模糊、稍微压暗（画面一直在动，不显得卡），
    /// 新画面来了再从模糊的旧画面溶解过渡到新画面、同时变清楚
    private enum Phase {
        case idle
        /// 正在糊上 / 等相机换好
        case hiding(start: Double)
        /// 相机换好，新画面来了：溶解到新画面
        case revealing(start: Double, from: Double)
    }
    private var phase = Phase.idle
    /// 切换开始时复制下来的最后一帧（自己的内存，相机回收缓冲也不影响）
    private var snapshot: CIImage?
    private var awaitingNewFrame = false
    /// 打开相机：第一帧来了先糊着，过一会儿再变清楚
    private var pendingOpen = false
    private var ticking = false
    /// 用户 2026-12-09：build 71 的模糊太重 → 轻一点（像系统相机那样淡淡一层），曲线更顺
    private static let hideTime = 0.2, revealTime = 0.42, openHold = 0.2, blurSigma: Double = 22, dim = -0.18
    /// 换好之后，新画面要连续这么多帧尺寸不变、并且过了 settleTime 才开始变清楚：
    /// 刚换完的几帧可能是系统还在调整的画面（开关实况时会"放大一下再缩回"），这些帧藏在模糊后面不露出来
    private static let settleFrames = 6, settleTime = 0.18
    private var settleSize = CGSize.zero
    private var settleCount = 0
    private var settleStart: Double?
    /// 相机线程（停顿时没有新帧，要自己定时重画）
    var queue: DispatchQueue?

    /// 不录像时取景画面调色的最大宽度（像素）。录像时按录像的输出大小（4K 就是全分辨率）
    static let previewWidth: CGFloat = 1600

    init(context: CIContext, preview: PreviewMetalView, detector: SubjectDetector) {
        self.context = context
        self.preview = preview
        self.detector = detector
    }

    func process(_ pb: CVPixelBuffer, time: CMTime) {
        let now = CACurrentMediaTime()
        if pendingOpen {
            pendingOpen = false
            takeSnapshot(of: pb)
            phase = .hiding(start: now - Self.hideTime)
            queue?.asyncAfter(deadline: .now() + Self.openHold) { [weak self] in self?.transitionConfigured() }
        }
        lastFrame.set(pb)
        switch phase {
        case .hiding:
            // 相机还在换：新帧先不露出来（可能是换之前的旧帧或启动时的黑帧），等配置做完后的第一帧
            guard awaitingNewFrame, !Self.isDark(pb) else { settleCount = 0; return }
            let size = CGSize(width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
            if size != settleSize { settleSize = size; settleCount = 0; settleStart = now }
            settleCount += 1
            if settleStart == nil { settleStart = now }
            guard settleCount >= Self.settleFrames, now - (settleStart ?? now) >= Self.settleTime else { return }
            awaitingNewFrame = false
            settleStart = nil; settleCount = 0
            phase = .revealing(start: now, from: hiddenAmount(now))
        default: break
        }
        render(CIImage(cvPixelBuffer: pb), pixelBuffer: pb, time: time, live: true)
    }

    /// 切换开始（相机线程）
    func beginTransition() {
        let now = CACurrentMediaTime()
        let current = hiddenAmount(now)
        if case .idle = phase, let pb = lastFrame.get() { takeSnapshot(of: pb) }
        // 还没完全变清楚又切换：从现在的模糊程度接着糊
        phase = .hiding(start: now - current * Self.hideTime)
        awaitingNewFrame = false
        startTicking()
        // 保险：2 秒还没换好也恢复
        queue?.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, case .hiding(let s) = self.phase, CACurrentMediaTime() - s >= 1.9 else { return }
            self.phase = .revealing(start: CACurrentMediaTime(), from: 1)
        }
    }

    /// 打开相机 / 切到后台（相机线程）：现在屏幕上的画面先糊上，下次来的第一帧也糊着出来，再变清楚
    func beginOpen() {
        pendingOpen = true
        if let pb = lastFrame.get() {
            takeSnapshot(of: pb)
            phase = .hiding(start: CACurrentMediaTime() - Self.hideTime)
            drawSnapshot()
        }
    }

    /// 相机配置做完（相机线程）：下一帧新画面来了开始溶解变清楚
    func transitionConfigured() {
        guard case .hiding = phase else { return }
        settleCount = 0; settleStart = nil; settleSize = .zero
        awaitingNewFrame = true
    }

    /// 复制一份缩小的最后一帧（约 1080 宽，自己的内存）
    private func takeSnapshot(of pb: CVPixelBuffer) {
        let src = CIImage(cvPixelBuffer: pb)
        let k = min(1, 1080 / src.extent.width)
        let small = src.transformed(by: CGAffineTransform(scaleX: k, y: k))
        guard let cg = context.createCGImage(small, from: small.extent) else { return }
        snapshot = CIImage(cgImage: cg).transformed(by: CGAffineTransform(scaleX: 1 / k, y: 1 / k))
    }

    /// 糊上的程度 0–1
    private func hiddenAmount(_ now: Double) -> Double {
        switch phase {
        case .idle: return 0
        case .hiding(let s): return min(1, (now - s) / Self.hideTime)
        case .revealing(let s, let from): return max(0, from * (1 - (now - s) / Self.revealTime))
        }
    }

    /// 停顿期间每 1/60 秒重画一次复制下来的画面，模糊慢慢加深
    private func startTicking() {
        guard !ticking else { return }
        ticking = true
        func tick() {
            queue?.asyncAfter(deadline: .now() + 1.0 / 60) { [weak self] in
                guard let self else { return }
                guard case .hiding = self.phase else { self.ticking = false; return }
                self.drawSnapshot()
                tick()
            }
        }
        drawSnapshot()
        tick()
    }

    private func drawSnapshot() {
        guard let snap = snapshot else { return }
        render(snap, pixelBuffer: nil, time: .zero, live: false)
    }

    /// 几乎全黑的帧（换镜头 / 换模式刚开始时可能出现）：抽中间一小块看亮度
    private static func isDark(_ pb: CVPixelBuffer) -> Bool {
        guard CVPixelBufferGetPlaneCount(pb) > 0 else { return false }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return false }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let row = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let p = base.assumingMemoryBound(to: UInt8.self)
        var maxY: UInt8 = 0
        for y in stride(from: h / 4, to: h * 3 / 4, by: max(1, h / 16)) {
            for x in stride(from: w / 4, to: w * 3 / 4, by: max(1, w / 16)) { maxY = max(maxY, p[y * row + x]) }
        }
        return maxY < 24
    }

    /// 用现在的设置把最近一帧再画一次（相机线程）。切换拍照 / 录像时调用：
    /// 取景框变形的同时画面已经是新的比例。过渡中画的是复制下来的那一帧（相机自己的缓冲这时可能已被回收）
    func redisplay() {
        if case .idle = phase, let pb = lastFrame.get() {
            render(CIImage(cvPixelBuffer: pb), pixelBuffer: pb, time: .zero, live: false)
        } else {
            drawSnapshot()
        }
    }

    /// 裁剪 + 调色（取景大小）
    private func processed(_ src: CIImage, _ st: RenderState, width: CGFloat?) -> CIImage {
        let e = src.extent
        let view = st.viewRect(frameAspect: e.width / e.height).ciRect(in: e)
        let s = min(1, (width ?? Self.previewWidth) / view.width)
        var img = src.cropped(to: view)
            .transformed(by: CGAffineTransform(translationX: -view.minX, y: -view.minY)
                .concatenating(CGAffineTransform(scaleX: s, y: s)))
        img = FilterEngine.apply(img, st.params, grainScale: img.extent.height / 1920)
        return FilterEngine.finish(img, st.params)
    }

    private static func veiled(_ img: CIImage, _ amount: Double) -> CIImage {
        guard amount > 0.001 else { return img }
        let e = img.extent
        let t = amount * amount * amount * (amount * (amount * 6 - 15) + 10)
        return img.clampedToExtent()
            .applyingGaussianBlur(sigma: blurSigma * t)
            .applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: dim * t])
            .cropped(to: e)
    }

    /// live：真正的新一帧（送去 AI 识别、录像时写进视频）；false 只是重画
    private func render(_ src: CIImage, pixelBuffer pb: CVPixelBuffer?, time: CMTime, live: Bool) {
        let st = state.get()
        let e = src.extent
        let aspect = e.width / e.height
        lastFrameAspect.set(aspect)

        if live, let pb { detector.submit(pb, base: st.baseRect(frameAspect: aspect)) }

        // 先裁出要显示的区域（AI 放大时用的是原始高清像素，放大更清楚），
        // 再缩到要用的大小做调色：平时约 1600 宽（画面越小越省电、越不容易掉帧），录像时就是录像的大小
        let rec = live ? recorder.get() : nil
        var img = processed(src, st, width: rec?.size.width)
        // 切换过渡：只糊取景，不进录像
        if rec == nil {
            let now = CACurrentMediaTime()
            switch phase {
            case .idle: break
            case .hiding:
                img = Self.veiled(img, hiddenAmount(now))
            case .revealing(let s, let from):
                let p = min(1, (now - s) / Self.revealTime)
                let ease = p * p * p * (p * (p * 6 - 15) + 10)
                if p >= 1 {
                    phase = .idle
                    snapshot = nil
                } else {
                    // 从模糊的旧画面溶解到正在变清楚的新画面（构图变了也不会硬跳）
                    var target = Self.veiled(img, from * (1 - ease))
                    if live, let snap = snapshot {
                        var old = Self.veiled(processed(snap, st, width: nil), from)
                        let oe = old.extent, ne = target.extent
                        if oe.size != ne.size {
                            old = old.transformed(by: CGAffineTransform(scaleX: ne.width / oe.width, y: ne.height / oe.height))
                        }
                        target = old.applyingFilter("CIDissolveTransition", parameters: [
                            kCIInputTargetImageKey: target, kCIInputTimeKey: ease,
                        ]).cropped(to: ne)
                    }
                    img = target
                }
            }
        }
        // 录像时先写进视频，再把写好的这一帧拿来显示：滤镜只算一次（4K 时很重要），看到的就是录到的。
        // 写视频不等 GPU（见 VideoRecorder），取景最多 60 帧刷新，省下 GPU 给 120 帧录像
        if let rec {
            let preview = self.preview, lastShown = self.lastShown
            rec.appendVideo(img, time: time, context: context) { pb in
                let t = time.seconds
                var show = false
                lastShown.update { last in
                    if t - last >= 1.0 / 65 || t < last { last = t; show = true }
                }
                if show { preview.display(rec.image(of: pb)) }
            }
        } else {
            preview.display(img)
        }
    }

    func processAudio(_ sb: CMSampleBuffer) {
        recorder.get()?.appendAudio(sb)
    }
}
