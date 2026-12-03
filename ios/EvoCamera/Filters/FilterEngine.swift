import CoreImage

/// 把调色参数变成 Core Image 滤镜链（取景、拍照、录像、导入都用同一套，保证看到的就是拍到的）。
/// 参数含义和网页版着色器一致：曝光 → 色温色调 → 高光阴影 / 对比 / 褪色（一条曲线）→ 饱和 → 锐化 → 颗粒 → 强度混合。
enum FilterEngine {

    /// 调色（不含暗角，暗角要在裁剪后加，见 finish）
    /// - wb: 工具栏"色温"滑块，叠加在参数色温上
    /// - grainScale: 颗粒大小随分辨率缩放（1 ≈ 1920 高）
    static func apply(_ input: CIImage, _ p: FilterParams, wb: Double = 0, grainScale: CGFloat = 1) -> CIImage {
        let temp = p.temp + wb
        if p.isNeutral && abs(wb) < 0.001 { return input }
        let extent = input.extent
        var c = input

        if abs(p.exposure) > 0.001 {
            c = c.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: p.exposure])
        }
        // 色温 / 色调：和网页版一样直接加偏移（暖 = 红 + 蓝 -）
        if abs(temp) > 0.001 || abs(p.tint) > 0.001 {
            c = c.applyingFilter("CIColorMatrix", parameters: [
                "inputBiasVector": CIVector(x: temp * 0.08, y: p.tint * 0.05, z: -temp * 0.08, w: 0),
            ])
        }
        // 高光 / 阴影 / 对比 / 褪色：合成一条明暗曲线
        if abs(p.highlights) > 0.001 || abs(p.shadows) > 0.001 || abs(p.contrast - 1) > 0.001 || p.fade > 0.001 {
            func curve(_ x: Double) -> Double {
                var y = x + p.shadows * 0.35 * (1 - x) * (1 - x) + p.highlights * 0.3 * x * x
                y = (y - 0.5) * p.contrast + 0.5
                y = y * (1 - p.fade * 0.22) + p.fade * 0.1
                return min(1, max(0, y))
            }
            let xs: [Double] = [0, 0.25, 0.5, 0.75, 1]
            var params: [String: Any] = [:]
            for (i, x) in xs.enumerated() { params["inputPoint\(i)"] = CIVector(x: x, y: curve(x)) }
            c = c.applyingFilter("CIToneCurve", parameters: params)
        }
        if abs(p.saturation - 1) > 0.001 {
            c = c.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: p.saturation])
        }
        if p.sharpness > 0.001 {
            c = c.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: p.sharpness * 1.2, kCIInputRadiusKey: 1.5])
        }
        if p.grain > 0.001 {
            // 颗粒：随机噪点，中心化后叠加
            let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
                .transformed(by: CGAffineTransform(scaleX: max(1, grainScale), y: max(1, grainScale)))
                .cropped(to: extent)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputGVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputBVector": CIVector(x: 0.33, y: 0.33, z: 0.33, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                    "inputBiasVector": CIVector(x: -0.5, y: -0.5, z: -0.5, w: 0),
                ])
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: p.grain * 0.16, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: p.grain * 0.16, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: p.grain * 0.16, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                ])
            c = noise.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: c])
        }
        c = c.cropped(to: extent)
        if p.strength < 0.999 {
            c = input.applyingFilter("CIDissolveTransition", parameters: [kCIInputTargetImageKey: c, kCIInputTimeKey: p.strength])
        }
        return c.cropped(to: extent)
    }

    /// 裁剪之后的收尾：暗角（按最终画面的中心和大小算）
    static func finish(_ input: CIImage, _ p: FilterParams) -> CIImage {
        guard p.vignette > 0.001 else { return input }
        let e = input.extent
        let v = input.applyingFilter("CIVignetteEffect", parameters: [
            kCIInputCenterKey: CIVector(x: e.midX, y: e.midY),
            kCIInputRadiusKey: max(e.width, e.height) * 0.62,
            kCIInputIntensityKey: p.vignette * p.strength,
            "inputFalloff": 0.6,
        ])
        return v.cropped(to: e)
    }
}
