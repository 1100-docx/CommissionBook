//
//  Ledger.swift  ·  账本主页
//
//  一张卡两只手：
//    往右滑 → 催稿话术 · 分享 · 归档（拖到底：归档被拉长，松手自动归档）
//    往左滑 → 推进 · 退回 · 删除（拖到底：推进被拉长，松手自动推进一档）
//  推进到「已交付」→ 来一下小庆祝，进度条变绿。
//

import SwiftUI

// MARK: - 筛选 / 排序

enum LedgerFilter: String, CaseIterable, Identifiable {
    case ongoing, archived, all
    var id: String { rawValue }
    var label: String {
        switch self {
        case .ongoing:  return String(localized: "进行中")
        case .archived: return String(localized: "已归档")
        case .all:      return String(localized: "全部")
        }
    }
}

enum LedgerSort: String, CaseIterable, Identifiable {
    case byDeadline, byDate, byAmount
    var id: String { rawValue }
    var label: String {
        switch self {
        case .byDeadline: return String(localized: "截止日优先")
        case .byDate:     return String(localized: "按日期")
        case .byAmount:   return String(localized: "按金额")
        }
    }
}

// MARK: - 主页

struct LedgerScreen: View {
    @EnvironmentObject private var store: Store

    var embedded: Bool = false

    @State private var filter: LedgerFilter = .ongoing
    @State private var sort: LedgerSort = .byDeadline
    @State private var keyword = ""

    @State private var editing: Commission? = nil
    @State private var creating = false
    @State private var nudgeTarget: Commission? = nil
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var deleteTarget: Commission? = nil
    @State private var celebrate = false
    @State private var toast: String? = nil

    private var mode: AppMode { store.mode }

    private var rows: [Commission] {
        var list = store.commissions.filter { $0.mode == mode }
        switch filter {
        case .ongoing:  list = list.filter { !$0.archived }
        case .archived: list = list.filter { $0.archived }
        case .all:      break
        }
        if !keyword.isEmpty {
            let k = keyword.lowercased()
            list = list.filter {
                $0.artist.lowercased().contains(k)
                || $0.title.lowercased().contains(k)
                || $0.note.lowercased().contains(k)
            }
        }
        switch sort {
        case .byDeadline:
            list.sort { a, b in
                switch (a.deadline, b.deadline) {
                case let (x?, y?): return x < y
                case (_?, nil):    return true
                case (nil, _?):    return false
                case (nil, nil):   return a.date > b.date
                }
            }
        case .byDate:   list.sort { $0.date > $1.date }
        case .byAmount: list.sort { $0.total > $1.total }
        }
        return list
    }

    private var ongoing: [Commission] {
        store.commissions.filter { $0.mode == mode && !$0.archived }
    }
    private var totalSum: Double { ongoing.reduce(0) { $0 + $1.total } }
    private var paidSum: Double  { ongoing.reduce(0) { $0 + $1.deposit } }

    var body: some View {
        ZStack {
            content

            if let toast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(CBColor.chipActive, in: Capsule())
                        .padding(.bottom, 120)
                }
                .transition(.opacity)
                .allowsHitTesting(false)
            }

