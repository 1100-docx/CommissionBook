import Foundation
import CryptoKit
import CommonCrypto

/// 一份可挑的备份候选
struct BackupCandidate: Identifiable {
    let id = UUID()
    let url: URL
    let count: Int?
    /// 加密备份标「要密码」
    let encrypted: Bool
    /// 文件修改时间（列表里显示的时间）
    let modified: Date
    /// 空备份（0 条），列表里标橙色提醒别选
    var isEmpty: Bool { (count ?? 0) == 0 }
}

/// 备份与恢复
enum Backup {
    /// App 文档目录下的备份文件夹
    static var folder: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let f = dir.appendingPathComponent("约稿账本备份", isDirectory: true)
        if !FileManager.default.fileExists(atPath: f.path) {
            try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        }
        return f
    }

    static var snapshotURL: URL { folder.appendingPathComponent("最新快照.json") }

    private static func stamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }

    /// 写出一份备份文件（manual = true 时带时间戳文件名）
    @discardableResult
    static func makeFile(manual: Bool) -> URL? {
        let items = Storage.load()
        let payload = makePayload(items)
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]) else { return nil }
        let url = manual ? folder.appendingPathComponent("约稿账本-\(stamp()).json") : snapshotURL
        return (try? data.write(to: url, options: .atomic)) == nil ? nil : url
    }

    /// 刷新固定名快照（职责：让文件夹在「文件」App 里显出来）
    @discardableResult
    static func refreshSnapshot() -> URL? { makeFile(manual: false) }

    static func makePayload(_ items: [Commission]) -> [String: Any] {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .deferredToDate
        let data = (try? enc.encode(items)) ?? Data()
        let arr = (try? JSONSerialization.jsonObject(with: data)) as? [Any] ?? []
        // 分类（2026-12-03 补回来）：之前这四行是写死的空值 ——
        // 备份出去等于把分类全丢了。现在摊真数据进去，形状跟原版/安卓一致。
        let cat = CategoryStore.load()
        var payload: [String: Any] = [
            "commissions": arr,
            "artistNotes": Storage.loadNotes(),
            "artistAvatars": AvatarStore.allBase64(),
            "phrases": PhraseBook.load(),
            "artistPhotos": [:],
            "artistCategories": cat.artistMap,
            "artistCategoryDefs": jsonArray(cat.artistDefs),
            "clientCategories": cat.clientMap,
            "clientCategoryDefs": jsonArray(cat.clientDefs),
        ]
        if BackupCrypto.hasPassword {
            payload["isSealed"] = true
            payload["encrypted"] = true
        }
        return payload
    }

    /// 把一串 Codable 转成 JSONSerialization 能吃的数组
    private static func jsonArray<T: Encodable>(_ value: T) -> Any {
        let enc = JSONEncoder()
        guard let d = try? enc.encode(value),
              let o = try? JSONSerialization.jsonObject(with: d) else { return [] }
        return o
    }

    /// 列出所有候选备份（固定名快照排除；按时间倒序）
    ///
    /// ⚠️ 2026-12-03 修（逸风：「文件夹里有一个文件，但是识别不到」）：
    ///
    ///   ① **只扫了备份子文件夹**。界面上写的是「「文件」App → 我的 iPhone →
    ///      约稿账本，把备份拖进去」—— 那一层其实是 App 的 Documents 根目录，
    ///      不是 `约稿账本备份/` 子文件夹。拖进根目录的文件永远扫不到。
    ///      现在**两层都扫**。
    ///   ② 解析失败直接 `continue` 悄悄丢掉。可 `restore(from:)` 明明支持
    ///      光秃秃的数组（老版本 / 安卓直接导的那份）—— 那种文件在列表里
    ///      根本看不见。现在照样列出来（条数显示「读不出来」，点它会有提示）。
    ///   ③ 加密备份原来也只当读不出来。现在先试着自己解一遍，解得开就报条数。
    static func candidates() -> [BackupCandidate] {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        // App 自己的家底，不是备份，别混进候选单里
        let internalNames: Set<String> = ["commissions.json", "artistNotes.json",
                                         "categories.json", "crashlog.json"]

        var urls: [URL] = []
        // ① 备份子文件夹（固定名快照不算候选 —— 它只是给「文件」App 显形用的）
        if let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) {
            for n in names where n.lowercased().hasSuffix(".json")
                && n != snapshotURL.lastPathComponent {
                urls.append(folder.appendingPathComponent(n))
            }
        }
        // ② Documents 根目录 —— 「文件」App 里显示成「约稿账本」的就是这一层
        if let names = try? FileManager.default.contentsOfDirectory(atPath: docs.path) {
            for n in names where n.lowercased().hasSuffix(".json")
                && !internalNames.contains(n) {
                urls.append(docs.appendingPathComponent(n))
            }
        }
        // 去重（保险）
        var seen = Set<String>()
        urls = urls.filter { seen.insert($0.standardizedFileURL.path).inserted }

        var out: [BackupCandidate] = []
        for url in urls {
            guard let data = try? Data(contentsOf: url) else { continue }
            let json = try? JSONSerialization.jsonObject(with: data)

            var count: Int?
            var encrypted = false
            if let obj = json as? [String: Any] {
                encrypted = obj["encrypted"] as? Bool ?? false
                if let arr = obj["commissions"] as? [Any] {
                    count = arr.count
                } else if let cipher = obj["ciphertext"] as? String {
                    // 加密备份：能解开就报条数，解不开就老实说读不出来
                    if let plain = BackupCrypto.decrypt(cipher),
                       let inner = (try? JSONSerialization.jsonObject(with: plain)) as? [String: Any],
                       let arr = inner["commissions"] as? [Any] {
                        count = arr.count
                    }
                }
            } else if let arr = json as? [Any] {
                // 光秃秃的数组（老版本 / 安卓直接导的）—— 这种也算备份
                count = arr.count
            }
            // 完全解析不出来：count 留 nil，照样进列表（否则用户以为文件被吞了）

            let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                ?? (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate)
                ?? .distantPast
            out.append(BackupCandidate(url: url, count: count, encrypted: encrypted, modified: mod))
        }
        return out.sorted { $0.modified > $1.modified }
    }

    /// 从某份备份恢复，返回恢复了几条；读不出来返回 nil
    @discardableResult
    static func restore(from url: URL) -> Int? {
        guard let data = try? Data(contentsOf: url),
              var obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        // 加密备份（若设过密码）
        if obj["encrypted"] as? Bool == true, let cipher = obj["ciphertext"] as? String {
            guard let plain = BackupCrypto.decrypt(cipher),
                  let inner = (try? JSONSerialization.jsonObject(with: plain)) as? [String: Any] else { return nil }
            obj = inner
        }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .deferredToDate
        let items: [Commission]
        if let arr = obj["commissions"] as? [Any],
           let arrData = try? JSONSerialization.data(withJSONObject: arr) {
            items = (try? dec.decode([Commission].self, from: arrData)) ?? []
        } else if let arr = (try? JSONSerialization.jsonObject(with: data)) as? [Any],
                  let arrData = try? JSONSerialization.data(withJSONObject: arr) {
            items = (try? dec.decode([Commission].self, from: arrData)) ?? []
        } else { return nil }
        Storage.save(items)
        if let notes = obj["artistNotes"] as? [String: String] { Storage.saveNotes(notes) }
        // 分类（2026-12-03 补回来）：备份里有分类就一起恢复。
        // ⚠️ 只在备份**确实带了**分类键时才动本地的 categories.json ——
        //    老备份没有这四个键，无脑解码会拿到一份默认值，把本地分类冲掉。
        let hasCategories = obj["artistCategoryDefs"] != nil || obj["clientCategoryDefs"] != nil
            || obj["artistCategories"] != nil || obj["clientCategories"] != nil
        if hasCategories,
           let catData = try? JSONSerialization.data(withJSONObject: obj),
           let cat = try? JSONDecoder().decode(CategoryData.self, from: catData) {
            CategoryStore.save(cat)
        }
        // 头像（2026-12-03）：备份里有就整份覆盖。同样只在**确实带了这个键**时才动，
        // 老备份没有 `artistAvatars`，无脑覆盖会把本地头像清空。
        if let avatars = obj["artistAvatars"] as? [String: String] {
            AvatarStore.replaceAll(avatars)
        }
        // 通知界面重新读盘（不然还显示内存里那份旧的）
        NotificationCenter.default.post(name: .dataRestored, object: nil)
        return items.count
    }
}

