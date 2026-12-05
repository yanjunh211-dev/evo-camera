import AVKit
import SwiftUI

/// 查看这次拍的照片 / 视频（原件已经存进系统相册），可以左右滑、分享
struct ReviewView: View {
    @ObservedObject var store: CameraStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        let p = settings.palette, tr = settings.tr
        VStack(spacing: 0) {
            HStack {
                Button(tr("back")) { dismiss() }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(p.accent)
                Spacer()
                if !store.gallery.isEmpty {
                    Text("\(index + 1) / \(store.gallery.count)").font(.system(size: 14, weight: .medium).monospacedDigit())
                        .foregroundStyle(p.muted)
                }
                Spacer()
                if store.gallery.indices.contains(index) {
                    let item = store.gallery[index]
                    if let url = item.videoURL {
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                    } else {
                        let img = Image(uiImage: item.image)
                        ShareLink(item: img, preview: SharePreview("Evo Camera", image: img)) { Image(systemName: "square.and.arrow.up") }
                    }
                }
            }
            .font(.system(size: 18))
            .foregroundStyle(p.accent)
            .padding(.horizontal, 20)
            .frame(height: 52)

            TabView(selection: $index) {
                ForEach(Array(store.gallery.enumerated()), id: \.element.id) { i, item in
                    Group {
                        if let url = item.videoURL {
                            VideoPlayer(player: AVPlayer(url: url))
                        } else {
                            Image(uiImage: item.image).resizable().scaledToFit()
                        }
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            Text(tr("savedToPhotos"))
                .font(.evoCaption)
                .foregroundStyle(p.muted)
                .padding(.vertical, 14)
        }
        .background(p.bg.ignoresSafeArea())
        .onAppear { index = store.reviewIndex ?? max(0, store.gallery.count - 1) }
        .preferredColorScheme(settings.theme == .dark ? .dark : .light)
    }
}
