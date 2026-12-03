//
//  Categories.swift
//
//  画师分类 / 客户分类（2026-12-03 补回来）。
//
//  逸风报：「设置页画师（或客户）页画师（或客户）分类也没了」——
//  原版 3.9.48 里这是三件套：设置里「分类管理」管清单、画师页按分类分组、
//  编辑单子时能给对方标一个分类。重建成新工程时整块丢了，这里按原版口径补回。
//
//  口径（跟安卓一字不差）：
//    · 清单里那两档**内置**分类只能改名、不能删 —— 它们是「没标过」和
//      「分类被删了」的落点。删掉就没人接得住了。
//    · 归属表存的是**分类 id，不是名字**：所以改个名只动清单一条，归属全跟着走。
//    · 删分类**不删记录**，只是把归属回落到第一档内置分类。
//

import SwiftUI

// MARK: - 表单定义

/// 画师分类。预置 `regular` / `template` 两档。
struct CategoryDef: Codable, Identifiable, Hashable {
    var id: String
    var name: String

    static let regular = "regular"
    static let template = "template"

    var isBuiltIn: Bool { id == Self.regular || id == Self.template }

    static func newId() -> String {
        "c" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)
    }

    static var defaults: [CategoryDef] {
        [
            CategoryDef(id: regular,  name: String(localized: "常稿画师")),
            CategoryDef(id: template, name: String(localized: "模版画师")),
        ]
    }
}

/// 客户分类。预置 `frequent` / `infrequent` 两档。
struct ClientCategoryDef: Codable, Identifiable, Hashable {
    var id: String
    var name: String

    static let frequent = "frequent"
    static let infrequent = "infrequent"

    var isBuiltIn: Bool { id == Self.frequent || id == Self.infrequent }

    static func newId() -> String {
        "c" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)
    }

    static var defaults: [ClientCategoryDef] {
        [
            ClientCategoryDef(id: frequent,   name: String(localized: "常约客户")),
            ClientCategoryDef(id: infrequent, name: String(localized: "不常约客户")),
        ]
    }
}

// MARK: - 存盘

/// 整份分类数据（清单 + 归属）
///
/// ⚠️ 单独一个 `categories.json`，**不塞进 commissions.json** ——
///    那个文件是两端互导的账本本体，多塞键容易在安卓那边被当成脏数据。
///    备份（`Backup.makePayload`）会把这份摊平进导出的 JSON，形状仍是原版那份。
struct CategoryData: Codable, Equatable {
    var artistDefs: [CategoryDef] = CategoryDef.defaults
    /// `{ "画师名": "分类 id" }`
    var artistMap: [String: String] = [:]
    var clientDefs: [ClientCategoryDef] = ClientCategoryDef.defaults
    var clientMap: [String: String] = [:]

    enum CodingKeys: String, CodingKey {
        case artistDefs = "artistCategoryDefs"
        case artistMap = "artistCategories"
        case clientDefs = "clientCategoryDefs"
        case clientMap = "clientCategories"
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let a = try c.decodeIfPresent([CategoryDef].self, forKey: .artistDefs) ?? []
        let b = try c.decodeIfPresent([ClientCategoryDef].self, forKey: .clientDefs) ?? []
        // 清单空了就补默认那两档 —— 少了内置档，「没标过」的人就没地方落
        artistDefs = a.isEmpty ? CategoryDef.defaults : a
        clientDefs = b.isEmpty ? ClientCategoryDef.defaults : b
        artistMap = try c.decodeIfPresent([String: String].self, forKey: .artistMap) ?? [:]
        clientMap = try c.decodeIfPresent([String: String].self, forKey: .clientMap) ?? [:]
    }
}

enum CategoryStore {
    static let changed = Notification.Name("com.yifeng.commissionbook.categoriesChanged")

    static var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("categories.json")
    }

    static func load() -> CategoryData {
        guard let data = try? Data(contentsOf: fileURL),
              let d = try? JSONDecoder().decode(CategoryData.self, from: data) else {
            return CategoryData()
        }
        return d
    }

    static func save(_ d: CategoryData) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        guard let data = try? enc.encode(d) else { return }
        try? data.write(to: fileURL, options: .atomic)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    // MARK: 按模式取那一套

    /// 当前模式下「有几个分类、各叫什么」（画师模式取客户那套，按原版口径）
    static func defs(mode: AppMode) -> [(id: String, name: String, builtIn: Bool)] {
        let d = load()
        return mode == .buyer
            ? d.artistDefs.map { ($0.id, $0.name, $0.isBuiltIn) }
            : d.clientDefs.map { ($0.id, $0.name, $0.isBuiltIn) }
    }

    /// 某个「对方」属于哪一档；没标过 / 标的那档被删了 → 回落到第一档内置分类
    static func category(of name: String, mode: AppMode) -> String {
        let d = load()
        if mode == .buyer {
            let known = Set(d.artistDefs.map(\.id))
            if let id = d.artistMap[name], known.contains(id) { return id }
            return CategoryDef.regular
        } else {
            let known = Set(d.clientDefs.map(\.id))
            if let id = d.clientMap[name], known.contains(id) { return id }
            return ClientCategoryDef.frequent
        }
    }

    static func setCategory(_ id: String, for name: String, mode: AppMode) {
        guard !name.isEmpty else { return }
        var d = load()
        if mode == .buyer { d.artistMap[name] = id } else { d.clientMap[name] = id }
        save(d)
    }

    // MARK: 清单增删改

    static func add(name: String, mode: AppMode) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        var d = load()
        if mode == .buyer {
            d.artistDefs.append(CategoryDef(id: CategoryDef.newId(), name: n))
        } else {
            d.clientDefs.append(ClientCategoryDef(id: ClientCategoryDef.newId(), name: n))
        }
        save(d)
    }

    static func rename(id: String, to name: String, mode: AppMode) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        var d = load()
        if mode == .buyer {
            if let i = d.artistDefs.firstIndex(where: { $0.id == id }) { d.artistDefs[i].name = n }
        } else {
            if let i = d.clientDefs.firstIndex(where: { $0.id == id }) { d.clientDefs[i].name = n }
        }
        save(d)
    }

    /// ⚠️ 删分类**不删记录**，归属自动回落（`category(of:)` 找不到 id 就给第一档）
    static func remove(id: String, mode: AppMode) {
        var d = load()
        if mode == .buyer {
            d.artistDefs.removeAll { $0.id == id && !$0.isBuiltIn }
        } else {
            d.clientDefs.removeAll { $0.id == id && !$0.isBuiltIn }
        }
        save(d)
    }
}

