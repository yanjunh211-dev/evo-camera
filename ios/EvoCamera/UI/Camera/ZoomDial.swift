import SwiftUI

/// 变焦转盘的形状：一个大圆的上沿，圆刚好经过取景框底边的两个角。
/// 刻度按倍数的对数排（每翻一倍转同样的角度），手指横着拖的距离和刻度在弧上走的距离一样。
struct DialGeometry {
    let width: CGFloat

    static let degreesPerDoubling: Double = 22
    /// 圆弧最高点离转盘顶部（留给描边）
    static let top: CGFloat = 1

    /// 圆弧最高点到取景框底边的高度
    var sag: CGFloat { width * 0.335 }
    var radius: CGFloat { (sag * sag + width * width / 4) / (2 * sag) }
    var height: CGFloat { sag + Self.top }
    /// 圆弧在取景框里露出来的半角（度）
    var halfAngle: Double { asin(Double(width / 2 / radius)) * 180 / .pi }
    /// 手指拖多少点 = 倍数翻一倍
    var pointsPerDoubling: CGFloat { radius * CGFloat(Self.degreesPerDoubling * .pi / 180) }
}

/// 倍数 ↔ 等效焦距（毫米）。镜头档位取好看的整数（.5× ≈ 13、4.2× ≈ 100），
/// 档位之间按对数平滑过渡，所以转盘上的数字和中间显示的焦距永远对得上。
struct FocalScale {
    private struct Anchor { let zoom: Double; let mm: Double }
    private let anchors: [Anchor]

    /// 苹果标的那些焦距，算出来的数离它们不远就用它们
    private static let nice: [Double] = [13, 24, 26, 28, 35, 48, 52, 65, 77, 100, 120, 200, 240]

    init(stops: [CGFloat], focalAt1x: CGFloat) {
        let f = Double(focalAt1x)
        anchors = stops.map { s in
            let raw = Double(s) * f
            let n = Self.nice.min { abs($0 - raw) < abs($1 - raw) } ?? raw
            return Anchor(zoom: Double(s), mm: abs(n - raw) / raw < 0.09 ? n : raw.rounded())
        }
    }

    func mm(_ zoom: CGFloat) -> Double {
        map(Double(zoom), from: \.zoom, to: \.mm)
    }

    func zoom(_ mm: Double) -> CGFloat {
        CGFloat(map(mm, from: \.mm, to: \.zoom))
    }

    private func map(_ v: Double, from: KeyPath<Anchor, Double>, to: KeyPath<Anchor, Double>) -> Double {
        guard let first = anchors.first, let last = anchors.last else { return v }
        if v <= first[keyPath: from] { return v * first[keyPath: to] / first[keyPath: from] }
        if v >= last[keyPath: from] { return v * last[keyPath: to] / last[keyPath: from] }
        guard let i = anchors.lastIndex(where: { $0[keyPath: from] <= v }), i + 1 < anchors.count else { return v }
        let a = anchors[i], b = anchors[i + 1]
        let t = log(v / a[keyPath: from]) / log(b[keyPath: from] / a[keyPath: from])
        return a[keyPath: to] * pow(b[keyPath: to] / a[keyPath: to], t)
    }
}

/// 半圆变焦转盘：暗色底 + 细描边，沿弧的毫米刻度（越往长焦越密），
/// 镜头档位和常用焦距是长刻度 + 沿弧的数字，正中间小三角指着当前焦距。
struct ZoomDial: View {
    let zoom: CGFloat
    let minZoom: CGFloat
    let maxZoom: CGFloat
    let stops: [CGFloat]
    let focalAt1x: CGFloat
    let geometry: DialGeometry
    let accent: Color

    /// 档位之外也标出来的常用焦距（离别的数字太近就不标）
    private static let classic: [Double] = [28, 35, 200, 400, 600]
    /// 两个数字之间至少隔多少度
    private static let labelGap: Double = 7

