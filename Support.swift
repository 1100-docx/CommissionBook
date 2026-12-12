import Foundation
import SwiftUI
import UserNotifications
import UIKit
import LocalAuthentication
import BackgroundTasks

// MARK: - 已交付自动归档（2026-12-08 加，逸风提的）

/// 一个单子推到「已交付」就自动收进归档，账本页少一条。
///
/// ⚠️ **默认是开的**，所以不能用 `UserDefaults.standard.bool(forKey:)` 读 ——
///    没存过这个键时它返回 false，会把「默认开」读成「关」。
///    这里用 `object(forKey:) == nil` 判断「从没设置过」→ 当 true。
/// ⚠️ 跟安卓同一个键名（autoArchiveDelivered），两端口径一致。
/// ⚠️ 只在**刚变成**已交付那一刻自动归档：改别的字段、或他自己手动解除归档之后，
///    都不会被再塞回去（不然「放回列表」这个动作等于没有）。
enum AutoArchive {
    static let key = "autoArchiveDelivered"

    static var enabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: key) == nil { return true }
            return UserDefaults.standard.bool(forKey: key)
        }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// 这次改动是不是「刚刚变成已交付」—— 是的话要不要顺手归档
    static func shouldArchive(from old: CommissionStatus?, to new: CommissionStatus) -> Bool {
        new == .delivered && old != .delivered && enabled
    }
}

// MARK: - 每周自动备份排期
/// 设置页的开关直接写 UserDefaults（key: autoBackupEnabled），
/// 这里提供 schedule()/cancel() 供开关变化时手动调用。
enum BackupScheduler {
    static let taskID = "com.yifeng.commissionbook.autobackup"
    static let enabledKey = "autoBackupEnabled"

    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// 注册后台任务 handler（在 App 启动时调用一次）
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
            guard let processing = task as? BGProcessingTask else { task.setTaskCompleted(success: false); return }
            processing.expirationHandler = { task.setTaskCompleted(success: false) }
            // 充电 + 空闲时系统才唤起，这里做一次快照备份
            Backup.refreshSnapshot()
            task.setTaskCompleted(success: true)
            // 续排下一周
            schedule()
        }
    }

    /// 排一次每周备份（要求充电、网络不限）
    static func schedule() {
        guard enabled else { return }
        let request = BGProcessingTaskRequest(identifier: taskID)
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = true
        request.earliestBeginDate = Date(timeIntervalSinceNow: 7 * 24 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func cancel() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
    }
}

// MARK: - 使用模式 / 帮助引导

enum ModeStore {
    static let key = "appMode"
    static let chosenKey = "modeChosen"
}

enum HelpStore {
    static let seenKey = "helpSeen"
    static let guideKey = "guideShown"
}

// MARK: - 常用语

enum PhraseBook {
    static let key = "phrases"
    static let defaults = ["画风很棒，谢谢！", "预计本周内交付", "可以修改一次"]

    static func load() -> [String] {
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? defaults
        return saved.isEmpty ? defaults : saved
    }
    static func save(_ list: [String]) { UserDefaults.standard.set(list, forKey: key) }
    static func append(_ phrase: String, to note: String) -> String {
        note.isEmpty ? phrase : note + "\n" + phrase
    }
}

// MARK: - 触感

enum HapticStrength: String, CaseIterable, Identifiable {
    case off, light, medium, heavy
    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: return String(localized: "关闭")
        case .light: return String(localized: "轻")
        case .medium: return String(localized: "中")
        case .heavy: return String(localized: "重")
        }
    }
}

