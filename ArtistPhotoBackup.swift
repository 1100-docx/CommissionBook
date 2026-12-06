//
//  ArtistPhotoBackup.swift
//
//  画师图片备注 · 存盘与进出备份（2026-12-06 加）。
//
//  这是安卓 2026-10-11 就有的功能（`artistPhotos`），当时逸风拍板「只做安卓」，
//  所以 iOS 这边一直是「读备份时忽略它」。现在补上，形状**逐字节跟安卓对齐**：
//
//      Documents/artistPhotos.json   →  { "画师名": ["ap1a2b3c.jpg", "ap4d5e6f.jpg"] }
//      Documents/artistphotos/       →  图本体（`ap` 前缀，跟参考图的 `p` 分开）
//      备份里的 artistPhotos 键      →  { "画师名": [ { "name": "...", "b64": "..." } ] }
//
//  ⚠️ 三条从安卓抄来的规矩，别自己发明：
//    ① **一张都没挂就连键都不写**（跟 artistAvatars / phrases 同一个规矩：
//       老备份长什么样、新备份还长什么样）。
//    ② 图取不到时**只留 name**、不带 b64 —— 名字还在，图缺一张，
//       总比整份备份导不出去好（参考图那边也是这么兜的）。
//    ③ 备份能从外面塞进来 → 文件名一律过 `safeName`，带 `../` 会写到别的目录去。
//
//  为什么单独一个文件、而且只依赖 Foundation：
//  不碰 `UIImage`，所以能在 macOS 上拿临时目录**真跑**回归测试
//  （`tools/backup_scan_test/` 里那一段就是拿真代码跑的，不是桩）。
//

import Foundation

enum ArtistPhotoBackup {
    /// 挂了一张 / 删了一张 / 从备份恢复过 → 详情页那排缩略图自己重画。
    /// 放在这一层（而不是 UIKit 那个 `ArtistPhotoNote`）是为了让
    /// `tools/backup_scan_test` 能拿真代码跑 —— 那边的 `Backup.swift` 要 post 它。
    static let changed = Notification.Name("com.yifeng.commissionbook.artistPhotosChanged")

    /// Documents 根。测试里改成临时目录，跑完不用管手机上的真数据
    static var docsRoot: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    /// 索引：`{ 画师名: [文件名] }`。名字挂在名字上，跟备注 / 头像一个路数
    static var indexURL: URL { docsRoot.appendingPathComponent("artistPhotos.json") }

    /// 图放哪：`Documents/artistphotos/`
    /// 用 Documents 不是 Caches —— 缓存会被系统在空间紧张时自己删，用户挂的图不能是这种命
    static var dir: URL {
        let d = docsRoot.appendingPathComponent("artistphotos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: d.path) {
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        return d
    }

    // MARK: - 索引

    /// 读索引。坏了就当空的（不让一个坏文件把 App 弄崩）
    static func readIndex() -> [String: [String]] {
        guard let data = try? Data(contentsOf: indexURL),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
        var out: [String: [String]] = [:]
        for (artist, value) in obj {
            guard let arr = value as? [Any] else { continue }
            let names = arr.compactMap { $0 as? String }.map { PhotoBackup.safeName($0) }.filter { !$0.isEmpty }
            if !names.isEmpty { out[artist] = names }
        }
        return out
    }

    static func writeIndex(_ map: [String: [String]]) {
        var clean: [String: [String]] = [:]
        for (artist, names) in map where !names.isEmpty {
            clean[artist] = names
        }
        guard let data = try? JSONSerialization.data(withJSONObject: clean, options: [.prettyPrinted]) else { return }
        try? data.write(to: indexURL, options: .atomic)
    }

    /// 这个画师挂了哪几张（按添加顺序）
    static func names(for artist: String) -> [String] {
        readIndex()[artist] ?? []
    }

    static func setNames(_ names: [String], for artist: String) {
        var map = readIndex()
        if names.isEmpty {
            map.removeValue(forKey: artist)
        } else {
            map[artist] = names
        }
        writeIndex(map)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    // MARK: - 进出备份

    /// 导出用：`{ 画师名: [ {name, b64} ] }`。
    /// **一张都没挂就返回 nil** —— 调用方据此决定「连键都不写」。
    static func exportObject() -> [String: Any]? {
        var root: [String: Any] = [:]
        for (artist, names) in readIndex() {
            guard !names.isEmpty else { continue }
            var arr: [Any] = []
            for name in names {
                var entry: [String: String] = ["name": name]
                // 取不到原字节就只留名字（跟安卓一个兜底）
                if let data = PhotoBackup.bytes(of: name, in: dir) {
                    entry["b64"] = data.base64EncodedString()
                }
                arr.append(entry)
            }
            if !arr.isEmpty { root[artist] = arr }
        }
        return root.isEmpty ? nil : root
    }

    /// 恢复用：备份里**确实带了这个键**才调（没带就别调，会把本地那几张清空）。
    /// 图本体落盘，索引整份覆盖。返回写了几张图。
    @discardableResult
    static func importObject(_ obj: [String: Any]) -> Int {
        var map: [String: [String]] = [:]
        var written = 0
        for (artist, value) in obj {
            guard let arr = value as? [Any] else { continue }
            var names: [String] = []
            for case let entry as [String: Any] in arr {
                guard let raw = entry["name"] as? String else { continue }
                let safe = PhotoBackup.safeName(raw)
                guard !safe.isEmpty else { continue }
                names.append(safe)
                if let b64 = entry["b64"] as? String, !b64.isEmpty {
                    written += PhotoBackup.write([safe: b64], into: dir)
                }
            }
            if !names.isEmpty { map[artist] = names }
        }
        writeIndex(map)
        NotificationCenter.default.post(name: changed, object: nil)
        return written
    }
}
