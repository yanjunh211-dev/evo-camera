import Combine
import QuartzCore
import SwiftUI

/// AI 构图的"大脑"（主线程）：选主体 → 判断场景 → 出构图方案 → 引导 / 自动放大。
/// 流程（aiPhase）：分析（稳住手机 1.6 秒）→ 对准圆环（偏太多时）→ 发光推荐框 1 秒 → 自动拉近 → 完成。
final class CompositionController: ObservableObject {
    enum Phase { case analyze, aim, frame, done }

    struct Hint: Equatable {
        var key: String
        var ok = false
    }

    // MARK: 给界面用的状态
    // 只有 enabled 用 @Published。其余状态每秒变几十次（识别 + 30 帧动画），如果每次都通知界面，
    // 整个取景区都会跟着重画，导致卡顿掉帧。所以：
    // - 推荐框 / 放大框 / 主体框这些动画状态不发通知，构图动效层自己按帧读取；
    // - 按钮和提示用到的状态，在每次处理完后比较一次，真的变了才通知界面（publishIfChanged）。
    @Published private(set) var enabled = false
    private(set) var phase: Phase = .analyze
    private(set) var subject: Subject?
    private(set) var scene: SceneInfo?
    private(set) var score: Int?
    /// 推荐取景框（基础取景坐标，已平滑）
    private(set) var shownFrame: FrameBox?
    /// 当前 AI 数码放大的取景框（基础取景坐标）
    private(set) var crop: FrameBox = .identity
    private(set) var hint: Hint?
    private(set) var variantDesc = ""
    private(set) var variantCount = 0
    private(set) var variantIndex = 0
    private(set) var canGoCloser = false

    /// 按钮和提示条用到的状态，用来判断要不要通知界面
    private struct UISnapshot: Equatable {
        var phase: Phase, scene: SceneKey?, score: Int?, hint: Hint?
        var variantDesc: String, variantCount: Int, variantIndex: Int, canGoCloser: Bool
    }
    private var lastSnapshot: UISnapshot?

    private func publishIfChanged() {
        let snap = UISnapshot(phase: phase, scene: scene?.key, score: score, hint: hint, variantDesc: variantDesc,
                              variantCount: variantCount, variantIndex: variantIndex, canGoCloser: canGoCloser)
        if snap != lastSnapshot { lastSnapshot = snap; objectWillChange.send() }
    }

    // MARK: 外部设置
    var autoZoom = true
    var autoShoot = false
    var tilt: CGFloat?
    /// AI 放大框变化时通知渲染管线（主线程）
    var onCropChange: ((FrameBox) -> Void)?
    /// 构图到位自动拍
    var onAutoShoot: (() -> Void)?
    /// 点选空白处时开始跟踪（基础取景坐标）
    var onStartTracking: ((CGRect) -> Void)?
    var onStopTracking: (() -> Void)?

    // MARK: 内部状态
    private struct Plan {
        var sceneKey: SceneKey
        var variants: [Variant]
        var index = 0
        var step = 0
        var anchor: CGPoint?
        var framed = false
        var shot = false
    }
    private enum Lock {
        case none
        case detection(Subject, lost: Int)
        case tracking(Subject)
    }

    private var features: SceneFeatures?
    private var candidates: [Subject] = []
    private var labels: Set<String> = []
    private var lock: Lock = .none
    private var pending: Subject?
    private var pendingN = 0
    private var stableN = 0
    private var sceneCand: SceneKey?
    private var sceneCandN = 0
    private var plan: Plan?
    private var goal: FrameBox?
    private var planLostAt: CFTimeInterval = 0
    private var phaseAt: CFTimeInterval = 0
    private var doneAt: CFTimeInterval = 0
    private var noSubjectSince: CFTimeInterval?
    private var cropGoal: FrameBox = .identity
    private var smoothedScore: CGFloat?
    private var timer: Timer?

    // MARK: 开关