            CelebrateOverlay(show: celebrate) { celebrate = false }
        }
        .background(CBColor.bg)
        .sheet(item: $editing) { c in
            EditorSheet(original: c).environmentObject(store)
        }
        .sheet(isPresented: $creating) {
            EditorSheet(original: nil).environmentObject(store)
        }
        .sheet(item: $nudgeTarget) { c in
            NudgeSheet(commission: c, mode: mode) { tone in
                flash(String(format: String(localized: "已复制「%@」那段 ✓"), tone))
            }
        }
        .sheet(isPresented: $showShare) {
            #if os(iOS)
            ActivityView(items: shareItems)
            #endif
        }
        .alert(String(localized: "删除这一单？"),
               isPresented: Binding(get: { deleteTarget != nil },
                                    set: { if !$0 { deleteTarget = nil } })) {
            Button(String(localized: "删除"), role: .destructive) {
                if let c = deleteTarget {
                    store.delete([c.id])
                    Haptics.warning()
                    flash(String(localized: "已删除"))
                }
                deleteTarget = nil
            }
            Button(String(localized: "取消"), role: .cancel) { deleteTarget = nil }
        } message: {
            Text(String(localized: "删了就找不回来了。只是不想看它，用「归档」就行。"))
        }
    }

    // MARK: 内容

    private var content: some View {
        Group {
            if embedded {
                stack
            } else {
                ScrollView(showsIndicators: false) { stack }
            }
        }
    }

    private var stack: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            title
            searchBar
            summary
            filterBar
            records
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 120)
    }

    private var header: some View {
        HStack {
            Menu {
                Picker(String(localized: "排序"), selection: $sort) {
                    ForEach(LedgerSort.allCases) { s in
                        Text(s.label).tag(s)
                    }
                }
                Picker(String(localized: "显示"), selection: $filter) {
                    ForEach(LedgerFilter.allCases) { f in
                        Text(f.label).tag(f)
                    }
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.arrow.down")
                    Image(systemName: "slider.horizontal.3")
                }
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(CBColor.textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(CBColor.chip, in: Capsule())
            }

            Spacer()

            Button {
                creating = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(CBColor.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(CBColor.chip, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }

    private var title: some View {
        Text(String(localized: "约稿账本"))
            .font(.system(size: 34, weight: .bold))
            .foregroundStyle(CBColor.textPrimary)
            .padding(.top, 18)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(CBColor.textSecond)
            TextField("", text: $keyword, prompt: Text(Terms.searchHint(mode))
                .foregroundStyle(CBColor.textSecond))
                .font(.system(size: 16))
                .foregroundStyle(CBColor.textPrimary)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                .submitLabel(.search)
                .opacity(CBRenderMode.staticFields ? 0 : 1)
                .overlay(alignment: .leading) {
                    if CBRenderMode.staticFields {
                        Text(Terms.searchHint(mode))
                            .font(.system(size: 16))
                            .foregroundStyle(CBColor.textSecond)
                    }
                }
            if !keyword.isEmpty {
                Button { keyword = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CBColor.textSecond)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(CBColor.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.top, 20)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "进行中合计"))
                .font(.system(size: 13))
                .foregroundStyle(CBColor.textSecond)

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Terms.totalLabel(mode))
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                    Text(Money.text(totalSum))
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(CBColor.textPrimary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Text(Terms.paid(mode))
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                    Text(Money.text(paidSum))
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(CBColor.orange)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.top, 22)
    }

    private var filterBar: some View {
        HStack(spacing: 0) {
            ForEach(LedgerFilter.allCases) { f in
                let on = f == filter
                Text(f.label)
                    .font(.system(size: 15, weight: on ? .semibold : .regular))
                    .foregroundStyle(on ? CBColor.textPrimary : CBColor.textSecond)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if on { Capsule().fill(CBColor.chipActive) }
                    }
                    .contentShape(Capsule())
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.18)) { filter = f }
                    }
            }
        }
        .padding(4)
        .background(CBColor.chip, in: Capsule())
        .padding(.top, 22)
    }

    private var records: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Terms.record(mode))
                .font(.system(size: 13))
                .foregroundStyle(CBColor.textSecond)
                .padding(.top, 24)

            if rows.isEmpty {
                Text(mode.emptyText)
                    .font(.system(size: 15))
                    .foregroundStyle(CBColor.textSecond)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else {
                ForEach(rows) { c in
                    row(c)
                }
            }
        }
    }

    // MARK: 一张卡

    private func row(_ c: Commission) -> some View {
        SwipeCard(
            leading: leadingActions(c),
            trailing: trailingActions(c),
            onTap: { editing = c }
        ) {
            LedgerCardBody(commission: c, mode: mode)
        }
    }

    /// 右滑露出（从左到右，最后一颗贴卡片 = 归档）
    private func leadingActions(_ c: Commission) -> [SwipeAction] {
        [
            SwipeAction(id: "nudge",
                        title: Nudge.title(mode),
                        icon: "text.bubble",
                        tint: CBColor.accent,
                        fill: Color(red: 0.16, green: 0.44, blue: 0.93),
                        run: { nudgeTarget = c }),
            SwipeAction(id: "share",
                        title: String(localized: "分享"),
                        icon: "square.and.arrow.up",
                        tint: Color(red: 0.30, green: 0.82, blue: 0.60),
                        fill: Color(red: 0.10, green: 0.58, blue: 0.42),
                        run: { doShare(c) }),
            SwipeAction(id: "archive",
                        title: c.archived ? String(localized: "取消归档") : String(localized: "归档"),
                        icon: c.archived ? "tray.and.arrow.up" : "archivebox",
                        tint: CBColor.orange,
                        fill: Color(red: 0.90, green: 0.50, blue: 0.03),
                        stretches: true,
                        run: {
                            store.setArchived(c.id, !c.archived)
                            Haptics.success()
                            flash(c.archived ? String(localized: "已放回进行中")
                                             : String(localized: "已归档"))
                        }),
        ]
    }

    /// 左滑露出（从左到右，第一颗贴卡片 = 推进）
    private func trailingActions(_ c: Commission) -> [SwipeAction] {
        [
            SwipeAction(id: "advance",
                        title: String(localized: "推进"),
                        icon: "arrow.right",
                        tint: CBColor.accent,
                        fill: Color(red: 0.16, green: 0.44, blue: 0.93),
                        stretches: true,
                        run: { advance(c) }),
            SwipeAction(id: "retreat",
                        title: String(localized: "退回"),
                        icon: "arrow.left",
                        tint: CBColor.textSecond,
                        fill: Color(white: 0.34),
                        run: { retreat(c) }),
            SwipeAction(id: "delete",
                        title: String(localized: "删除"),
                        icon: "trash",
                        tint: CBColor.red,
                        fill: Color(red: 0.80, green: 0.16, blue: 0.14),
                        run: { deleteTarget = c }),
        ]
    }

    // MARK: 动作

    private func advance(_ c: Commission) {
        let wasDelivered = c.status == .delivered
        guard store.advance(c.id) else {
            flash(String(localized: "已经是最后一档"))
            return
        }
        if !wasDelivered, store.commissions.first(where: { $0.id == c.id })?.status == .delivered {
            celebrate = true
        } else if let n = c.status.next {
            flash(String(format: String(localized: "推进到%@"), Terms.status(n, mode)))
        }
    }

    private func retreat(_ c: Commission) {
        guard store.retreat(c.id) else {
            flash(String(localized: "已经是第一档"))
            return
        }
        if let p = c.status.previous {
            flash(String(format: String(localized: "退回一档 → %@"), Terms.status(p, mode)))
        }
    }

    private func doShare(_ c: Commission) {
        #if os(iOS)
        guard let img = shareCardImage(c, mode: mode) else { return }
        shareItems = [img]
        showShare = true
        #endif
    }

    private func flash(_ s: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = s }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
    }
}
