//
//  CBLedger.swift  ·  账本主界面
//
//  照着截图一像素一像素对：顶栏两颗按钮 → 大标题 → 搜索框 → 进行中合计卡片
//  → 三个筛选标签 → 约稿记录列表 → 底部悬浮导航
//

import SwiftUI

// MARK: - 筛选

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

// MARK: - 主界面

struct LedgerScreen: View {
    @EnvironmentObject private var state: CBState

    /// 离屏渲染（ImageRenderer）时 ScrollView 不会铺内容，用这个开关直出 VStack
    var embedded: Bool = false

    @State private var filter: LedgerFilter = .ongoing
    @State private var keyword: String = ""

    private var rows: [Commission] {
        state.commissions.filter { c in
            switch filter {
            case .ongoing:  if c.archived { return false }
            case .archived: if !c.archived { return false }
            case .all:      break
            }
            guard !keyword.isEmpty else { return true }
            let k = keyword.lowercased()
            return c.artist.lowercased().contains(k)
                || c.title.lowercased().contains(k)
                || c.note.lowercased().contains(k)
        }
    }

    /// 进行中合计：只算没归档的
    private var ongoing: [Commission] { state.commissions.filter { !$0.archived } }
    private var totalSum: Double   { ongoing.reduce(0) { $0 + $1.total } }
    private var paidSum: Double    { ongoing.reduce(0) { $0 + $1.deposit } }

    var body: some View {
        Group {
            if embedded {
                content
            } else {
                ScrollView(showsIndicators: false) { content }
            }
        }
        .background(CBColor.bg)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            title
            searchBar
            summary
            filterBar
            records
        }
        .padding(.horizontal, 20)
        // 给底部悬浮导航让位
        .padding(.bottom, 120)
    }

    // MARK: 顶栏

    private var header: some View {
        HStack {
            Button {
                // TODO: 排序 / 筛选面板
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
                // TODO: 新增约稿
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(CBColor.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(CBColor.chip, in: Circle())
            }
        }
        .padding(.top, 8)
    }

    private var title: some View {
        Text(String(localized: "约稿账本"))
            .font(.system(size: 34, weight: .bold))
            .foregroundStyle(CBColor.textPrimary)
            .padding(.top, 18)
    }

    // MARK: 搜索

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(CBColor.textSecond)
            TextField("", text: $keyword, prompt: Text(Terms.searchHint(.buyer) )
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
                        Text(Terms.searchHint(.buyer))
                            .font(.system(size: 16))
                            .foregroundStyle(CBColor.textSecond)
                    }
                }
            if !keyword.isEmpty {
                Button { keyword = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CBColor.textSecond)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(CBColor.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.top, 20)
    }

    // MARK: 进行中合计

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "进行中合计"))
                .font(.system(size: 13))
                .foregroundStyle(CBColor.textSecond)

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(Terms.totalLabel(.buyer))
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                    Text(Money.text(totalSum))
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(CBColor.textPrimary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    Text(Terms.paid(.buyer))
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

    // MARK: 筛选标签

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
                        if on {
                            Capsule().fill(CBColor.chipActive)
                        }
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

    // MARK: 记录列表

    private var records: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Terms.record(.buyer))
                .font(.system(size: 13))
                .foregroundStyle(CBColor.textSecond)
                .padding(.top, 24)

            if rows.isEmpty {
                Text(AppMode.buyer.emptyText)
                    .font(.system(size: 15))
                    .foregroundStyle(CBColor.textSecond)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            } else {
                ForEach(rows) { c in
                    LedgerRow(commission: c, mode: .buyer)
                }
            }
        }
    }
}

// MARK: - 一条记录

struct LedgerRow: View {
    let commission: Commission
    let mode: AppMode

    private var displayName: String {
        commission.artist.isEmpty ? Terms.otherBlank(mode) : commission.artist
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                CBAvatar(name: displayName, size: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text(displayName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(CBColor.textPrimary)
                        .lineLimit(1)
                    if !commission.title.isEmpty {
                        Text(commission.title)
                            .font(.system(size: 13))
                            .foregroundStyle(CBColor.textSecond)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                CBStatusPill(text: Terms.status(commission.status, mode))
            }

            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 14) {
                    Text("\(String(localized: "总价")) \(Money.text(commission.total))")
                        .font(.system(size: 15))
                        .foregroundStyle(CBColor.textPrimary)
                    Text("\(Terms.paid(mode)) \(Money.text(commission.deposit))")
                        .font(.system(size: 15))
                        .foregroundStyle(CBColor.orange)
                }
                Spacer(minLength: 8)
                Text(CBDate.text(commission.date))
                    .font(.system(size: 13))
                    .foregroundStyle(CBColor.textSecond)
            }

            CBProgressBar(stage: commission.status.stageIndex + 1)
        }
        .padding(16)
        .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
