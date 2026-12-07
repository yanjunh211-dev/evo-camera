import SwiftUI

enum AppTheme: String { case light, dark }
enum AppLanguage: String { case en, zh }

/// 用户偏好：主题、语言、构图相关开关。都存在 UserDefaults 里，下次打开还在。
final class AppSettings: ObservableObject {
    private let defaults = UserDefaults.standard

    @Published var theme: AppTheme { didSet { defaults.set(theme.rawValue, forKey: Keys.theme) } }
    @Published var language: AppLanguage { didSet { defaults.set(language.rawValue, forKey: Keys.language) } }
    /// 三分线网格
    @Published var showGrid: Bool { didSet { defaults.set(showGrid, forKey: Keys.grid) } }
    /// 水平仪
    @Published var showLevel: Bool { didSet { defaults.set(showLevel, forKey: Keys.level) } }
    /// AI 自动取景：构图完成后自动放大、移到推荐位置
    @Published var aiAutoZoom: Bool { didSet { defaults.set(aiAutoZoom, forKey: Keys.autoZoom) } }
    /// 最高像素：拍照时后置改用单个物理镜头，拍这台手机的最高像素（换镜头会停一下）。默认关：用多摄虚拟镜头，换镜头、变焦完全不停
    @Published var maxResolution: Bool { didSet { defaults.set(maxResolution, forKey: Keys.maxRes) } }
    /// 实况照片（拍照时闪光灯左边的开关）。用户 2026-12-07 决定：不记住，每次重新打开 App 都是关的（切后台再回来保持原样）（开实况取景只有 30 帧）
    @Published var livePhoto = false
    /// 录像格式（比如 "2160p60"）。空 = 按手机自动选最好的
    @Published var videoFormat: String { didSet { defaults.set(videoFormat, forKey: Keys.videoFormat) } }

    private enum Keys {
        static let theme = "evo.theme", language = "evo.lang", grid = "evo.grid", level = "evo.level", autoZoom = "evo.autoZoom"
        static let maxRes = "evo.maxRes", videoFormat = "evo.videoFormat", live = "evo.livePhoto"
    }

    init() {
        // 默认浅色 + 英文（用户 2026-11-30 的决定），都可以在设置里切换
        theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .light
        language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .en
        showGrid = defaults.object(forKey: Keys.grid) as? Bool ?? true
        showLevel = defaults.object(forKey: Keys.level) as? Bool ?? true
        aiAutoZoom = defaults.object(forKey: Keys.autoZoom) as? Bool ?? true
        // 用户 2026-12-05 决定：默认顺滑（多摄虚拟镜头），48MP 在设置里自己开
        maxResolution = defaults.object(forKey: Keys.maxRes) as? Bool ?? false
        videoFormat = defaults.string(forKey: Keys.videoFormat) ?? ""
        // 默认改成 4K 120 时（2026-12-07）清掉以前选的一次，让大家都从新默认开始
        if !defaults.bool(forKey: "evo.videoDefault4K120") {
            defaults.set(true, forKey: "evo.videoDefault4K120")
            videoFormat = ""
            defaults.removeObject(forKey: Keys.videoFormat)
        }
        defaults.removeObject(forKey: Keys.live)
    }

    var tr: Tr { Tr(language) }
    var palette: Palette { theme == .dark ? .dark : .light }
}
