import SwiftUI

/// AI 构图动效（画在取景画面上）：
/// 分析中 = 陶土橙光点流过画面；对准 = 圆环 + 准星；推荐 = 发光圆角框 + 点阵、框外压暗；主体 = 四角括号
struct CompositionOverlay: View {
    @ObservedObject var composition: CompositionController

    private static let particles: [(x: CGFloat, y: CGFloat, p: Double, r: CGFloat)] = (0..<140).map { _ in
        (CGFloat.random(in: 0...1), CGFloat.random(in: 0...1), Double.random(in: 0...6.28), CGFloat.random(in: 0.6...2.0))
    }

    var body: some View {
        // 最多 60 帧/秒就够顺滑（ProMotion 屏幕默认会跑 120 帧，白白多一倍开销）
        TimelineView(.animation(minimumInterval: 1.0 / 60)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let crop = composition.crop
                func pt(_ p: CGPoint) -> CGPoint { let d = crop.toDisplay(p); return CGPoint(x: d.x * size.width, y: d.y * size.height) }

                if let sub = composition.subject, composition.phase != .analyze {
                    drawBrackets(ctx, crop.toDisplay(sub.rect), size)
                }
                switch composition.phase {
                case .analyze:
                    drawParticles(ctx, size, t)
                case .aim:
                    if let f = composition.shownFrame { drawRing(ctx, pt(CGPoint(x: f.cx, y: f.cy)), size, t) }
                case .frame:
                    if let f = composition.shownFrame { drawGlowFrame(ctx, crop.toDisplay(f.rect), size, t, ok: false) }
                case .done:
                    if let f = composition.shownFrame {
                        let r = crop.toDisplay(f.rect)
                        // 已经自动放大到位：框几乎和画面重合，只描一圈绿色；没放大（关了自动取景）就显示目标框
                        if abs(r.width - 1) < 0.08 && abs(r.midX - 0.5) < 0.06 && abs(r.midY - 0.5) < 0.06 {
                            let rr = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
                            ctx.stroke(Path(roundedRect: rr, cornerRadius: 14), with: .color(AIColors.ok.opacity(0.8)), lineWidth: 2.5)
                        } else {
                            drawGlowFrame(ctx, r, size, t, ok: true)
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func drawParticles(_ ctx: GraphicsContext, _ size: CGSize, _ t: Double) {
        for q in Self.particles {
            let k = CGFloat((t / 4 + q.p).truncatingRemainder(dividingBy: 1))
            let x = (q.x + k * 0.35).truncatingRemainder(dividingBy: 1) * size.width
            let y = (q.y + k * 0.5).truncatingRemainder(dividingBy: 1) * size.height
            let a = 0.25 + 0.6 * abs(sin(t * 2.5 + q.p * 3))
            let r = q.r * 1.6
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(AIColors.glow.opacity(a)))
        }
    }

    private func drawRing(_ ctx: GraphicsContext, _ c: CGPoint, _ size: CGSize, _ t: Double) {
        var g = ctx
        g.addFilter(.shadow(color: AIColors.glow, radius: 6))
        let R = 20 * (1 + 0.06 * sin(t * 4.5))
        g.stroke(Path(ellipseIn: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2)), with: .color(AIColors.glow), lineWidth: 2.5)
        // 准星（屏幕中心）
        let s = CGPoint(x: size.width / 2, y: size.height / 2), a: CGFloat = 8
        var star = Path()
        let pts: [CGPoint] = [CGPoint(x: 0, y: -a), CGPoint(x: a * 0.28, y: -a * 0.28), CGPoint(x: a, y: 0), CGPoint(x: a * 0.28, y: a * 0.28),
                              CGPoint(x: 0, y: a), CGPoint(x: -a * 0.28, y: a * 0.28), CGPoint(x: -a, y: 0), CGPoint(x: -a * 0.28, y: -a * 0.28)]
        star.addLines(pts.map { CGPoint(x: s.x + $0.x, y: s.y + $0.y) })
        star.closeSubpath()
        g.fill(star, with: .color(.white))
    }

    private func drawGlowFrame(_ ctx: GraphicsContext, _ r: CGRect, _ size: CGSize, _ t: Double, ok: Bool) {
        let rect = CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height)
        let frame = Path(roundedRect: rect, cornerRadius: 16)
        // 框外压暗
        var dim = Path(CGRect(origin: .zero, size: size))
        dim.addPath(frame)
        ctx.fill(dim, with: .color(.black.opacity(0.35)), style: FillStyle(eoFill: true))
        // 框内点阵，一道光从上往下扫
        var inner = ctx
        inner.clip(to: frame)
        let sp: CGFloat = 13
        let ph = (t / 0.9).truncatingRemainder(dividingBy: 1)
        var y = rect.minY + sp / 2
        while y < rect.maxY {
            let a = 0.18 + 0.3 * max(0, sin(Double((y - rect.minY) / max(1, rect.height)) * 6.283 - ph * 6.283))
            var x = rect.minX + sp / 2
            var row = Path()
            while x < rect.maxX { row.addRect(CGRect(x: x - 1, y: y - 1, width: 2, height: 2)); x += sp }
            inner.fill(row, with: .color(AIColors.dots.opacity(a)))
            y += sp
        }
        var g = ctx
        g.addFilter(.shadow(color: ok ? AIColors.ok : AIColors.glow, radius: 8))
        g.stroke(frame, with: .color(ok ? AIColors.ok : AIColors.frame), lineWidth: 2.5)
    }

    private func drawBrackets(_ ctx: GraphicsContext, _ r: CGRect, _ size: CGSize) {
        let rect = CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height)
        let l = min(18, rect.width * 0.25, rect.height * 0.25)
        var p = Path()
        for (c, dx, dy) in [(CGPoint(x: rect.minX, y: rect.minY), 1.0, 1.0), (CGPoint(x: rect.maxX, y: rect.minY), -1.0, 1.0),
                            (CGPoint(x: rect.minX, y: rect.maxY), 1.0, -1.0), (CGPoint(x: rect.maxX, y: rect.maxY), -1.0, -1.0)] {
            p.move(to: CGPoint(x: c.x + l * dx, y: c.y)); p.addLine(to: c); p.addLine(to: CGPoint(x: c.x, y: c.y + l * dy))
        }
        ctx.stroke(p, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
    }
}

/// 顶部提示（构图到位变绿）
struct HintPill: View {
    let hint: CompositionController.Hint?
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        if let hint {
            let p = settings.palette
            Text(settings.tr(hint.key))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(hint.ok ? Color.white : p.fg)
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(hint.ok ? p.ok : p.surface.opacity(0.92), in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
                .animation(.easeOut(duration: 0.2), value: hint)
        }
    }
}

/// 构图按钮条：评分 + 场景、换一个构图、继续拉近、退出构图
struct PlanBar: View {
    @ObservedObject var composition: CompositionController
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        let tr = settings.tr
        HStack(spacing: 6) {
            if let s = composition.score, let scene = composition.scene {
                chip {
                    Text("\(s)").font(.system(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color(hex: 0xC96442))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Color(hex: 0xFAF9F5), in: Capsule())
                    Text(tr("sc_" + scene.key.rawValue))
                }
            }
            if composition.variantCount > 1 && composition.phase != .analyze {
                Button { composition.nextVariant() } label: {
                    chip {
                        Text("↻").foregroundStyle(AIColors.frame)
                        Text(tr(composition.variantDesc))
                        Text("\(composition.variantIndex + 1)/\(composition.variantCount)").opacity(0.7)
                    }
                }
            }
            if composition.phase == .done {
                if composition.canGoCloser {
                    Button { composition.closer() } label: { chip { Text("⊕").foregroundStyle(AIColors.frame); Text(tr("closerBtn")) } }
                }
                Button { composition.resetFraming() } label: { chip { Text("✕").foregroundStyle(AIColors.frame); Text(tr("exitBtn")) } }
            }
        }
        .padding(.horizontal, 12)
    }

    private func chip<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 6) { content() }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(Color(hex: 0x141412, opacity: 0.55), in: Capsule())
    }
}
