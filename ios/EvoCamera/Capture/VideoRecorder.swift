import AVFoundation
import CoreImage

/// 带滤镜的录像：把处理好的每一帧（和麦克风声音）写成 .mov 文件。
/// appendVideo / appendAudio 都在相机线程调用。
/// 120 帧时每帧只有 8 毫秒：相机线程只把这一帧交给 GPU 就返回，等 GPU 算完、写进文件在另一条线程做，
/// 几帧同时在算（以前每帧都等 GPU 算完再收下一帧，4K 120 实际只写进约 60 帧）。
final class VideoRecorder {
    let url: URL
    private let writer: AVAssetWriter
    private let videoIn: AVAssetWriterInput
    private let audioIn: AVAssetWriterInput?
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    /// 输出画面大小（竖拍：1080×1920 或 2160×3840）
    let size: CGSize
    private let started = Locked(false)
    private let finished = Locked(false)
    /// 写文件的线程：等 GPU 算完一帧就按顺序写进去；声音也在这里写，和结束录像不会撞
    private let writeQueue = DispatchQueue(label: "evo.recorder.write", qos: .userInteractive)
    /// 正在 GPU 上算的帧数；太多（GPU 跟不上）就丢新来的帧
    private let inFlight = Locked(0)
    private static let maxInFlight = 4
    /// 上一段录像实际写进去多少帧（隐藏诊断页用）
    static let lastStats = Locked("no recording yet")
    private var writtenFrames = 0, droppedFrames = 0, busyFrames = 0
    private var firstTime = CMTime.invalid, lastTime = CMTime.invalid
    private let targetFPS: Int
    /// 直接算成编码器要的 YUV（4K 120 时比 BGRA 省一半多的内存带宽，编码器也不用再转一次）
    private let colorSpace = CGColorSpace(name: CGColorSpace.itur_709)!

    /// - fps: 录像帧率（决定码率）
    /// - transform: 横拿手机录像时，给视频加旋转标记，播放时自动转正
    init(size: CGSize, fps: Int, transform: CGAffineTransform, withAudio: Bool) throws {
        let w = Int(size.width) & ~1, h = Int(size.height) & ~1
        self.size = CGSize(width: w, height: h)
        targetFPS = fps
        url = FileManager.default.temporaryDirectory.appendingPathComponent("evo-\(UUID().uuidString).mov")
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        // HEVC 码率按每秒像素数算，和系统相机差不多：4K 30 帧约 27 Mbps，4K 60 帧约 55 Mbps
        let bitrate = max(8_000_000, Int(Double(w * h * fps) * 0.11))
        videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: bitrate, AVVideoExpectedSourceFrameRateKey: fps,
                                              AVVideoAllowFrameReorderingKey: fps <= 60],
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        ])
        videoIn.expectsMediaDataInRealTime = true
        videoIn.transform = transform
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoIn, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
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

    /// 写一帧：交给 GPU 就返回，算完后在写文件线程写进去，再把写进去的那一帧交给 written（取景直接拿它显示，不用再算一遍滤镜）。
    /// 返回 false：这一帧没写（GPU 忙不过来或已结束）
    @discardableResult
    func appendVideo(_ image: CIImage, time: CMTime, context: CIContext, written: @escaping (CVPixelBuffer) -> Void) -> Bool {
        guard !finished.get() else { return false }
        if !started.get() {
            guard writer.startWriting() else { return false }
            writer.startSession(atSourceTime: time)
            started.set(true)
        }
        guard inFlight.get() < Self.maxInFlight, let pool = adaptor.pixelBufferPool else {
            writeQueue.async { [self] in busyFrames += 1 }
            return false
        }
        var pb: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
        guard let pb else { return false }
        CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
        CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
        // 画面缩放到输出大小
        let e = image.extent
        let scaled = image.transformed(by: CGAffineTransform(scaleX: size.width / e.width, y: size.height / e.height))
        let dest = CIRenderDestination(pixelBuffer: pb)
        dest.colorSpace = colorSpace
        guard let task = try? context.startTask(toRender: scaled, from: CGRect(origin: .zero, size: size), to: dest, at: .zero) else { return false }
        inFlight.update { $0 += 1 }
        writeQueue.async { [self] in
            defer { inFlight.update { $0 -= 1 } }
            _ = try? task.waitUntilCompleted()
            guard !finished.get(), videoIn.isReadyForMoreMediaData, adaptor.append(pb, withPresentationTime: time) else {
                droppedFrames += 1; return
            }
            writtenFrames += 1
            if !firstTime.isValid { firstTime = time }
            lastTime = time
            written(pb)
        }
        return true
    }

    /// 写进去的帧当成图像（按写入时的色彩空间读）
    func image(of pb: CVPixelBuffer) -> CIImage {
        CIImage(cvPixelBuffer: pb)
    }

    func appendAudio(_ sb: CMSampleBuffer) {
        guard started.get(), audioIn != nil else { return }
        writeQueue.async { [self] in
            guard !finished.get(), let a = audioIn, a.isReadyForMoreMediaData else { return }
            a.append(sb)
        }
    }

    /// 结束录像，返回文件位置（没录到画面就返回 nil）
    /// 还在 GPU 上算的帧先写完再结束
    func finish(completion: @escaping (URL?) -> Void) {
        writeQueue.async { [self] in
            guard started.get(), !finished.get() else { finished.set(true); completion(nil); return }
            finished.set(true)
            let span = firstTime.isValid ? (lastTime - firstTime).seconds : 0
            let fps = span > 0 ? Double(writtenFrames - 1) / span : 0
            Self.lastStats.set(String(format: "%dx%d target %d · wrote %d frames in %.1fs = %.1f fps · gpu busy %d · encoder busy %d",
                                      Int(size.width), Int(size.height), targetFPS, writtenFrames, span, fps, busyFrames, droppedFrames))
            videoIn.markAsFinished()
            audioIn?.markAsFinished()
            writer.finishWriting { [writer, url] in
                completion(writer.status == .completed ? url : nil)
            }
        }
    }
}
