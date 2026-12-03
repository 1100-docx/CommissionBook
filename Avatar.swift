//
//  Avatar.swift
//
//  头像（2026-12-03 新做）。
//
//  原版 3.9.48 里这块只有文案、没有实现 —— 三份 Localizable 里躺着
//  「换个头像」「移除头像」「头像挂在名字上 —— 设一次，这个人的每一条约稿
//  都带上它。换手机时头像也跟着备份走。」，可代码里一个字的实现都没有，
//  列表里永远是名字首字的色块。
//
//  口径（照那几句文案定的）：
//    · 头像**挂在名字上**，不是挂在单子上 —— 同一个人所有单子共用一个头像
//    · 存进备份：`artistAvatars` 那个键（`{ "画师名": "base64 jpeg" }`），
//      这也是原版备份格式里早就留好的位置（之前一直写死成 `[:]`）
//    · 图片压到 512px 长的 JPEG 再 base64 —— 不压的话一张原图就能把
//      备份文件撑到几 MB，微信都发不出去
//

import SwiftUI
import UIKit

// MARK: - 存

enum AvatarStore {
    /// 头像换了 / 被移除 → 所有头像圆自己重读一遍
    static let changed = Notification.Name("com.yifeng.commissionbook.avatarsChanged")

    static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("avatars.json")
    }

    /// `{ "画师名": "base64 jpeg" }` —— 跟备份里 `artistAvatars` 一个形状
    private static var map: [String: String] = [:]
    private static var decoded: [String: UIImage] = [:]
    private static var loaded = false

    private static func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        guard let data = try? Data(contentsOf: fileURL),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: String] else { return }
        map = obj
    }

    private static func flush() {
        guard let data = try? JSONSerialization.data(withJSONObject: map, options: [.prettyPrinted]) else { return }
        try? data.write(to: fileURL, options: .atomic)
        decoded.removeAll()
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// 这个人有没有自己设过头像
    static func hasCustom(_ name: String) -> Bool {
        ensureLoaded()
        return map[name] != nil
    }

    static func image(for name: String) -> UIImage? {
        ensureLoaded()
        guard let b64 = map[name] else { return nil }
        if let hit = decoded[name] { return hit }
        guard let data = Data(base64Encoded: b64), let ui = UIImage(data: data) else { return nil }
        decoded[name] = ui
        return ui
    }

    /// 传 nil = 移除头像，回到名字首字那个色块
    static func set(image: UIImage?, for name: String) {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        ensureLoaded()
        if let image, let data = jpegData(from: image) {
            map[key] = data.base64EncodedString()
        } else {
            map.removeValue(forKey: key)
        }
        flush()
    }

    // MARK: 备份用

    static func allBase64() -> [String: String] {
        ensureLoaded()
        return map
    }

    /// 从备份整份覆盖（备份里没这个键时**不要**调，会把本地头像清空）
    static func replaceAll(_ incoming: [String: String]) {
        loaded = true
        map = incoming
        flush()
    }

    // MARK: 压图

    /// 长边压到 512、JPEG 0.85 —— 头像显示最大也就 64pt，512 已经够到视网膜屏三倍了
    private static func jpegData(from image: UIImage) -> Data? {
        let maxSide: CGFloat = 512
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image.jpegData(compressionQuality: 0.85) }
        let scale = min(1, maxSide / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let scaled = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return scaled.jpegData(compressionQuality: 0.85)
    }
}

// MARK: - 头像圆

struct AvatarCircle: View {
    let name: String
    let size: CGFloat

    /// 设过头像就显示图，没设就是名字首字的色块
    ///
    /// ⚠️ 不能写成 `= AvatarStore.image(for: name)` —— 属性初始化器跑在 `self` 可用之前，
    ///    那里引用不了 `name`（编译报 "cannot use instance member 'name' within
    ///    property initializer"）。所以显式写 init，在里面给初值，
    ///    这样列表滚动时也不会先闪一下色块再变成头像。
    @State private var image: UIImage?

    private let palette: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo, .brown]

    init(name: String, size: CGFloat) {
        self.name = name
        self.size = size
        _image = State(initialValue: AvatarStore.image(for: name))
    }

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let ch = trimmed.first.map { String($0) } ?? "?"
                let idx = trimmed.unicodeScalars.reduce(0) { $0 + Int($1.value) } % palette.count
                ZStack {
                    Circle().fill(palette[idx].opacity(0.25))
                    Text(ch).font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(palette[idx])
                }
                .frame(width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .onAppear { image = AvatarStore.image(for: name) }
        .onChange(of: name) { _, _ in image = AvatarStore.image(for: name) }
        .onReceive(NotificationCenter.default.publisher(for: AvatarStore.changed)) { _ in
            image = AvatarStore.image(for: name)
        }
    }
}
