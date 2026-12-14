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
// ⚠️ 2026-12-06 二次改（筱樾的四条要求逐条对上）：
//
//   ① 「完成」不再是文字按钮 → 右上角一颗**蓝底白勾**的圆按钮
//   ② 分享单独挪到**左上角**（原来跟「完成」并排挤在右上）
//   ③ 左右切换改成**液态玻璃按钮**（iOS 26 `.buttonStyle(.glass)`，老系统退
//      `.ultraThinMaterial`），**上一张放左下角、下一张放右下角**
//   ④ 滑动要**跟手** —— 这是这次最实质的一条：
//      原来用 `DragGesture` + `onEnded` 才翻页，手指在走、图一动不动，
//      松手才「唰」一下跳过去，手感是假的（阻力、回弹、边界全没有）。
//      现在整页交给 `TabView(.page)`：分页 / 吸附 / 边界回弹全由系统做，
//      拖动时图**贴着手指走**，拖到一半能看见相邻那张的边缘，松手按速度自己收。
//      代价是不能再自己写 transition —— 换页的位移由分页器给，硬套 transition 会打架。
//
//   早前那两版的问题（都留在这儿，别再走回去）：
//     · 最初两颗箭头塞在**同一个** `ToolbarItem(.bottomBar)` 的 HStack 里，
//       系统底部栏对单个 ToolbarItem 是「居中 + 内容自适应宽度」，`Spacer()` 撑不开，
//       两个图标就粘在屏幕正中；
//     · 第二版改成 `.overlay(alignment:)` 贴边 + 松手翻页，位置对了但手势还是假的。
//
//   ⚠️ 分享出去的是**带水印的那一张**：屏幕上的水印和导出图用的是同一个
//      `WatermarkOverlay`，只是在 `ImageRenderer` 里铺了一遍，不是另写一份画法。
//      原图（沙盒里的 jpg）一个字节都不动 —— 这是水印功能一开始就定下的规矩。

struct PhotoViewerView: View {
    @Environment(\.cbAccent) private var cbAccent
    @Binding var photos: [PhotoItem]
    let startIndex: Int
    let watermark: WatermarkStyle?
    /// 图从哪儿读。默认 `Documents/photos/`（参考图）；
    /// 画师图片备注那边传 `ArtistPhotoNote.load(name:)` —— 同一套浏览体验，不复制第二份
    let loader: (String) -> UIImage?
    @State private var index: Int
    /// 手指正在拖的位移（松手后归零）。翻页位置 = `-index × 宽 + drag`
    @State private var drag: CGFloat = 0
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

