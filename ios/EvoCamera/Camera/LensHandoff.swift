import AVFoundation
import QuartzCore

/// 换镜头时让新镜头的画面直接接上：
/// 1. 新镜头先用旧镜头的曝光和白平衡（按光圈换算），不从全黑 / 偏色开始重新测光；接上后再交回自动。
/// 2. 新镜头刚启动时可能先出几帧全黑的，这几帧不显示，屏幕停在旧镜头最后一帧。
///    只跳过真正全黑的帧：新旧镜头看到的范围不同（比如 0.5× 换 4×），亮度本来就会不一样，不能因此多等。
final class LensHandoff {
    private struct Pending {
        let device: AVCaptureDevice
        let start: CFTimeInterval
        let refLuma: Float
        /// 同一颗镜头换格式时：新格式的画面大小（不分横竖）。旧格式还在路上的帧不算接上
        let size: (Int, Int)?
        /// 新画面第一帧到的时间（黑帧最多从这时起跳过 maxHold）
        var firstFrame: CFTimeInterval?
    }
    private let pending = Locked<Pending?>(nil)
    /// 最近一帧画面的平均亮度（0–1）
    private let lastLuma = Locked<Float>(0)
    /// 新镜头的画面显示出来了（相机线程回调）
    var onSettled: ((AVCaptureDevice) -> Void)?

    /// 新镜头启动时最多跳过这么久的黑帧
    private static let maxHold: CFTimeInterval = 0.3
    /// 低于这个平均亮度算全黑
    private static let blackLuma: Float = 0.03

    /// 开始换镜头之前调用（sessionQueue）。carry：沿用旧镜头的曝光白平衡（前后摄像头互换时看的不是同一个场景，不沿用）
    func begin(from old: AVCaptureDevice, to new: AVCaptureDevice, carry: Bool = true) {
        if carry { Self.carrySettings(from: old, to: new) }
        pending.set(Pending(device: new, start: CACurrentMediaTime(), refLuma: lastLuma.get(), size: nil))
    }

    /// 同一颗镜头换格式（比如拍照 4:3 → 录像 16:9）之前调用：传感器换模式时可能出几帧全黑的，同样不显示
    func begin(reformatting d: AVCaptureDevice, to format: AVCaptureDevice.Format) {
        let s = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        pending.set(Pending(device: d, start: CACurrentMediaTime(), refLuma: lastLuma.get(),
                            size: (Int(min(s.width, s.height)), Int(max(s.width, s.height)))))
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
        var settled: AVCaptureDevice?
        pending.update { pending in
            // 没在换镜头，或者是旧镜头还在路上的帧：照常显示
            guard var p = pending, let source, source.uniqueID == p.device.uniqueID else { return }
            if let size = p.size {
                let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
                guard (min(w, h), max(w, h)) == size || now - p.start > 1 else { return }
            }
            let first = p.firstFrame ?? now
            if p.firstFrame == nil { p.firstFrame = now; pending = p }
            if luma < Self.blackLuma, p.refLuma > Self.blackLuma * 3, now - first < Self.maxHold {
                show = false
                return
            }
            settled = p.device
            pending = nil
        }
        guard show else { return false }
        lastLuma.set(luma)
        if let settled { onSettled?(settled) }
        return true
    }

    /// 新镜头接上后交回自动曝光、自动白平衡（从刚才沿用的值开始调，不会忽明忽暗）。
    /// whiteBalance = false：用户在用手动白平衡，白平衡不交回自动
    static func resumeAuto(_ d: AVCaptureDevice, whiteBalance: Bool = true) {
        guard (try? d.lockForConfiguration()) != nil else { return }
        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
        if whiteBalance, d.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { d.whiteBalanceMode = .continuousAutoWhiteBalance }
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
            let tt = old.temperatureAndTintValues(for: old.clamped(old.deviceWhiteBalanceGains))
            new.setWhiteBalanceModeLocked(with: new.clamped(new.deviceWhiteBalanceGains(for: tt)), completionHandler: nil)
        }
        if new.isFocusModeSupported(.continuousAutoFocus) { new.focusMode = .continuousAutoFocus }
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

extension AVCaptureDevice {
    /// 白平衡增益必须在 1…最大值之间，超出系统会直接崩
    func clamped(_ g: WhiteBalanceGains) -> WhiteBalanceGains {
        let m = maxWhiteBalanceGain
        func c(_ v: Float) -> Float { v.isFinite ? clamp(v, 1, m) : 1 }
        return WhiteBalanceGains(redGain: c(g.redGain), greenGain: c(g.greenGain), blueGain: c(g.blueGain))
    }
}
