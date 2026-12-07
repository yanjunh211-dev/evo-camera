import AVFoundation
import CoreImage

/// 实况照片的动态部分：把相机录的前后约 3 秒短片按照片同样的调色、裁剪（画幅 + AI 放大）、方向重新写一遍，
/// 声音原样带上，再写上和照片相同的配对编号、标出照片在短片里的时间点，系统相册才认得它们是一张实况照片。
enum LivePhotoMovie {
    enum MakeError: Error { case noVideo, writeFailed }

    /// - codec：平时 HEVC（和系统相机一样）；测试时可换 H.264
    static func make(from source: URL, stillTime: CMTime, identifier: String, state: RenderState,
                     orientation: CGImagePropertyOrientation, context: CIContext,
                     codec: AVVideoCodecType = .hevc) async throws -> URL {
        defer { try? FileManager.default.removeItem(at: source) }
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw MakeError.noVideo }
        let (natural, transform, range) = try await track.load(.naturalSize, .preferredTransform, .timeRange)
        let audioTrack = try await asset.loadTracks(withMediaType: .audio).first
        let audioHint = try await audioTrack?.load(.formatDescriptions).first

        // 短片的画面可能是横着存的（带旋转标记），先转正，再按照片的取景区域裁
        let upright = uprightOrientation(transform)
        let turned = upright == .left || upright == .right
        let frame = CGRect(x: 0, y: 0, width: turned ? natural.height : natural.width, height: turned ? natural.width : natural.height)
        let view = state.viewRect(frameAspect: frame.width / frame.height).ciRect(in: frame)
        let sideways = orientation == .left || orientation == .right
        let w = Int(sideways ? view.height : view.width) & ~1, h = Int(sideways ? view.width : view.height) & ~1
        guard w > 0, h > 0 else { throw MakeError.noVideo }

