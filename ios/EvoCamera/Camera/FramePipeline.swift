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
    private(set) var lastFrameAspect = Locked<CGFloat>(3.0 / 4)
    /// 最近一帧（拍照失败时兜底用）
    private let lastImage = Locked<CIImage?>(nil)

    /// 取景画面调色时的最大宽度（像素）
    static let previewWidth: CGFloat = 1600

    init(context: CIContext, preview: PreviewMetalView, detector: SubjectDetector) {
        self.context = context
        self.preview = preview
        self.detector = detector
    }

    func process(_ pb: CVPixelBuffer, time: CMTime) {
        let st = state.get()
        let src = CIImage(cvPixelBuffer: pb)
        let e = src.extent
        let aspect = e.width / e.height
        lastFrameAspect.set(aspect)

        detector.submit(pb, base: st.baseRect(frameAspect: aspect))

        // 先裁出要显示的区域（AI 放大时用的是原始高清像素，放大更清楚），
        // 再缩到约 1600 宽做调色：高像素格式（4800 万像素拍照）的取景画面很大，全尺寸调色太费电、会掉帧
        let view = st.viewRect(frameAspect: aspect).ciRect(in: e)
        let s = min(1, Self.previewWidth / view.width)
        var img = src.cropped(to: view)
            .transformed(by: CGAffineTransform(translationX: -view.minX, y: -view.minY)
                .concatenating(CGAffineTransform(scaleX: s, y: s)))
        img = FilterEngine.apply(img, st.params, wb: st.wb, grainScale: img.extent.height / 1920)
        img = FilterEngine.finish(img, st.params)
        if let shown = transitionFrame(live: img) { preview.display(shown) } else { preview.display(img) }
        lastImage.set(img)
        recorder.get()?.appendVideo(img, time: time, context: context)
    }

    // MARK: 切换镜头时的模糊过渡（像苹果翻转镜头那样）
    // 换镜头 / 前后切换要重新配置相机，画面会停一下。这段时间显示上一帧的模糊图，
    // 新镜头出画后再在约 0.25 秒内淡入，把停顿盖住。

    private struct Transition {
        var blurred: CIImage
        var holding = true
        var startedAt = CACurrentMediaTime()
        var fadeFrom: CFTimeInterval = 0
    }
    private let transition = Locked<Transition?>(nil)
    private static let fadeDuration: CFTimeInterval = 0.25

    /// 相机开始重新配置前调用（任意线程）：马上把当前画面换成模糊定格
    func beginTransition() {
        guard let last = lastImage.get() else { return }
        let e = last.extent
        // 缩成小图模糊后渲染成静态图（只算一次，定格期间每帧直接用，不占性能）
        let k = min(1, 360 / e.width)
        let small = last.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY).scaledBy(x: k, y: k))
        let blurredSmall = small.clampedToExtent().applyingGaussianBlur(sigma: 7).cropped(to: small.extent)
            .applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: -0.06])
        guard let cg = context.createCGImage(blurredSmall, from: small.extent) else { return }
        let blurred = CIImage(cgImage: cg).transformed(by: CGAffineTransform(scaleX: e.width / CGFloat(cg.width), y: e.height / CGFloat(cg.height)))
        transition.set(Transition(blurred: blurred))
        preview.display(blurred)
    }

    /// 相机配置好了：等新画面来了就开始淡入
    func endTransition() {
        transition.update { t in
            guard t != nil else { return }
            t?.holding = false
            t?.fadeFrom = CACurrentMediaTime() + 0.05   // 新镜头头一两帧可能还没测好光，稍等一下
        }
    }

    /// 返回过渡期间要显示的画面；没有过渡返回 nil
    private func transitionFrame(live: CIImage) -> CIImage? {
        guard let t = transition.get() else { return nil }
        let now = CACurrentMediaTime()
        // 保险：配置超过 1.5 秒还没结束也放行
        if t.holding && now - t.startedAt < 1.5 { return t.blurred }
        let p = t.holding ? 0 : (now - t.fadeFrom) / Self.fadeDuration
        if p >= 1 || (t.holding && now - t.startedAt >= 1.5) { transition.set(nil); return nil }
        guard p > 0 else { return t.blurred }
        let frozen = t.blurred.transformed(by: CGAffineTransform(scaleX: live.extent.width / t.blurred.extent.width,
                                                                 y: live.extent.height / t.blurred.extent.height))
        return frozen.applyingFilter("CIDissolveTransition", parameters: [
            kCIInputTargetImageKey: live, kCIInputTimeKey: p,
        ]).cropped(to: live.extent)
    }

    func processAudio(_ sb: CMSampleBuffer) {
        recorder.get()?.appendAudio(sb)
    }
}
