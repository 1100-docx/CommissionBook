//
//  Store.swift  ·  存盘 + 全局状态
//
//  落盘口径照安卓：
//    - 备份是 {"commissions":[…], "artistNotes":{…}, "artistAvatars":{…}} 一份 JSON
//    - 日期走 JSONEncoder 默认（Swift 参考日期秒数 2001-01-01 UTC），安卓那边专门对齐了
//    - 空列表不写带时间戳的备份（避免「恢复出一份空的」那个老事故）
//

import Foundation
import SwiftUI

@MainActor
final class Store: ObservableObject {

    // MARK: 数据

    @Published var commissions: [Commission] = [] { didSet { scheduleSave() } }
    @Published var artistNotes: [String: String] = [:] { didSet { scheduleSave() } }
    @Published var artistAvatars: [String: String] = [:] { didSet { scheduleSave() } }
    @Published var phrases: [String] = [] { didSet { scheduleSave() } }
    @Published var mode: AppMode = .buyer { didSet { UserDefaults.standard.set(mode.rawValue, forKey: "cb.mode") } }
    @Published var remindersOn: Bool = false { didSet { UserDefaults.standard.set(remindersOn, forKey: "cb.reminders") } }
    @Published var reminderHour: Int = 19 { didSet { UserDefaults.standard.set(reminderHour, forKey: "cb.reminderHour") } }

    private var saveTask: Task<Void, Never>?

    // MARK: 路径

    nonisolated static var docs: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    nonisolated static var dataURL: URL { docs.appendingPathComponent("commissionbook.json") }
    nonisolated static var backupDir: URL { docs.appendingPathComponent("backups", isDirectory: true) }

    // MARK: 读写

    struct Payload: Codable {
        var commissions: [Commission]
        var artistNotes: [String: String]
        var artistAvatars: [String: String]
    }

    func load() {
        mode = AppMode.from(UserDefaults.standard.string(forKey: "cb.mode"))
        remindersOn = UserDefaults.standard.bool(forKey: "cb.reminders")
        let h = UserDefaults.standard.object(forKey: "cb.reminderHour") as? Int
        reminderHour = h ?? 19

        if let data = try? Data(contentsOf: Self.dataURL),
           let p = try? JSONDecoder().decode(Payload.self, from: data) {
            commissions = p.commissions
            artistNotes = p.artistNotes
            artistAvatars = p.artistAvatars
        }
        if let arr = UserDefaults.standard.stringArray(forKey: "cb.phrases") {
            phrases = arr
        } else {
            phrases = Self.defaultPhrases
        }
        if commissions.isEmpty { seed() }
    }

    private func seed() {
        let cal = Calendar.current
        let today = Date()
        var a = Commission(artist: "示例 · 小蓝", title: "半身头像", total: 180, deposit: 90,
                           status: .drawing, date: today)
        a.deadline = cal.date(byAdding: .day, value: 3, to: today)
        var b = Commission(artist: "示例 · 白毛", title: "全身立绘", total: 420, deposit: 420,
                           status: .delivered, date: cal.date(byAdding: .day, value: -20, to: today)!)
        b.archived = true
        commissions = [a, b]
    }

    /// 拖 250ms 合并写盘，避免连续改动反复落盘
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        let p = Payload(commissions: commissions, artistNotes: artistNotes, artistAvatars: artistAvatars)
        guard let data = try? JSONEncoder().encode(p) else { return }
        try? data.write(to: Self.dataURL, options: .atomic)
        UserDefaults.standard.set(phrases, forKey: "cb.phrases")
    }

    // MARK: 增删改

    func upsert(_ c: Commission) {
        if let i = commissions.firstIndex(where: { $0.id == c.id }) {
            commissions[i] = c
        } else {
            commissions.append(c)
        }
    }

    func delete(_ ids: Set<String>) {
        commissions.removeAll { ids.contains($0.id) }
    }

    func setArchived(_ id: String, _ v: Bool) {
        guard let i = commissions.firstIndex(where: { $0.id == id }) else { return }
        commissions[i].archived = v
    }

    /// 推进一档；已经到「已交付」就返回 false
    @discardableResult
    func advance(_ id: String) -> Bool {
        guard let i = commissions.firstIndex(where: { $0.id == id }),
              let next = commissions[i].status.next else { return false }
        commissions[i].status = next
        return true
    }

    /// 退回一档
    @discardableResult
    func retreat(_ id: String) -> Bool {
        guard let i = commissions.firstIndex(where: { $0.id == id }),
              let prev = commissions[i].status.previous else { return false }
        commissions[i].status = prev
        return true
    }

    // MARK: 查询

    func items(for mode: AppMode) -> [Commission] {
        commissions.filter { $0.mode == mode }
    }

    static let defaultPhrases: [String] = [
        "定金已收到，我这边排进档期啦～",
        "草稿好了，有不满意的地方随时说，改到你满意为止。",
        "已经交稿啦，尾款方便的时候结一下就好～",
    ]
}