    var body: some View {
        let g = geometry
        let scale = FocalScale(stops: stops, focalAt1x: focalAt1x)
        Canvas { ctx, size in
            let r = g.radius
            let center = CGPoint(x: size.width / 2, y: DialGeometry.top + r)
            func point(_ deg: Double, _ radius: CGFloat) -> CGPoint {
                let a = (deg - 90) * .pi / 180
                return CGPoint(x: center.x + radius * CGFloat(cos(a)), y: center.y + radius * CGFloat(sin(a)))
            }
            let lzNow = log2(Double(zoom))
            func angle(_ z: CGFloat) -> Double { (log2(Double(z)) - lzNow) * DialGeometry.degreesPerDoubling }
            let visible = g.halfAngle - 1.5
            let lo = minZoom, hi = max(maxZoom, minZoom)

            // 底：往下渐暗的大圆 + 细描边
            let disc = Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            ctx.fill(disc, with: .linearGradient(
                Gradient(colors: [.black.opacity(0.42), .black.opacity(0.64)]),
                startPoint: CGPoint(x: 0, y: DialGeometry.top), endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(disc, with: .color(.white.opacity(0.22)), lineWidth: 1)

            // 要标数字的焦距：镜头档位一定标，常用焦距不挤才标
            var labels = stops.map { (zoom: $0, mm: scale.mm($0)) }
            for mm in Self.classic {
                let z = scale.zoom(mm)
                guard z >= lo - 0.001, z <= hi + 0.001 else { continue }
                let d = log2(Double(z))
                if labels.allSatisfy({ abs(log2(Double($0.zoom)) - d) * DialGeometry.degreesPerDoubling >= Self.labelGap }) {
                    labels.append((zoom: z, mm: mm))
                }
            }
            let labelAngles = labels.map { angle($0.zoom) }

            func tick(_ deg: Double, long: Bool) {
                var p = Path()
                p.move(to: point(deg, r - 3))
                p.addLine(to: point(deg, r - (long ? 19 : 10)))
                ctx.stroke(p, with: .color(.white.opacity(long ? 0.95 : 0.5)), lineWidth: long ? 1.5 : 1)
            }
            // 短刻度：每 0.1×（广角段每 0.05×，长焦远端放宽），按对数排，所以越往长焦越密
            var z = (lo / 0.05).rounded(.up) * 0.05
            while z <= hi + 0.0001 {
                let deg = angle(z)
                if abs(deg) < visible, !labelAngles.contains(where: { abs($0 - deg) < 0.4 }) { tick(deg, long: false) }
                let step: CGFloat = z < 0.999 ? 0.05 : z < 9.999 ? 0.1 : z < 19.999 ? 0.25 : 0.5
                z = ((z + step) / step).rounded() * step
            }
            // 长刻度 + 沿弧的数字（正中间那个被当前焦距盖住，不画数字）
            for (label, deg) in zip(labels, labelAngles) where abs(deg) < visible {
                tick(deg, long: true)
                guard abs(deg) < visible - 4 else { continue }
                let fade = min(1, max(0, (abs(deg) - 7) / 4))
                guard fade > 0 else { continue }
                var c = ctx
                c.opacity = fade
                let p = point(deg, r - 33)
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: .degrees(deg))
                c.draw(Text(String(Int(label.mm.rounded())))
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.white.opacity(0.92)), at: .zero)
            }
            // 指针：正中间一个小三角
            var pointer = Path()
            pointer.move(to: CGPoint(x: center.x, y: DialGeometry.top + 22))
            pointer.addLine(to: CGPoint(x: center.x + 5, y: DialGeometry.top + 29))
            pointer.addLine(to: CGPoint(x: center.x - 5, y: DialGeometry.top + 29))
            pointer.closeSubpath()
            ctx.fill(pointer, with: .color(accent))
            // 当前焦距
            let value = Text("\(Int(scale.mm(zoom).rounded()))mm")
                .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundColor(accent)
            ctx.draw(value, at: CGPoint(x: center.x, y: DialGeometry.top + 50))
        }
        .frame(width: g.width, height: g.height)
    }
}
