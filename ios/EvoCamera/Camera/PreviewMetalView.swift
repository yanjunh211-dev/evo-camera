import CoreImage
import Metal
import SwiftUI
import UIKit

/// 取景画面：用 Metal 直接把 Core Image 处理好的每一帧画到屏幕上（相机线程里画，不占主线程）。
final class PreviewMetalView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

    let device: MTLDevice
    let context: CIContext
    private let queue: MTLCommandQueue
    private let drawableSize = Locked(CGSize.zero)
    private let colorSpace = CGColorSpace(name: CGColorSpace.displayP3)!

    init(device: MTLDevice, context: CIContext) {
        self.device = device
        self.context = context
        self.queue = device.makeCommandQueue()!
        super.init(frame: .zero)
        metalLayer.device = device
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = false
        // 用 P3 广色域显示，和照片颜色一致，更鲜明
        metalLayer.colorspace = colorSpace
        metalLayer.contentsGravity = .resizeAspectFill
        backgroundColor = .black
        isOpaque = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let size = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
        metalLayer.drawableSize = size
        drawableSize.set(size)
    }

    /// 相机线程调用：把图像等比铺满画到屏幕
    func display(_ image: CIImage) {
        let size = drawableSize.get()
        guard size.width > 1, image.extent.width > 0, let drawable = metalLayer.nextDrawable(),
              let buffer = queue.makeCommandBuffer() else { return }
        let e = image.extent
        let s = max(size.width / e.width, size.height / e.height)
        let tx = (size.width - e.width * s) / 2 - e.minX * s
        let ty = (size.height - e.height * s) / 2 - e.minY * s
        let scaled = image.transformed(by: CGAffineTransform(scaleX: s, y: s).concatenating(CGAffineTransform(translationX: tx, y: ty)))
        let bounds = CGRect(origin: .zero, size: size)
        context.render(scaled, to: drawable.texture, commandBuffer: buffer, bounds: bounds, colorSpace: colorSpace)
        buffer.present(drawable)
        buffer.commit()
    }
}

/// SwiftUI 里用的取景画面
struct CameraPreview: UIViewRepresentable {
    let view: PreviewMetalView
    func makeUIView(context: Context) -> PreviewMetalView { view }
    func updateUIView(_ uiView: PreviewMetalView, context: Context) {}
}
