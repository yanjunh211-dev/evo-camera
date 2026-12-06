import SwiftUI

/// 变焦：平时是镜头按钮（.5 / 1 / 2 / 4…），在按钮上左右拖就展开成半圆转盘，跟着手指连续变焦；
/// 松手一会儿后收回成按钮。转盘贴着取景框底边，圆弧经过取景框底下两个角。
struct ZoomControl: View {
    @ObservedObject var camera: CameraService
    @ObservedObject var motion: MotionManager
    /// 取景框宽度（转盘大小跟着它）
    let width: CGFloat
    let accent: Color

    @State private var dialShown = false
    /// 正在拖：开始拖时的倍数 / 现在要的倍数（显示用这个，不等相机回报，跟手）
    @State private var dragStart: CGFloat?
    @State private var dragZoom: CGFloat?
    @State private var lastStop: Int?
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        let stops = camera.lensStops
        let geometry = DialGeometry(width: width)
        ZStack(alignment: .bottom) {
            if dialShown {
                ZoomDial(zoom: dragZoom ?? camera.zoom, minZoom: stops.first ?? 1, maxZoom: camera.maxZoom,
                         stops: stops, focalAt1x: CameraService.mainFocalLength, geometry: geometry, accent: accent)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)))
            } else {
                LensButtons(camera: camera, motion: motion)
                    .padding(.bottom, 14)
                    .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .highPriorityGesture(drag(stops: stops, pointsPerDoubling: geometry.pointsPerDoubling))
        .opacity(stops.count > 1 ? 1 : 0)
        .allowsHitTesting(stops.count > 1)
    }

    private func drag(stops: [CGFloat], pointsPerDoubling: CGFloat) -> some Gesture {
        // 用全屏坐标：转盘展开时这块区域会变大，局部坐标会跟着挪，拖动距离就会突然跳一下
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { v in
                if dragStart == nil {
                    dragStart = camera.zoom
                    lastStop = Self.stopIndex(camera.zoom, stops)
                    camera.setPinching(true)
                    hideTask?.cancel()
                    withAnimation(.easeOut(duration: 0.18)) { dialShown = true }
                }
                // 手指往左，转盘往左转，倍数变大；转盘上的刻度跟着手指走
                var z = (dragStart ?? 1) * CGFloat(pow(2, -Double(v.translation.width / pointsPerDoubling)))
                z = clamp(z, stops.first ?? 1, max(camera.maxZoom, stops.last ?? 1))
                // 经过镜头档位（.5 / 1 / 2 / 4）时稍微吸一下，并轻震一下
                if let s = stops.first(where: { abs(log2(Double(z / $0))) < 0.035 }) { z = s }
                let idx = Self.stopIndex(z, stops)
                if idx != lastStop { lastStop = idx; Haptics.tap() }
                dragZoom = z
                camera.setZoom(z)
            }
            .onEnded { _ in
                dragStart = nil
                camera.setPinching(false)
                hideTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 1_400_000_000)
                    guard !Task.isCancelled else { return }
                    dragZoom = nil
                    withAnimation(.easeOut(duration: 0.22)) { dialShown = false }
                }
            }
    }

    private static func stopIndex(_ z: CGFloat, _ stops: [CGFloat]) -> Int? {
        stops.lastIndex { z >= $0 - 0.001 }
    }
}

/// 镜头按钮：0.5 / 1 / 2 / 4，当前镜头显示实际倍数
struct LensButtons: View {
    @ObservedObject var camera: CameraService
    @ObservedObject var motion: MotionManager

    var body: some View {
        let stops = camera.lensStops
        let active = stops.last(where: { camera.zoom >= $0 - 0.05 }) ?? stops.first ?? 1
        HStack(spacing: 6) {
            ForEach(stops, id: \.self) { s in
                let on = s == active
                Button { Haptics.tap(); camera.setZoom(s, ramp: true) } label: {
                    Text(on ? Self.fmt(camera.zoom) + "×" : Self.fmt(s))
                        .font(.system(size: on ? 12 : 11, weight: .bold))
                        .foregroundStyle(on ? Color(hex: 0x1F1E1B) : .white)
                        .frame(minWidth: on ? 40 : 34, minHeight: 34)
                        .padding(.horizontal, on ? 4 : 0)
                        .background(on ? Color.white.opacity(0.9) : Color.black.opacity(0.25), in: Capsule())
                        .rotatesWithDevice(motion)
                }
            }
        }
        .padding(4)
        .background(Color(hex: 0x141412, opacity: 0.45), in: Capsule())
    }

    static func fmt(_ z: CGFloat) -> String {
        let v = (z * 10).rounded() / 10
        if v < 1 { return String(format: ".%d", Int((v * 10).rounded())) }
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}