    func setEnabled(_ on: Bool) {
        guard on != enabled else { return }
        enabled = on
        if on {
            reset()
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        } else {
            timer?.invalidate(); timer = nil
            reset()
            crop = .identity; cropGoal = .identity
            onCropChange?(crop)
        }
        publishIfChanged()
    }

    private func reset() {
        lock = .none; onStopTracking?()
        subject = nil; plan = nil; goal = nil; shownFrame = nil; scene = nil; score = nil
        hint = nil; smoothedScore = nil; pending = nil; stableN = 0
        variantCount = 0; variantIndex = 0; variantDesc = ""; canGoCloser = false
        cropGoal = .identity
        setPhase(.analyze)
    }

    private func setPhase(_ p: Phase, at t: CFTimeInterval = CACurrentMediaTime()) {
        phase = p; phaseAt = t
        if p == .done { doneAt = t }
    }

    // MARK: 识别结果进来（约 10 次/秒）

    func ingest(_ r: DetectionResult) {
        guard enabled else { return }
        candidates = r.candidates
        labels = r.labels
        if let f = r.features { features = f }
        if case .tracking = lock {
            if let t = r.tracked { lock = .tracking(t) } else if r.trackingLost { lock = .none }
        }
        subject = chooseSubject()
        updateScene()
        updatePlan()
        publishIfChanged()
    }

    private func weight(_ c: Subject) -> CGFloat {
        let dx = c.cx - 0.5, dy = c.cy - 0.5
        let kindW: CGFloat
        switch c.kind {
        case .group: kindW = 6
        case .face: kindW = c.area > 0.003 ? 3 : 1.2
        case .person: kindW = 1.6
        case .animal: kindW = 2
        default: kindW = 1
        }
        return kindW * c.score * c.area.squareRoot() * (1 - 0.7 * (dx * dx + dy * dy))
    }

    /// 选主体：带防抖（当前主体加分，换主体要连续胜出 4 次），稳定一会儿后自动咬住
    private func chooseSubject() -> Subject? {
        switch lock {
        case .tracking(let t):
            // 跟踪中如果又识别到了同一个东西，切回识别框（更准）
            if let back = candidates.first(where: { $0.distance(to: t) < 0.12 }) {
                lock = .detection(back, lost: 0); onStopTracking?(); return back
            }
            return t
        case .detection(let l, let lost):
            var best: Subject?
            var bd: CGFloat = 0.25
            for c in candidates {
                let d = c.distance(to: l) * (c.label == l.label ? 1 : 1.4)
                if d < bd { bd = d; best = c }
            }
            if let best { lock = .detection(best, lost: 0); return best }
            if lost + 1 > 6 {
                // 识别框丢了：改用画面跟踪
                lock = .tracking(l); onStartTracking?(l.rect); return l
            }
            lock = .detection(l, lost: lost + 1)
            return l
        case .none:
            break
        }
        guard !candidates.isEmpty else { return nil }
        var best: Subject?
        var bw: CGFloat = 0
        var cur: Subject?
        for c in candidates {
            let same = subject.map { $0.label == c.label && c.distance(to: $0) < 0.15 } ?? false
            if same, let s = subject, cur == nil || c.distance(to: s) < cur!.distance(to: s) { cur = c }
            let w = weight(c) * (same ? 1.8 : 1)
            if w > bw { bw = w; best = c }
        }
        guard let best else { return nil }
        var res: Subject
        if subject == nil || best == cur { pending = nil; res = best }
        else {
            if let p = pending, p.distance(to: best) < 0.15 { pendingN += 1 } else { pending = best; pendingN = 1 }
            if pendingN >= 4 || cur == nil { pending = nil; res = best } else { res = cur! }
        }
        if let s = subject, res.distance(to: s) < 0.12 { stableN += 1 } else { stableN = 0 }
        if stableN >= 6 { lock = .detection(res, lost: 0); stableN = 0 }
        return res
    }

