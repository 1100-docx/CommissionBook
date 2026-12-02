//
//  CBApp.swift  ·  App 入口 + 全局状态 + 底部悬浮导航
//

import SwiftUI

// MARK: - 全局状态

@MainActor
final class CBState: ObservableObject {
    @Published var commissions: [Commission] = []
    @Published var mode: AppMode = .buyer

    init() {
        commissions = CBState.demo
    }

    /// 先把界面对出来用的假数据（跟截图那一屏一致）
    static var demo: [Commission] {
        let cal = Calendar.current
        let d = cal.date(from: DateComponents(year: 2026, month: 11, day: 16)) ?? Date()
        return [
            Commission(artist: "星辉 Xinghui", title: "无偿",
                       total: 0, deposit: 0,
                       status: .drawing, date: d),
        ]
    }
}

// MARK: - 底部导航

enum AppTab: String, CaseIterable, Identifiable {
    case ledger, artists, stats, settings

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .ledger:   return "doc.text.fill"
        case .artists:  return "person.2.fill"
        case .stats:    return "chart.pie.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var label: String {
        switch self {
        case .ledger:   return String(localized: "账本")
        case .artists:  return String(localized: "画师")
        case .stats:    return String(localized: "统计")
        case .settings: return String(localized: "设置")
        }
    }
}

struct CBBottomBar: View {
    @Binding var tab: AppTab

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { t in
                let on = t == tab
                Button {
                    withAnimation(.easeOut(duration: 0.18)) { tab = t }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: t.icon)
                            .font(.system(size: 18, weight: .medium))
                        Text(t.label)
                            .font(.system(size: 11, weight: on ? .semibold : .regular))
                    }
                    .foregroundStyle(on ? CBColor.accent : CBColor.textSecond)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(CBColor.chipActive)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(CBColor.chip, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }
}

// MARK: - 占位页

struct CBPlaceholder: View {
    let title: String
    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(CBColor.textPrimary)
            Text(String(localized: "还没做"))
                .font(.system(size: 15))
                .foregroundStyle(CBColor.textSecond)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CBColor.bg)
    }
}

// MARK: - 根视图

struct RootView: View {
    @StateObject private var state = CBState()
    @State private var tab: AppTab = .ledger

    var body: some View {
        ZStack(alignment: .bottom) {
            CBColor.bg.ignoresSafeArea()

            Group {
                switch tab {
                case .ledger:   LedgerScreen()
                case .artists:  CBPlaceholder(title: String(localized: "画师"))
                case .stats:    CBPlaceholder(title: String(localized: "统计"))
                case .settings: CBPlaceholder(title: String(localized: "设置"))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            CBBottomBar(tab: $tab)
        }
        .environmentObject(state)
        .preferredColorScheme(.dark)
    }
}

// MARK: - 入口

@main
struct CommissionBookApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