enum Haptics {
    static func migrateLegacySwitchIfNeeded() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: "hapticsEnabled") != nil else { return }
        let on = defaults.bool(forKey: "hapticsEnabled")
        defaults.set(on ? HapticStrength.medium.rawValue : HapticStrength.off.rawValue, forKey: "hapticStrength")
        defaults.removeObject(forKey: "hapticsEnabled")
    }

    /// 常驻的三只发生器 —— **不要每次新建**。
    /// `UIImpactFeedbackGenerator()` 刚建出来是「冷」的，第一次 `impactOccurred()`
    /// 要等 Taptic Engine 唤醒，手快的人根本感觉不到（逸风报「震动失效」就有这一半原因）。
    /// 留着实例 + `prepare()` 才能做到「手指一落下就震」。
    private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private static let heavyGen = UIImpactFeedbackGenerator(style: .heavy)

    static var currentStrength: HapticStrength {
        let raw = UserDefaults.standard.string(forKey: "hapticStrength") ?? HapticStrength.medium.rawValue
        return HapticStrength(rawValue: raw) ?? .medium
    }

    static func fire() {
        fire(currentStrength)
    }

    static func fire(_ strength: HapticStrength) {
        guard strength != .off else { return }
        switch strength {
        case .light:
            lightGen.impactOccurred()
            lightGen.prepare()
        case .medium:
            mediumGen.impactOccurred()
            mediumGen.prepare()
        case .heavy:
            heavyGen.impactOccurred()
            heavyGen.prepare()
        case .off:
            break
        }
    }

    // MARK: - 全局那只「耳朵」
    //
    // ⚠️ 2026-12-03：原来只有 Ledger 里推进进度那一下会 `Haptics.fire()`，
    //    所以除了推进，点哪儿都不震 —— 逸风报的「震动失效」就是这个。
    //    设置页那段注释一直写着「窗口级那只耳朵对每一次点击都已经震过了」，
    //    可那只耳朵在新工程里**根本没装上**。这里补回来。
    //
    // 做法：往 keyWindow 上挂一只 UITapGestureRecognizer。
    //   - `cancelsTouchesInView = false`：只旁听，不吃掉按钮自己的点击
    //   - `delaysTouchesEnded = false`：不拖慢界面反应
    //   - delegate 里同时/失败关系全放开：SwiftUI 内部也有自己的手势识别器，
    //     不放开的话它俩会互相等，最后谁都不触发
    private static weak var earedWindow: UIWindow?

    static func installGlobalEar() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: { $0.isKeyWindow }) ?? scene?.windows.first else { return }
        guard earedWindow !== window else { return }

        // 先把旧窗口上那只拆掉（重装/换场景不会叠出两只）
        if let old = earedWindow {
            for g in old.gestureRecognizers ?? [] where g is TapEarGesture { old.removeGestureRecognizer(g) }
        }

        let ear = UITapGestureRecognizer(target: TapEar.shared, action: #selector(TapEar.shared.fired))
        ear.cancelsTouchesInView = false
        ear.delaysTouchesEnded = false
        ear.delegate = TapEar.shared
        window.addGestureRecognizer(ear)
        earedWindow = window

        // 先热一遍三只发生器
        lightGen.prepare(); mediumGen.prepare(); heavyGen.prepare()
    }
}

/// 只是给上面那只耳朵一个可识别的类型（拆旧的时候要认出来）
final class TapEarGesture: UITapGestureRecognizer {}

/// 耳朵本体（得是 NSObject 才能当 target / delegate）
final class TapEar: NSObject, UIGestureRecognizerDelegate {
    static let shared = TapEar()

    @objc func fired() { Haptics.fire() }

    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }
    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { false }
}

// MARK: - 点空白处收起键盘（2026-12-09 加，筱樾要求）

/// 点「不是输入框」的地方，就把键盘收起来。
///
/// 为什么挂在**窗口**上，而不是逐个界面加 `.onTapGesture`：
///   · 新建订单那张表是 sheet 弹出来的，挂在根视图上的手势**管不到 sheet 里**；
///     窗口这一层级在 sheet 之上，一处搞定全部界面（含 Sheet / Alert / 搜索框）。
///   · `cancelsTouchesInView = false` ＋ 全放行的手势代理：这只手势只做「顺手收键盘」，
///     **不抢任何触摸** —— 按钮、卡片左右滑、列表滚动、翻页全都照旧。
///   · 落点如果落在输入框上（或输入框里面的子视图），**不动键盘** ——
///     那是用户想切换光标，不是在点空白。
///
/// ⚠️ 跟 `Haptics.installGlobalEar()` 是同一套写法（窗口层级、换窗口要重挂），
///    但**是两只独立的手势**：震动那只不带位置信息、也不知道点到了什么，
///    硬塞进去反而会互相牵连。拆开各管一件事。
enum KeyboardDismiss {
    private static weak var installedOn: UIView?

