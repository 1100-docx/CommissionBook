import Foundation

/// 存盘：一份 JSON 数组放在 App 的 Documents 目录
enum Storage {
    static var dataURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("commissions.json")
    }

    static var notesURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("artistNotes.json")
    }

    static func load() -> [Commission] {
        guard let data = try? Data(contentsOf: dataURL),
              let text = String(data: data, encoding: .utf8) else {
            let seed = sampleCommissions()
            save(seed)
            DemoStore.forget()
            DemoStore.save(ids: seed.map { $0.id })
            return seed
        }
        do {
            return try decodeAnyCommissionJSON(text)
        } catch {
            // 读不出来绝不静默返回空表 —— 先把原件改名留底
            let backup = dataURL.deletingLastPathComponent()
                .appendingPathComponent("commissions-读不出来-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: dataURL, to: backup)
            return []
        }
    }

    static func save(_ items: [Commission]) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        // 与安卓 SwiftDate / 原 iOS 备份一致：2001-01-01 起的秒数
        enc.dateEncodingStrategy = .deferredToDate
        guard let data = try? enc.encode(items) else { return }
        try? data.write(to: dataURL, options: .atomic)
    }

    /// 兼容两种格式：光秃秃数组 / 带 artistNotes 的备份对象
    static func decodeAnyCommissionJSON(_ text: String) throws -> [Commission] {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .deferredToDate
        let d = Data(text.utf8)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("[") {
            return try dec.decode([Commission].self, from: d)
        }
        struct Root: Decodable { let commissions: [Commission]? }
        return (try dec.decode(Root.self, from: d)).commissions ?? []
    }

    static func loadNotes() -> [String: String] {
        guard let data = try? Data(contentsOf: notesURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            // 兜底：从 commissions.json 里找（iOS 备份是一份文件装全部）
            guard let data = try? Data(contentsOf: dataURL),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let notes = obj["artistNotes"] as? [String: String] else { return [:] }
            return notes
        }
        return obj
    }

    static func saveNotes(_ notes: [String: String]) {
        guard let data = try? JSONSerialization.data(withJSONObject: notes, options: [.prettyPrinted]) else { return }
        try? data.write(to: notesURL, options: .atomic)
    }

    // MARK: - 联系方式（2026-12-08 加，双端同键 `contacts`）
    //
    // 名字 → 一段联系方式，跟 artistNotes 一个路数，按名字挂。
    // 为什么不并进备注：备注是「随便写点什么」，联系方式是「要能一眼找到怎么联系」，
    // 新建条目时点完名字就能顺手补上，不用专门跑到画师页建档。

    static var contactsURL: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return dir.appendingPathComponent("artistContacts.json")
    }

    static func loadContacts() -> [String: String] {
        guard let data = try? Data(contentsOf: contactsURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            // 兜底：从 commissions.json 里找（一份文件装全部的备份里带着 contacts）
            guard let data = try? Data(contentsOf: dataURL),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let m = obj["contacts"] as? [String: String] else { return [:] }
            return m
        }
        return obj
    }

    static func saveContacts(_ m: [String: String]) {
        guard let data = try? JSONSerialization.data(withJSONObject: m, options: [.prettyPrinted]) else { return }
        try? data.write(to: contactsURL, options: .atomic)
    }

    /// 按名字查联系方式（2026-12-31 加）。
    ///
    /// ⚠️ 为什么要它：以前各处都是 `loadContacts()[name]`，**只认一模一样的写法**。
    ///    名字里多一个空格、大小写不同（"Sora" / "sora"）就查不到 —— 看着就是
    ///    「联系方式不见了」。查的时候统一走这里，宽松一点。
    ///    没有这条（或存的是空串）→ nil。
    static func contact(for name: String) -> String? {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        let m = loadContacts()
        if let v = m[key], !v.isEmpty { return v }
        for (k, v) in m where k.caseInsensitiveCompare(key) == .orderedSame && !v.isEmpty { return v }
        return nil
    }

    /// **只改一个人**的联系方式 —— 从盘上读最新的、改一个键、写回去。
    ///
    /// ⚠️⚠️ 2026-12-31 修（逸风报的：「存了联系方式过一段时间会自动消失」）：
    ///    以前是 `commitContact()` 拿**进表单那一刻读的 `contactsMap` 快照**，
    ///    `var m = contactsMap; m[name] = v; saveContacts(m)` —— 整份写回去。
    ///    只要这个快照是旧的（表单开着的时候别处写过、或者上一次写了以后缓存没跟上），
    ///    这一下就把**之后新存进来的联系人全抹了**。
    ///    ⇒ 现在一律「读-改-写」，绝不整份覆盖别人。
    ///    `value` 空串 = 删掉这个人的联系方式。
    static func setContact(_ value: String, for name: String) {
        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        let val = value.trimmingCharacters(in: .whitespacesAndNewlines)
        var m = loadContacts()
        // 已经有一个只差大小写/空格的写法 → 改那一条，别再新建一份（免得同一个人两条记录）
        let realKey = m.keys.first { $0.caseInsensitiveCompare(key) == .orderedSame } ?? key
        let old = m[realKey] ?? ""
        guard val != old else { return }
        if val.isEmpty { m.removeValue(forKey: realKey) } else { m[realKey] = val }
        saveContacts(m)
    }

    static func sampleCommissions() -> [Commission] {
        var a = Commission()
        a.artist = String(localized: "示例 · 蓝莓")
        a.title = String(localized: "示例 · 全身立绘")
        a.total = 300; a.deposit = 150; a.status = .drawing
        a.deadline = Date().addingTimeInterval(10 * 86400)
        var b = Commission()
        b.artist = String(localized: "示例 · 白茶")
        b.title = String(localized: "示例 · Q版")
        b.total = 80; b.deposit = 80; b.status = .delivered
        b.date = Date().addingTimeInterval(-12 * 86400)
        return [a, b]
    }
}

// MARK: - 示例数据的 id（单开一个键，不动备份格式）

enum DemoStore {
    static let key = "demoIds"
    static var ids: Set<UUID> {
        Set((UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",")
            .compactMap { UUID(uuidString: String($0)) })
    }
    static func save(ids: [UUID]) {
        UserDefaults.standard.set(ids.map { $0.uuidString }.joined(separator: ","), forKey: key)
    }
    static func forget() { UserDefaults.standard.removeObject(forKey: key) }
}
