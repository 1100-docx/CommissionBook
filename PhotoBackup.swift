//
//  PhotoBackup.swift
//
//  参考图进出备份（2026-12-03 补）。
//
//  背景：备份 JSON 里 `artistPhotos` 这个键**从第一天起就是写死的空字典**，
//  可界面和帮助里一直写着「图只存在这台手机里，导出备份时会一起打包进去」——
//  实际换机 / 重装之后参考图全丢，而文案还在保证它不会丢。
//  （同一类毛病这次连着修了三个：分类、头像、参考图。）
//
//  格式：`{ "文件名": "base64 jpeg" }`
//  文件名就是 `commissions[].photos[].name` 里那个名字，跟 `Documents/photos/` 对齐。
//
//  为什么单独一个文件、只依赖 Foundation：
//  不碰 `UIImage`，所以能在 macOS 上拿临时目录**真跑**测试
//  （`tools/backup_scan_test/` 里那一段），不用上真机点。
//

import Foundation

/// 参考图 ⇄ 备份里的 base64 字典
enum PhotoBackup {
    /// 单张上限 8 MB。原图存盘前已经按 0.82 压过一遍，正常几百 KB；
    /// 真超过这个数说明文件不对劲（或者有人手动塞了原图），别把备份撑到发不出去。
    static let maxBytesPerPhoto = 8 * 1024 * 1024

    /// 把目录里的图片读成 `{ 文件名: base64 }`
    static func read(dir: URL) -> [String: String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else {
            return [:]
        }
        var out: [String: String] = [:]
        for name in names.sorted() {
            let lower = name.lowercased()
            guard lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg") || lower.hasSuffix(".png") else {
                continue
            }
            let url = dir.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: url), !data.isEmpty,
                  data.count <= maxBytesPerPhoto else { continue }
            out[name] = data.base64EncodedString()
        }
        return out
    }

    /// 把 `{ 文件名: base64 }` 写回目录，返回成功写了几张
    @discardableResult
    static func write(_ incoming: [String: String], into dir: URL) -> Int {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var written = 0
        for (name, b64) in incoming {
            // 只留文件名 —— 备份是外部文件，里面若写着 `../../xxx` 绝不能照抄
            let safe = (name as NSString).lastPathComponent
                .replacingOccurrences(of: "/", with: "")
                .replacingOccurrences(of: "..", with: "")
            guard !safe.isEmpty, !safe.hasPrefix("."),
                  let data = Data(base64Encoded: b64), !data.isEmpty else { continue }
            let url = dir.appendingPathComponent(safe)
            if (try? data.write(to: url, options: .atomic)) != nil { written += 1 }
        }
        return written
    }
}
