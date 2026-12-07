import AVFoundation
import CoreImage

/// 实况照片的动态部分：把相机录的前后约 3 秒短片按照片同样的调色、裁剪（画幅 + AI 放大）、方向重新写一遍，
/// 再写上和照片相同的配对编号、标出照片在短片里的时间点，系统相册才认得它们是一张实况照片。
enum LivePhotoMovie {
    enum MakeError: Error { case noVideo, writeFailed }

    static func make(from source: URL, stillTime: CMTime, identifier: String, state: RenderState,
                     orientation: CGImagePropertyOrientation, context: CIContext) async throws -> URL {
        defer { try? FileManager.default.removeItem(at: source) }
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw MakeError.noVideo }
        let (natural, transform) = try await track.load(.naturalSize, .preferredTransform)

        // 短片的画面可能是横着存的（带旋转标记），先转正，再按照片的取景区域裁
        let upright = uprightOrientation(transform)
        let turned = upright == .left || upright == .right
        let frame = CGRect(x: 0, y: 0, width: turned ? natural.height : natural.width, height: turned ? natural.width : natural.height)
        let view = state.viewRect(frameAspect: frame.width / frame.height).ciRect(in: frame)
        let sideways = orientation == .left || orientation == .right
        let w = Int(sideways ? view.height : view.width) & ~1, h = Int(sideways ? view.width : view.height) & ~1
        guard w > 0, h > 0 else { throw MakeError.noVideo }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw MakeError.noVideo }
        reader.add(output)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("evo-live-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.metadata = [metadataItem("com.apple.quicktime.content.identifier", identifier as NSString, kCMMetadataBaseDataType_UTF8)]
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.hevc,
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

        guard writer.startWriting(), reader.startReading() else { throw MakeError.writeFailed }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        var started = false
        while let sample = output.copyNextSampleBuffer() {
            guard let pb = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample)
            if !started {
                writer.startSession(atSourceTime: time)
                // 照片在短片里的时间点（只有一条，先写完，免得写视频时等它）
                let item = metadataItem("com.apple.quicktime.still-image-time", NSNumber(value: 0), kCMMetadataBaseDataType_SInt8)
                stillAdaptor.append(AVTimedMetadataGroup(items: [item], timeRange: CMTimeRange(start: stillTime, duration: CMTime(value: 1, timescale: 100))))
                stillIn.markAsFinished()
                started = true
            }
            var img = normalized(CIImage(cvPixelBuffer: pb).oriented(upright))
            img = FilterEngine.apply(img, state.params, grainScale: img.extent.height / 1920)
                .cropped(to: view)
                .transformed(by: CGAffineTransform(translationX: -view.minX, y: -view.minY))
            img = FilterEngine.finish(img, state.params)
            if orientation != .up { img = normalized(img.oriented(orientation)) }

            while !videoIn.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 2_000_000) }
            guard let pool = adaptor.pixelBufferPool else { throw MakeError.writeFailed }
            var out: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
            guard let out else { continue }
            let e = img.extent
            let scaled = img.transformed(by: CGAffineTransform(scaleX: CGFloat(w) / e.width, y: CGFloat(h) / e.height))
            context.render(scaled, to: out, bounds: CGRect(x: 0, y: 0, width: w, height: h), colorSpace: space)
            adaptor.append(out, withPresentationTime: time)
        }
        guard started, reader.status == .completed else { writer.cancelWriting(); throw MakeError.writeFailed }
        videoIn.markAsFinished()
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
