import CoreImage
import ImageIO
import UIKit

/// 把高清原图按取景时的设置处理成成片：调色 → 裁剪（画幅 + AI 放大）→ 暗角 → 按手机方向转正 → HEIF。
struct PhotoProcessor {
    let context: CIContext

    struct Output {
        let data: Data
        let preview: UIImage
    }

    /// - liveIdentifier: 实况照片的配对编号（和短片里写的一样），有就写进照片
    func process(_ source: CIImage, state: RenderState, orientation: CGImagePropertyOrientation, liveIdentifier: String? = nil) -> Output? {
        let src = source.transformed(by: CGAffineTransform(translationX: -source.extent.minX, y: -source.extent.minY))
        let e = src.extent
        let view = state.viewRect(frameAspect: e.width / e.height).ciRect(in: e)
        var img = FilterEngine.apply(src, state.params, grainScale: e.height / 1920)
            .cropped(to: view)
            .transformed(by: CGAffineTransform(translationX: -view.minX, y: -view.minY))
        img = FilterEngine.finish(img, state.params)
        if orientation != .up { img = img.oriented(orientation) }
        return encode(img, liveIdentifier: liveIdentifier)
    }

    /// 导入的照片：整张调色，不裁剪
    func processImport(_ source: CIImage, params: FilterParams) -> Output? {
        let src = source.transformed(by: CGAffineTransform(translationX: -source.extent.minX, y: -source.extent.minY))
        var img = FilterEngine.apply(src, params, grainScale: src.extent.height / 1920)
        img = FilterEngine.finish(img, params)
        return encode(img)
    }

    private func encode(_ image: CIImage, liveIdentifier: String? = nil) -> Output? {
        let img = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        let space = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        let opts: [CIImageRepresentationOption: Any] = [
            CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.92,
        ]
        let encoded: Data?
        if let id = liveIdentifier {
            encoded = encodeLive(img, identifier: id, space: space)
        } else {
            // HEIF：同样画质文件大约是 JPEG 的一半（4800 万像素照片用 JPEG 太大）
            encoded = context.heifRepresentation(of: img, format: .RGBA8, colorSpace: space, options: opts)
                ?? context.jpegRepresentation(of: img, colorSpace: space, options: opts)
        }
        guard let data = encoded else { return nil }
        // 相册里预览用的小图
        let s = min(1, 1600 / max(img.extent.width, img.extent.height))
        let small = img.transformed(by: CGAffineTransform(scaleX: s, y: s))
        guard let cg = context.createCGImage(small, from: small.extent) else { return nil }
        return Output(data: data, preview: UIImage(cgImage: cg))
    }

    /// 实况照片：把配对编号写进照片的苹果私有信息（MakerApple 第 17 项），相册靠它和短片配对。
    /// 用 ImageIO 写 JPEG（这条写法最稳，实况照片最高 1200 万像素，文件不大）
    private func encodeLive(_ img: CIImage, identifier: String, space: CGColorSpace) -> Data? {
        guard let cg = context.createCGImage(img, from: img.extent, format: .RGBA8, colorSpace: space) else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        let props: [CFString: Any] = [
            kCGImagePropertyMakerAppleDictionary: ["17": identifier],
            kCGImageDestinationLossyCompressionQuality: 0.92,
        ]
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
