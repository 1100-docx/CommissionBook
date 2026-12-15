import SwiftUI
import UserNotifications

@main
struct CommissionBookApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    /// 外观（浅色 / 暗色 / 跟随系统）
    ///
    /// ⚠️ 2026-12-03 修：设置页那个「外观」三选一**从重建起就是死的** ——
    ///    `AppAppearance` 和它的 `colorScheme` 都写好了，注释里也写着
    ///    「真正变颜色的是 App.swift 里那句 .preferredColorScheme」，
    ///    可 App.swift 里**根本没有那句话**。选了没反应，就是这个。
    @AppStorage(AppAppearance.key) private var appearanceRaw = AppAppearance.system.rawValue

    /// 主题颜色（2026-12-14 加，见 Theme.swift）。
    ///
    /// ⚠️ 2026-12-15 修：这里原来挂的是两句 `@AppStorage` —— `themeColor` 和
    ///    `themeCustomColor`。挂后者本意是「拖色盘时也重算」，可它**从没在 body 里被读过**：
    ///    `@AppStorage` 只把「这次 body 求值里读过的值」算作依赖，没读过等于没挂。
    ///    症状（逸风报的）：切到自定义之后再拖色盘，界面一动不动；先切到别的色再切回来
    ///    （那时 `themeRaw` 变了）才一下全变。
    ///    ⇒ 换成 `ThemeStore`：直接听 UserDefaults 变更 + `@Published` 往外推。
    /// 主色不在这儿算了 —— 挪到下面的 `ThemeScope`（它才读得到 `\.colorScheme`）。
    /// 见 `ThemeScope` 上面那段解释。

    init() {
        Haptics.migrateLegacySwitchIfNeeded()
        // 每周自动备份：注册 handler 并续排（开关开着才排）
        BackupScheduler.register()
        BackupScheduler.schedule()

        // ⚠️ 2026-12-03 挪走两件事（逸风：「顺序乱了，应该开屏显示隐私政策，依次是别的」）：
        //
        //   ① 原来在这里 `Task { await Reminders.askPermission() }` —— App 一 init 就
        //      弹系统的「允许通知吗」，**压在隐私政策前面**，把人劈头拦一下。
        //      现在挪到 RootTabView 的启动顺序里，等模式选完再问。
        //   ② 原来「你用这个 App 做什么？」那个模式弹窗挂在 WindowGroup 根上 ——
        //      它的层级比 RootTabView 里的全屏隐私门**还高**，会盖在政策上面。
        //      现在也交给 RootTabView 的顺序机，一次只说一件事。
    }

    var body: some Scene {
        WindowGroup {
            ThemeScope()
                .onOpenURL { url in
                    Backup.restore(from: url)
                }
                // 外观：一句话把整个 App 的深浅色定下来。
                // 「跟随系统」交出去的 nil 是**有意义的** —— 不是「没设」，是「听系统的」。
                .preferredColorScheme((AppAppearance(rawValue: appearanceRaw) ?? .system).colorScheme)
        }
    }
}

/// 把主色按「现在到底是浅色还是深色」算好，再往下递。
///
/// ⚠️ 2026-12-15 加：`ThemeChoice.accent` 不够用了 —— 「暗夜」那一套的深灰（#3D4554）
///    压在深色底上对比度只有 1.8:1，等于看不见，深色模式下要提亮一档（见 `accentInDark`）。
///    而「现在算浅色还是深色」只有**真正的 View** 读得到（`\.colorScheme`），
///    App 的 body 读不到 —— 所以放进这个 View，它正好在 `.preferredColorScheme(...)` 的下游。
private struct ThemeScope: View {
    @StateObject private var store = ThemeStore.shared
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let accent = store.accent(dark: scheme == .dark)
        RootTabView()
            // 主题颜色：一句 `.tint` 管住**系统控件**（开关 / 分段 / 导航返回箭头 /
            // 选择器 / 弹窗按钮），一句 `.environment(\.cbAccent, …)` 管住**我们自己写的**
            // 那些 `Color.accentColor`（已全换成 `cbAccent`）。
            // ⚠️ 两句都要。少了 `.tint`，系统控件还是蓝的；少了 environment，
            //    自绘的那些还是蓝的 —— 只换一半，看着像 bug。
            .tint(accent)
            .environment(\.cbAccent, accent)
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        // 全局点击震动那只「耳朵」——窗口这时还没建好，等一拍再挂（见 Haptics.installGlobalEar）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            Haptics.installGlobalEar()
            // 同一时机挂上「点空白处收键盘」（2026-12-09 加，筱樾要求）
            KeyboardDismiss.install()
        }
        return true
    }

    /// 每次回到前台再确认一遍：万一窗口被重建过（换场景 / 换图标），耳朵和收键盘都要跟着挂到新窗口上
    func applicationDidBecomeActive(_ application: UIApplication) {
        Haptics.installGlobalEar()
        KeyboardDismiss.install()
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
}