    /// 收键盘。整个 App 任何地方都可以直接调。
    static func hide() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
        )
    }

    static func install() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard let window = scene?.windows.first(where: { $0.isKeyWindow }) ?? scene?.windows.first
        else { return }
        guard installedOn !== window else { return }

        // 旧窗口上的那只拆掉（换场景 / 换图标重挂窗口时不会叠出两只）
        if let old = installedOn {
            for g in old.gestureRecognizers ?? [] where g is DismissKeyboardTapGesture {
                old.removeGestureRecognizer(g)
            }
        }

        let tap = DismissKeyboardTapGesture(
            target: DismissKeyboardTapper.shared,
            action: #selector(DismissKeyboardTapper.shared.fired(_:))
        )
        tap.cancelsTouchesInView = false
        tap.delaysTouchesEnded = false
        tap.delegate = DismissKeyboardTapper.shared
        window.addGestureRecognizer(tap)
        installedOn = window
    }
}

/// 只为了让上面那只手势**认得出自己**（重挂窗口时按类型摘掉旧的那只）
final class DismissKeyboardTapGesture: UITapGestureRecognizer {}

final class DismissKeyboardTapper: NSObject, UIGestureRecognizerDelegate {
    static let shared = DismissKeyboardTapper()

    @objc func fired(_ g: UITapGestureRecognizer) {
        guard let host = g.view else { return }
        // 从落点往上走一层层看：中途撞到输入框就说明「这一下是点在输入框上」，不动键盘
        var v: UIView? = host.hitTest(g.location(in: host), with: nil)
        while let cur = v {
            if cur is UITextField || cur is UITextView || cur.isFirstResponder { return }
            v = cur.superview
        }
        KeyboardDismiss.hide()
    }

    // 全放行：这只手势不参与任何「谁先谁后」的争夺，纯粹搭个便车
    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { false }
    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRequireFailureOf other: UIGestureRecognizer) -> Bool { false }
}

// MARK: - 截止日提醒

enum Reminders {
    static let defaultHour = 19
    static let defaultMinute = 0
    static var hour: Int { UserDefaults.standard.integer(forKey: "reminderHour") == 0 ? defaultHour : UserDefaults.standard.integer(forKey: "reminderHour") }
    static var minute: Int { UserDefaults.standard.integer(forKey: "reminderMinute") }

    static func askPermission() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func reschedule(_ items: [Commission], enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }
        var cal = Calendar.current
        for item in items {
            guard let deadline = item.deadline, !item.archived else { continue }
            for daysBefore in [3, 1] {
                guard let day = cal.date(byAdding: .day, value: -daysBefore, to: deadline),
                      let fireDate = cal.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                      fireDate > Date() else { continue }
                let content = UNMutableNotificationContent()
                content.title = String(localized: "约稿截止提醒")
                let who = item.artist.isEmpty ? String(localized: "某位画师") : item.artist
                content.body = String(localized: "「\(item.title)」还有 \(daysBefore) 天截止（\(who)）")
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let req = UNNotificationRequest(identifier: "\(item.id)-\(daysBefore)", content: content, trigger: trigger)
                center.add(req)
            }
        }
    }
}

// MARK: - 图片存储

enum PhotoStore {
    static let maxCount = 6
    static var dir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("photos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: d.path) {
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        return d
    }

    @discardableResult
    static func save(image: UIImage) -> PhotoItem? {
        guard let data = image.jpegData(compressionQuality: 0.82) else { return nil }
        let name = "p" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(14) + ".jpg"
        guard (try? data.write(to: dir.appendingPathComponent(name), options: .atomic)) != nil else { return nil }
        return PhotoItem(name: name)
    }

    static func load(name: String) -> UIImage? {
        guard let data = try? Data(contentsOf: dir.appendingPathComponent(safeName(name))) else { return nil }
        return UIImage(data: data)
    }

    static func prune(keeping names: Set<String>) {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for f in files where !names.contains(f) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(f))
        }
    }

    static func safeName(_ name: String) -> String {
        (name as NSString).lastPathComponent.replacingOccurrences(of: "/", with: "")
    }
}

// MARK: - 生物识别

// 2026-12-03：`Biometrics` 整块搬去 Biometrics.swift 了 ——
// 原来只吐一个 symbol，锁屏却把「用 Face ID 解锁」写死，遇上 iPhone Duo
// 这种指纹机就对着用户喊错话。现在它要分 faceID / touchID / passcode 三档，
// 还要出图标和文案，已经不是「一小段工具函数」的量级。


// MARK: - 崩溃日志

enum CrashLog {
    static var file: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("crashlog.json")
    }
    static func allRecords() -> [[String: Any]] {
        guard let data = try? Data(contentsOf: file),
              let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return [] }
        return arr
    }
    static func clear() { try? FileManager.default.removeItem(at: file) }
}
