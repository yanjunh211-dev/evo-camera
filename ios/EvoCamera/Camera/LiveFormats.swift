import AVFoundation
import UIKit

/// 哪些镜头格式能拍实况。系统只说"实况只在某些格式下支持"，没有按格式查的接口，
/// 所以第一次启动、相机还没开始取景时把每个拍照格式都设一下试试（不影响画面），结果记住，以后不用再试。
enum LiveFormats {
    /// 格式的指纹（同一台手机、同一个系统版本里稳定）
    static func signature(_ f: AVCaptureDevice.Format) -> String {
        let s = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
        let fps = Int(f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0)
        let photo = f.supportedMaxPhotoDimensions.map { Int($0.width) * Int($0.height) }.max() ?? 0
        let sub = CMFormatDescriptionGetMediaSubType(f.formatDescription)
        return "\(s.width)x\(s.height)/\(fps)/\(sub)/\(photo)/\(f.isHighestPhotoQualitySupported ? 1 : 0)/\(f.isVideoHDRSupported ? 1 : 0)"
    }

    private static func key(_ d: AVCaptureDevice) -> String {
        "evo.liveFormats.\(UIDevice.current.systemVersion).\(d.uniqueID)"
    }

    /// 以前试过的结果（没试过是 nil）
    static func load(for d: AVCaptureDevice) -> Set<String>? {
        (UserDefaults.standard.array(forKey: key(d)) as? [String]).map(Set.init)
    }

    static func save(_ found: Set<String>, for d: AVCaptureDevice) {
        UserDefaults.standard.set(Array(found), forKey: key(d))
    }

    /// 逐个格式设一下，看拍照输出支不支持实况。只在会话还没开始运行时调用（设格式不会让画面停）
    static func probe(_ d: AVCaptureDevice, candidates: [AVCaptureDevice.Format], output: AVCapturePhotoOutput) -> Set<String> {
        var found = Set<String>()
        if output.isLivePhotoCaptureSupported { found.insert(signature(d.activeFormat)) }
        for f in candidates {
            guard (try? d.lockForConfiguration()) != nil else { continue }
            d.activeFormat = f
            d.unlockForConfiguration()
            if output.isLivePhotoCaptureSupported { found.insert(signature(f)) }
        }
        return found
    }
}
