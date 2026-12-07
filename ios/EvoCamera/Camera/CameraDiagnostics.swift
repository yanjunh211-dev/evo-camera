import AVFoundation
import QuartzCore

/// 切换拍照 / 录像（或录像格式）时画面停了多久：记下切换的时刻，之后 2 秒里相邻两帧的最大间隔。
/// 只用于设置里隐藏的诊断页（长按版本号），平时不显示
final class FrameGapMeter {
    private struct State {
        var last: CFTimeInterval = 0
        var mark: CFTimeInterval = 0
        var maxGap: CFTimeInterval = 0
        var label = ""
    }
    private let state = Locked(State())

    /// 开始切换前调用
    func mark() {
        let now = CACurrentMediaTime()
        state.update { $0.mark = now; $0.maxGap = 0; $0.label = "" }
    }

    /// 切换做完后写上做了什么
    func describe(_ label: String) { state.update { $0.label = label } }

    /// 相机线程：每来一帧调用
    func frame() {
        let now = CACurrentMediaTime()
        state.update { s in
            if s.last > 0, now - s.mark < 2 { s.maxGap = max(s.maxGap, now - s.last) }
            s.last = now
        }
    }

    var summary: String {
        let s = state.get()
        guard s.mark > 0 else { return "no switch yet" }
        return "\(s.label) | longest frame gap \(Int(s.maxGap * 1000)) ms"
    }
}

enum CameraDiagnostics {
    /// "1920×1440 @60-30"：格式大小和现在的帧率范围
    static func label(_ d: AVCaptureDevice?) -> String {
        guard let d else { return "-" }
        let s = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription)
        let fast = Int((1 / d.activeVideoMinFrameDuration.seconds).rounded()), slow = Int((1 / d.activeVideoMaxFrameDuration.seconds).rounded())
        return "\(s.width)×\(s.height) @\(fast == slow ? "\(fast)" : "\(fast)-\(slow)")"
    }

    /// 一行一个格式：大小 · 最高帧率 · 照片像素 · 实况 · 能不能直接出所选录像格式
    static func formatLines(_ formats: [AVCaptureDevice.Format], live: Set<String>?, canRecord: (AVCaptureDevice.Format) -> Bool,
                            active: AVCaptureDevice.Format?) -> [String] {
        var seen = Set<String>()
        var lines: [String] = []
        for f in formats {
            let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            let fps = Int(f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0)
            let mp = (f.supportedMaxPhotoDimensions.map { Int($0.width) * Int($0.height) }.max() ?? 0) / 1_000_000
            let liveMark = live.map { $0.contains(LiveFormats.signature(f)) ? "live✓" : "live✗" } ?? "live?"
            let line = "\(s.width)×\(s.height) · \(fps)fps · \(mp)MP · \(liveMark) · rec\(canRecord(f) ? "✓" : "✗")"
                + (f.isHighestPhotoQualitySupported ? " · HQ" : "")
            if f == active { lines.append("▶ " + line); seen.insert(line); continue }
            if seen.insert(line).inserted { lines.append("  " + line) }
        }
        return lines
    }
}
