import CoreImage
import Foundation
import simd

/// 滤镜的"底色"：一条明暗曲线 + 饱和 + 暗部/亮部偏色。
/// 和调色盘（影调 / 颜色）一起烤成一个 33³ 的 3D LUT，取景、拍照、录像、实况都走同一个 LUT。
/// 数学和 /mnt/project-files/evo-camera/previews/filters-v3/look.py 一致（预览图就是用它算的）。
struct FilterLook {
    let curveX: [Double]
    let curveY: [Double]
    let saturation: Double
    let shadowTint: SIMD3<Double>
    let highlightTint: SIMD3<Double>
    /// 蓝色往青色推的量（电影感青橙），0 = 不推
    var teal: Double = 0
    /// 通道混合（行 = 输出 R/G/B，列 = 输入 R/G/B），nil = 不混
    var mix: [Double]? = nil
    /// 暖色（红多于蓝）单独提亮的量，像阳光照到的墙面发光，0 = 不提
    var glow: Double = 0

    static let natural = FilterLook(curveX: [0, 1], curveY: [0, 1], saturation: 1, shadowTint: .zero, highlightTint: .zero)

    /// 洛杉矶（原名曼哈顿，电影感版，用户 2026-12-09 选定并改名）：黑色微抬、暗部偏青、亮部偏暖琥珀，
    /// 蓝色往青色推出青橙对比；暗角在 FilterPreset 的 vignette 里
    static let losAngeles = FilterLook(
        curveX: [0, 0.1, 0.28, 0.5, 0.72, 0.9, 1],
        curveY: [0.045, 0.06, 0.18, 0.43, 0.71, 0.87, 0.93],
        saturation: 0.8,
        shadowTint: SIMD3(-0.075, 0.012, 0.045),
        highlightTint: SIMD3(0.075, 0.03, -0.055),
        teal: 0.8)

    /// 复古胶片（用户 2026-12-09 选定）：黑色微抬、整体暖黄、蓝色变淡；颗粒和暗角在 FilterPreset 里
    static let vintageFilm = FilterLook(
        curveX: [0, 0.15, 0.35, 0.55, 0.75, 0.9, 1],
        curveY: [0.06, 0.13, 0.33, 0.56, 0.77, 0.89, 0.95],
        saturation: 0.95,
        shadowTint: SIMD3(0.01, 0.025, 0),
        highlightTint: SIMD3(0.08, 0.05, -0.04),
        mix: [1.04, 0.03, 0, 0, 1.0, 0.02, 0.04, 0.08, 0.84])

    /// 赛博朋克（用户 2026-12-09 定稿：调淡、只带一点点粉）：蓝色偏亮青、暗部偏蓝
    static let cyberpunk = FilterLook(
        curveX: [0, 0.15, 0.35, 0.55, 0.75, 0.9, 1],
        curveY: [0.015, 0.08, 0.27, 0.51, 0.76, 0.91, 0.97],
        saturation: 1.1,
        shadowTint: SIMD3(-0.008, 0.0015, 0.05675),
        highlightTint: SIMD3(0.007, 0.0052, 0),
        teal: 0.4825,
        mix: [0.987, 0.013, 0, 0, 0.979, 0.021, 0, 0.03, 1.0535])

    /// 曼哈顿（用户 2026-12-10 定稿：方案 B 降强度）：通透清爽、微暖高光、略增饱和
    static let manhattan = FilterLook(
        curveX: [0, 0.15, 0.35, 0.55, 0.75, 0.9, 1],
        curveY: [0, 0.096, 0.302, 0.544, 0.78, 0.918, 0.988],
        saturation: 1.15,
        shadowTint: SIMD3(0, 0, 0.015),
        highlightTint: SIMD3(0.03, 0.015, -0.021),
        mix: [1.048, -0.012, -0.018, -0.006, 1.0, 0.0, -0.018, 0.0, 1.03])

    /// 暗调（用户 2026-12-10 定稿，三选一里的 B）：黑压深、中间调下沉、高光保住、颜色收、微冷
    static let dark = FilterLook(
        curveX: [0, 0.12, 0.3, 0.5, 0.7, 0.85, 1],
        curveY: [0, 0.01, 0.09, 0.29, 0.55, 0.76, 0.96],
        saturation: 0.75,
        shadowTint: SIMD3(-0.01, 0, 0.015),
        highlightTint: SIMD3(-0.005, 0, 0.01),
        mix: [0.96, 0.04, 0, 0, 1, 0, 0, 0.03, 1.0])

    /// 光影（用户 2026-12-10 给的"光影"调色教程 + 两组前后对比图逐像素拟合）：
    /// 整体压暗、暗部扎实；被阳光照到的暖色单独提亮（glow）；暗部微暖、高光偏冷蓝
    static let lightShadow = FilterLook(
        curveX: [0, 0.12, 0.3, 0.5, 0.7, 0.85, 1],
        curveY: [0.033, 0.07, 0.144, 0.25, 0.358, 0.531, 1],
        saturation: 0.822,
        shadowTint: SIMD3(-0.06, -0.064, -0.065),
        highlightTint: SIMD3(-0.014, 0.033, 0.15),
        mix: [1.066, 0.045, -0.127, -0.003, 1.007, -0.071, -0.044, -0.059, 0.884],
        glow: 0.768)

