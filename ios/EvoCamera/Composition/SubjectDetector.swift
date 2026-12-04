import CoreImage
import CoreVideo
import QuartzCore
import Vision

/// 在手机上本地跑 AI 识别（Apple Vision 框架，不联网）：
/// 人脸、人体、猫狗、显著物体、场景分类，外加点选主体后的跟踪。
/// 相机每来一帧都会调用 submit，这里自己限速（约 7 次/秒），忙的时候直接丢帧。
/// 识别在低优先级线程跑，让取景画面优先，避免卡顿。
final class SubjectDetector {
    var onResult: ((DetectionResult) -> Void)?

    private let queue = DispatchQueue(label: "evo.ai.detect", qos: .utility)
    private let lock = NSLock()
    private var busy = false
    private var lastSubmit: CFTimeInterval = 0
    private var _enabled = false
    private var pendingTrack: CGRect?      // 基础取景坐标
    private var cancelTrack = false

    // 只在 queue 上访问
    private var lastClassify: CFTimeInterval = 0
    private var labels: Set<String> = []
    private var trackRequest: VNTrackObjectRequest?
    private var sequence = VNSequenceRequestHandler()
    private let ciContext: CIContext
    private let sampleW = 48, sampleH = 64
    // 识别请求建一次反复用（每次新建会重复准备模型，浪费时间）
    private let faceReq = VNDetectFaceRectanglesRequest()
    private let humanReq: VNDetectHumanRectanglesRequest = {
        let r = VNDetectHumanRectanglesRequest(); r.upperBodyOnly = false; return r
    }()
    private let animalReq = VNRecognizeAnimalsRequest()
    private let salReq = VNGenerateObjectnessBasedSaliencyImageRequest()
    private let classifyReq = VNClassifyImageRequest()

    init(context: CIContext) { ciContext = context }

