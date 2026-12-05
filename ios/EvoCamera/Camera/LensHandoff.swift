import AVFoundation
import QuartzCore

/// 换镜头时让新镜头的画面直接接上：
/// 1. 新镜头先用旧镜头的曝光和白平衡（按光圈换算），不从全黑 / 偏色开始重新测光；接上后再交回自动。
/// 2. 新镜头刚启动时可能先出几帧全黑的，这几帧不显示，屏幕停在旧镜头最后一帧。
///    只跳过真正全黑的帧：新旧镜头看到的范围不同（比如 0.5× 换 4×），亮度本来就会不一样，不能因此多等。
/// 3. 记下这次换镜头每一步用了多久（设置里显示，方便看还卡不卡、卡在哪）。
final class LensHandoff {
    struct Timing {
        /// 新镜头第一帧到达（ms，从开始换算起）
        let firstFrameMs: Int
        /// 新镜头画面真正显示出来（ms）
        let shownMs: Int
        /// 跳过的全黑帧数
        let dropped: Int
    }
    private struct Pending {
        let device: AVCaptureDevice
        let start: CFTimeInterval
        let refLuma: Float
        var firstFrame: CFTimeInterval?
        var dropped = 0
    }
    private let pending = Locked<Pending?>(nil)
    /// 最近一帧画面的平均亮度（0–1）
    private let lastLuma = Locked<Float>(0)
    /// 新镜头的画面显示出来了（相机线程回调）
    var onSettled: ((AVCaptureDevice, Timing) -> Void)?

    /// 新镜头启动时最多跳过这么久的黑帧
    private static let maxHold: CFTimeInterval = 0.3
    /// 低于这个平均亮度算全黑
    private static let blackLuma: Float = 0.03

    /// 开始换镜头之前调用（sessionQueue）
    func begin(from old: AVCaptureDevice, to new: AVCaptureDevice) {
        Self.carrySettings(from: old, to: new)
        pending.set(Pending(device: new, start: CACurrentMediaTime(), refLuma: lastLuma.get()))
    }

    /// 换镜头失败时调用（sessionQueue）
    func cancel(_ new: AVCaptureDevice) {
        pending.set(nil)
        Self.resumeAuto(new)
    }

    /// 相机线程：这一帧要不要显示
    func accept(_ pb: CVPixelBuffer, from connection: AVCaptureConnection) -> Bool {
        let luma = Self.meanLuma(pb)
        let source = (connection.inputPorts.first?.input as? AVCaptureDeviceInput)?.device
        let now = CACurrentMediaTime()
        var show = true
        var settled: (AVCaptureDevice, Timing)?
        pending.update { pending in
            // 没在换镜头，或者是旧镜头还在路上的帧：照常显示
            guard var p = pending, let source, source.uniqueID == p.device.uniqueID else { return }
            if p.firstFrame == nil { p.firstFrame = now }
            if luma < Self.blackLuma, p.refLuma > Self.blackLuma * 3, now - p.start < Self.maxHold {
                p.dropped += 1
                pending = p
                show = false
                return
            }
            func ms(_ t: CFTimeInterval) -> Int { Int(((t - p.start) * 1000).rounded()) }
            settled = (p.device, Timing(firstFrameMs: ms(p.firstFrame ?? now), shownMs: ms(now), dropped: p.dropped))
            pending = nil
        }
        guard show else { return false }
        lastLuma.set(luma)
        if let settled { onSettled?(settled.0, settled.1) }
        return true
    }

    /// 新镜头接上后交回自动曝光、自动白平衡（从刚才沿用的值开始调，不会忽明忽暗）
    static func resumeAuto(_ d: AVCaptureDevice) {
        guard (try? d.lockForConfiguration()) != nil else { return }
        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
        if d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
        d.unlockForConfiguration()
    }

    /// 把旧镜头当前的曝光、曝光补偿、白平衡搬到新镜头上
    private static func carrySettings(from old: AVCaptureDevice, to new: AVCaptureDevice) {
        guard (try? new.lockForConfiguration()) != nil else { return }
        defer { new.unlockForConfiguration() }
        let f = new.activeFormat

        // 画面亮度 ∝ 快门 × ISO ÷ 光圈²：快门尽量不变，用 ISO 补上光圈差，ISO 不够再动快门
        let oldSeconds = old.exposureDuration.seconds
        if new.isExposureModeSupported(.custom), oldSeconds > 0, old.iso > 0, old.lensAperture > 0, new.lensAperture > 0 {
            let needed = Double(old.iso) * oldSeconds * Double(pow(new.lensAperture / old.lensAperture, 2))
            let lo = f.minExposureDuration.seconds
            let hi = min(f.maxExposureDuration.seconds, new.activeVideoMaxFrameDuration.seconds)
            var seconds = clamp(oldSeconds, lo, hi)
            if needed / seconds > Double(f.maxISO) { seconds = clamp(needed / Double(f.maxISO), lo, hi) }
            if needed / seconds < Double(f.minISO) { seconds = clamp(needed / Double(f.minISO), lo, hi) }
            let iso = clamp(Float(needed / seconds), f.minISO, f.maxISO)
            if seconds > 0, iso.isFinite {
                new.setExposureModeCustom(duration: CMTime(seconds: seconds, preferredTimescale: 1_000_000_000),
                                          iso: iso, completionHandler: nil)
            }
        }
        let bias = clamp(old.exposureTargetBias, new.minExposureTargetBias, new.maxExposureTargetBias)
        if new.exposureTargetBias != bias { new.setExposureTargetBias(bias, completionHandler: nil) }

        // 白平衡：先换算成色温 / 色调，再转成新镜头自己的增益（每颗传感器的增益不一样）
        if new.isLockingWhiteBalanceWithCustomDeviceGainsSupported {
            let tt = old.temperatureAndTintValues(for: clampedGains(old.deviceWhiteBalanceGains, max: old.maxWhiteBalanceGain))
            let g = clampedGains(new.deviceWhiteBalanceGains(for: tt), max: new.maxWhiteBalanceGain)
            new.setWhiteBalanceModeLocked(with: g, completionHandler: nil)
        }
        if new.isFocusModeSupported(.continuousAutoFocus) { new.focusMode = .continuousAutoFocus }
    }

    /// 白平衡增益必须在 1…max 之间，超出系统会直接崩
    private static func clampedGains(_ g: AVCaptureDevice.WhiteBalanceGains, max m: Float) -> AVCaptureDevice.WhiteBalanceGains {
        func c(_ v: Float) -> Float { v.isFinite ? clamp(v, 1, m) : 1 }
        return AVCaptureDevice.WhiteBalanceGains(redGain: c(g.redGain), greenGain: c(g.greenGain), blueGain: c(g.blueGain))
    }

    /// 画面平均亮度：在 Y 平面上均匀取 16×16 个点（很省，每帧都能算）
    private static func meanLuma(_ pb: CVPixelBuffer) -> Float {
        guard CVPixelBufferGetPlaneCount(pb) > 0 else { return 1 }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0) else { return 1 }
        let w = CVPixelBufferGetWidthOfPlane(pb, 0), h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        let p = base.assumingMemoryBound(to: UInt8.self)
        let n = 16
        var sum = 0
        for j in 0..<n {
            let row = p + (h * (2 * j + 1) / (2 * n)) * stride
            for i in 0..<n { sum += Int(row[w * (2 * i + 1) / (2 * n)]) }
        }
        return Float(sum) / Float(n * n * 255)
    }
}
