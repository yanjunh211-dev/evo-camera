import AVFoundation
import CoreImage
import Photos
import XCTest
@testable import EvoCamera

/// 实况照片：在模拟器里走一遍真实流程（照片写配对编号 → 短片按滤镜重写、带声音 → 存进相册），
/// 检查系统相册真的认成实况。云端编译检查每次都会跑。
final class LivePhotoTests: XCTestCase {
    private let context = CIContext()

    func testSavedPairIsALivePhoto() async throws {
        let id = UUID().uuidString
        let photo = try makeStill(id: id)
        XCTAssertEqual(PhotoProcessor.liveIdentifier(in: photo), id, "照片里要写上配对编号")

        let source = try await Self.makeSourceMovie()
        let movie = try await LivePhotoMovie.make(from: source, stillTime: CMTime(value: 3, timescale: 2),
                                                  identifier: id, state: RenderState(), orientation: .up, context: context, codec: .h264)
        let asset = AVURLAsset(url: movie)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(audio.count, 1, "短片要带声音")
        let timed = try await asset.loadTracks(withMediaType: .metadata)
        XCTAssertEqual(timed.count, 1, "短片要有照片时间点那条轨道")
        let items = try await asset.load(.metadata)
        let contentItem = items.first(where: { $0.identifier == .quickTimeMetadataContentIdentifier })
        let tagged = try await contentItem?.load(.stringValue)
        XCTAssertEqual(tagged, id, "短片里要写上同一个配对编号")

        let stillURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(id).jpg")
        try photo.write(to: stillURL)
        let live = await loadLivePhoto([stillURL, movie])
        print("LIVE-TEST PHLivePhoto from files: \(live == nil ? "rejected" : "ok")")
        XCTAssertNotNil(live, "系统要能把这对文件读成实况")

        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else {
            print("LIVE-TEST library check skipped, photo access \(status.rawValue)")
            return
        }
        let created = Locked<String?>(nil)
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: photo, options: nil)
            request.addResource(with: .pairedVideo, fileURL: movie, options: nil)
            created.set(request.placeholderForCreatedAsset?.localIdentifier)
        }
        let localID = try XCTUnwrap(created.get())
        let saved = try XCTUnwrap(PHAsset.fetchAssets(withLocalIdentifiers: [localID], options: nil).firstObject)
        print("LIVE-TEST library subtypes: \(saved.mediaSubtypes.rawValue)")
        XCTAssertTrue(saved.mediaSubtypes.contains(.photoLive), "相册里要是实况照片")
    }

    /// 对照：编号对不上时系统不认，说明上面的检查真的在查配对
    func testMismatchedPairIsRejected() async throws {
        let photo = try makeStill(id: UUID().uuidString)
        let source = try await Self.makeSourceMovie()
        let movie = try await LivePhotoMovie.make(from: source, stillTime: CMTime(value: 3, timescale: 2),
                                                  identifier: UUID().uuidString, state: RenderState(), orientation: .up,
                                                  context: context, codec: .h264)
        let stillURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).jpg")
        try photo.write(to: stillURL)
        let live = await loadLivePhoto([stillURL, movie])
        print("LIVE-TEST mismatched pair: \(live == nil ? "rejected" : "accepted")")
        XCTAssertNil(live)
    }

    // MARK: 工具

    private func makeStill(id: String) throws -> Data {
        let image = CIImage(color: CIColor(red: 0.8, green: 0.5, blue: 0.3)).cropped(to: CGRect(x: 0, y: 0, width: 1080, height: 1440))
        let out = try XCTUnwrap(PhotoProcessor(context: context).process(image, state: RenderState(), orientation: .up, liveIdentifier: id))
        return out.data
    }

    private func loadLivePhoto(_ urls: [URL]) async -> PHLivePhoto? {
        let result = Locked<PHLivePhoto?>(nil)
        let done = expectation(description: "PHLivePhoto")
        let finished = Locked(false)
        PHLivePhoto.request(withResourceFileURLs: urls, placeholderImage: nil, targetSize: CGSize(width: 300, height: 400),
                            contentMode: .aspectFit) { live, info in
            if (info[PHLivePhotoInfoIsDegradedKey] as? Bool) == true, live != nil { return }
            if let error = info[PHLivePhotoInfoErrorKey] { print("LIVE-TEST PHLivePhoto error: \(error)") }
            var first = false
            finished.update { if !$0 { $0 = true; first = true } }
            guard first else { return }
            result.set(live)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 60)
        return result.get()
    }

    /// 像相机录的实况短片：1440×1080、带竖拍旋转标记、30 帧 3 秒、有声音（440Hz）
    private static func makeSourceMovie() async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("src-\(UUID().uuidString).mov")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let w = 1440, h = 1080, fps: Int32 = 30, rate = 44_100
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: w, AVVideoHeightKey: h,
        ])
        videoIn.expectsMediaDataInRealTime = true
        videoIn.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: CGFloat(h), ty: 0)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoIn, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: w, kCVPixelBufferHeightKey as String: h,
        ])
        let audioIn = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVNumberOfChannelsKey: 1, AVSampleRateKey: rate, AVEncoderBitRateKey: 64_000,
        ])
        audioIn.expectsMediaDataInRealTime = true
        writer.add(videoIn)
        writer.add(audioIn)
        let started = writer.startWriting()
        XCTAssertTrue(started, "\(String(describing: writer.error))")
        writer.startSession(atSourceTime: .zero)
        let perFrame = rate / Int(fps)
        let pool = try XCTUnwrap(adaptor.pixelBufferPool)
        for i in 0..<90 {
            while !videoIn.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            var pb: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb)
            let buffer = try XCTUnwrap(pb)
            CVPixelBufferLockBaseAddress(buffer, [])
            memset(CVPixelBufferGetBaseAddress(buffer), Int32(40 + i * 2), CVPixelBufferGetBytesPerRow(buffer) * h)
            CVPixelBufferUnlockBaseAddress(buffer, [])
            XCTAssertTrue(adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps)))
            while !audioIn.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 1_000_000) }
            let chunk = try tone(start: i * perFrame, count: perFrame, rate: rate)
            XCTAssertTrue(audioIn.append(chunk))
        }
        videoIn.markAsFinished()
        audioIn.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, "\(String(describing: writer.error))")
        return url
    }

    /// 一段 16 位单声道 PCM 正弦波
    private static func tone(start: Int, count: Int, rate: Int) throws -> CMSampleBuffer {
        var asbd = AudioStreamBasicDescription(mSampleRate: Float64(rate), mFormatID: kAudioFormatLinearPCM,
                                               mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
                                               mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1,
                                               mBitsPerChannel: 16, mReserved: 0)
        var format: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil,
                                       extensions: nil, formatDescriptionOut: &format)
        let step = 2 * Double.pi * 440 / Double(rate)
        var samples = [Int16](repeating: 0, count: count)
        for k in 0..<count {
            let phase = Double(start + k) * step
            samples[k] = Int16(sin(phase) * 8000)
        }
        let bytes = count * 2
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil, customBlockSource: nil,
                                           offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        let data = try XCTUnwrap(block)
        let fmt = try XCTUnwrap(format)
        _ = samples.withUnsafeBytes { CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: data, offsetIntoDestination: 0, dataLength: bytes) }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: data, formatDescription: fmt,
                                                             sampleCount: count, presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: CMTimeScale(rate)),
                                                             packetDescriptions: nil, sampleBufferOut: &sample)
        return try XCTUnwrap(sample)
    }
}
