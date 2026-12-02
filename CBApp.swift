//
//  CBApp.swift   ·   重建版入口
//

import SwiftUI

@main
struct CommissionBookApp: App {
    @StateObject private var app = AppState()
    @StateObject private var gate = LockGate()
    @Environment(\.scenePhase) private var scenePhase

    @State private var showPolicy = Privacy.needsConsent

    init() {
        Haptics.migrateLegacySwitchIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootTabView()
                    .environmentObject(app)

                // 切到后台时盖一层 —— 不然任务切换器能截到账本内容，锁屏白做
                if scenePhase != .active {
                    PrivacyShield()
                }

                if gate.locked {
                    LockScreen {
                        withAnimation { gate.locked = false }
                    }
                    .background(.regularMaterial)
                }
            }
            .sheet(isPresented: $showPolicy) {
                PrivacyPolicyView(needsAgree: true) { showPolicy = false }
            }
            .task {
                app.reload()
                app.seedIfNeeded()
                gate.lockIfNeeded()
                Reminder.resync(app.active, mode: app.mode)
            }
            .onReceive(NotificationCenter.default.publisher(for: .ledgerReloaded)) { _ in
                app.reload()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { gate.lockIfNeeded() }
            }
        }
    }
}

/// 后台遮罩：只有一个 App 图标 + 名字，什么都不露
struct PrivacyShield: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.regularMaterial).ignoresSafeArea()
            VStack(spacing: 12) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 42))
                    .foregroundStyle(.secondary)
                Text("约稿账本").font(.headline).foregroundStyle(.secondary)
            }
        }
        .transition(.opacity)
    }
}

struct RootTabView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        TabView {
            LedgerView()
                .tabItem { Label(String(localized: "账本"), systemImage: "book") }

            ArtistsView()
                .tabItem { Label(Terms.other(app.mode), systemImage: "person.2") }

            StatsView()
                .tabItem { Label(String(localized: "统计"), systemImage: "chart.bar") }

            SettingsView()
                .tabItem { Label(String(localized: "设置"), systemImage: "gearshape") }
        }
    }
}
