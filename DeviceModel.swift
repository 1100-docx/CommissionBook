//
//  DeviceModel.swift
//  机型识别（2026-12-03 加，为 iPhone Duo 适配）
//
//  为什么不用 `UIDevice.current.model`：它只会给「iPhone」三个字，看不出是哪台。
//  真正的硬数据是机型标识（machine identifier）：
//      真机   → `uname()` 取 "iPhone19,4"
//      模拟器 → `uname()` 只给 "arm64"，得读 SIMULATOR_MODEL_IDENTIFIER
//
//  ⚠️ 机型表只用来「显示名字」和「判断硬件有没有指纹」，
//     **不用来取代系统判定** —— 到底这台机器让人刷脸还是按指纹，
//     由 `Biometrics.kind()` 问 LAContext 决定。原因很实在：
//     机型表遇到新机器就滞后，而 iPhone Duo 恰好就是那个例外 ——
//     本机 SDK 的 133 个设备类型里，iPhone 家族**只有 iPhone19,4 带
//     `com.apple.touch-id` 标记**，别的 iPhone 都没有（人家是面容）。
//     这种数据不问系统、只靠机型表猜，早晚猜错。
//
//  表的数据来源（真数据，不是手编的）：
//      本机 Xcode /Library/Developer/CoreSimulator/Profiles/DeviceTypes/*/profile.plist
//      重新生成：python3 tools/scan_device_profiles.py --inject DeviceModel.swift
//

import Foundation
import UIKit

enum DeviceModel {

    /// 是不是跑在模拟器里（uname 在模拟器上拿不到机型，得靠环境变量）
    static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    /// 机型标识，如 "iPhone19,4" / "iPad17,2"；拿不到给空串
    static var machineIdentifier: String {
        if let sim = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           !sim.isEmpty {
            return sim
        }
        var info = utsname()
        guard uname(&info) == 0 else { return "" }
        return withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }

    /// 好看的机型名：表里有就用表里的（"iPhone Duo"），没有就退回 "iPhone"
    static var displayName: String {
        names[machineIdentifier] ?? UIDevice.current.model
    }

    /// 「iPhone Duo (iPhone19,4)」—— 给反馈邮件用，光写「iPhone」等于没写
    static var prettyDescription: String {
        let id = machineIdentifier
        guard !id.isEmpty else { return UIDevice.current.model }
        return "\(names[id] ?? UIDevice.current.model) (\(id))"
    }

    /// 硬件上带指纹吗？
    /// - `true`  表里明确标了指纹
    /// - `nil`   表里没说（不代表没有 —— 比如 iPad (8th generation) 其实有指纹，
    ///           但档案里没标。这种情况交回 LAContext 判，别硬猜）
    static var hasTouchIDHardware: Bool? {
        touchIDModels.contains(machineIdentifier) ? true : nil
    }

