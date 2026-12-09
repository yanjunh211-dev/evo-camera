import CoreMotion
import Combine
import ImageIO
import SwiftUI

/// 陀螺仪：水平仪角度 + 手机朝向（App 界面锁竖屏，横拿时只把图标转过来）
final class MotionManager: ObservableObject {
    /// 偏离水平的角度（度，顺时针为正）；手机平放时为 nil
    @Published private(set) var tilt: Double?
    /// 图标旋转角度：0 竖拿，90 / -90 横拿
    @Published private(set) var uiRotation: Double = 0

    private let manager = CMMotionManager()
    private var candidate: Double = 0
    private var candidateSince = Date()

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 20
        manager.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let self, let g = m?.gravity else { return }
            self.update(gx: g.x, gy: g.y, gz: g.z)
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }

    private func update(gx: Double, gy: Double, gz: Double) {
        // 朝向：横过来超过一定角度且保持 0.3 秒才转，避免来回抖
        let target: Double = gx < -0.65 ? 90 : gx > 0.65 ? -90 : (abs(gy) > 0.55 ? 0 : uiRotation)
        if target != candidate { candidate = target; candidateSince = Date() }
        if candidate != uiRotation && Date().timeIntervalSince(candidateSince) > 0.3 {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { uiRotation = candidate }
        }
        if abs(gz) > 0.85 { tilt = nil; return }
        let deg: Double
        switch uiRotation {
        case 90: deg = atan2(-gy, -gx) * 180 / .pi
        case -90: deg = atan2(gy, gx) * 180 / .pi
        default: deg = atan2(gx, -gy) * 180 / .pi
        }
        tilt = deg
    }

    /// 照片要怎么转才是正的（照片按竖屏拍，横拿时转 90°）
    func photoOrientation(front: Bool) -> CGImagePropertyOrientation {
        switch uiRotation {
        case 90: return front ? .right : .left
        case -90: return front ? .left : .right
        default: return .up
        }
    }

    /// 录像的旋转标记
    func videoTransform(front: Bool) -> CGAffineTransform {
        switch uiRotation {
        case 90: return CGAffineTransform(rotationAngle: front ? .pi / 2 : -.pi / 2)
        case -90: return CGAffineTransform(rotationAngle: front ? -.pi / 2 : .pi / 2)
        default: return .identity
        }
    }
}
