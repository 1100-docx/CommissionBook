//
//  Photo.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 参考图横条

struct PhotoStripView: View {
    @Binding var photos: [PhotoItem]
    let onTap: (Int) -> Void
    @State private var pickerItems: [PhotosPickerItem] = []

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(photos.indices, id: \.self) { i in
                    Button {
                        onTap(i)
                    } label: {
                        if let img = PhotoStore.load(name: photos[i].name) {
                            Image(uiImage: img).resizable().scaledToFill()
                                .frame(width: 68, height: 68).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        } else {
                            RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.15))
                                .frame(width: 68, height: 68)
                                .overlay(Image(systemName: "photo"))
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) { photos.remove(at: i) } label: {
                            Label(String(localized: "删除这张"), systemImage: "trash")
                        }
                    }
                }
                if photos.count < PhotoStore.maxCount {
                    PhotosPicker(selection: $pickerItems, maxSelectionCount: PhotoStore.maxCount - photos.count,
                                 matching: .images) {
                        VStack {
                            Image(systemName: "plus")
                            Text(String(localized: "加图")).font(.caption2)
                        }
                        .frame(width: 68, height: 68)
                        .background(Color.gray.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .onChange(of: pickerItems) { _, new in
                        Task {
                            for item in new {
                                if let data = try? await item.loadTransferable(type: Data.self),
                                   let img = UIImage(data: data),
                                   let saved = PhotoStore.save(image: img),
                                   photos.count < PhotoStore.maxCount {
                                    photos.append(saved)
                                }
                            }
                            pickerItems = []
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

// MARK: - 看大图
//
// ⚠️ 2026-12-06 改（筱樾：①左右切换按钮挨太近 ②切换要动画 ③没有分享按钮）：
//
//   ① 原来两颗箭头塞在**同一个** `ToolbarItem(placement: .bottomBar)` 的 HStack 里。
//      系统底部栏对单个 ToolbarItem 是「居中 + 内容自适应宽度」的，里面那个 Spacer()
//      撑不开 —— 于是两个 20pt 的图标就粘在屏幕正中。现在改成两颗 44pt 圆形按钮，
//      用 `.overlay(alignment: .leading / .trailing)` 钉在左右两边，跟系统相册一样贴边。
//
//   ② 切换原来是一帧硬切。现在 `index` 一变就走「滑入 + 淡入」：
//      `dir` 记住往哪边翻，insertion 从对侧进来、removal 往同侧出去。
//      顺带加了左右滑动手势（手机上没人愿意去点那两颗小箭头）。
//
//   ③ 原来这颗页面**只有**「2 / 2」标题和「完成」，没有任何分享/保存入口 ——
//      所以只能看不能发。现在右上角补一颗 `square.and.arrow.up`。
//
//   ⚠️ 分享出去的是**带水印的那一张**：屏幕上的水印和导出图用的是同一个
//      `WatermarkOverlay`，只是在 `ImageRenderer` 里铺了一遍，不是另写一份画法。
//      原图（沙盒里的 jpg）一个字节都不动 —— 这是水印功能一开始就定下的规矩。

struct PhotoViewerView: View {
    @Binding var photos: [PhotoItem]
    let startIndex: Int
    let watermark: WatermarkStyle?
    /// 图从哪儿读。默认 `Documents/photos/`（参考图）；
    /// 画师图片备注那边传 `ArtistPhotoNote.load(name:)` —— 同一套浏览体验，不复制第二份
    let loader: (String) -> UIImage?
    @State private var index: Int
    /// 翻页方向：1 = 往后翻，-1 = 往前翻。只用来决定滑动动画从哪一边进来
    @State private var dir: Int = 1
    @State private var shareImage: UIImage?
    @State private var note: String?
    @Environment(\.dismiss) private var dismiss

    init(photos: Binding<[PhotoItem]>, startIndex: Int, watermark: WatermarkStyle?,
         loader: @escaping (String) -> UIImage? = { PhotoStore.load(name: $0) }) {
        self._photos = photos
        self.startIndex = startIndex
        self.watermark = watermark
        self.loader = loader
        self._index = State(initialValue: startIndex)
    }

    private var current: UIImage? {
        guard photos.indices.contains(index) else { return nil }
        return loader(photos[index].name)
    }

    private var canPrev: Bool { index > 0 }
    private var canNext: Bool { index < photos.count - 1 }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if let img = current {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .overlay {
                            if let w = watermark {
                                WatermarkOverlay(style: w)
                            }
                        }
                        // id 一变 SwiftUI 就当「旧的走、新的来」处理，transition 才会跑
                        .id(index)
                        .transition(.asymmetric(
                            insertion: .move(edge: dir > 0 ? .trailing : .leading)
                                .combined(with: .opacity),
                            removal: .move(edge: dir > 0 ? .leading : .trailing)
                                .combined(with: .opacity)
                        ))
                }
            }
            // 左右滑切换（第二张往后才有意义）
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { g in
                        guard abs(g.translation.width) > abs(g.translation.height) else { return }
                        if g.translation.width < -40 { step(1) }
                        else if g.translation.width > 40 { step(-1) }
                    }
            )
            .overlay(alignment: .leading) {
                if photos.count > 1 {
                    arrow("chevron.left", enabled: canPrev) { step(-1) }
                        .padding(.leading, 14)
                }
            }
            .overlay(alignment: .trailing) {
                if photos.count > 1 {
                    arrow("chevron.right", enabled: canNext) { step(1) }
                        .padding(.trailing, 14)
                }
            }
            .navigationTitle("\(index + 1) / \(photos.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        shareOut()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(String(localized: "分享出去"))

                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .sheet(item: Binding(
                get: { shareImage.map { PhotoShareBox(image: $0) } },
                set: { if $0 == nil { shareImage = nil } }
            )) { box in
                ActivityView(items: [box.image])
                    .presentationDetents([.medium, .large])
            }
            .alert(note ?? "", isPresented: Binding(
                get: { note != nil },
                set: { if !$0 { note = nil } }
            )) {
                Button(String(localized: "好")) { note = nil }
            }
        }
    }

    /// 左右两侧那颗圆按钮。44pt 是手指舒服的最小尺寸，比原来的裸图标大一圈
    private func arrow(_ name: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.black.opacity(0.45), in: Circle())
                .overlay(Circle().stroke(Color.white.opacity(0.15), lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.25)
        .animation(.easeInOut(duration: 0.18), value: enabled)
    }

    private func step(_ d: Int) {
        guard photos.indices.contains(index + d) else { return }
        dir = d
        withAnimation(.easeInOut(duration: 0.26)) { index += d }
    }

    // MARK: 分享

    /// 把「原图 + 同一套水印」在 ImageRenderer 里重铺一遍，出成一张图。
    /// 长边压到 1600pt —— 原图可能几 MB，分享面板里塞巨图会卡。
    @MainActor
    private func renderShare() -> UIImage? {
        guard let img = current else { return nil }
        let raw = img.size
        guard raw.width > 1, raw.height > 1 else { return nil }
        let shrink = min(1, 1600 / max(raw.width, raw.height))
        let size = CGSize(width: (raw.width * shrink).rounded(),
                          height: (raw.height * shrink).rounded())
        let canvas = Image(uiImage: img)
            .resizable()
            .scaledToFill()
            .frame(width: size.width, height: size.height)
            .clipped()
            .overlay {
                if let w = watermark { WatermarkOverlay(style: w) }
            }
        return ShareImage.render(canvas, scale: 2)
    }

    private func shareOut() {
        guard let image = renderShare() else {
            note = String(localized: "没生成出来，再试一次")
            return
        }
        shareImage = image
    }
}

/// `.sheet(item:)` 要一个 Identifiable —— 给 UIImage 套层壳（Share.swift 那个是 private，不复用）
private struct PhotoShareBox: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// 斜排平铺水印（跟分享图同一个画法）
