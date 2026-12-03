//
//  AppIcon.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 图标选择（占位：系统图标）

struct AppIconPicker: View {
    var body: some View {
        Text(String(localized: "在设置里换图标")).font(.caption).foregroundStyle(.secondary)
    }
}

// MARK: - 金额格式化（全局辅助）

func cbMoney(_ v: Double) -> String {
    if v.truncatingRemainder(dividingBy: 1) == 0 {
        return String(format: "¥%.0f", v)
    }
    return String(format: "¥%.2f", v)
}
