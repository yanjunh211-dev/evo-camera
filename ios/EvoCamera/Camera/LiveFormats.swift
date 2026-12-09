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
        "evo.liveFormats3.\(UIDevice.current.systemVersion).\(d.uniqueID)"
    }

    private static func flagKey(_ name: String) -> String { "evo.\(name).\(UIDevice.current.systemVersion)" }

    /// 麦克风的声音数据输出接在会话里时实况拍不拍得了（nil = 没试过）
    static var audioOutputBlocksLive: Bool? {
        get { UserDefaults.standard.object(forKey: flagKey("audioBlocksLive")) as? Bool }
        set { UserDefaults.standard.set(newValue, forKey: flagKey("audioBlocksLive")) }
    }

    /// 格式都试不出实况时，"照片"预设能不能拍
    static var photoPresetWorks: Bool {
        get { UserDefaults.standard.bool(forKey: flagKey("photoPresetLive")) }
        set { UserDefaults.standard.set(newValue, forKey: flagKey("photoPresetLive")) }
    }

    /// 以前试过的结果（没试过是 nil）
    static func load(for d: AVCaptureDevice) -> Set<String>? {
        (UserDefaults.standard.array(forKey: key(d)) as? [String]).map(Set.init)
    }

    static func save(_ found: Set<String>, for d: AVCaptureDevice) {
        UserDefaults.standard.set(Array(found), forKey: key(d))
    }

    /// 逐个格式设一下，看拍照输出支不支持实况。只在会话还没开始运行时调用（设格式不会让画面停）
    /// 每个格式都放在一次 begin/commit 里设：会话还没跑时，不提交的话"支不支持实况"不会重新算（build 42 实测全是 ×，照片预设下同一个格式却能拍）
    static func probe(_ d: AVCaptureDevice, candidates: [AVCaptureDevice.Format], output: AVCapturePhotoOutput,
                      session: AVCaptureSession) -> Set<String> {
        var found = Set<String>()
        for f in candidates {
            session.beginConfiguration()
            if (try? d.lockForConfiguration()) != nil {
                d.activeFormat = f
                d.unlockForConfiguration()
            }
            session.commitConfiguration()
            if d.activeFormat == f, output.isLivePhotoCaptureSupported { found.insert(signature(f)) }
        }
        return found
    }
}
