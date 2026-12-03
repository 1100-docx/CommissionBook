//
//  App.swift  ·  入口 + 底部导航
//

import SwiftUI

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

struct BottomBar: View {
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

// MARK: - 根视图

struct RootView: View {
    @StateObject private var store = Store()
    @State private var tab: AppTab = .ledger
    @State private var loaded = false

    var body: some View {
        ZStack(alignment: .bottom) {
            CBColor.bg.ignoresSafeArea()

            Group {
                switch tab {
                case .ledger:   LedgerScreen()
                case .artists:  ArtistsScreen()
                case .stats:    StatsScreen()
                case .settings: SettingsScreen()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            BottomBar(tab: $tab)
        }
        .environmentObject(store)
        .preferredColorScheme(.dark)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            store.load()
            Haptics.level = Haptics.level
        }
    }
}

@main
struct CommissionBookApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