        let reader = try AVAssetReader(asset: asset)
        let videoOut = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ])
        videoOut.alwaysCopiesSampleData = false
        guard reader.canAdd(videoOut) else { throw MakeError.noVideo }
        reader.add(videoOut)
        // 声音不重新编码，原样搬过去
        var audioOut: AVAssetReaderTrackOutput?
        if let audioTrack {
            let o = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: nil)
            if reader.canAdd(o) { reader.add(o); audioOut = o }
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("evo-live-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.metadata = [metadataItem("com.apple.quicktime.content.identifier", identifier as NSString, kCMMetadataBaseDataType_UTF8)]
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: codec,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: max(6_000_000, w * h * 4)],
        ])
        videoIn.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoIn, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w,
            kCVPixelBufferHeightKey as String: h,
            kCVPixelBufferMetalCompatibilityKey as String: true,
        ])
        let stillIn = try stillTimeInput()
        let stillAdaptor = AVAssetWriterInputMetadataAdaptor(assetWriterInput: stillIn)
        guard writer.canAdd(videoIn), writer.canAdd(stillIn) else { throw MakeError.writeFailed }
        writer.add(videoIn)
        writer.add(stillIn)
        var audioIn: AVAssetWriterInput?
        if audioOut != nil {
            let a = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: audioHint)
            a.expectsMediaDataInRealTime = false
            if writer.canAdd(a) { writer.add(a); audioIn = a }
        }

        guard writer.startWriting(), reader.startReading() else { throw MakeError.writeFailed }
        writer.startSession(atSourceTime: range.start)
        // 照片在短片里的时间点（只有一条，先写完，免得写画面和声音时等它）
        let item = metadataItem("com.apple.quicktime.still-image-time", NSNumber(value: 0), kCMMetadataBaseDataType_SInt8)
        _ = stillAdaptor.append(AVTimedMetadataGroup(items: [item], timeRange: CMTimeRange(start: stillTime, duration: CMTime(value: 1, timescale: 100))))
        stillIn.markAsFinished()

        // 画面和声音同时写（写入器要求两边交错着来，先写完一边会卡住）
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let pumps = DispatchGroup()
        let failed = Locked(false)

        pumps.enter()
        let videoDone = Locked(false)
        func finishVideo(ok: Bool) {
            if !ok { failed.set(true) }
            videoDone.set(true)
            videoIn.markAsFinished()
            pumps.leave()
        }
        videoIn.requestMediaDataWhenReady(on: DispatchQueue(label: "evo.live.video")) {
            while videoIn.isReadyForMoreMediaData, !videoDone.get() {
                guard let sample = videoOut.copyNextSampleBuffer() else { finishVideo(ok: true); return }
                guard let pb = CMSampleBufferGetImageBuffer(sample) else { continue }
                let time = CMSampleBufferGetPresentationTimeStamp(sample)
                var img = normalized(CIImage(cvPixelBuffer: pb).oriented(upright))
                img = FilterEngine.apply(img, state.params, grainScale: img.extent.height / 1920)
                    .cropped(to: view)
                    .transformed(by: CGAffineTransform(translationX: -view.minX, y: -view.minY))
                img = FilterEngine.finish(img, state.params)
                if orientation != .up { img = normalized(img.oriented(orientation)) }
                var out: CVPixelBuffer?
                if let pool = adaptor.pixelBufferPool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out) }
                guard let out else { finishVideo(ok: false); return }
                let e = img.extent
                let scaled = img.transformed(by: CGAffineTransform(scaleX: CGFloat(w) / e.width, y: CGFloat(h) / e.height))
                context.render(scaled, to: out, bounds: CGRect(x: 0, y: 0, width: w, height: h), colorSpace: space)
                guard adaptor.append(out, withPresentationTime: time) else { finishVideo(ok: false); return }
            }
        }
        if let audioIn, let audioOut {
            pumps.enter()
            let audioDone = Locked(false)
            audioIn.requestMediaDataWhenReady(on: DispatchQueue(label: "evo.live.audio")) {
                while audioIn.isReadyForMoreMediaData, !audioDone.get() {
                    // 声音写不进去不算失败：最多这张实况没声音
                    guard let sample = audioOut.copyNextSampleBuffer(), audioIn.append(sample) else {
                        audioDone.set(true); audioIn.markAsFinished(); pumps.leave(); return
                    }
                }
            }
        }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in pumps.notify(queue: .global()) { c.resume() } }

        guard !failed.get(), reader.status != .failed else { writer.cancelWriting(); throw MakeError.writeFailed }
        await writer.finishWriting()
        guard writer.status == .completed else { throw MakeError.writeFailed }
        return url
    }

    /// 旋转标记 → 把画面转正要用的方向
    private static func uprightOrientation(_ t: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (t.a, t.b, t.c, t.d) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        default: return .up
        }
    }

    private static func normalized(_ img: CIImage) -> CIImage {
        img.transformed(by: CGAffineTransform(translationX: -img.extent.minX, y: -img.extent.minY))
    }

    private static func metadataItem(_ key: String, _ value: NSCopying & NSObjectProtocol, _ type: CFString) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.keySpace = .quickTimeMetadata
        item.key = key as NSString
        item.value = value
        item.dataType = type as String
        return item
    }

    /// 写"照片时间点"的那条元数据轨道
    private static func stillTimeInput() throws -> AVAssetWriterInput {
        let spec: [String: Any] = [
            kCMMetadataFormatDescriptionMetadataSpecificationKey_Identifier as String: "mdta/com.apple.quicktime.still-image-time",
            kCMMetadataFormatDescriptionMetadataSpecificationKey_DataType as String: kCMMetadataBaseDataType_SInt8 as String,
        ]
        var desc: CMFormatDescription?
        CMMetadataFormatDescriptionCreateWithMetadataSpecifications(allocator: kCFAllocatorDefault, metadataType: kCMMetadataFormatType_Boxed,
                                                                    metadataSpecifications: [spec] as CFArray, formatDescriptionOut: &desc)
        guard let desc else { throw MakeError.writeFailed }
        return AVAssetWriterInput(mediaType: .metadata, outputSettings: nil, sourceFormatHint: desc)
    }
}
