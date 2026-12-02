//
//  CBAppState.swift   ·   全局状态（重建版）
//

import Foundation
import SwiftUI
import Combine

final class AppState: ObservableObject {

    @Published var commissions: [Commission] = []
    @Published var artistNotes: [String: String] = [:]
    @Published var phrases: [String] = []
    @Published var artistCategoryDefs: [CategoryDef] = []
    @Published var artistCategories: [String: String] = [:]
    @Published var clientCategoryDefs: [ClientCategoryDef] = []
    @Published var clientCategories: [String: String] = [:]

    /// 使用模式：两摞记录分开看，切换不动数据
    @Published var mode: AppMode = .buyer {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "appMode") }
    }

    private var suspendSave = false

    init() {
        mode = AppMode.from(UserDefaults.standard.string(forKey: "appMode"))
        reload()
    }

    // MARK: 读写

    func reload() {
        let f = LedgerStore.load()
        suspendSave = true
        commissions         = f.commissions
        artistNotes         = f.artistNotes
        phrases             = f.phrases.isEmpty ? AppState.defaultPhrases : f.phrases
        artistCategoryDefs  = f.artistCategoryDefs.isEmpty ? CategoryDef.defaults : f.artistCategoryDefs
        artistCategories    = f.artistCategories
        clientCategoryDefs  = f.clientCategoryDefs.isEmpty ? ClientCategoryDef.defaults : f.clientCategoryDefs
        clientCategories    = f.clientCategories
        suspendSave = false
    }

    private func persist() {
        guard !suspendSave else { return }
        var f = LedgerFile()
        f.commissions        = commissions
        f.artistNotes        = artistNotes
        f.phrases            = phrases
        f.artistCategoryDefs = artistCategoryDefs
        f.artistCategories   = artistCategories
        f.clientCategoryDefs = clientCategoryDefs
        f.clientCategories   = clientCategories
        LedgerStore.save(f)
    }

    // MARK: 当前模式的记录

    var current: [Commission] {
        commissions.filter { $0.mode == mode }
    }

    var active: [Commission] {
        current.filter { !$0.archived }
    }

    var archived: [Commission] {
        current.filter { $0.archived }
    }

    /// 按状态筛（nil = 全部）
    func list(status: CommissionStatus? = nil, search: String = "", showArchived: Bool = false) -> [Commission] {
        var out = showArchived ? archived : active
        if let status { out = out.filter { $0.status == status } }
        let q = search.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty {
            out = out.filter {
                $0.artist.localizedCaseInsensitiveContains(q)
                    || $0.title.localizedCaseInsensitiveContains(q)
                    || $0.note.localizedCaseInsensitiveContains(q)
                    || (artistNotes[$0.artist]?.localizedCaseInsensitiveContains(q) ?? false)
            }
        }
        // 有截止日的靠前（按截止日），其余按时间倒序
        return out.sorted { a, b in
            switch (a.deadline, b.deadline) {
            case let (x?, y?): return x < y
            case (_?, nil):    return true
            case (nil, _?):    return false
            default:           return a.date > b.date
            }
        }
    }

    // MARK: 增删改

    func upsert(_ item: Commission) {
        if let i = commissions.firstIndex(where: { $0.id == item.id }) {
            commissions[i] = item
        } else {
            commissions.append(item)
        }
        persist()
    }

    func delete(_ ids: Set<String>) {
        commissions.removeAll { ids.contains($0.id) }
        for id in ids {
            if let c = commissions.first(where: { $0.id == id }) {
                for p in c.photos { try? FileManager.default.removeItem(at: LedgerStore.photoDir.appendingPathComponent(p.name)) }
            }
        }
        persist()
    }

    func setArchived(_ ids: Set<String>, _ value: Bool) {
        for i in commissions.indices where ids.contains(commissions[i].id) {
            commissions[i].archived = value
        }
        persist()
    }

    func advance(_ item: Commission, forward: Bool) {
        guard let i = commissions.firstIndex(where: { $0.id == item.id }) else { return }
        let cur = commissions[i].status
        if forward, let n = cur.next { commissions[i].status = n }
        if !forward, let p = cur.previous { commissions[i].status = p }
        persist()
    }

    // MARK: 备注 / 分类

    func note(for name: String) -> String { artistNotes[name] ?? "" }

    func setNote(_ text: String, for name: String) {
        guard !name.isEmpty else { return }
        if text.isEmpty { artistNotes.removeValue(forKey: name) } else { artistNotes[name] = text }
        persist()
    }

    /// 出现过的对方名字（当前模式），按约过几次排序
    var otherNames: [String] {
        var count: [String: Int] = [:]
        for c in current where !c.artist.isEmpty {
            count[c.artist, default: 0] += 1
        }
        return count.keys.sorted { (count[$0] ?? 0) > (count[$1] ?? 0) || ((count[$0] ?? 0) == (count[$1] ?? 0) && $0 < $1) }
    }

    func categoryOf(_ name: String) -> String {
        let map = mode == .buyer ? artistCategories : clientCategories
        let fallback = mode == .buyer ? CategoryDef.regular : ClientCategoryDef.frequent
        return map[name] ?? fallback
    }

    func setCategory(_ id: String, for name: String) {
        if mode == .buyer { artistCategories[name] = id } else { clientCategories[name] = id }
        persist()
    }

    // MARK: 统计

    func sum(_ list: [Commission], _ key: (Commission) -> Double) -> Double {
        list.reduce(0) { $0 + key($1) }
    }

    /// 手上还有几单没交付
    var pendingCount: Int {
        active.filter { $0.status != .delivered }.count
    }

    // MARK: 常用语

    func addPhrase(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !phrases.contains(t) else { return }
        phrases.append(t)
        persist()
    }

    func removePhrase(_ s: String) {
        phrases.removeAll { $0 == s }
        persist()
    }

    // MARK: 分类清单（增删改）

    /// 分类清单单独存一次 —— 分类一改，界面上所有分组都要跟着变
    func saveCategories() {
        persist()
    }

    static let defaultPhrases = [
        "定金 50%，画完再付尾款",
        "稿子发你了，麻烦确认一下",
        "这两天在赶，进度我会同步",
    ]

    // MARK: 首次示例数据

    func seedIfNeeded() {
        guard commissions.isEmpty, !UserDefaults.standard.bool(forKey: "seeded") else { return }
        UserDefaults.standard.set(true, forKey: "seeded")

        var a = Commission()
        a.artist = String(localized: "示例 · 小蓝")
        a.title = "半身"
        a.total = 180
        a.deposit = 90
        a.status = .drawing
        a.deadline = Calendar.current.date(byAdding: .day, value: 3, to: Date())
        a.note = "示例数据，点右上角可以清掉"

        var b = Commission()
        b.artist = String(localized: "示例 · 白毛")
        b.title = "全身"
        b.total = 420
        b.deposit = 420
        b.status = .delivered
        b.archived = true

        commissions = [a, b]
        persist()
    }
}
