//
//  Artists.swift
//
//  画师 / 客户页（2026-12-03 按分类分组补回来）。
//
//  原版这一页是**按分类分段**的：常稿画师一档、模版画师一档、你自己加的排在后面，
//  点一档进去能看这一档里都有谁。重建成新工程时退化成了一个平列表，
//  分类那套也跟着没了 —— 逸风报的就是这个。
//

import SwiftUI
import PhotosUI

// MARK: - 画师 / 客户列表

struct ArtistListView: View {
    let items: [Commission]
    @Binding var allItems: [Commission]
    let mode: AppMode

    /// 分类清单（跟着设置里改立即变）
    @State private var defs: [(id: String, name: String, builtIn: Bool)] = []

    /// 这一摞里出现过的对方：名字 / 几单 / 一共多少钱（按钱倒序）
    private var people: [(name: String, count: Int, money: Double)] {
        let d = Dictionary(grouping: items) { $0.artist }
        return d.map { (name: $0.key.isEmpty ? mode.otherBlank : $0.key,
                        count: $0.value.count,
                        money: $0.value.reduce(0) { $0 + $1.total }) }
                .sorted { $0.money > $1.money }
    }

    /// 某一档里有谁
    private func rows(in categoryId: String) -> [(name: String, count: Int, money: Double)] {
        let blank = mode.otherBlank
        return people.filter { p in
            // 「未填画师」那种空名字不参与分类，统一落在第一档里（不然它会单独飘着）
            p.name == blank ? categoryId == (defs.first?.id ?? "") : CategoryStore.category(of: p.name, mode: mode) == categoryId
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if people.isEmpty {
                    ContentUnavailableView(mode.otherBlank, systemImage: "person.2",
                                           description: Text(String(localized: "记一单就有了")))
                }
                ForEach(defs, id: \.id) { d in
                    let group = rows(in: d.id)
                    if !group.isEmpty {
                        Section(d.name) {
                            ForEach(group, id: \.name) { g in
                                NavigationLink {
                                    ArtistDetailView(name: g.name, items: items,
                                                     allItems: $allItems, mode: mode)
                                } label: {
                                    HStack {
                                        AvatarCircle(name: g.name, size: 36)
                                        VStack(alignment: .leading) {
                                            Text(g.name).font(.headline)
                                            Text(String(localized: "\(g.count) 单"))
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(cbMoney(g.money))
                                            .font(.subheadline.bold()).monospacedDigit()
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(mode.other)
            .onAppear { defs = CategoryStore.defs(mode: mode) }
            .onReceive(NotificationCenter.default.publisher(for: CategoryStore.changed)) { _ in
                defs = CategoryStore.defs(mode: mode)
            }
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
    @State private var photoItems: [PhotosPickerItem] = []

    private var mine: [Commission] { items.filter { $0.artist == name } }

    var body: some View {
        List {
            // 分类（2026-12-03 补回来）：在这一页也能直接改档，不用回编辑单子
            if name != mode.otherBlank {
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
    }
}
