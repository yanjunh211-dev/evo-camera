import CoreGraphics

/// ② 构图分析 + ③ 审美评分。纯计算，没有状态，方便以后单独测试。
/// 从网页版 app.js 的 variantsFor / autoVariants / frameU / scoreU 移植。
///
/// 原则：只有合影、静物、很大的主体、对称的建筑才居中；其他主体放三分线 / 黄金分割点，
/// 并顺着主体原来的一侧（少挪手机），主体在正中时放到背景"重"的另一侧，空的一侧留白。
enum CompositionPlanner {

    struct Context {
        var features: SceneFeatures
        var scene: SceneKey
        /// 手机倾斜角度（度），来自陀螺仪；没有就用地平线角度
        var tilt: CGFloat?
    }

    static let thirds: [CGPoint] = [CGPoint(x: 1.0 / 3, y: 1.0 / 3), CGPoint(x: 2.0 / 3, y: 1.0 / 3),
                                    CGPoint(x: 1.0 / 3, y: 2.0 / 3), CGPoint(x: 2.0 / 3, y: 2.0 / 3)]

    /// 按场景列出合适的摆放方式（最多 3 种，第一种是 AI 最推荐的）
    static func variants(subject: Subject?, context c: Context, step: Int = 0) -> [Variant] {
        guard let sub = subject else {
            // 没有主体但有地平线：地平线放上 / 下三分
            guard c.features.horizon != nil else { return [] }
            let low = Variant(name: "vHzLow", tx: 0.5, ty: 2.0 / 3, fill: 0, anchor: .horizon, desc: "vHzLow")
            let high = Variant(name: "vHzHigh", tx: 0.5, ty: 1.0 / 3, fill: 0, anchor: .horizon, desc: "vHzHigh")
            return c.features.sky > 0.4 ? [low, high] : [high, low]
        }
        return autoVariants(sub: sub, context: c, step: step)
    }

    static func autoVariants(sub: Subject, context c: Context, step: Int) -> [Variant] {
        let f = c.features
        let face = sub.kind == .face, group = sub.kind == .group
        let person = !face && !group && (sub.kind == .person || sub.label == "person")
        let food = sub.label == "food"
        let big = max(sub.w, sub.h) > 0.5
        let centerOK = group || food || big || (c.scene == .architecture && f.symmetry > 0.6) || sub.h / max(0.01, sub.w) > 2.2

        var TX: [CGFloat], TY: [CGFloat], FILL: [CGFloat]
        var dim: Variant.Dim
        var pref: CGFloat
        let golden: CGFloat = 0.382, golden2: CGFloat = 0.618
        if face {
            TX = [1.0 / 3, golden, 0.5, golden2, 2.0 / 3]; TY = [0.3, 0.34, 0.38]; FILL = [0.14, 0.2, 0.28, 0.36]; dim = .h; pref = 0.2
        } else if group {
            TX = [0.5, 0.45, 0.55]; TY = [0.4, 0.45, 0.5]; FILL = [0.5, 0.6, 0.7]; dim = .w; pref = 0.62
        } else if person {
            TX = [1.0 / 3, golden, 0.5, golden2, 2.0 / 3]; TY = [0.5, 0.55, 0.6]; FILL = [0.4, 0.55, 0.7]; dim = .h; pref = 0.55
        } else {
            TX = [1.0 / 3, golden, 0.5, golden2, 2.0 / 3]; TY = [0.38, 0.5, 0.56, golden2, 0.667]; FILL = [0.35, 0.45, 0.55, 0.65]
            dim = sub.w > sub.h * 1.2 ? .w : .max; pref = 0.5
        }
        // "继续拉近"每一档主体再大 25%
        let k = pow(1.25, CGFloat(step))
        pref = min(0.92, pref * k)
        FILL = FILL.map { min(0.92, $0 * k) }

        let side: CGFloat = abs(sub.cx - 0.5) > 0.06 ? (sub.cx < 0.5 ? -1 : 1) : (f.bx > 0.5 ? -1 : 1)
        var pts: [CGPoint] = thirds + [CGPoint(x: golden, y: golden), CGPoint(x: golden2, y: golden),
                                       CGPoint(x: golden, y: golden2), CGPoint(x: golden2, y: golden2)]
        if centerOK { pts += [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.5, y: 0.42), CGPoint(x: 0.5, y: golden2)] }
        if face { pts += [CGPoint(x: 1.0 / 3, y: 0.34), CGPoint(x: 2.0 / 3, y: 0.34), CGPoint(x: golden, y: 0.34), CGPoint(x: golden2, y: 0.34)] }
        // 主体在地平线下面（站在地上的前景）：天际线放上三分
        let below: Bool = { if let hz = f.horizon { return sub.cy - sub.h / 2 > hz.y - 0.05 }; return false }()
        let prefVariant = Variant(name: "", tx: 0.5, ty: 0.5, fill: pref, dim: dim)

