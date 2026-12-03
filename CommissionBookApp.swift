import SwiftUI
import UserNotifications

@main
struct CommissionBookApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @AppStorage(ModeStore.chosenKey) private var modeChosen = false
    @AppStorage(ModeStore.key) private var appModeRaw = AppMode.buyer.rawValue
    /// 外观（浅色 / 暗色 / 跟随系统）
    ///
    /// ⚠️ 2026-12-03 修：设置页那个「外观」三选一**从重建起就是死的** ——
    ///    `AppAppearance` 和它的 `colorScheme` 都写好了，注释里也写着
    ///    「真正变颜色的是 App.swift 里那句 .preferredColorScheme」，
    ///    可 App.swift 里**根本没有那句话**。选了没反应，就是这个。
    @AppStorage(AppAppearance.key) private var appearanceRaw = AppAppearance.system.rawValue

    init() {
        Haptics.migrateLegacySwitchIfNeeded()
        // 问通知权限（等权限问完再弹模式选择，顺序才不乱）
        Task { await Reminders.askPermission() }
        // 每周自动备份：注册 handler 并续排（开关开着才排）
        BackupScheduler.register()
        BackupScheduler.schedule()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                // 第一次打开：问买家 / 画师
                //
                // 2026-12-03 改：原来是自绘的一张「卡片蒙层」，逸风要**原生弹窗**。
                // 换成 .alert 之后白拿三样东西：系统的圆角卡片、系统的按钮排布、
                // 以及**不能被滑掉**（自绘那张能往下拽走，拽走就等于没选）。
                .alert(String(localized: "你用这个 App 做什么？"),
                       isPresented: Binding(get: { !modeChosen }, set: { _ in })) {
                    Button(String(localized: "买家 · 我约别人画")) {
                        choose(.buyer)
                    }
                    Button(String(localized: "画师 · 别人找我画")) {
                        choose(.artist)
                    }
                } message: {
                    Text(String(localized: "随时可以在设置里改，不会动任何数据。"))
                }
                .onOpenURL { url in
                    Backup.restore(from: url)
                }
                // 外观：一句话把整个 App 的深浅色定下来。
                // 「跟随系统」交出去的 nil 是**有意义的** —— 不是「没设」，是「听系统的」。
                .preferredColorScheme((AppAppearance(rawValue: appearanceRaw) ?? .system).colorScheme)
        }
    }

    private func choose(_ mode: AppMode) {
        appModeRaw = mode.rawValue
        modeChosen = true
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // 全局点击震动那只「耳朵」——窗口这时还没建好，等一拍再挂（见 Haptics.installGlobalEar）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            Haptics.installGlobalEar()
        }
        return true
    }

    /// 每次回到前台再确认一遍：万一窗口被重建过（换场景 / 换图标），耳朵要跟着挂到新窗口上
    func applicationDidBecomeActive(_ application: UIApplication) {
        Haptics.installGlobalEar()
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
}
