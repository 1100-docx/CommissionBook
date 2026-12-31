//
//  Artists.swift
//
//  画师 / 客户页（2026-12-03 按逸风的截图重做）。
//
//  截图里的样子：
//    · 大标题「画师」，左上角一颗圆形的「排序」按钮（上下箭头）
//    · 每档分类是一段：段头是灰色的分类名，右边一枚蓝色箭头
//      —— 收起来的显示「蓝色的人数 + ›」，展开的显示「⌄」
//    · 每一行：圆头像 + 名字（粗）+「约过 N 次 最近 9月26日」+ 右边金额 + ›
//
//  ⚠️ 顶栏那颗排序按钮和账本页那颗是同一个意思（左边箭头换排序），
//     只是这一页排的是「人」，不是「单子」。
//

import SwiftUI
import PhotosUI

// MARK: - 一个「对方」的汇总

struct ArtistSummary: Identifiable {
    let name: String
    let count: Int
    let money: Double
    /// 最近一次下单是哪天
    let latest: Date

    var id: String { name }

    /// 「最近 9月26日」
    var latestText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日"
        return String(localized: "最近 \(f.string(from: latest))")
    }
}

// MARK: - 排序

enum PersonSort: String, CaseIterable, Identifiable {
    case recent, money, count, name

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recent: return String(localized: "最近约稿")
        case .money:  return String(localized: "金额从高到低")
        case .count:  return String(localized: "约稿次数")
        case .name:   return String(localized: "名字")
        }
    }

    func apply(_ list: [ArtistSummary]) -> [ArtistSummary] {
        switch self {
        case .recent: return list.sorted { $0.latest > $1.latest }
        case .money:  return list.sorted { $0.money > $1.money }
        case .count:  return list.sorted { $0.count > $1.count }
        // 名字：中英文混着排，用 localizedStandard 才不会把英文全丢到最前面
        case .name:   return list.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }
}

// MARK: - 画师 / 客户列表

struct ArtistListView: View {
    let items: [Commission]
    @Binding var allItems: [Commission]
    let mode: AppMode

    /// 分类清单（设置里一改，这里立刻跟着变）
    @State private var defs: [(id: String, name: String, builtIn: Bool)] = []
    @State private var sort: PersonSort = .recent
    /// 哪几档被收起来了（默认全展开 —— 收起来是用户自己的动作）
    @State private var collapsed: Set<String> = []

    /// 搜索框里打的字（2026-12-03 加）
    @State private var search = ""