    /// 晴空（原名"新海诚"，为过审改名；用户 2026-12-10 给的调色教程前后对比图拟合后手调）：提亮、暗部不黑，蓝推青、绿偏黄绿，暖色干净
    static let shinkai = FilterLook(
        curveX: [0, 0.12, 0.3, 0.5, 0.7, 0.85, 1],
        curveY: [0.02, 0.17, 0.42, 0.62, 0.79, 0.93, 1],
        saturation: 1.3,
        shadowTint: SIMD3(0, 0.03, 0.02),
        highlightTint: SIMD3(0.02, 0, -0.02),
        teal: 0.3,
        mix: [0.977, 0.133, -0.165, -0.041, 1.034, -0.031, 0.041, -0.105, 0.966],
        glow: 0.3)

    /// FilterParams.look 的编号 → 底色
    static func of(_ id: Int) -> FilterLook {
        switch id {
        case 1: return .losAngeles
        case 2: return .vintageFilm
        case 3: return .cyberpunk
        case 4: return .manhattan
        case 5: return .dark
        case 6: return .lightShadow
        case 7: return .shinkai
        default: return .natural
        }
    }

    private func curve(_ x: Double) -> Double {
        if x <= curveX[0] { return curveY[0] }
        for i in 1..<curveX.count where x <= curveX[i] {
            let t = (x - curveX[i - 1]) / (curveX[i] - curveX[i - 1])
            return curveY[i - 1] + (curveY[i] - curveY[i - 1]) * t
        }
        return curveY[curveY.count - 1]
    }

    /// 一个 sRGB 颜色（0…1，伽马编码）经过底色和调色盘之后的颜色
    func map(_ input: SIMD3<Double>, tone: Double, color: Double) -> SIMD3<Double> {
        let lw = SIMD3<Double>(0.2126, 0.7152, 0.0722)
        var c = SIMD3(curve(input.x), curve(input.y), curve(input.z))
        if let m = mix, m.count == 9 {
            c = SIMD3(m[0] * c.x + m[1] * c.y + m[2] * c.z,
                      m[3] * c.x + m[4] * c.y + m[5] * c.z,
                      m[6] * c.x + m[7] * c.y + m[8] * c.z)
        }
        var y = (c * lw).sum()
        c = SIMD3(repeating: y) + (c - SIMD3(repeating: y)) * saturation
        let ws = pow(min(1, max(0, 1 - y / 0.6)), 2)
        let wh = pow(min(1, max(0, (y - 0.4) / 0.6)), 2)
        c += shadowTint * ws + highlightTint * wh
        if teal > 0 {
            let d = min(1, max(0, c.z - c.x))
            c += SIMD3(-0.15, 0.35, -0.05) * (d * teal)
        }
        if glow > 0 {
            let d = min(1, max(0, c.x - c.z))
            c += SIMD3(1, 0.75, 0.3) * (d * glow)
        }
        c = simd_clamp(c, .zero, SIMD3(repeating: 1))

        // 调色盘 · 影调：中间调提亮 / 压暗，顺带一点点对比
        if abs(tone) > 0.001 {
            let g = pow(2, -tone * 1.1)
            c = SIMD3(pow(c.x, g), pow(c.y, g), pow(c.z, g))
            c = SIMD3(repeating: 0.5) + (c - SIMD3(repeating: 0.5)) * (1 - 0.08 * tone)
        }
        // 调色盘 · 颜色：往右更浓更暖，往左更淡更冷
        if abs(color) > 0.001 {
            y = (c * lw).sum()
            c = SIMD3(repeating: y) + (c - SIMD3(repeating: y)) * (1 + 0.6 * color)
            c += SIMD3(0.03, 0.01, -0.03) * color
        }
        return simd_clamp(c, .zero, SIMD3(repeating: 1))
    }
}

/// 烤好的 LUT 缓存（取景每帧都要用，拖调色盘时才会重新烤）
enum StyleCube {
    static let size = 33
    private struct Key: Hashable { let look: Int; let tone: Int; let color: Int }
    private static var cache: [Key: Data] = [:]
    private static var order: [Key] = []
    private static let lock = NSLock()
    private static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    static func needed(_ p: FilterParams) -> Bool {
        p.look != 0 || abs(p.tone) > 0.001 || abs(p.color) > 0.001
    }

    static func apply(_ image: CIImage, _ p: FilterParams) -> CIImage {
        guard needed(p) else { return image }
        return image.applyingFilter("CIColorCubeWithColorSpace", parameters: [
            "inputCubeDimension": size,
            "inputCubeData": data(p),
            "inputColorSpace": srgb,
        ])
    }

    private static func data(_ p: FilterParams) -> Data {
        // 调色盘位置按 1% 取整，拖动时不会每帧都重烤
        let key = Key(look: p.look, tone: Int((p.tone * 100).rounded()), color: Int((p.color * 100).rounded()))
        lock.lock()
        if let d = cache[key] { lock.unlock(); return d }
        lock.unlock()

        let look = FilterLook.of(key.look)
        let tone = Double(key.tone) / 100, color = Double(key.color) / 100
        let n = size
        var floats = [Float](repeating: 0, count: n * n * n * 4)
        let step = 1 / Double(n - 1)
        var i = 0
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    let o = look.map(SIMD3(Double(r) * step, Double(g) * step, Double(b) * step), tone: tone, color: color)
                    floats[i] = Float(o.x); floats[i + 1] = Float(o.y); floats[i + 2] = Float(o.z); floats[i + 3] = 1
                    i += 4
                }
            }
        }
        let d = floats.withUnsafeBufferPointer { Data(buffer: $0) }

        lock.lock()
        cache[key] = d
        order.append(key)
        if order.count > 12 { cache[order.removeFirst()] = nil }
        lock.unlock()
        return d
    }
}
