import Foundation
import SwiftUI
import UserNotifications
import UIKit
import LocalAuthentication
import BackgroundTasks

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
            // ⚠️ 重建版：备份逻辑现在只有 `LedgerStore.exportBackup()`
            //    （旧的 `Backup.refreshSnapshot()` 已随 Views/Backup 一起重建掉）
            _ = LedgerStore.exportBackup(suffix: "-自动")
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

    static func fire() {
        let raw = UserDefaults.standard.string(forKey: "hapticStrength") ?? HapticStrength.medium.rawValue
        guard let strength = HapticStrength(rawValue: raw), strength != .off else { return }
        let style: UIFeedbackGenerator? = nil
        _ = style
        switch strength {
        case .light:
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium:
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .heavy:
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .off:
            break
        }
    }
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

// MARK: - 生物识别（面容 / 指纹）

enum Biometrics {
    /// 系统验证界面是否正在显示（避免把系统验证造成的「退后台」当成真的离开）
    static var inFlight = false

    static func available() -> Bool {
        let ctx = LAContext()
        var err: NSError?
        return ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err)
    }

    static var symbol: String {
        let ctx = LAContext()
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
            if #available(iOS 16.0, *) {
                return ctx.biometryType == .faceID ? "faceid" : "touchid"
            }
            return "touchid"
        }
        return "lock"
    }

    static func authenticate(reason: String, completion: @escaping (Bool) -> Void) {
        let ctx = LAContext()
        inFlight = true
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { ok, _ in
            DispatchQueue.main.async {
                inFlight = false
                completion(ok)
            }
        }
    }
}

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
