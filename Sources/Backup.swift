//
//  Backup.swift  ·  备份导出 / 恢复
//
//  老事故（2026-09-29 数据全没了）的三条加固，一条都不能少：
//    ① 空列表**不写**带时间戳的备份（否则「最新那份」可能是空的，恢复出个空账本）
//    ② 恢复时**给一张候选单自己挑**，不是闷头取最新
//    ③ 备份留最近 20 份，不轻易物理删掉旧快照
//

import Foundation

struct BackupPayload: Codable {
    var commissions: [Commission]
    var artistNotes: [String: String]
    var artistAvatars: [String: String]
}

enum Backup {

    static var dir: URL {
        let d = Store.docs.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return f
    }()

    /// 导出：空账本直接返回 nil（不写空备份）
    @discardableResult
    static func export(_ commissions: [Commission],
                       notes: [String: String],
                       avatars: [String: String]) -> URL? {
        guard !commissions.isEmpty else { return nil }
        let p = BackupPayload(commissions: commissions, artistNotes: notes, artistAvatars: avatars)
        guard let data = try? JSONEncoder().encode(p) else { return nil }
        let url = dir.appendingPathComponent("约稿账本备份-\(stamp.string(from: Date())).json")
        try? data.write(to: url, options: .atomic)
        prune()
        return url
    }

    /// 候选备份（新的在前）
    static func candidates() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
    }

    static func count(in url: URL) -> Int {
        guard let data = try? Data(contentsOf: url),
              let p = try? JSONDecoder().decode(BackupPayload.self, from: data) else { return 0 }
        return p.commissions.count
    }

    static func read(_ url: URL) -> BackupPayload? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(BackupPayload.self, from: data)
    }

    /// 只留最近 20 份
    private static func prune() {
        let list = candidates()
        guard list.count > 20 else { return }
        for old in list.dropFirst(20) {
            try? FileManager.default.removeItem(at: old)
        }
    }
}
