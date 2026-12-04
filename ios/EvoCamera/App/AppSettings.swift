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
    /// 照片像素档位（百万像素：12 / 24 / 48）。默认 48 = 这台手机能拍的最高档，不支持就自动降一档
    @Published var photoMP: Int { didSet { defaults.set(photoMP, forKey: Keys.photoMP) } }

    private enum Keys {
        static let theme = "evo.theme", language = "evo.lang", grid = "evo.grid", level = "evo.level", autoZoom = "evo.autoZoom", photoMP = "evo.photoMP"
    }

    init() {
        // 默认浅色 + 英文（用户 2026-11-30 的决定），都可以在设置里切换
        theme = AppTheme(rawValue: defaults.string(forKey: Keys.theme) ?? "") ?? .light
        language = AppLanguage(rawValue: defaults.string(forKey: Keys.language) ?? "") ?? .en
        showGrid = defaults.object(forKey: Keys.grid) as? Bool ?? true
        showLevel = defaults.object(forKey: Keys.level) as? Bool ?? true
        aiAutoZoom = defaults.object(forKey: Keys.autoZoom) as? Bool ?? true
        photoMP = defaults.object(forKey: Keys.photoMP) as? Int ?? PhotoTier.highest
    }

    var tr: Tr { Tr(language) }
    var palette: Palette { theme == .dark ? .dark : .light }
}
