import AVFoundation
import CoreGraphics
import CoreImage

enum CaptureMode: String { case photo, video }

enum FlashMode: Int, CaseIterable {
    case off, auto, on
    var avMode: AVCaptureDevice.FlashMode {
        switch self { case .off: return .off; case .auto: return .auto; case .on: return .on }
    }
    var next: FlashMode { FlashMode(rawValue: (rawValue + 1) % FlashMode.allCases.count) ?? .off }
}

/// 照片像素档位：把相机支持的拍照尺寸归到 12 / 24 / 48 百万像素三档
enum PhotoTier {
    static let all = [12, 24, 48]
    static let highest = 48
    /// 默认档位（用户 2026-12-04 选的 24MP：细节够、文件不太大）
    static let defaultTier = 24

    /// 某个拍照尺寸属于哪一档
    static func tier(of d: CMVideoDimensions) -> Int {
        let mp = Double(d.width) * Double(d.height) / 1_000_000
        return mp < 16 ? 12 : mp < 36 ? 24 : 48
    }
}

/// 画幅比例（宽 / 高，竖拿）
enum FrameRatio: String, CaseIterable {
    case r3x4 = "3:4", r1x1 = "1:1", r9x16 = "9:16"
    var value: CGFloat {
        switch self { case .r3x4: return 3.0 / 4; case .r1x1: return 1; case .r9x16: return 9.0 / 16 }
    }
    var next: FrameRatio {
        let all = FrameRatio.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}

/// 相机画面渲染要用的全部设置（主线程写，相机线程读，用锁保护，每帧读一次快照）
struct RenderState {
    var params = FilterParams.natural
    var wb: Double = 0
    /// 显示比例（宽 / 高）
    var aspect: CGFloat = 3.0 / 4
    /// AI 自动放大的框（基础取景坐标）
    var aiCrop = FrameBox.identity

    /// 基础取景在整幅画面里的位置（归一化，左上原点）
    func baseRect(frameAspect a: CGFloat) -> CGRect {
        let t = aspect
        if t < a {
            let w = t / a
            return CGRect(x: (1 - w) / 2, y: 0, width: w, height: 1)
        } else {
            let h = a / t
            return CGRect(x: 0, y: (1 - h) / 2, width: 1, height: h)
        }
    }

    /// 最终要显示 / 保存的区域（归一化，左上原点）= 画幅裁剪 + AI 放大
    func viewRect(frameAspect a: CGFloat) -> CGRect {
        let b = baseRect(frameAspect: a)
        let c = aiCrop.rect
        return CGRect(x: b.minX + c.minX * b.width, y: b.minY + c.minY * b.height,
                      width: c.width * b.width, height: c.height * b.height)
    }
}

extension CGRect {
    /// 归一化（左上原点）→ Core Image 像素坐标（左下原点）
    func ciRect(in extent: CGRect) -> CGRect {
        CGRect(x: extent.minX + minX * extent.width,
               y: extent.minY + (1 - maxY) * extent.height,
               width: width * extent.width,
               height: height * extent.height).integral
    }
}

final class Locked<Value> {
    private let lock = NSLock()
    private var value: Value
    init(_ v: Value) { value = v }
    func get() -> Value { lock.lock(); defer { lock.unlock() }; return value }
    func set(_ v: Value) { lock.lock(); value = v; lock.unlock() }
    func update(_ f: (inout Value) -> Void) { lock.lock(); f(&value); lock.unlock() }
}
