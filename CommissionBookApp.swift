import SwiftUI
import UserNotifications

@main
struct CommissionBookApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @AppStorage("lockEnabled") private var lockEnabled = true
    @AppStorage(ModeStore.chosenKey) private var modeChosen = false
    @AppStorage(ModeStore.key) private var appModeRaw = AppMode.buyer.rawValue
    @State private var unlocked = false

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
            ZStack {
                RootTabView()

                // 第一次打开：问买家 / 画师
                if !modeChosen {
                    ModePickerSheet { chosen in
                        appModeRaw = chosen.rawValue
                        modeChosen = true
                    }
                }

                // 锁屏盖在最上层
                if lockEnabled && Passcode.isSet && !unlocked {
                    PasscodeLockScreen { unlocked = true }
                }
            }
            .onOpenURL { url in
                Backup.restore(from: url)
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
}

// MARK: - 首次模式选择

struct ModePickerSheet: View {
    let onChoose: (AppMode) -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea()
            VStack(spacing: 24) {
                Text(String(localized: "你用这个 App 做什么？")).font(.title2.bold())
                Text(String(localized: "随时可以在设置里改，不会动任何数据。"))
                    .font(.subheadline).foregroundStyle(.secondary)
                Button {
                    onChoose(.buyer)
                } label: {
                    VStack {
                        Image(systemName: "cart").font(.title)
                        Text(String(localized: "买家 · 我约别人画")).bold()
                    }.frame(maxWidth: .infinity).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
                Button {
                    onChoose(.artist)
                } label: {
                    VStack {
                        Image(systemName: "paintbrush").font(.title)
                        Text(String(localized: "画师 · 别人找我画")).bold()
                    }.frame(maxWidth: .infinity).padding().background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(30)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(30)
        }
    }
}