        var all: [(Variant, CGFloat)] = []
        for tx in TX {
            for ty in TY {
                for fill in FILL {
                    var v = Variant(name: "vAuto", tx: tx, ty: ty, fill: fill, dim: dim)
                    guard let fr = frame(for: v, subject: sub, features: f) else { continue }
                    var r = CGFloat(score(frame: fr, subject: sub, variant: prefVariant, points: pts, context: c, balance: false).total)
                    if below, let hz = f.horizon {
                        let hy = (hz.y - fr.cy) / fr.s + 0.5
                        r += 10 * exp(-pow((hy - 0.33) / 0.08, 2))
                    }
                    let sx: CGFloat = abs(tx - 0.5) < 0.001 ? 0 : (tx < 0.5 ? -1 : 1)
                    if sx == 0 { r -= centerOK ? 0 : 14 } else { r += sx == side ? 6 : 0 }
                    r -= fr.s > 1 ? 30 * (fr.s - 1) : 4 * abs(log(fr.s))
                    r -= 12 * max(0, hypot(fr.cx - 0.5, fr.cy - 0.5) - 0.2)
                    v.desc = tx < 0.45 ? (ty < 0.45 ? "vLeftTop" : ty > 0.55 ? "vLeftBottom" : "vThirdL")
                        : tx > 0.55 ? (ty < 0.45 ? "vRightTop" : ty > 0.55 ? "vRightBottom" : "vThirdR") : "vCenter"
                    all.append((v, r))
                }
            }
        }
        all.sort { $0.1 > $1.1 }
        var out: [Variant] = []
        var used = Set<String>()
        for (v, _) in all where !used.contains(v.desc) {
            used.insert(v.desc); out.append(v)
            if out.count >= 3 { break }
        }
        return out
    }

    /// 某个摆放方式对应的取景框（s 是框相对当前画面的大小）
    static func frame(for v: Variant, subject: Subject?, features f: SceneFeatures) -> FrameBox? {
        if v.anchor == .horizon {
            guard let hz = f.horizon else { return nil }
            return FrameBox(cx: 0.5, cy: 0.5 + clamp(hz.y - v.ty, -0.22, 0.22), s: 1)
        }
        guard let sub = subject else { return nil }
        let size = v.dim == .w ? sub.w : v.dim == .max ? max(sub.w, sub.h) : sub.h
        let s = v.fill > 0 ? clamp(size / v.fill, 0.3, 1.6) : 1
        return FrameBox(cx: sub.cx - (v.tx - 0.5) * s, cy: sub.cy - (v.ty - 0.5) * s, s: s)
    }

    /// 审美评分：主体位置、大小、完整度、地平线、水平、平衡感，按场景加权，35–100
    static func score(frame fr: FrameBox, subject sub: Subject?, variant v: Variant?, points pts: [CGPoint],
                      context c: Context, balance: Bool = true) -> CompositionScore {
        let f = c.features
        var P: [ScorePart] = []
        func map(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x - fr.cx) / fr.s + 0.5, y: (y - fr.cy) / fr.s + 0.5) }
        if let sub {
            let p = map(sub.cx, sub.cy - (sub.kind == .face ? sub.h * 0.1 : 0)) // 人脸按眼睛位置算
            var d: CGFloat = 9
            for q in pts { d = min(d, hypot(p.x - q.x, p.y - q.y)) }
            P.append(ScorePart(key: "place", value: exp(-pow(d / 0.08, 2)), weight: 0.35))
            if let v, v.fill > 0 {
                let size = v.dim == .w ? sub.w : v.dim == .max ? max(sub.w, sub.h) : sub.h
                P.append(ScorePart(key: "size", value: exp(-pow(log(size / fr.s / v.fill) / 0.4, 2)), weight: 0.2))
            }
            let a = map(sub.rect.minX, sub.rect.minY), b = map(sub.rect.maxX, sub.rect.maxY), m: CGFloat = 0.02
            let cut = max(0, m - a.x) + max(0, b.x - 1 + m) + max(0, m - a.y) + max(0, b.y - 1 + m)
            P.append(ScorePart(key: "edge", value: max(0, 1 - (cut / max(0.05, min(b.x - a.x, b.y - a.y))) * 1.5), weight: 0.15))
        }
        if let hz = f.horizon {
            let hy = map(0.5, hz.y).y
            let d = min(abs(hy - 1.0 / 3), abs(hy - 2.0 / 3))
            P.append(ScorePart(key: "horizon", value: exp(-pow(d / 0.06, 2)), weight: sub != nil ? 0.12 : 0.35))
        }
        if let ang = c.tilt ?? f.horizon?.angle {
            let important = f.horizon != nil || c.scene == .architecture || c.scene == .landscape
            P.append(ScorePart(key: "level", value: exp(-pow(ang / 2.5, 2)), weight: important ? 0.25 : 0.1))
        }
        if sub == nil && c.scene == .architecture { P.append(ScorePart(key: "symmetry", value: f.symmetry, weight: 0.25)) }
        else if sub == nil && f.horizon == nil { P.append(ScorePart(key: "focus", value: f.focus, weight: 0.3)) }
        if balance {
            let bx = map(f.bx, f.by).x
            P.append(ScorePart(key: "balance", value: max(0, 1 - abs(bx - 0.5) * 2.5), weight: 0.1))
        }
        var sw: CGFloat = 0, sv: CGFloat = 0
        for p in P { sw += p.weight; sv += p.value * p.weight }
        return CompositionScore(total: Int((35 + 65 * (sw > 0 ? sv / sw : 0.5)).rounded()), parts: P)
    }
}