    private func updateScene() {
        guard let f = features else { return }
        let c = SceneAnalyzer.classify(features: f, candidates: candidates, labels: labels)
        guard let s = scene else { scene = c; return }
        if c.key == s.key { scene?.elements = c.elements; sceneCandN = 0; return }
        // 构图完成后场景先锁住，拉近后画面变了也不重来；其他时候要连续 3 次一致才换
        if plan != nil && (phase == .frame || phase == .done) { return }
        if c.key == sceneCand { sceneCandN += 1 } else { sceneCand = c.key; sceneCandN = 1 }
        if sceneCandN >= 3 { scene = c; sceneCandN = 0; plan = nil; goal = nil }
    }

    private func context() -> CompositionPlanner.Context? {
        guard let f = features, let s = scene else { return nil }
        return CompositionPlanner.Context(features: f, scene: s.key, tilt: tilt)
    }

    private func updatePlan() {
        let now = CACurrentMediaTime()
        guard let ctx = context() else { return }
        let sub = subject
        if sub == nil && ctx.features.horizon == nil {
            if noSubjectSince == nil { noSubjectSince = now }
            if plan != nil && now - planLostAt > 2 {
                plan = nil; goal = nil; shownFrame = nil; cropGoal = .identity; setPhase(.analyze, at: now)
            }
        } else {
            noSubjectSince = nil
            planLostAt = now
            // 方案生成后保持住：同一个主体（位置连续）、同一个场景就不重做
            let same: Bool = {
                guard let p = plan, p.sceneKey == ctx.scene else { return false }
                if let s = sub, let a = p.anchor { return hypot(a.x - s.cx, a.y - s.cy) < 0.3 }
                return sub == nil && p.anchor == nil
            }()
            if !same {
                let vs = CompositionPlanner.variants(subject: sub, context: ctx)
                if !vs.isEmpty {
                    plan = Plan(sceneKey: ctx.scene, variants: vs, anchor: sub.map { CGPoint(x: $0.cx, y: $0.cy) })
                    goal = nil
                    if phase == .done { setPhase(.analyze, at: now) }
                } else { plan = nil }
            }
            if var p = plan {
                if let s = sub { p.anchor = CGPoint(x: s.cx, y: s.cy) }
                plan = p
                let v = p.variants[min(p.index, p.variants.count - 1)]
                if let fu = CompositionPlanner.frame(for: v, subject: sub, features: ctx.features) {
                    // 目标框：小幅变化直接忽略（死区），大小变化更迟钝
                    if var g = goal {
                        if abs(fu.cx - g.cx) > 0.012 { g.cx += (fu.cx - g.cx) * 0.5 }
                        if abs(fu.cy - g.cy) > 0.012 { g.cy += (fu.cy - g.cy) * 0.5 }
                        if abs(fu.s - g.s) / g.s > 0.06 { g.s += (fu.s - g.s) * 0.35 }
                        goal = g
                    } else { goal = fu }
                    if shownFrame == nil { shownFrame = goal }
                    advancePhase(now: now)
                }
                variantDesc = v.desc
                variantCount = p.variants.count
                variantIndex = p.index
                canGoCloser = sub != nil && p.step < 3
            }
        }
        // 实时评分（相对当前看到的画面），平滑一下数字不乱跳
        let pts = plan.map { $0.variants.map { CGPoint(x: $0.tx, y: $0.ty) } } ?? ([CGPoint(x: 0.5, y: 0.5)] + CompositionPlanner.thirds)
        let v = plan.map { $0.variants[min($0.index, $0.variants.count - 1)] }
        let sc = CompositionPlanner.score(frame: crop, subject: sub, variant: v, points: pts, context: ctx)
        smoothedScore = smoothedScore.map { $0 + (CGFloat(sc.total) - $0) * 0.35 } ?? CGFloat(sc.total)
        score = smoothedScore.map { Int($0.rounded()) }
        updateHint(now: now)
    }

