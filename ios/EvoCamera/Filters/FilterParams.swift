import Foundation

/// 一组调色参数（和网页版 PARAMS 一一对应，默认值 = 原片不加工）
struct FilterParams: Equatable, Codable {
    var exposure: Double = 0      // -2 … 2
    var contrast: Double = 1      // 0.5 … 1.6
    var saturation: Double = 1    // 0 … 2
    var temp: Double = 0          // -1 … 1  色温
    var tint: Double = 0          // -1 … 1  色调
    var fade: Double = 0          // 0 … 1   褪色
    var grain: Double = 0         // 0 … 1   颗粒
    var vignette: Double = 0      // 0 … 1   暗角
    var highlights: Double = 0    // -1 … 1
    var shadows: Double = 0       // -1 … 1
    var sharpness: Double = 0     // 0 … 1
    var clarity: Double = 0       // 0 … 1   通透（大半径局部反差，不加细碎颗粒）
    var strength: Double = 1      // 0 … 1   滤镜强度
    var look: Int = 0             // 滤镜底色编号（FilterLook.of），0 = 原片
    var tone: Double = 0          // -1 … 1  调色盘上下：影调（亮 / 暗）
    var color: Double = 0         // -1 … 1  调色盘左右：颜色（淡冷 / 浓暖）

    static let natural = FilterParams()

    var isNeutral: Bool { self == .natural }

    /// 调节面板里的滑块定义
    struct Slider: Identifiable {
        let key: WritableKeyPath<FilterParams, Double>
        let name: String   // L10n key
        let range: ClosedRange<Double>
        var id: String { name }
    }

    static let sliders: [Slider] = [
        Slider(key: \.exposure, name: "exposure", range: -2...2),
        Slider(key: \.contrast, name: "contrast", range: 0.5...1.6),
        Slider(key: \.saturation, name: "saturation", range: 0...2),
        Slider(key: \.temp, name: "temp", range: -1...1),
        Slider(key: \.tint, name: "tint", range: -1...1),
        Slider(key: \.highlights, name: "highlights", range: -1...1),
        Slider(key: \.shadows, name: "shadows", range: -1...1),
        Slider(key: \.sharpness, name: "sharpness", range: 0...1),
        Slider(key: \.fade, name: "fade", range: 0...1),
        Slider(key: \.grain, name: "grain", range: 0...1),
        Slider(key: \.vignette, name: "vignette", range: 0...1),
    ]
}

/// 滤镜预设。用户 2026-12-01 决定先只留"原片"，之后一个一个加：
/// 新滤镜在 all 里加一行，并在 L10n 里加 p1、p2… 的中英文名。
struct FilterPreset: Identifiable {
    let id: Int
    let params: FilterParams
    var nameKey: String { "p\(id)" }

    static let all: [FilterPreset] = [
        FilterPreset(id: 0, params: .natural), // 原片：相机画面原样输出，不加任何风格
        FilterPreset(id: 1, params: FilterParams(vignette: 0.3, look: 1)), // 洛杉矶（电影感青橙 + 轻暗角）
        FilterPreset(id: 2, params: FilterParams(grain: 0.45, vignette: 0.3, look: 2)), // 复古胶片（暖黄褪色 + 颗粒）
        FilterPreset(id: 3, params: FilterParams(vignette: 0.3, look: 3)), // 赛博朋克（亮青 + 蓝紫暗部）
        FilterPreset(id: 4, params: FilterParams(grain: 0.1, vignette: 0.2, look: 4)), // 曼哈顿（通透微暖）
        FilterPreset(id: 5, params: FilterParams(vignette: 0.45, clarity: 0.12, look: 5)), // 暗调（暗、冷灰、颜色收）
        FilterPreset(id: 6, params: FilterParams(vignette: 0.25, look: 6)), // 光影（压暗 + 暖色受光面提亮）
        FilterPreset(id: 7, params: FilterParams(look: 7)), // 秒速（动画感：明亮、青蓝天空、黄绿树）
    ]
}
