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
    let lastFrameAspect = Locked<CGFloat>(3.0 / 4)
    /// 最近一帧相机画面：切换拍照 / 录像时按新的取景比例马上重画一次（见 redisplay）
    private let lastFrame = Locked<CVPixelBuffer?>(nil)
    /// 录像时上一次刷新取景的时间（秒）
    private let lastShown = Locked<Double>(-1)

    /// 不录像时取景画面调色的最大宽度（像素）。录像时按录像的输出大小（4K 就是全分辨率）
    static let previewWidth: CGFloat = 1600

    init(context: CIContext, preview: PreviewMetalView, detector: SubjectDetector) {
        self.context = context
        self.preview = preview
        self.detector = detector
    }

    func process(_ pb: CVPixelBuffer, time: CMTime) {
        lastFrame.set(pb)
        render(pb, time: time, live: true)
    }

    /// 用现在的设置把最近一帧再画一次（相机线程）。切换拍照 / 录像时调用：
    /// 取景框变形的同时画面已经是新的比例，摄像头换模式停顿的那一下也不会先露出旧比例的画面、再跳过去
    func redisplay() {
        guard let pb = lastFrame.get() else { return }
        render(pb, time: .zero, live: false)
    }

    /// live：真正的新一帧（送去 AI 识别、录像时写进视频）；false 只是重画
    private func render(_ pb: CVPixelBuffer, time: CMTime, live: Bool) {
        let st = state.get()
        let src = CIImage(cvPixelBuffer: pb)
        let e = src.extent
        let aspect = e.width / e.height
        lastFrameAspect.set(aspect)

        if live { detector.submit(pb, base: st.baseRect(frameAspect: aspect)) }

        // 先裁出要显示的区域（AI 放大时用的是原始高清像素，放大更清楚），
        // 再缩到要用的大小做调色：平时约 1600 宽（画面越小越省电、越不容易掉帧），录像时就是录像的大小
        let rec = live ? recorder.get() : nil
        let view = st.viewRect(frameAspect: aspect).ciRect(in: e)
        let s = min(1, (rec?.size.width ?? Self.previewWidth) / view.width)
        var img = src.cropped(to: view)
            .transformed(by: CGAffineTransform(translationX: -view.minX, y: -view.minY)
                .concatenating(CGAffineTransform(scaleX: s, y: s)))
        img = FilterEngine.apply(img, st.params, grainScale: img.extent.height / 1920)
        img = FilterEngine.finish(img, st.params)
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
