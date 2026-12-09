import SwiftUI

/// 点按对焦的框，旁边一个小太阳：在取景框里上下拖动调亮度（曝光补偿），太阳跟着上下走。
/// 只负责画，手势和计时在 Viewfinder 里。
struct FocusIndicator: View {
    /// 对焦点（取景区里的坐标，点）
    let point: CGPoint
    /// 当前曝光补偿（-2…2）
    let ev: Double
    /// 正在拖动调亮度（显示太阳的轨道）
    let adjusting: Bool
    /// 一会儿没操作就变淡
    let dimmed: Bool
    let width: CGFloat
    let color: Color

    static let box: CGFloat = 70
    /// 太阳从中间往上 / 往下最多走多远（对应 +2 / -2 EV）
    static let travel: CGFloat = 56
    /// 手指拖多少点改 1 EV
    static let pointsPerEV: CGFloat = 110

    @State private var landed = false

    var body: some View {
        let half = Self.box / 2
        // 太阳默认在框右边，靠右边缘放不下就放左边
        let sunOnLeft = point.x + half + 34 > width
        let sunX = point.x + (sunOnLeft ? -(half + 17) : half + 17)
        let sunY = point.y - CGFloat(ev / 2) * Self.travel
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(color, lineWidth: 1.3)
                .frame(width: Self.box, height: Self.box)
                .scaleEffect(landed ? 1 : 1.4)
                .position(point)
            Capsule()
                .fill(color.opacity(0.75))
                .frame(width: 1, height: Self.travel * 2 + 20)
                .position(x: sunX, y: point.y)
                .opacity(adjusting ? 1 : 0)
            Image(systemName: "sun.max.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color)
                .position(x: sunX, y: sunY)
        }
        .shadow(color: .black.opacity(0.3), radius: 2)
        .opacity(dimmed ? 0.45 : 1)
        .animation(.easeOut(duration: 0.15), value: adjusting)
        .animation(.easeOut(duration: 0.3), value: dimmed)
        .allowsHitTesting(false)
        .onAppear { withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { landed = true } }
    }
}
