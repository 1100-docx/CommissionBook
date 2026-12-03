//
//  PhotoBackup.swift
//
//  参考图进出备份（2026-12-03 补）。
//
//  背景：界面和帮助里一直写着「图只存在这台手机里，导出备份时会一起打包进去」，
//  可 `makePayload` 里 `artistPhotos` 从第一天起就是写死的 `[:]`，
//  `restore` 里也根本没有恢复照片的代码 —— 换机 / 重装之后参考图全丢。
//
//  ⚠️ 2026-12-03 第一次写错了，第二天对着安卓源码改正：
//
//    参考图**不是**放在顶层 `artistPhotos` 里，而是**每条约稿自己的 `photos` 数组**，
//    每张照片对象额外带一个 `"b64"`：
//        "photos": [ { "name": "p1.jpg", "b64": "/9j/4AA…" } ]
//    （安卓 `Models.kt` 的 `Json.encodeCommissions(items, photoBytes)` 就是这个形状）
//
//    顶层 `artistPhotos` 是安卓的「**画师图片备注**」（`{画师名: [{name,b64}]}`），
//    是完全另一个功能。iOS 本来就只忽略它，绝不能往那个键里塞别的形状 ——
//    那样一份带了画师备注的安卓备份过一遍 iOS 就会被写坏。
//
//  为什么单独一个文件、而且只依赖 Foundation：
//  不碰 `UIImage`，所以能在 macOS 上拿临时目录**真跑**测试（`tools/backup_scan_test/`）。
//

import Foundation

/// 参考图 ⇄ 备份里的 base64
enum PhotoBackup {
    /// 单张上限 8 MB。原图存盘前已经按 0.82 压过，正常几百 KB；
    /// 真超过这个数说明文件不对劲（或者是被人手动塞进来的原图），
    /// 宁可这一张不带，也别把整份备份撑到发不出去。
    static let maxBytesPerPhoto = 8 * 1024 * 1024

    /// 读一张图的字节（文件名只取最后一段，防止 `../` 串出去）
    static func bytes(of name: String, in dir: URL) -> Data? {
        let safe = safeName(name)
        guard !safe.isEmpty else { return nil }
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(safe)),
              !data.isEmpty, data.count <= maxBytesPerPhoto else { return nil }
        return data
    }

    /// 把 `{ 文件名: base64 }` 写回目录，返回成功写了几张
    @discardableResult
    static func write(_ incoming: [String: String], into dir: URL) -> Int {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var written = 0
        for (name, b64) in incoming {
            let safe = safeName(name)
            guard !safe.isEmpty, let data = Data(base64Encoded: b64), !data.isEmpty else { continue }
            if (try? data.write(to: dir.appendingPathComponent(safe), options: .atomic)) != nil {
                written += 1
            }
        }
        return written
    }

    /// 从备份的 `commissions` 数组里把带 `b64` 的图落盘，返回写了几张
    ///
    /// 只认形状对的条目；没有 `b64` 的（App 自己存盘那份、或者安卓取不到图时
    /// 只留名字的那种）直接跳过 —— 名字还在，图缺一张，总比整份导不进来好。
    @discardableResult
    static func restoreFromCommissions(_ arr: [Any], into dir: URL) -> Int {
        var written = 0
        for case let record as [String: Any] in arr {
            guard let photos = record["photos"] as? [Any] else { continue }
            for case let photo as [String: Any] in photos {
                guard let name = photo["name"] as? String,
                      let b64 = photo["b64"] as? String else { continue }
                written += write([name: b64], into: dir)
            }
        }
        return written
    }

    /// 给一条 encode 好的约稿字典补上 `photos[].b64`（导出备份用）
    ///
    /// 返回补了几张。取不到图的照片**保持原样**（只有名字），跟安卓一个做法。
    static func injectBase64(into record: [String: Any], dir: URL) -> ([String: Any], Int) {
        guard let photos = record["photos"] as? [Any], !photos.isEmpty else { return (record, 0) }
        var patched: [Any] = []
        var injected = 0
        for case var photo as [String: Any] in photos {
            if let name = photo["name"] as? String,
               let data = bytes(of: name, in: dir) {
                photo["b64"] = data.base64EncodedString()
                injected += 1
            }
            patched.append(photo)
        }
        var out = record
        out["photos"] = patched
        return (out, injected)
    }

    /// 只留文件名，去掉路径和 `..`（备份是外部文件，里面的名字不能信）
    static func safeName(_ name: String) -> String {
        let base = (name as NSString).lastPathComponent
            .replacingOccurrences(of: "/", with: "")
            .replacingOccurrences(of: "..", with: "")
        return base.hasPrefix(".") ? "" : base
    }
}