    private func advancePhase(now: CFTimeInterval) {
        guard let g = goal, var p = plan else { return }
        let d = crop.toDisplay(CGPoint(x: g.cx, y: g.cy))
        let off = hypot(d.x - 0.5, d.y - 0.5)
        switch phase {
        case .analyze where now - phaseAt > 1.6:
            setPhase(off > 0.2 && g.s / crop.s > 0.95 ? .aim : .frame, at: now)
        case .aim where off < 0.12:
            setPhase(.frame, at: now); Haptics.tap()
        case .frame where now - phaseAt > 1.0:
            if autoZoom, let sf = shownFrame, abs(sf.cx - g.cx) < 0.05, abs(sf.cy - g.cy) < 0.05 {
                p.framed = true; plan = p
                cropGoal = FrameBox(cx: g.cx, cy: g.cy, s: max(0.34, g.s)).clampedInside()
                setPhase(.done, at: now); Haptics.success()
            } else if !autoZoom {
                setPhase(.done, at: now)
            }
        case .done:
            // 完成后框继续跟着主体走（像稳定器），主体动了画面跟着微调
            if autoZoom && p.framed {
                let target = FrameBox(cx: g.cx, cy: g.cy, s: max(0.34, g.s)).clampedInside()
                if abs(target.cx - cropGoal.cx) > 0.02 || abs(target.cy - cropGoal.cy) > 0.02 || abs(target.s - cropGoal.s) / cropGoal.s > 0.08 {
                    cropGoal = target
                }
            }
            if autoShoot && !p.shot && now - doneAt > 1.0 && (score ?? 0) >= 70 {
                p.shot = true; plan = p; onAutoShoot?()
            }
        default:
            break
        }
    }

    private func updateHint(now: CFTimeInterval) {
        guard plan != nil, let g = goal else {
            if subject == nil, let t = noSubjectSince, now - t > 3 { hint = Hint(key: "noSubject") }
            else { hint = Hint(key: phase == .analyze ? "analyzing" : "searching") }
            return
        }
        switch phase {
        case .analyze: hint = Hint(key: "analyzing")
        case .aim: hint = Hint(key: "aimRing")
        case .frame: hint = Hint(key: autoZoom ? "framing" : "alignFrame")
        case .done:
            if g.s > 1.05 { hint = Hint(key: "backoff") }
            else if let t = tilt, abs(t) > 3 { hint = Hint(key: "holdLevel") }
            else { hint = Hint(key: "aiDoneHint", ok: true) }
        }
    }

    // MARK: 动画（30 次/秒）：推荐框和放大框平滑移动

    private func tick() {
        if let g = goal {
            var f = shownFrame ?? g
            let k: CGFloat = 0.18
            f.cx += (g.cx - f.cx) * k; f.cy += (g.cy - f.cy) * k; f.s += (g.s - f.s) * k
            if f != shownFrame { shownFrame = f }
        } else if shownFrame != nil { shownFrame = nil }
        let c = crop, t = cropGoal
        if abs(c.cx - t.cx) > 0.0005 || abs(c.cy - t.cy) > 0.0005 || abs(c.s - t.s) > 0.0005 {
            let k: CGFloat = 0.12
            crop = FrameBox(cx: c.cx + (t.cx - c.cx) * k, cy: c.cy + (t.cy - c.cy) * k, s: c.s + (t.s - c.s) * k)
            onCropChange?(crop)
        }
    }

    // MARK: 用户操作

    /// 点取景画面（显示坐标 0–1）：点到识别框就锁定它，点空白处就从那里开始跟踪；再点一次已锁定的主体取消
    func tap(at displayPoint: CGPoint) {
        guard enabled else { return }
        let p = crop.toBase(displayPoint)
        if case .detection(let l, _) = lock, l.contains(p) { unlock(); return }
        if case .tracking(let t) = lock, t.contains(p) { unlock(); return }
        let hit = candidates.filter { $0.contains(p) }.min { $0.area < $1.area }
        if let hit {
            lock = .detection(hit, lost: 0); onStopTracking?(); subject = hit
        } else {
            let r = growRegion(at: p) ?? CGRect(x: p.x - 0.11, y: p.y - 0.08, width: 0.22, height: 0.16)
            let s = Subject(rect: r, kind: .tracked, label: "subject", score: 1)
            lock = .tracking(s); subject = s
            onStartTracking?(r)
        }
        plan = nil; goal = nil
        setPhase(.analyze, at: CACurrentMediaTime() - 1.0)
        Haptics.tap()
        publishIfChanged()
    }

