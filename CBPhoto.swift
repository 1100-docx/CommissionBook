//
//  CBPhoto.swift   ·   参考图 + 水印 + 大图浏览
//
//  图本体存沙盒 `Documents/photos/<uid>.jpg`，`ledger.json` 里只留文件名 + 说明
//  （键名 `name`/`caption`，跟安卓一致）。
//
//  水印是**每条约稿自己一套**（wm / wmText / wmColor / wmPercent 四个键跟着那一单走），
//  跟安卓同一个字段口径。渲染用 CoreGraphics 平铺斜排文字，导出走系统分享。
//

import SwiftUI
import PhotosUI
import UIKit

// MARK: - 参考图列表（编辑页里用）

struct PhotoSectionView: View {
    @Binding var item: Commission

    @State private var picked: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var preview: PhotoItem? = nil
    @State private var showWM = false

    var body: some View {
        Section {
            if item.photos.isEmpty {
                Text(String(localized: "还没有参考图"))
                    .font(.footnote).foregroundStyle(.tertiary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(item.photos) { p in
                            Button { preview = p } label: {
                                VStack(spacing: 2) {
                                    thumb(p)
                                    if let c = p.caption, !c.isEmpty {
                                        Text(c).font(.caption2).lineLimit(1).frame(width: 72)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(role: .destructive) {
                                    delete(p)
                                } label: { Label(String(localized: "删除"), systemImage: "trash") }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            PhotosPicker(selection: $picked, maxSelectionCount: 9, matching: .images) {
                Label(loading ? String(localized: "正在导入…") : String(localized: "添加参考图"),
                      systemImage: "photo.on.rectangle.angled")
            }
            .disabled(loading)

            Toggle(isOn: $item.wm) {
                Label(String(localized: "导出时打水印"), systemImage: "drop.halffull")
            }
            if item.wm {
                NavigationLink {
                    WatermarkForm(item: $item)
                } label: {
                    HStack {
                        Text(String(localized: "水印设置"))
                        Spacer()
                        Text(wmSummary).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text(String(localized: "参考图"))
        }
        .sheet(item: $preview) { p in
            PhotoFullPage(photos: item.photos, start: p, item: item)
        }
        .onChange(of: picked) { _, list in
            guard !list.isEmpty else { return }
            loading = true
            Task {
                for it in list {
                    if let data = try? await it.loadTransferable(type: Data.self),
                       let saved = PhotoLibrary.store(data) {
                        await MainActor.run { item.photos.append(saved) }
                    }
                }
                await MainActor.run { picked = []; loading = false }
            }
        }
    }

    private var wmSummary: String {
        let t = item.wmText.isEmpty ? String(localized: "（没写文字）") : item.wmText
        return "\(t) · \(item.wmPercent)%"
    }

    @ViewBuilder
    private func thumb(_ p: PhotoItem) -> some View {
        if let img = PhotoLibrary.image(p.name) {
            Image(uiImage: img)
                .resizable().scaledToFill()
                .frame(width: 72, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.secondary.opacity(0.15))
                .frame(width: 72, height: 72)
                .overlay(Image(systemName: "photo").foregroundStyle(.tertiary))
        }
    }

    private func delete(_ p: PhotoItem) {
        PhotoLibrary.remove(p.name)
        item.photos.removeAll { $0.name == p.name }
    }
}

// MARK: - 水印设置

struct WatermarkForm: View {
    @Binding var item: Commission

    private let colors: [(String, Int)] = [
        ("红", 0xFFFF3B30), ("白", 0xFFFFFFFF), ("黑", 0xFF000000),
        ("蓝", 0xFF0A84FF), ("绿", 0xFF34C759), ("橙", 0xFFFF9F0A),
    ]

    var body: some View {
        Form {
            Section(String(localized: "水印文字")) {
                TextField(String(localized: "比如 仅参考 · 请勿使用"), text: $item.wmText)
            }
            Section(String(localized: "颜色")) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                    ForEach(colors, id: \.1) { name, hex in
                        Button {
                            item.wmColor = hex
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(height: 32)
                                .overlay(
                                    Circle().stroke(Color.primary.opacity(item.wmColor == hex ? 0.9 : 0.15),
                                                    lineWidth: item.wmColor == hex ? 2.5 : 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(name))
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                HStack {
                    Text(String(localized: "浓度"))
                    Slider(value: Binding(
                        get: { Double(item.wmPercent) },
                        set: { item.wmPercent = Int($0) }
                    ), in: 5...100, step: 5)
                    Text("\(item.wmPercent)%").monospacedDigit().frame(width: 46, alignment: .trailing)
                }
            } footer: {
                Text(String(localized: "浓度越高越显眼。给客户看构图的时候建议 30% 左右。"))
            }
        }
        .navigationTitle(String(localized: "水印"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 大图浏览

struct PhotoFullPage: View {
    let photos: [PhotoItem]
    let start: PhotoItem
    let item: Commission

    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var shareImage: UIImage? = nil
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                TabView(selection: $index) {
                    ForEach(Array(photos.enumerated()), id: \.offset) { i, p in
                        VStack(spacing: 12) {
                            if let img = PhotoLibrary.image(p.name) {
                                Image(uiImage: img)
                                    .resizable().scaledToFit()
                                    .padding(.horizontal, 8)
                            } else {
                                Text(String(localized: "图找不到了")).foregroundStyle(.white)
                            }
                            if let c = p.caption, !c.isEmpty {
                                Text(c).font(.footnote).foregroundStyle(.white.opacity(0.7))
                            }
                        }
                        .tag(i)
                    }
                }
                .tabViewStyle(.page)
            }
            .navigationTitle("\(index + 1) / \(photos.count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "关闭")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        if let img = currentImage() {
                            shareImage = item.wm ? Watermark.render(img, text: item.wmText,
                                                                   color: item.wmColor,
                                                                   percent: item.wmPercent)
                                                 : img
                            showShare = shareImage != nil
                        }
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                if let shareImage { ShareSheet(items: [shareImage]) }
            }
            .onAppear {
                index = photos.firstIndex(of: start) ?? 0
            }
        }
    }

    private func currentImage() -> UIImage? {
        guard photos.indices.contains(index) else { return nil }
        return PhotoLibrary.image(photos[index].name)
    }
}

// MARK: - 图库读写

enum PhotoLibrary {
    /// 存一张图（压到最长边 1600，JPEG 0.82）—— 别把 4MB 原图直接塞进去，
    /// 一份备份里几十张就变上百兆，发微信都发不出去
    static func store(_ data: Data) -> PhotoItem? {
        guard let img = UIImage(data: data) else { return nil }
        let scaled = downscale(img, maxSide: 1600)
        guard let jpg = scaled.jpegData(compressionQuality: 0.82) else { return nil }

        let name = UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16) + ".jpg"
        let url = LedgerStore.photoDir.appendingPathComponent(String(name))
        guard (try? jpg.write(to: url, options: .atomic)) != nil else { return nil }
        return PhotoItem(name: String(name))
    }

    static func image(_ name: String) -> UIImage? {
        let url = LedgerStore.photoDir.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func remove(_ name: String) {
        let url = LedgerStore.photoDir.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
    }

    static func downscale(_ img: UIImage, maxSide: CGFloat) -> UIImage {
        let w = img.size.width, h = img.size.height
        let longest = max(w, h)
        guard longest > maxSide else { return img }
        let ratio = maxSide / longest
        let size = CGSize(width: w * ratio, height: h * ratio)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

// MARK: - 水印渲染

enum Watermark {
    /// 平铺斜排文字。浓度 = 文字 alpha，颜色走 0xAARRGGBB。
    static func render(_ img: UIImage, text: String, color: Int, percent: Int) -> UIImage {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return img }

        let size = img.size
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = img.scale
        fmt.opaque = true

        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            img.draw(in: CGRect(origin: .zero, size: size))

            let cg = ctx.cgContext
            let alpha = CGFloat(max(5, min(percent, 100))) / 100.0 * 0.6
            let font = UIFont.systemFont(ofSize: max(size.width, size.height) / 22, weight: .semibold)

            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor(hex: color).withAlphaComponent(alpha),
            ]
            let textSize = (t as NSString).size(withAttributes: attrs)

            cg.saveGState()
            cg.translateBy(x: size.width / 2, y: size.height / 2)
            cg.rotate(by: -.pi / 6)
            cg.translateBy(x: -size.width / 2, y: -size.height / 2)

            let stepX = textSize.width + size.width / 7
            let stepY = textSize.height + size.height / 9
            var y = -size.height / 2
            while y < size.height * 1.5 {
                var x = -size.width / 2
                while x < size.width * 1.5 {
                    (t as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: attrs)
                    x += stepX
                }
                y += stepY
            }
            cg.restoreGState()
        }
    }
}

// MARK: - 颜色小工具

extension UIColor {
    convenience init(hex: Int) {
        let a = CGFloat((hex >> 24) & 0xFF) / 255
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: a == 0 ? 1 : a)
    }
}

extension Color {
    init(hex: Int) { self.init(uiColor: UIColor(hex: hex)) }
}
