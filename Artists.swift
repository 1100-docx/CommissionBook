//
//  Artists.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 画师/客户列表（占位实现，功能等价）

struct ArtistListView: View {
    let items: [Commission]
    @Binding var allItems: [Commission]
    let mode: AppMode

    private var groups: [(name: String, count: Int, money: Double)] {
        let d = Dictionary(grouping: items) { $0.artist }
        return d.map { (name: $0.key.isEmpty ? mode.otherBlank : $0.key,
                        count: $0.value.count,
                        money: $0.value.reduce(0) { $0 + $1.total }) }
                .sorted { $0.money > $1.money }
    }

    var body: some View {
        NavigationStack {
            List {
                if groups.isEmpty {
                    ContentUnavailableView(mode.otherBlank, systemImage: "person.2",
                                           description: Text(String(localized: "记一单就有了")))
                }
                ForEach(groups, id: \.name) { g in
                    NavigationLink {
                        ArtistDetailView(name: g.name, items: items, allItems: $allItems, mode: mode)
                    } label: {
                        HStack {
                            AvatarCircle(name: g.name, size: 36)
                            VStack(alignment: .leading) {
                                Text(g.name).font(.headline)
                                Text(String(localized: "\(g.count) 单")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(cbMoney(g.money)).font(.subheadline.bold()).monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle(mode.other)
        }
    }
}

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