        /// 机型标识 → 机型名（由 `tools/scan_device_profiles.py` 从本机 SDK 生成，别手改）
    static let names: [String: String] = [
        "RealityDevice14,1": "Apple Vision Pro (at 2732x2048)",
        "iPad11,1": "iPad mini (5th generation)",
        "iPad11,3": "iPad Air (3rd generation)",
        "iPad11,7": "iPad (8th generation)",
        "iPad12,2": "iPad (9th generation)",
        "iPad13,10": "iPad Pro (12.9-inch) (5th generation)",
        "iPad13,17": "iPad Air (5th generation)",
        "iPad13,18": "iPad (10th generation)",
        "iPad13,2": "iPad Air (4th generation)",
        "iPad13,5": "iPad Pro (11-inch) (3rd generation)",
        "iPad14,1": "iPad mini (6th generation)",
        "iPad14,11": "iPad Air 13-inch (M2)",
        "iPad14,3": "iPad Pro (11-inch) (4th generation)",
        "iPad14,4": "iPad Pro (11-inch) (4th generation) (16GB)",
        "iPad14,5": "iPad Pro (12.9-inch) (6th generation) (16GB)",
        "iPad14,9": "iPad Air 11-inch (M2)",
        "iPad15,3": "iPad Air 11-inch (M3)",
        "iPad15,5": "iPad Air 13-inch (M3)",
        "iPad15,7": "iPad (A16)",
        "iPad16,11": "iPad Air 13-inch (M4)",
        "iPad16,2": "iPad mini (A17 Pro)",
        "iPad16,4": "iPad Pro 11-inch (M4) (16GB)",
        "iPad16,6": "iPad Pro 13-inch (M4) (16GB)",
        "iPad16,9": "iPad Air 11-inch (M4)",
        "iPad17,2": "iPad Pro 11-inch (M5) (16GB)",
        "iPad17,4": "iPad Pro 13-inch (M5) (16GB)",
        "iPad19,2": "iPad mini (A20 Pro)",
        "iPad5,1": "iPad mini 4",
        "iPad5,4": "iPad Air 2",
        "iPad6,12": "iPad (5th generation)",
        "iPad6,4": "iPad Pro (9.7-inch)",
        "iPad6,8": "iPad Pro (12.9-inch) (1st generation)",
        "iPad7,1": "iPad Pro (12.9-inch) (2nd generation)",
        "iPad7,12": "iPad (7th generation)",
        "iPad7,3": "iPad Pro (10.5-inch)",
        "iPad7,6": "iPad (6th generation)",
        "iPad8,1": "iPad Pro (11-inch) (1st generation)",
        "iPad8,12": "iPad Pro (12.9-inch) (4th generation)",
        "iPad8,5": "iPad Pro (12.9-inch) (3rd generation)",
        "iPad8,9": "iPad Pro (11-inch) (2nd generation)",
        "iPhone10,4": "iPhone 8",
        "iPhone10,5": "iPhone 8 Plus",
        "iPhone10,6": "iPhone X",
        "iPhone11,2": "iPhone Xs",
        "iPhone11,4": "iPhone Xs Max",
        "iPhone11,8": "iPhone Xʀ",
        "iPhone12,1": "iPhone 11",
        "iPhone12,3": "iPhone 11 Pro",
        "iPhone12,5": "iPhone 11 Pro Max",
        "iPhone12,8": "iPhone SE (2nd generation)",
        "iPhone13,1": "iPhone 12 mini",
        "iPhone13,2": "iPhone 12",
        "iPhone13,3": "iPhone 12 Pro",
        "iPhone13,4": "iPhone 12 Pro Max",
        "iPhone14,2": "iPhone 13 Pro",
        "iPhone14,3": "iPhone 13 Pro Max",
        "iPhone14,4": "iPhone 13 mini",
        "iPhone14,5": "iPhone 13",
        "iPhone14,6": "iPhone SE (3rd generation)",
        "iPhone14,7": "iPhone 14",
        "iPhone14,8": "iPhone 14 Plus",
        "iPhone15,2": "iPhone 14 Pro",
        "iPhone15,3": "iPhone 14 Pro Max",
        "iPhone15,4": "iPhone 15",
        "iPhone15,5": "iPhone 15 Plus",
        "iPhone16,1": "iPhone 15 Pro",
        "iPhone16,2": "iPhone 15 Pro Max",
        "iPhone17,1": "iPhone 16 Pro",
        "iPhone17,2": "iPhone 16 Pro Max",
        "iPhone17,3": "iPhone 16",
        "iPhone17,4": "iPhone 16 Plus",
        "iPhone17,5": "iPhone 16e",
        "iPhone18,1": "iPhone 17 Pro",
        "iPhone18,2": "iPhone 17 Pro Max",
        "iPhone18,3": "iPhone 17",
        "iPhone18,4": "iPhone Air",
        "iPhone18,5": "iPhone 17e",
        "iPhone19,2": "iPhone 18 Pro",
        "iPhone19,3": "iPhone 18 Pro Max",
        "iPhone19,4": "iPhone Duo",
        "iPhone8,1": "iPhone 6s",
        "iPhone8,2": "iPhone 6s Plus",
        "iPhone8,4": "iPhone SE (1st generation)",
        "iPhone9,1": "iPhone 7",
        "iPhone9,2": "iPhone 7 Plus",
        "iPod9,1": "iPod touch (7th generation)",
    ]

    /// 硬件上带指纹（本机 SDK 里带 `com.apple.touch-id` 标记的机型）
    static let touchIDModels: Set<String> = [
        "iPad11,1",   // iPad mini (5th generation)
        "iPad11,3",   // iPad Air (3rd generation)
        "iPad13,17",   // iPad Air (5th generation)
        "iPad13,2",   // iPad Air (4th generation)
        "iPad14,1",   // iPad mini (6th generation)
        "iPad14,11",   // iPad Air 13-inch (M2)
        "iPad14,9",   // iPad Air 11-inch (M2)
        "iPad15,3",   // iPad Air 11-inch (M3)
        "iPad15,5",   // iPad Air 13-inch (M3)
        "iPad16,11",   // iPad Air 13-inch (M4)
        "iPad16,2",   // iPad mini (A17 Pro)
        "iPad16,9",   // iPad Air 11-inch (M4)
        "iPad19,2",   // iPad mini (A20 Pro)
        "iPad5,1",   // iPad mini 4
        "iPhone19,4",   // iPhone Duo
    ]
}