/// 备份加密：AES-256-GCM + PBKDF2 20 万次（跟安卓版同一套格式）
enum BackupCrypto {
    static var hasPassword: Bool {
        !(UserDefaults.standard.string(forKey: "backupPassword") ?? "").isEmpty
    }

    static func decrypt(_ base64: String) -> Data? {
        guard let password = UserDefaults.standard.string(forKey: "backupPassword"),
              let raw = Data(base64Encoded: base64) else { return nil }
        // 格式：salt(16) | iv(12) | ciphertext+tag
        guard raw.count > 28 else { return nil }
        let salt = raw.prefix(16)
        let iv = raw.dropFirst(16).prefix(12)
        let cipher = raw.dropFirst(28)
        let tag = cipher.suffix(16)
        let body = cipher.dropLast(16)
        let key = SymmetricKey(data: pbkdf2(password: password, salt: salt))
        return try? AES.GCM.open(AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: body, tag: tag), using: key)
    }

    private static func pbkdf2(password: String, salt: Data) -> SymmetricKey {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = password.withCString { pwd in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pwd, strlen(pwd),
                                 [UInt8](salt), salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                 200_000, &bytes, 32)
        }
        return SymmetricKey(data: Data(bytes))
    }
}

// MARK: - 恢复完成通知

extension Notification.Name {
    static let dataRestored = Notification.Name("com.yifeng.commissionbook.dataRestored")
}