                // 跟手翻页。**自己排**，不用 `TabView(.page)` ——
                // ⚠️ 2026-12-07（筱樾：「左右滑动时图片会上移一下，不影响使用但影响心情」）：
                //    上一版用的是 `TabView(.page)`。它内部是 UIPageViewController，
                //    每一页会**各自**吃安全区/导航栏那一套 inset，手指一动 inset 就重算一次，
                //    于是 `scaledToFit` 的图跟着重新居中 —— 看起来就是「滑的时候图往上跳一下」。
                //    现在整块尺寸只由**外面这个** `GeometryReader` 决定，滑动过程中
                //    `w`/`h` 一个字节都不变，图片不可能再跳。
                GeometryReader { geo in
                    let w = geo.size.width
                    HStack(spacing: 0) {
                        ForEach(photos.indices, id: \.self) { i in
                            page(i)
                                .frame(width: w, height: geo.size.height)
                        }
                    }
                    .offset(x: -CGFloat(index) * w + drag)
                    .frame(width: w, height: geo.size.height, alignment: .leading)
                    .clipped()
                    .contentShape(Rectangle())
                    .gesture(pager(w: w))
                }
                .ignoresSafeArea()
            }
            .overlay(alignment: .bottomLeading) {
                glassArrow("chevron.left", label: String(localized: "上一张"), enabled: canPrev) {
                    step(-1)
                }
                .padding(.leading, 18)
                .padding(.bottom, 14)
            }
            .overlay(alignment: .bottomTrailing) {
                glassArrow("chevron.right", label: String(localized: "下一张"), enabled: canNext) {
                    step(1)
                }
                .padding(.trailing, 18)
                .padding(.bottom, 14)
            }
            .navigationTitle("\(index + 1) / \(photos.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 分享单独放左上角
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        shareOut()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel(String(localized: "分享出去"))
                }
                // 「完成」→ 蓝底白勾
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(cbAccent, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "完成"))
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

    /// 一页。水印照旧只铺在图上（`WatermarkOverlay` 自己不吃手势）
    @ViewBuilder
    private func page(_ i: Int) -> some View {
        if photos.indices.contains(i), let img = loader(photos[i].name) {
            Image(uiImage: img)
                .resizable()
                .scaledToFit()
                .overlay {
                    if let w = watermark {
                        WatermarkOverlay(style: w)
                    }
                }
                // 正片叠底只跟这张图合成，别把后面的黑底乘进来（白字乘黑 = 黑，会消失）
                .compositingGroup()
        } else {
            Color.black       // 图读不出来（文件被清过）就留黑，不要塌成 0 高
        }
    }

    /// 跟手拖拽：拖的时候 `drag` 就是手指位移（图贴着手指走），松手按**速度和距离**决定翻不翻。
    ///
    /// 拖到第一张还想往右 / 最后一张还想往左时，位移只算 35% —— 这就是边上那点橡皮筋的手感，
    /// 系统相册也是这么做的（不这样的话边缘会是一片死硬的空白）。
    private func pager(w: CGFloat) -> some Gesture {
        // ⚠️ 2026-12-09 修（筱樾：「加图片大图，左右切换按钮会失灵」）：
        //    `minimumDistance` 原来是 **1**。手指按在左下/右下那两颗圆钮上时，
        //    几乎一定会带 1–3pt 的微小位移，于是这个拖拽手势**在按下瞬间就开始跟踪**，
        //    跟上层按钮抢同一次触摸 —— 表现出来就是「有时候点得动、有时候点了没反应」。
        //    提到 8pt：正常点按（含手指抖动）再也不会被当成拖拽，而真要翻页
        //    手指至少要移 8pt，手感一点没变。
        DragGesture(minimumDistance: 8)
            .onChanged { g in
                guard w > 0, abs(g.translation.width) > abs(g.translation.height) else { return }
                var d = g.translation.width
                if (index == 0 && d > 0) || (index == photos.count - 1 && d < 0) {
                    d *= 0.35
                }
                drag = d
            }
            .onEnded { g in
                guard w > 0 else { drag = 0; return }
                let moved = g.translation.width
                let flung = g.predictedEndTranslation.width
                var target = index
                // 两个判据取更敏感的那个：走够三分之一屏，或者甩得够快
                if moved < -w * 0.30 || flung < -w * 0.55 {
                    target = min(index + 1, photos.count - 1)
                } else if moved > w * 0.30 || flung > w * 0.55 {
                    target = max(index - 1, 0)
                }
                withAnimation(.interactiveSpring(response: 0.34, dampingFraction: 0.86)) {
                    index = target
                    drag = 0
                }
            }
    }

    /// 液态玻璃**圆形**按钮。iOS 26 起自己铺 `glassEffect(in: Circle())`，老系统退材质圆。
    ///
    /// ⚠️ 2026-12-06 修（筱樾：「左右切换按钮改成圆形」）：
    ///    上一版用的是 `.buttonStyle(.glass)` —— 那是**系统按钮样式**，它会按内容
    ///    自己决定玻璃底板形状（46×46 的方框出来是个圆角方块，还带一圈内边距，
    ///    看着像横着的药丸）。想要真正圆形，得绕开那个样式，自己在内容上铺玻璃、
    ///    把形状钉死成 `Circle`：`.glassEffect(.regular.interactive(), in: Circle())`。
    ///    `.interactive()` 保留按下时玻璃会缩一下的那点手感，跟系统玻璃按钮一致。
    @ViewBuilder
    private func glassArrow(_ name: String, label: String, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        let glyph = Image(systemName: name)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)

        Group {
            if #available(iOS 26.0, *) {
                Button(action: action) { glyph }
                    .buttonStyle(.plain)
                    // 明确告诉系统「这一整颗 46×46 都是可点的」—— 光有 frame 不够，
                    // 图标周围那圈空白默认不参与命中测试（2026-12-09 跟拖拽手势抢触摸一起修的）
                    .contentShape(Circle())
                    .glassEffect(.regular.interactive(), in: Circle())
            } else {
                Button(action: action) {
                    glyph.background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .contentShape(Circle())
            }
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .accessibilityLabel(label)
    }

    /// 按钮翻页。`TabView` 自己会有位移过渡，这里只要给 `index` 套一层动画
    private func step(_ d: Int) {
        let target = index + d
        guard photos.indices.contains(target) else { return }
        withAnimation(.easeInOut(duration: 0.28)) { index = target }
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
            // 正片叠底只跟这张图合成，别乘到别处去
            .compositingGroup()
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
