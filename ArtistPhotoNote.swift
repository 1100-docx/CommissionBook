//
//  ArtistPhotoNote.swift
//
//  画师图片备注 · 交互（2026-12-06 加）。
//
//  安卓 2026-10-11 就有这个功能，iOS 一直没做（当时拍板「只做安卓」），
//  所以 iOS 的画师详情页只有一段文字备注。现在补上：
//
//    · 挂在**名字**上（不是挂在某一单上）—— 跟头像、文字备注一个口径
//    · 一排缩略图 + 一个加号，走系统图片选择器（不用相册权限）
//    · 点开看大图：直接复用参考图那个 `PhotoViewerView`，只是换个 loader
//      （所以左右切换、滑动翻页、分享水印那一套不用写第二遍）
//    · 长按缩略图 → 移除这张
//
//  图本身压到「长边 1400 / JPEG 82」—— 跟安卓 `Photos.compress` 一模一样，
//  那档是肉眼几乎看不出降质的分界，再大只是白占地方。
//
//  存盘 / 备份的形状全在 `ArtistPhotoBackup`（只依赖 Foundation，能在 macOS 上跑测试）。
//

import SwiftUI
import PhotosUI
import UIKit

// MARK: - 存

enum ArtistPhotoNote {
    /// 加了一张 / 删了一张 → 详情页那排缩略图自己重画。
    /// 真身挂在 `ArtistPhotoBackup.changed`（纯 Foundation 那层，`setNames` 里统一 post）
    static let changed = ArtistPhotoBackup.changed

    /// 长边上限、JPEG 质量 —— 抄安卓 `Photos.MAX_SIDE` / `Photos.QUALITY`
    private static let maxSide: CGFloat = 1400
    private static let quality: CGFloat = 0.82

    /// 解码过的小图缓存（一排缩略图滚动时别每次都重解）
    private static var thumbs: [String: UIImage] = [:]

    static func names(for artist: String) -> [String] {
        ArtistPhotoBackup.names(for: artist)
    }

    /// 读原图（看大图用）
    static func load(name: String) -> UIImage? {
        let safe = PhotoBackup.safeName(name)
        guard !safe.isEmpty else { return nil }
        guard let data = try? Data(contentsOf: ArtistPhotoBackup.dir.appendingPathComponent(safe)) else { return nil }
        return UIImage(data: data)
    }

    /// 收一张进来的图：压好、落盘、挂到名字上。返回是否成功
    @discardableResult
    static func add(image: UIImage, for artist: String) -> Bool {
        let key = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let data = compress(image) else { return false }
        // 名字前缀 `ap` 跟参考图的 `p` 分开 —— 万一以后两个目录合并了也能一眼认出谁是谁
        let name = "ap" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(14) + ".jpg"
        guard (try? data.write(to: ArtistPhotoBackup.dir.appendingPathComponent(name), options: .atomic)) != nil else {
            return false
        }
        var list = ArtistPhotoBackup.names(for: key)
        list.append(name)
        ArtistPhotoBackup.setNames(list, for: key)
        NotificationCenter.default.post(name: changed, object: nil)
        return true
    }

    static func remove(name: String, for artist: String) {
        let key = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        var list = ArtistPhotoBackup.names(for: key)
        list.removeAll { $0 == name }
        ArtistPhotoBackup.setNames(list, for: key)
        try? FileManager.default.removeItem(at: ArtistPhotoBackup.dir.appendingPathComponent(PhotoBackup.safeName(name)))
        thumbs.removeValue(forKey: name)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// 缩略图（长边 300 就够这排小方块了，别拿原图去糊）
    static func thumbnail(name: String) -> UIImage? {
        if let hit = thumbs[name] { return hit }
        guard let full = load(name: name) else { return nil }
        let size = full.size
        guard size.width > 0, size.height > 0 else { return full }
        let k = min(1, 300 / max(size.width, size.height))
        let target = CGSize(width: size.width * k, height: size.height * k)
        let small = UIGraphicsImageRenderer(size: target).image { _ in
            full.draw(in: CGRect(origin: .zero, size: target))
        }
        thumbs[name] = small
        return small
    }

    // MARK: 压图

    private static func compress(_ image: UIImage) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image.jpegData(compressionQuality: quality) }
        let k = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: (size.width * k).rounded(), height: (size.height * k).rounded())
        let scaled = UIGraphicsImageRenderer(size: target).image { _ in
            // 先铺白底：截图 / 带透明通道的 PNG 直接转 JPEG 会把透明处变黑
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: target))
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return scaled.jpegData(compressionQuality: quality)
    }
}

// MARK: - 详情页里那一排

struct ArtistPhotoStrip: View {
    let artist: String

    @State private var names: [String] = []
    @State private var picker: [PhotosPickerItem] = []
    /// 正在看第几张（nil = 没在看）
    @State private var viewing: PhotoViewRequest?
    /// 看大图那个视图要一个 Binding —— 这里只是拿名字占位，内容由 loader 读
    @State private var viewList: [PhotoItem] = []

    private let side: CGFloat = 74

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(names, id: \.self) { name in
                        Button {
                            viewList = names.map { PhotoItem(name: $0) }
                            if let i = names.firstIndex(of: name) {
                                viewing = PhotoViewRequest(index: i)
                            }
                        } label: {
                            tile(name)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                ArtistPhotoNote.remove(name: name, for: artist)
                                reload()
                            } label: {
                                Label(String(localized: "移除这张图"), systemImage: "trash")
                            }
                        }
                    }

                    // 加号：走系统图片选择器，不用相册权限
                    PhotosPicker(selection: $picker, matching: .images) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(.secondarySystemBackground))
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .medium))
                                .foregroundStyle(.tint)
                        }
                        .frame(width: side, height: side)
                    }
                    .accessibilityLabel(String(localized: "加一张图"))
                }
                .padding(.vertical, 2)
            }
        }
        .onAppear { reload() }
        .onChange(of: artist) { _, _ in reload() }
        .onChange(of: picker) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let ui = UIImage(data: data) {
                        ArtistPhotoNote.add(image: ui, for: artist)
                    }
                }
                picker = []
                reload()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: ArtistPhotoNote.changed)) { _ in
            reload()
        }
        .sheet(item: $viewing) { req in
            PhotoViewerView(photos: $viewList,
                            startIndex: req.index,
                            watermark: nil,
                            loader: { ArtistPhotoNote.load(name: $0) })
        }
    }

    private func reload() {
        names = ArtistPhotoNote.names(for: artist)
    }

    @ViewBuilder private func tile(_ name: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(.secondarySystemBackground))
            if let img = ArtistPhotoNote.thumbnail(name: name) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                // 图丢了（手动清过沙盒 / 备份里只有名字）—— 留个占位，别让格子凭空消失
                Image(systemName: "photo")
                    .font(.system(size: 20))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: side, height: side)
    }
}
