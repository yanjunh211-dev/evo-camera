import CoreGraphics

// 构图模块用到的数据类型。
// 坐标约定：都是 0–1 的归一化坐标，原点在左上角，竖屏方向，
// 相对于"基础取景"（按画幅比例裁好、还没被 AI 自动放大的画面）。

enum SubjectKind: String {
    case face, person, group, animal, object, tracked
}

struct Subject: Equatable {
    var rect: CGRect
    var kind: SubjectKind
    /// person / cat / dog / food / vehicle / plant / object / group / face / subject
    var label: String
    var score: CGFloat

    var cx: CGFloat { rect.midX }
    var cy: CGFloat { rect.midY }
    var w: CGFloat { rect.width }
    var h: CGFloat { rect.height }
    var area: CGFloat { w * h }

    func distance(to o: Subject) -> CGFloat { hypot(cx - o.cx, cy - o.cy) }
    func contains(_ p: CGPoint) -> Bool { rect.contains(p) }
}

struct Horizon: Equatable {
    /// 地平线在画面中间（x = 0.5）处的高度
    var y: CGFloat
    var slope: CGFloat
    /// 倾斜角度（度）
    var angle: CGFloat
}

/// 画面特征：从 48×64 的小图算出来（天空、地平线、植物、竖直线条、对称、亮度、视觉重心）
struct SceneFeatures {
    var width = 0
    var height = 0
    var r: [Float] = []
    var g: [Float] = []
    var b: [Float] = []
    var lum: [Float] = []
    var mean: CGFloat = 0.5
    var green: CGFloat = 0
    var edge: CGFloat = 0
    var sky: CGFloat = 0
    var horizon: Horizon?
    var vlines = 0
    var symmetry: CGFloat = 0
    var focus: CGFloat = 0
    var bx: CGFloat = 0.5
    var by: CGFloat = 0.5
    var p5: CGFloat = 0
    var p95: CGFloat = 1
}

enum SceneKey: String, CaseIterable {
    case portrait, group, pet, food, vehicle, street, people, architecture, landscape, plants, night, general
}

struct SceneInfo: Equatable {
    var key: SceneKey
    /// 画面元素（L10n key），比如 elSky / elPeople
    var elements: [String]
}

/// 一次 AI 识别的结果（识别线程 → 主线程）
struct DetectionResult {
    var candidates: [Subject]
    var features: SceneFeatures?
    /// 场景分类标签（Vision 的 VNClassifyImageRequest，已经过置信度筛选）
    var labels: Set<String>
    /// 点选后跟踪中的主体
    var tracked: Subject?
    var trackingLost = false
}

/// 一种摆放方式：主体在成片里的位置 (tx, ty)，主体占画面的比例 fill
struct Variant: Equatable {
    enum Dim { case h, w, max }
    enum Anchor { case subject, horizon }

    var name: String
    var tx: CGFloat
    var ty: CGFloat
    var fill: CGFloat
    var dim: Dim = .h
    var anchor: Anchor = .subject
    /// 给用户看的位置描述（L10n key）
    var desc: String = "vCenter"
}

/// 取景框：中心 (cx, cy)，大小 s（相对基础取景，s < 1 表示要放大）
struct FrameBox: Equatable {
    var cx: CGFloat
    var cy: CGFloat
    var s: CGFloat

    static let identity = FrameBox(cx: 0.5, cy: 0.5, s: 1)

    var rect: CGRect { CGRect(x: cx - s / 2, y: cy - s / 2, width: s, height: s) }

    /// 基础取景坐标 → 当前显示坐标（这个框占满屏幕时）
    func toDisplay(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x - (cx - s / 2)) / s, y: (p.y - (cy - s / 2)) / s)
    }
    func toDisplay(_ r: CGRect) -> CGRect {
        let o = toDisplay(r.origin)
        return CGRect(x: o.x, y: o.y, width: r.width / s, height: r.height / s)
    }
    /// 当前显示坐标 → 基础取景坐标
    func toBase(_ p: CGPoint) -> CGPoint {
        CGPoint(x: cx - s / 2 + p.x * s, y: cy - s / 2 + p.y * s)
    }

    /// 框不能超出画面（数码裁剪只能在画面里面裁）
    func clampedInside() -> FrameBox {
        let s = min(1, max(0.05, self.s))
        let cx = min(1 - s / 2, max(s / 2, self.cx))
        let cy = min(1 - s / 2, max(s / 2, self.cy))
        return FrameBox(cx: cx, cy: cy, s: s)
    }
}

struct ScorePart: Equatable {
    var key: String
    var value: CGFloat
    var weight: CGFloat
}

struct CompositionScore: Equatable {
    var total: Int
    var parts: [ScorePart]
}

@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(hi, max(lo, v)) }
