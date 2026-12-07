import AVFoundation
import CoreImage

/// 带滤镜的录像：把处理好的每一帧（和麦克风声音）写成 .mov 文件。
/// appendVideo / appendAudio 都在相机线程调用。
final class VideoRecorder {
    let url: URL
    private let writer: AVAssetWriter
    private let videoIn: AVAssetWriterInput
    private let audioIn: AVAssetWriterInput?
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    /// 输出画面大小（竖拍：1080×1920 或 2160×3840）
    let size: CGSize
    private var started = false
    private var finished = false
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    /// - fps: 录像帧率（决定码率）
    /// - transform: 横拿手机录像时，给视频加旋转标记，播放时自动转正
    init(size: CGSize, fps: Int, transform: CGAffineTransform, withAudio: Bool) throws {
        let w = Int(size.width) & ~1, h = Int(size.height) & ~1
        self.size = CGSize(width: w, height: h)
        url = FileManager.default.temporaryDirectory.appendingPathComponent("evo-\(UUID().uuidString).mov")
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // HEVC 码率按每秒像素数算，和系统相机差不多：4K 30 帧约 27 Mbps，4K 60 帧约 55 Mbps
        let bitrate = max(8_000_000, Int(Double(w * h * fps) * 0.11))
        videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoExpectedSourceFrameRateKey: fps],
        ])
        videoIn.expectsMediaDataInRealTime = true
        videoIn.transform = transform
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoIn, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w,
            kCVPixelBufferHeightKey as String: h,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        if writer.canAdd(videoIn) { writer.add(videoIn) }
        if withAudio {
            let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 1,
                AVSampleRateKey: 44_100,
                AVEncoderBitRateKey: 128_000,
            ])
            a.expectsMediaDataInRealTime = true
            if writer.canAdd(a) { writer.add(a); audioIn = a } else { audioIn = nil }
        } else { audioIn = nil }
    }

    /// 写一帧。返回写进去的那一帧（取景直接拿它显示，不用再算一遍滤镜）；这一帧没写就返回 nil
    @discardableResult
    func appendVideo(_ image: CIImage, time: CMTime, context: CIContext) -> CVPixelBuffer? {
        guard !finished else { return nil }
        if !started {
            guard writer.startWriting() else { return nil }
            writer.startSession(atSourceTime: time)
            started = true
        }
        guard videoIn.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return nil }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { return nil }
        // 画面缩放到输出大小
        let e = image.extent
        let scaled = image.transformed(by: CGAffineTransform(scaleX: size.width / e.width, y: size.height / e.height))
        context.render(scaled, to: pb, bounds: CGRect(origin: .zero, size: size), colorSpace: colorSpace)
        return adaptor.append(pb, withPresentationTime: time) ? pb : nil
    }

    /// 写进去的帧当成图像（按写入时的色彩空间读）
    func image(of pb: CVPixelBuffer) -> CIImage {
        CIImage(cvPixelBuffer: pb, options: [.colorSpace: colorSpace])
    }

    func appendAudio(_ sb: CMSampleBuffer) {
        guard started, !finished, let a = audioIn, a.isReadyForMoreMediaData else { return }
        a.append(sb)
    }

    /// 结束录像，返回文件位置（没录到画面就返回 nil）
    func finish(completion: @escaping (URL?) -> Void) {
        guard started, !finished else { finished = true; completion(nil); return }
        finished = true
        videoIn.markAsFinished()
        audioIn?.markAsFinished()
        writer.finishWriting { [writer, url] in
            completion(writer.status == .completed ? url : nil)
        }
    }
}