    var enabled: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _enabled }
        set { lock.lock(); _enabled = newValue; lock.unlock() }
    }

    /// 从点选位置开始跟踪（基础取景坐标）
    func startTracking(_ rect: CGRect) {
        lock.lock(); pendingTrack = rect; cancelTrack = false; lock.unlock()
    }

    func stopTracking() {
        lock.lock(); pendingTrack = nil; cancelTrack = true; lock.unlock()
    }

    /// 相机线程调用。base：基础取景在整幅画面里的位置（归一化，左上原点）
    func submit(_ pixelBuffer: CVPixelBuffer, base: CGRect) {
        let now = CACurrentMediaTime()
        lock.lock()
        guard _enabled, !busy, now - lastSubmit > 0.14 else { lock.unlock(); return }
        busy = true; lastSubmit = now
        let track = pendingTrack; pendingTrack = nil
        let cancel = cancelTrack; cancelTrack = false
        lock.unlock()

        queue.async { [weak self] in
            guard let self else { return }
            let result = self.run(pixelBuffer, base: base, startTrack: track, cancelTrack: cancel)
            self.lock.lock(); self.busy = false; self.lock.unlock()
            DispatchQueue.main.async { self.onResult?(result) }
        }
    }

    // MARK: - 识别

    private func run(_ pb: CVPixelBuffer, base: CGRect, startTrack: CGRect?, cancelTrack: Bool) -> DetectionResult {
        let now = CACurrentMediaTime()
        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .up, options: [:])
        var requests: [VNRequest] = [faceReq, humanReq, animalReq, salReq]
        let doClassify = now - lastClassify > 1.5
        if doClassify { requests.append(classifyReq) }
        try? handler.perform(requests)

        if doClassify {
            lastClassify = now
            let obs = classifyReq.results ?? []
            labels = Set(obs.filter { $0.confidence > 0.3 }.map { $0.identifier.lowercased() })
        }

        var list: [Subject] = []
        func toBase(_ vision: CGRect) -> CGRect? {
            // Vision：左下原点 → 左上原点 → 基础取景坐标
            let r = CGRect(x: vision.minX, y: 1 - vision.maxY, width: vision.width, height: vision.height)
            let b = CGRect(x: (r.minX - base.minX) / base.width, y: (r.minY - base.minY) / base.height,
                           width: r.width / base.width, height: r.height / base.height)
            let vis = b.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
            guard !vis.isNull, vis.width * vis.height > b.width * b.height * 0.4 else { return nil }
            return b
        }
        for f in faceReq.results ?? [] {
            if let r = toBase(f.boundingBox) { list.append(Subject(rect: r, kind: .face, label: "face", score: CGFloat(f.confidence))) }
        }
        for h in humanReq.results ?? [] where h.confidence > 0.4 {
            if let r = toBase(h.boundingBox) { list.append(Subject(rect: r, kind: .person, label: "person", score: CGFloat(h.confidence))) }
        }
        for a in animalReq.results ?? [] where a.confidence > 0.4 {
            let name = a.labels.first?.identifier.lowercased() ?? "animal"
            if let r = toBase(a.boundingBox) { list.append(Subject(rect: r, kind: .animal, label: name, score: CGFloat(a.confidence))) }
        }
        // 显著物体：没有人 / 动物时的主体来源。按场景分类给它一个类别（食物、交通工具、植物…）
        let objLabel: String = SceneAnalyzer.has(labels, SceneAnalyzer.foodLabels) ? "food"
            : SceneAnalyzer.has(labels, SceneAnalyzer.vehicleLabels) ? "vehicle"
            : SceneAnalyzer.has(labels, SceneAnalyzer.plantLabels) ? "plant" : "object"
        if let sal = salReq.results?.first as? VNSaliencyImageObservation {
            for o in (sal.salientObjects ?? []).prefix(3) {
                guard let r = toBase(o.boundingBox), r.width * r.height < 0.55, r.width * r.height > 0.004 else { continue }
                // 和人 / 动物框重叠很多的不重复算
                let dup = list.contains { s in
                    let i = s.rect.intersection(r)
                    return !i.isNull && i.width * i.height > 0.5 * min(r.width * r.height, s.area)
                }
                if !dup { list.append(Subject(rect: r, kind: .object, label: objLabel, score: CGFloat(o.confidence) * 0.8)) }
            }
        }
        // 两张以上差不多大的人脸：当作合影，把整组当一个主体
        let faces = list.filter { $0.kind == .face }
        if faces.count >= 2, let maxA = faces.map(\.area).max() {
            let grp = faces.filter { $0.area > maxA * 0.35 }
            if grp.count >= 2 {
                let u = grp.dropFirst().reduce(grp[0].rect) { $0.union($1.rect) }
                list.append(Subject(rect: u, kind: .group, label: "group", score: 1))
            }
        }

        // 点选后的跟踪
        var tracked: Subject?
        var lost = false
        if cancelTrack { trackRequest = nil }
        if let t = startTrack {
            let full = CGRect(x: base.minX + t.minX * base.width, y: base.minY + t.minY * base.height,
                              width: t.width * base.width, height: t.height * base.height)
            let vision = CGRect(x: full.minX, y: 1 - full.maxY, width: full.width, height: full.height)
            let req = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: vision))
            req.trackingLevel = .accurate
            trackRequest = req
            sequence = VNSequenceRequestHandler()
        }
        if let req = trackRequest {
            do {
                try sequence.perform([req], on: pb, orientation: .up)
                if let o = req.results?.first as? VNDetectedObjectObservation, o.confidence > 0.3, let r = toBase(o.boundingBox) {
                    req.inputObservation = o
                    tracked = Subject(rect: r, kind: .tracked, label: "subject", score: 1)
                } else { trackRequest = nil; lost = true }
            } catch { trackRequest = nil; lost = true }
        }

        let features = sampleFeatures(pb, base: base)
        return DetectionResult(candidates: list, features: features, labels: labels, tracked: tracked, trackingLost: lost)
    }

    /// 把基础取景缩成 48×64 的小图，算画面特征
    private func sampleFeatures(_ pb: CVPixelBuffer, base: CGRect) -> SceneFeatures? {
        let img = CIImage(cvPixelBuffer: pb)
        let e = img.extent
        // 归一化（左上原点）→ Core Image 像素坐标（左下原点）
        let crop = CGRect(x: e.minX + base.minX * e.width, y: e.minY + (1 - base.maxY) * e.height,
                          width: base.width * e.width, height: base.height * e.height)
        let sx = CGFloat(sampleW) / crop.width, sy = CGFloat(sampleH) / crop.height
        let small = img.cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.minX, y: -crop.minY))
            .transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        guard let cg = ciContext.createCGImage(small, from: CGRect(x: 0, y: 0, width: sampleW, height: sampleH)) else { return nil }
        var bytes = [UInt8](repeating: 0, count: sampleW * sampleH * 4)
        let ok: Bool = bytes.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: sampleW, height: sampleH, bitsPerComponent: 8,
                                      bytesPerRow: sampleW * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: sampleW, height: sampleH))
            return true
        }
        guard ok else { return nil }
        let n = sampleW * sampleH
        var R = [Float](repeating: 0, count: n), G = R, B = R
        for i in 0..<n {
            R[i] = Float(bytes[i * 4]) / 255; G[i] = Float(bytes[i * 4 + 1]) / 255; B[i] = Float(bytes[i * 4 + 2]) / 255
        }
        return SceneAnalyzer.features(r: R, g: G, b: B, width: sampleW, height: sampleH)
    }
}
