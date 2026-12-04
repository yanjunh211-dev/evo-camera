import CoreImage
import CoreVideo
import CoreMedia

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
        preview.display(img)
        lastImage.set(img)
        recorder.get()?.appendVideo(img, time: time, context: context)
    }

    func processAudio(_ sb: CMSampleBuffer) {
        recorder.get()?.appendAudio(sb)
    }
}
