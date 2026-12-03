//
//  Nudge.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

enum Nudge {
    static func title(_ mode: AppMode) -> String {
        mode == .buyer
            ? String(localized: "催交稿话术")
            : String(localized: "催尾款话术")
    }
}

/// 待结清单：未付/未收金额大于 0 的条目
func unpaidList(_ items: [Commission]) -> [Commission] {
    items.filter { $0.unpaid > 0 }
}

/// 金额转纯数字串（编辑表单回填用，整数不带小数点）
func cbMoneyNum(_ v: Double) -> String {
    if v.truncatingRemainder(dividingBy: 1) == 0 {
        return String(format: "%.0f", v)
    }
    return String(format: "%.2f", v)
}

/// 金额输入净化：只留数字和一个小数点，最多两位小数
func cbSanitizeMoney(_ s: String) -> String {
    var out = ""
    var dot = false
    var decimals = 0
    for ch in s {
        if ch == "." || ch == "。" {
            if !dot { out.append("."); dot = true }
        } else if ch.isNumber {
            out.append(ch)
            if dot { decimals += 1; if decimals >= 2 { break } }
        }
    }
    return out
}

/// 锁屏时糊住内容的那层（Face ID 解锁入口由 Passcode 处理）
