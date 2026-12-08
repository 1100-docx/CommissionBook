//
//  stubs.swift
//
//  只为了让 `Watermark.swift` 能在 macOS 上单独渲染。
//  `WatermarkStyle` / `WatermarkBlend` / `Watermark.color` 是从 Models.swift
//  **逐字抄来的**（那几段只依赖 SwiftUI，抄过来才能独立编译）。
//  ⚠️ Models.swift 那边加字段，这里必须跟着加，不然这个渲染测试会静默测不到新东西。
//

import SwiftUI

enum WatermarkBlend: String, CaseIterable, Identifiable {
    case normal
    case multiply

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal:   return "正常"
        case .multiply: return "正片叠底"
        }
    }
}

struct WatermarkStyle {
    var text: String
    var colorArgb: Int
    var percent: Double
    var blend: WatermarkBlend = .normal
}

enum Watermark {
    static let defaultColorArgb: Int = 0xFFFFFFFF
    static let defaultPercent: Double = 30

    /// ⚠️ 与 Models.swift 逐字一致（2026-12-08 定版：纯公式 (上层×下层)/255 + 透明度）
    static func recommendedPercentRange(_ blend: WatermarkBlend) -> ClosedRange<Double> {
        blend == .multiply ? 50...70 : 20...40
    }

    static func color(_ argb: Int) -> Color {
        Color(red:   Double((argb >> 16) & 0xFF) / 255,
              green: Double((argb >> 8) & 0xFF) / 255,
              blue:  Double(argb & 0xFF) / 255,
              opacity: Double((argb >> 24) & 0xFF) / 255)
    }
}
