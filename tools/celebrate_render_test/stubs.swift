//
//  stubs.swift
//
//  把 `Popups.swift` 在 macOS 上编起来所需的最小桩。
//  只为实现「渲图看曲线」，不参与 App 编译（`tools/` 不在工程里）。
//

import Foundation
import SwiftUI

/// `Support.swift` 里的震动发生器（UIKit 专属，macOS 没有）
enum HapticStrength: String {
    case off, light, medium, heavy
}

enum Haptics {
    static func fire() {}
    static func fire(_ strength: HapticStrength) {}
}

/// `Support.swift` 里那个金额格式化
func cbMoney(_ value: Double) -> String {
    String(format: "¥%.0f", value)
}
