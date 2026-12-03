//
//  Artists.swift  ·  画师 / 客户页
//
//  按名字归堆：一个人一张卡，多少单、一共多少钱、最近一次什么时候。
//  点开能看到这个人的每一单 + 联系方式小本子（备注）。
//

import SwiftUI

struct ArtistsScreen: View {
    @EnvironmentObject private var store: Store
    @State private var keyword = ""
    @State private var picked: String? = nil

    private var mode: AppMode { store.mode }

    private struct Group: Identifiable {
        let name: String
        let count: Int
        let total: Double
        let last: Date
        var id: String { name }
    }

    private var groups: [Group] {
        let list = store.commissions.filter { $0.mode == mode }
        var map: [String: [Commission]] = [:]
        for c in list {
            let key = c.artist.isEmpty ? Terms.otherBlank(mode) : c.artist
            map[key, default: []].append(c)
        }
        return map.map { name, items in
            Group(name: name,
                  count: items.count,
                  total: items.reduce(0) { $0 + $1.total },
                  last: items.map(\.date).max() ?? Date())
        }
        .filter { keyword.isEmpty || $0.name.localizedCaseInsensitiveContains(keyword) }
        .sorted { $0.total > $1.total }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Terms.other(mode) + String(localized: "们"))
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(CBColor.textPrimary)
                    .padding(.top, 12)

                searchBar

                Text("\(groups.count) 位")
                    .font(.system(size: 13))
                    .foregroundStyle(CBColor.textSecond)
                    .padding(.top, 18)

                VStack(spacing: 12) {
                    ForEach(groups) { g in
                        SoftCard(onTap: { picked = g.name }) {
                            HStack(spacing: 12) {
                                AvatarBubble(name: g.name, size: 44)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(g.name)
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(CBColor.textPrimary)
                                    Text("\(g.count) 单 · 最近 \(CBDate.text(g.last))")
                                        .font(.system(size: 12))
                                        .foregroundStyle(CBColor.textSecond)
                                }
                                Spacer()
                                Text(Money.text(g.total))
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundStyle(CBColor.textPrimary)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(CBColor.textFaint)
                            }
                        }
                    }
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(CBColor.bg)
        .sheet(item: Binding(get: { picked.map(ArtistKey.init) },
                             set: { picked = $0?.name })) { key in
            ArtistDetail(name: key.name).environmentObject(store)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(CBColor.textSecond)
            TextField("", text: $keyword, prompt: Text(String(localized: "搜名字或备注"))
                .foregroundStyle(CBColor.textSecond))
                .font(.system(size: 16))
                .foregroundStyle(CBColor.textPrimary)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(CBColor.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.top, 18)
    }
}

private struct ArtistKey: Identifiable {
    let name: String
    var id: String { name }
}

// MARK: - 一个人的详情

struct ArtistDetail: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let name: String

    @State private var note: String = ""

    private var mode: AppMode { store.mode }
    private var items: [Commission] {
        store.commissions.filter {
            $0.mode == mode && ($0.artist.isEmpty ? Terms.otherBlank(mode) : $0.artist) == name
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 14) {
                        AvatarBubble(name: name, size: 56)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name)
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(CBColor.textPrimary)
                            Text("\(items.count) 单 · 合计 \(Money.text(items.reduce(0) { $0 + $1.total }))")
                                .font(.system(size: 13))
                                .foregroundStyle(CBColor.textSecond)
                        }
                        Spacer()
                    }
                    .padding(.top, 8)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(String(localized: "联系方式 / 备注"))
                            .font(.system(size: 13))
                            .foregroundStyle(CBColor.textSecond)
                        TextField(String(localized: "QQ / 微信 / 平台 ID"),
                                  text: $note, axis: .vertical)
                            .lineLimit(1...4)
                            .font(.system(size: 15))
                            .foregroundStyle(CBColor.textPrimary)
                            .padding(12)
                            .background(CBColor.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .onChange(of: note) { _, v in
                                store.artistNotes[name] = v
                            }
                    }

                    Text(Terms.record(mode))
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                        .padding(.top, 4)

                    ForEach(items) { c in
                        LedgerCardBody(commission: c, mode: mode)
                            .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .background(CBColor.bg)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
        }
        .onAppear { note = store.artistNotes[name] ?? "" }
    }
}
