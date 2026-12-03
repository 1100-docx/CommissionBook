//
//  Biometrics.swift
//  这台机器到底让人「刷脸」还是「按指纹」（2026-12-03 从 Support.swift 搬出来并重写）
//
//  ── 为什么搬 ──
//  原来只管一个 `symbol`（返回 "faceid" 或 "touchid"），锁屏上却把字写死了
//  「用 Face ID 解锁」。iPhone Duo 是指纹机（没有面容），字写死就等于
//  对着用户喊「用 Face ID 解锁」，而他手指头按的是电源键。
//
//  ── 判定顺序（别颠倒） ──
//  ① 问 LAContext：它有面容/指纹的机器会直接告诉你 .faceID / .touchID，
//     这是唯一权威来源，新机器不用改代码。
//  ② 生物识别用不了、但机器有密码 → 走「密码」档（authenticate 用的是
//     `.deviceOwnerAuthentication`，本来就会退到密码，文案得跟着说实话）。
//  ③ 什么都没有 → `.none`，锁屏显示中性的「验证后才能看」。
//
//  ⚠️ `DeviceModel.hasTouchIDHardware` 只用来在设置里补一句提示
//     （「这台是指纹机，先去系统设置录指纹」），**不参与**上面的判定。
//     理由见 DeviceModel.swift 文件头。
//

import Foundation
import LocalAuthentication

/// 这台机器让人怎么验明正身
enum BiometricKind {
    case faceID
    case touchID
    /// Vision Pro 那种眼动验证（iPhone / iPad 上不会出现）
    case opticID
    /// 没生物识别，但有锁屏密码
    case passcode
    /// 什么都没设
    case none
}

extension BiometricKind {

    /// "Face ID" / "Touch ID" / "Optic ID" / "密码" / ""
    var techName: String {
        switch self {
        case .faceID:   return "Face ID"
        case .touchID:  return "Touch ID"
        case .opticID:  return "Optic ID"
        case .passcode: return String(localized: "密码")
        case .none:     return ""
        }
    }

    /// 锁屏中间那个大图标
    var symbol: String {
        switch self {
        case .faceID:   return "faceid"
        case .touchID:  return "touchid"
        case .opticID:  return "opticid"
        case .passcode, .none: return "lock"
        }
    }

    /// 锁屏副标题：刷脸才能看 / 指纹才能看 / 需要密码才能看 / 验证后才能看
    var lockHint: String {
        switch self {
        case .faceID:   return String(localized: "刷脸才能看")
        case .touchID:  return String(localized: "指纹才能看")
        case .opticID:  return String(localized: "看一眼才能看")
        case .passcode: return String(localized: "需要密码才能看")
        case .none:     return String(localized: "验证后才能看")
        }
    }

    /// 锁屏底部那颗胶囊上的字
    var unlockTitle: String {
        switch self {
        case .faceID:   return String(localized: "用 Face ID 解锁")
        case .touchID:  return String(localized: "用 Touch ID 解锁")
        case .opticID:  return String(localized: "用 Optic ID 解锁")
        case .passcode: return String(localized: "用密码解锁")
        case .none:     return String(localized: "解锁")
        }
    }

    /// 设置里那个开关的名字：用 Face ID 保护 / 用 Touch ID 保护 / 用密码保护
    var protectTitle: String {
        switch self {
        case .faceID:   return String(localized: "用 Face ID 保护")
        case .touchID:  return String(localized: "用 Touch ID 保护")
        case .opticID:  return String(localized: "用 Optic ID 保护")
        case .passcode: return String(localized: "用密码保护")
        case .none:     return String(localized: "用密码保护")
        }
    }
}

enum Biometrics {

    /// 系统验证界面是否正在显示（避免把系统验证造成的「退后台」当成真的离开）
    static var inFlight = false

    /// 算一次就记住 —— 生物识别类型在 App 生命周期内不会变（换机器才变，
    /// 而换机器 App 已经重启了）。回前台时调一次 `refresh()` 兜住
    /// 「刚在设置里录了指纹」这种情况。
    private static var cachedKind: BiometricKind?

    /// 这台机器让人怎么验明正身
    static func kind(refresh: Bool = false) -> BiometricKind {
        if !refresh, let cachedKind { return cachedKind }
        let fresh = detect()
        cachedKind = fresh
        return fresh
    }

    /// 回前台时调一下：用户可能刚去系统设置里录了指纹 / 关了面容
    static func refresh() {
        _ = kind(refresh: true)
    }

    private static func detect() -> BiometricKind {
        let ctx = LAContext()
        var err: NSError?
        if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
            switch ctx.biometryType {
            case .faceID:  return .faceID
            case .touchID: return .touchID
            case .opticID: return .opticID
            default:       break
            }
        }
        // 生物识别用不了（没录、被锁、沙盒里没配）—— 但机器有密码的话，
        // authenticate 仍然能靠密码放行，文案得照实说「密码」
        if LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) {
            return .passcode
        }
        return .none
    }

    /// 能不能锁（有生物识别、或有锁屏密码）
    static func available() -> Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    /// 兼容老调用点（Lock.swift 里两处 `Biometrics.symbol`）
    static var symbol: String { kind().symbol }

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
