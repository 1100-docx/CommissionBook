//
//  CBLedger.swift   ·   账本首页（重建版）
//
//  结构照安卓 `LedgerScreen.kt`：顶部模式切换 + 搜索 + 状态筛选胶囊 → 列表 → 底部统计条。
//

import SwiftUI

struct LedgerView: View {
    @EnvironmentObject var app: AppState

    @State private var search = ""
    @State private var filter: CommissionStatus? = nil
    @State private var showArchived = false
    @State private var editing: Commission? = nil
    @State private var showNew = false
    @State private var selection: Set<String> = []
    @State private var selectMode = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                modeBar
                searchBar
                statusBar
                list
            }
            .navigationTitle(String(localized: "账本"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(selectMode ? String(localized: "取消全选") : String(localized: "全选")) {
                        if selectMode { selection.removeAll() } else {
                            selection = Set(shown.map { $0.id })
                        }
                        selectMode.toggle()
                    }
                    .disabled(shown.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showNew) {
                EditorView(item: nil)
                    .environmentObject(app)
            }
            .sheet(item: $editing) { item in
                EditorView(item: item)
                    .environmentObject(app)
            }
            .confirmationDialog(String(localized: "删了就找不回来了"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(String(localized: "删除"), role: .destructive) {
                    app.delete(selection)
                    selection.removeAll()
                    selectMode = false
                }
                Button(String(localized: "取消"), role: .cancel) {}
            }
        }
    }

    private var shown: [Commission] {
        app.list(status: filter, search: search, showArchived: showArchived)
    }

    // MARK: 顶部：模式 + 归档

    private var modeBar: some View {
        HStack(spacing: 10) {
            ForEach(AppMode.allCases) { m in
                Button {
                    withAnimation(.snappy(duration: 0.18)) { app.mode = m }
                } label: {
                    Text(m.label)
                        .font(.subheadline.weight(app.mode == m ? .semibold : .regular))
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(app.mode == m ? Color.accentColor.opacity(0.15) : Color.clear,
                                    in: Capsule())
                        .foregroundStyle(app.mode == m ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            Button {
                withAnimation { showArchived.toggle(); filter = nil }
            } label: {
                Label(showArchived ? String(localized: "已归档") : String(localized: "进行中"),
                      systemImage: showArchived ? "archivebox.fill" : "tray.full")
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .foregroundStyle(showArchived ? Color.accentColor : Color.secondary)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    // MARK: 搜索

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(.footnote)
            TextField(Terms.searchHint(app.mode), text: $search)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !search.isEmpty {
                Button { search = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 9))
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    // MARK: 状态筛选

    private var statusBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(nil, String(localized: "全部"))
                ForEach(CommissionStatus.allCases) { s in
                    chip(s, Terms.status(s, app.mode))
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
    }

    private func chip(_ s: CommissionStatus?, _ title: String) -> some View {
        let on = filter == s
        return Button {
            withAnimation(.snappy(duration: 0.15)) { filter = on ? nil : s }
        } label: {
            Text(title)
                .font(.caption.weight(on ? .semibold : .regular))
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(on ? Color.accentColor.opacity(0.15) : Color(.secondarySystemFill), in: Capsule())
                .foregroundStyle(on ? Color.accentColor : Color.secondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: 列表

    private var list: some View {
        List {
            if shown.isEmpty {
                emptyView
            } else {
                ForEach(shown) { item in
                    row(item)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if selectMode {
                                if selection.contains(item.id) { selection.remove(item.id) } else { selection.insert(item.id) }
                            } else {
                                editing = item
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                app.delete([item.id])
                            } label: { Label(String(localized: "删除"), systemImage: "trash") }

                            Button {
                                app.setArchived([item.id], !item.archived)
                            } label: {
                                Label(item.archived ? String(localized: "放回去") : String(localized: "归档"),
                                      systemImage: item.archived ? "arrow.uturn.backward" : "archivebox")
                            }
                            .tint(.orange)
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                app.advance(item, forward: true)
                            } label: {
                                Label(String(localized: "推进 / 退回一档"), systemImage: "arrow.right")
                            }
                            .tint(.green)
                        }
                }
            }
        }
        .listStyle(.plain)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .overlay(alignment: .top) {
            if selectMode && !selection.isEmpty {
                HStack {
                    Text(String(localized: "已选 \(selection.count) 条"))
                        .font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label(String(localized: "删除"), systemImage: "trash").font(.footnote)
                    }
                }
                .padding(.horizontal).padding(.vertical, 6)
                .background(.thinMaterial)
            }
        }
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(.tertiary)
            Text(search.isEmpty ? app.mode.emptyText : String(localized: "没找到「\(search)」"))
                .foregroundStyle(.secondary)
            if search.isEmpty {
                Button(String(localized: "记一笔")) { showNew = true }.buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
        .listRowSeparator(.hidden)
    }

    private func row(_ item: Commission) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if selectMode {
                Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selection.contains(item.id) ? Color.accentColor : Color.secondary)
                    .padding(.top, 2)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(item.otherName(app.mode)).font(.body.weight(.medium))
                    Spacer()
                    Text(Money.text(item.total)).font(.body.weight(.semibold)).monospacedDigit()
                }
                HStack(spacing: 6) {
                    if !item.title.isEmpty {
                        Text(item.title).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(Terms.status(item.status, app.mode))
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(statusColor(item.status).opacity(0.15), in: Capsule())
                        .foregroundStyle(statusColor(item.status))
                    if item.unpaid > 0 {
                        Text("\(Terms.unpaid(app.mode)) \(Money.text(item.unpaid))")
                            .font(.caption2).foregroundStyle(.orange)
                    }
                    Spacer()
                    if let d = item.daysLeft() {
                        Text(daysText(d))
                            .font(.caption2)
                            .foregroundStyle(d < 0 ? .red : (d <= 3 ? .orange : .secondary))
                    }
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func daysText(_ d: Int) -> String {
        if d < 0 { return String(localized: "超期 \(abs(d)) 天") }
        if d == 0 { return String(localized: "今天截止") }
        return String(localized: "还剩 \(d) 天")
    }

    private func statusColor(_ s: CommissionStatus) -> Color {
        switch s {
        case .quoting:     return .secondary
        case .depositPaid: return .blue
        case .drawing:     return .orange
        case .delivered:   return .green
        }
    }

    // MARK: 底部合计

    private var bottomBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Terms.totalLabel(app.mode)).font(.caption2).foregroundStyle(.secondary)
                Text(Money.text(app.sum(shown, { $0.total })))
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Terms.unpaid(app.mode)).font(.caption2).foregroundStyle(.secondary)
                Text(Money.text(app.sum(shown, { $0.unpaid })))
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(app.sum(shown, { $0.unpaid }) > 0 ? .orange : .secondary)
            }
        }
        .padding(.horizontal).padding(.vertical, 8)
        .background(.bar)
    }
}