    private func unlock() {
        lock = .none; onStopTracking?(); subject = nil; plan = nil; goal = nil
        Haptics.tap()
        publishIfChanged()
    }

    /// 换一个构图
    func nextVariant() {
        guard var p = plan, p.variants.count > 1 else { return }
        p.index = (p.index + 1) % p.variants.count
        p.framed = false; p.shot = false
        plan = p; goal = nil
        setPhase(.frame, at: CACurrentMediaTime() - 0.4)
        Haptics.tap()
        publishIfChanged()
    }

    /// 继续拉近：同样的构图思路，主体再大一档
    func closer() {
        guard var p = plan, p.step < 3, let ctx = context(), let sub = subject else { return }
        p.step += 1
        let vs = CompositionPlanner.variants(subject: sub, context: ctx, step: p.step)
        guard !vs.isEmpty else { return }
        p.variants = vs; p.index = 0; p.framed = false; p.shot = false
        plan = p; goal = nil
        setPhase(.frame, at: CACurrentMediaTime() - 0.6)
        Haptics.tap()
        publishIfChanged()
    }

    /// 退出构图：恢复原始画面
    func resetFraming() {
        cropGoal = .identity
        if var p = plan { p.framed = false; plan = p }
        publishIfChanged()
    }

    /// 点选主体：从点的位置往外找颜色相近的连通区域，估计这个东西有多大
    private func growRegion(at p: CGPoint) -> CGRect? {
        guard let f = features, f.width > 0 else { return nil }
        let W = f.width, H = f.height
        let sx = min(W - 1, max(0, Int(p.x * CGFloat(W)))), sy = min(H - 1, max(0, Int(p.y * CGFloat(H))))
        let s0 = sy * W + sx
        var m: [Float] = [f.r[s0], f.g[s0], f.b[s0]]
        var n: Float = 1
        var seen = [Bool](repeating: false, count: W * H)
        var queue = [s0]; seen[s0] = true
        var x0 = W, x1 = 0, y0 = H, y1 = 0
        while let i = queue.popLast() {
            let xx = i % W, yy = i / W
            x0 = min(x0, xx); x1 = max(x1, xx); y0 = min(y0, yy); y1 = max(y1, yy)
            for j in [xx > 0 ? i - 1 : -1, xx < W - 1 ? i + 1 : -1, yy > 0 ? i - W : -1, yy < H - 1 ? i + W : -1] {
                guard j >= 0, !seen[j] else { continue }
                let dr = f.r[j] - m[0], dg = f.g[j] - m[1], db = f.b[j] - m[2]
                if (dr * dr + dg * dg + db * db).squareRoot() < 0.14 {
                    seen[j] = true; queue.append(j); n += 1
                    m[0] += dr / n; m[1] += dg / n; m[2] += db / n
                    if n > Float(W * H) * 0.35 { return nil }
                }
            }
        }
        let w = CGFloat(x1 - x0 + 1) / CGFloat(W), h = CGFloat(y1 - y0 + 1) / CGFloat(H)
        if n < 6 || w * h > 0.5 { return nil }
        let cx = CGFloat(x0 + x1 + 1) / 2 / CGFloat(W), cy = CGFloat(y0 + y1 + 1) / 2 / CGFloat(H)
        let ww = max(0.08, w), hh = max(0.08, h)
        return CGRect(x: cx - ww / 2, y: cy - hh / 2, width: ww, height: hh)
    }
}