    /// 正在搜吗
    private var searching: Bool {
        !search.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// 搜到的人：**名字、备注、联系方式三样都能搜**
    /// （备注里常写常用价、脾气；联系方式是 2026-12-08 拆出去的**另一本小册子**
    ///   `artistContacts.json` / `Storage.loadContacts()`，跟 `artistNotes` 不是一个文件 ——
    ///   2026-12-14 之前只查了前两样，所以填在「联系方式」里的电话/微信/QQ 搜不到。）
    private var hits: [ArtistSummary] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let notes = Storage.loadNotes()
        return sort.apply(everybody).filter { p in
            p.name.localizedCaseInsensitiveContains(q)
                || (notes[p.name] ?? "").localizedCaseInsensitiveContains(q)
                // ⚠️ 2026-12-31：走 Storage.contact（容忍大小写 / 首尾空格）——
                //    原来 `contacts[p.name]` 要求写法一模一样，差一点就搜不到
                || (Storage.contact(for: p.name) ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    /// 搜索时的结果段（不分档平铺 —— 分档会把一个人拆到好几段里，反而难找）
    @ViewBuilder private var searchSection: some View {
        if hits.isEmpty {
            ContentUnavailableView.search(text: search)
        } else {
            Section {
                ForEach(hits) { g in
                    NavigationLink {
                        ArtistDetailView(name: g.name, items: items,
                                         allItems: $allItems, mode: mode)
                    } label: {
                        row(g)
                    }
                }
            } header: {
                Text(String(localized: "找到 \(hits.count) 位"))
            }
        }
    }

    /// 这一摞里出现过的对方，按名字归堆
    private var everybody: [ArtistSummary] {
        let blank = mode.otherBlank
        let grouped = Dictionary(grouping: items) { $0.artist }
        return grouped.map { name, list in
            ArtistSummary(name: name.isEmpty ? blank : name,
                          count: list.count,
                          money: list.reduce(0) { $0 + $1.total },
                          latest: list.map(\.date).max() ?? .distantPast)
        }
    }

    /// 某一档里有谁
    private func rows(in categoryId: String) -> [ArtistSummary] {
        let blank = mode.otherBlank
        let first = defs.first?.id ?? ""
        return everybody.filter { p in
            // 「未填画师」那种空名字不参与分类，固定在**第一档**里 ——
            // 不然它会因为没有归属而彻底消失（原版 grouped() 也是这个落点）
            p.name == blank
                ? categoryId == first
                : CategoryStore.category(of: p.name, mode: mode) == categoryId
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // 搜索中：只留结果段，分档那套整块收走
                if searching {
                    searchSection
                }

                if !searching {
                if everybody.isEmpty {
                    ContentUnavailableView(mode.otherBlank, systemImage: "person.2",
                                           description: Text(String(localized: "记一单就有了")))
                }

                ForEach(defs, id: \.id) { d in
                    let group = sort.apply(rows(in: d.id))
                    let isFolded = collapsed.contains(d.id)

                    // ⚠️ 2026-12-03 晚（逸风：「没有画师/客户的话就不显示分类了呀」）：
                    //    这一档里一个人都没有 → **整段不显示**，不留空段头、也不留
                    //    「这一档还没有画师」那行字。空清单就该是空清单。
                    if !group.isEmpty {
                        Section {
                            if !isFolded {
                                ForEach(group) { g in
                                    NavigationLink {
                                        ArtistDetailView(name: g.name, items: items,
                                                         allItems: $allItems, mode: mode)
                                    } label: {
                                        row(g)
                                    }
                                }
                            }
                        } header: {
                            header(d, count: group.count, isFolded: isFolded)
                        }
                    }
                }
                }   // ← if !searching
            }
            .navigationTitle(mode.other)
            // 搜索（2026-12-03 加）。.always：这页不刷屏，搜索框常驻更好找
            .searchable(text: $search,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: mode.searchHint)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .onAppear { defs = CategoryStore.defs(mode: mode) }
            .onReceive(NotificationCenter.default.publisher(for: CategoryStore.changed)) { _ in
                defs = CategoryStore.defs(mode: mode)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // 排序：点这颗箭头换一种排法（照账本页那颗的写法）
                    Menu {
                        Picker(String(localized: "排序"), selection: $sort) {
                            ForEach(PersonSort.allCases) { s in
                                Text(s.label).tag(s)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                }
            }
            .animation(.snappy(duration: 0.24), value: sort)
            .animation(.snappy(duration: 0.24), value: collapsed)
        }
    }

    // MARK: 段头

    private func header(_ d: (id: String, name: String, builtIn: Bool),
                        count: Int, isFolded: Bool) -> some View {
        Button {
            if isFolded { collapsed.remove(d.id) } else { collapsed.insert(d.id) }
        } label: {
            HStack(spacing: 6) {
                Text(d.name)
                Spacer()
                if isFolded {
                    // 收起来了才报人数 —— 展开着的时候数字就在下面的行里，不用重复报
                    Text(verbatim: "\(count)")
                        .font(.subheadline)
                        .foregroundStyle(.tint)
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        // ⚠️ 2026-12-03：逸风「小箭头要跟数字一样大」——
                        //    原来这里是 caption2，比数字小一号，看着像配错的对。
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                } else {
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: 一行

    private func row(_ g: ArtistSummary) -> some View {
        HStack(spacing: 12) {
            AvatarCircle(name: g.name, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(g.name).font(.headline)
                HStack(spacing: 6) {
                    Text(String(localized: "约过 \(g.count) 次"))
                    Text(g.latestText)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(cbMoney(g.money))
                .font(.subheadline.bold())
                .monospacedDigit()
        }
    }
}

// MARK: - 单个画师 / 客户的详情

struct ArtistDetailView: View {
    let name: String
    let items: [Commission]
    @Binding var allItems: [Commission]
    let mode: AppMode
    @State private var notes = ""
    /// 「联系方式」那块点复制之后短暂显示「已复制」（2026-12-09 加）
    @State private var copiedContact = false
    @State private var photoItems: [PhotosPickerItem] = []
    /// 换头像：系统图片选择器挑一张（不用相册权限）
    @State private var pickedAvatar: PhotosPickerItem?

    private var mine: [Commission] { items.filter { $0.artist == name } }

    var body: some View {
        List {
            // 头像（2026-12-03 新做）：挂在名字上，这个人的每一条约稿都跟着用
            if name != mode.otherBlank {
                Section {
                    HStack(spacing: 14) {
                        AvatarCircle(name: name, size: 64)
                        VStack(alignment: .leading, spacing: 8) {
                            PhotosPicker(selection: $pickedAvatar, matching: .images) {
                                Label(String(localized: "换个头像"), systemImage: "photo")
                            }
                            if AvatarStore.hasCustom(name) {
                                Button(role: .destructive) {
                                    AvatarStore.set(image: nil, for: name)
                                } label: {
                                    Label(String(localized: "移除头像"), systemImage: "trash")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text(String(localized: "头像"))
                } footer: {
                    Text(String(localized: "头像挂在名字上 —— 设一次，这个人的每一条约稿都带上它。换手机时头像也跟着备份走。"))
                }

                Section {
                    CategoryPickerRow(name: name, mode: mode)
                }
            }
            Section(String(localized: "备注")) {
                TextEditor(text: $notes)
                    .frame(minHeight: 80)
                    .onAppear { notes = Storage.loadNotes()[name] ?? "" }
                    .onChange(of: notes) { _, v in
                        var n = Storage.loadNotes(); n[name] = v; Storage.saveNotes(n)
                    }
            }
            // 联系方式（2026-12-09 加，筱樾：编辑条目时填的联系方式，详情页看不到）
            //
            // ⚠️ 为什么以前看不到：联系方式是按「人」单独存的一本小册子
            //    （`artistContacts.json` / `Storage.loadContacts()`），
            //    而上面那块「备注」读的是**另一份**（`artistNotes`）—— 这一页从没读过联系方式。
            //    所以在编辑条目里填的联系方式，只进了它自己那个文件，详情页根本不知道。
            //
            // ⚠️ 2026-12-09 定的规矩（筱樾选的方案 A）：**这里只读、可点复制，不做输入框。**
            //    编辑入口统一留在「编辑条目」那个表单里。两个地方都能改同一份数据，
            //    迟早出现「哪边是新的」这种烂问题。
            let contact = (Storage.contact(for: name) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !contact.isEmpty {
                Section {
                    HStack(alignment: .top) {
                        Text(contact)
                            .font(.callout)
                            .textSelection(.enabled)
                        Spacer(minLength: 8)
                        Button {
                            UIPasteboard.general.string = contact
                            copiedContact = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
                                copiedContact = false
                            }
                        } label: {
                            Text(copiedContact ? String(localized: "已复制") : String(localized: "复制"))
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                    }
                } header: {
                    Text(String(localized: "联系方式"))
                } footer: {
                    Text(String(localized: "只读 —— 要改请去「编辑条目」的联系方式那一栏。"))
                }
            }
            // 图片备注（2026-12-06 加）：安卓早就有，iOS 一直缺 —— 见 ArtistPhotoNote.swift
            if name != mode.otherBlank {
                Section {
                    ArtistPhotoStrip(artist: name)
                } header: {
                    Text(String(localized: "图片备注"))
                } footer: {
                    Text(String(localized: "图挂在名字上，导出备份会一起打包，换手机也不丢。"))
                }
            }
            Section(String(localized: "记录")) {
                ForEach(mine) { c in
                    VStack(alignment: .leading) {
                        Text(c.title).font(.subheadline.bold())
                        HStack {
                            Text(cbMoney(c.total)).foregroundStyle(.secondary)
                            Text(c.status.label).font(.caption).foregroundStyle(c.status.color)
                        }
                    }
                }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        // 挑完图 → 压一压存进 AvatarStore（存完会发通知，列表和这一页的头像圆一起换）
        .onChange(of: pickedAvatar) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let ui = UIImage(data: data) {
                    AvatarStore.set(image: ui, for: name)
                }
                pickedAvatar = nil
            }
        }
    }
}