// MARK: - 分类管理页（设置 → 分类）

/// ⚠️ 自己不套 NavigationStack —— 它是被设置页 `NavigationLink` 推进去的，
///    再套一层会出来两条导航栏。
struct CategoryManagerView: View {
    let mode: AppMode

    @Environment(\.dismiss) private var dismiss
    @State private var defs: [(id: String, name: String, builtIn: Bool)] = []
    @State private var editingId: String?
    @State private var editingName = ""
    @State private var newName = ""
    @State private var askRemove: (id: String, name: String)?

    private var headerWord: String {
        mode == .buyer ? String(localized: "画师分类") : String(localized: "客户分类")
    }

    /// 每个「对方」出现了几次 —— 清单右边那个数字（自己从盘上数，不麻烦外面传）
    private var nameCounts: [String: Int] {
        var c: [String: Int] = [:]
        for it in Storage.load() where it.mode == mode && !it.artist.isEmpty {
            c[it.artist, default: 0] += 1
        }
        return c
    }

    var body: some View {
        List {
            Section {
                ForEach(defs, id: \.id) { d in
                    HStack {
                        Text(d.name)
                        Spacer()
                        if d.builtIn {
                            Text(String(localized: "内置"))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Text(verbatim: "\(count(d.id))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        editingId = d.id
                        editingName = d.name
                    }
                    .swipeActions {
                        if !d.builtIn {
                            Button(role: .destructive) {
                                askRemove = (d.id, d.name)
                            } label: {
                                Label(String(localized: "删除"), systemImage: "trash")
                            }
                        }
                    }
                }
            } footer: {
                Text(String(localized: "内置那两档是「没标过」和「分类被删了」的落点，所以只能改名不能删。点一项可以改名。"))
            }

            Section {
                HStack {
                    TextField(String(localized: "新分类名字"), text: $newName)
                    Button(String(localized: "加")) {
                        CategoryStore.add(name: newName, mode: mode)
                        newName = ""
                        reload()
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                Text(String(localized: "分类只是给你自己看的分组，删了不会动任何一条记录。"))
            }
        }
        .navigationTitle(headerWord)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        // 改名
        .alert(String(localized: "改名字"), isPresented: Binding(
            get: { editingId != nil },
            set: { if !$0 { editingId = nil } }
        )) {
            TextField(String(localized: "分类名字"), text: $editingName)
            Button(String(localized: "取消"), role: .cancel) { editingId = nil }
            Button(String(localized: "保存")) {
                if let id = editingId { CategoryStore.rename(id: id, to: editingName, mode: mode) }
                editingId = nil
                reload()
            }
        }
        // 删之前问一句
        .alert(String(localized: "删掉这个分类？"),
               isPresented: Binding(get: { askRemove != nil }, set: { if !$0 { askRemove = nil } }),
               presenting: askRemove) { item in
            Button(String(localized: "删除"), role: .destructive) {
                CategoryStore.remove(id: item.id, mode: mode)
                askRemove = nil
                reload()
            }
            Button(String(localized: "取消"), role: .cancel) { askRemove = nil }
        } message: { _ in
            Text(String(localized: "记录不会删，只是它们会回到第一档。"))
        }
    }

    private func reload() {
        defs = CategoryStore.defs(mode: mode)
    }

    /// 这一档里挂着几个「对方」
    private func count(_ id: String) -> Int {
        nameCounts.reduce(0) { partial, pair in
            partial + (CategoryStore.category(of: pair.key, mode: mode) == id ? pair.value : 0)
        }
    }
}

// MARK: - 编辑单子时用的「分类」选择行

/// 摆在编辑表单里：给对方标一个分类。
/// 名字还没填的时候界面那边不显示 —— 分类是**挂在名字上**的，没名字没处挂。
struct CategoryPickerRow: View {
    let name: String
    let mode: AppMode

    @State private var defs: [(id: String, name: String, builtIn: Bool)] = []
    @State private var selected = ""

    var body: some View {
        Picker(String(localized: "分类"), selection: $selected) {
            ForEach(defs, id: \.id) { d in
                Text(d.name).tag(d.id)
            }
        }
        .onAppear(perform: reload)
        .onChange(of: name) { _, _ in reload() }
        .onChange(of: selected) { _, v in
            guard !name.isEmpty, !v.isEmpty else { return }
            CategoryStore.setCategory(v, for: name, mode: mode)
        }
        .onReceive(NotificationCenter.default.publisher(for: CategoryStore.changed)) { _ in
            reload()
        }
    }

    private func reload() {
        defs = CategoryStore.defs(mode: mode)
        let cur = CategoryStore.category(of: name, mode: mode)
        if cur != selected { selected = cur }
    }
}
