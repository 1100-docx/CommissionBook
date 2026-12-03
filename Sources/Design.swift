//
//  Design.swift  ·  配色 + 通用小组件
//
//  浅色为主（跟 3.9.48 截图一致），深色自动跟着系统走。
//  阶段配色照安卓 `Ui.kt statusColor()`：
//    待报价 #8E8E93 · 已付定金 #FF9F0A · 绘制中 #0A84FF · 已交付 #30D158
//  进度条照安卓 `StageBar()`：4 格，走到的用当前阶段色，一格一格错开 55ms 亮起来。
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - 颜色（浅色 / 深色自适应）

enum CBColor {

    static func dyn(_ light: Color, _ dark: Color) -> Color {
        #if os(iOS)
        return Color(UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
        #else
        return light
        #endif
    }

    /// 页面底：#F2F2F7 / 纯黑
    static let pageBg     = dyn(Color(red: 0.949, green: 0.949, blue: 0.969), .black)
    /// 卡片：白 / #1C1C1E
    static let card       = dyn(.white, Color(white: 0.11))
    /// 搜索框、分段控件的槽：#E9E9EB / #2C2C2E
    static let slot       = dyn(Color(red: 0.914, green: 0.914, blue: 0.922), Color(white: 0.17))
    /// 分段控件里被选中的那颗：白 / #3A3A3C
    static let slotActive = dyn(.white, Color(white: 0.24))
    static let line       = dyn(Color(white: 0.90), Color(white: 0.20))

    // 兼容旧名字（其它文件在用）
    static let bg         = pageBg
    static let chip       = slot
    static let chipActive = slotActive

    static let textPrimary = dyn(.black, .white)
    static let textSecond  = Color(red: 0.557, green: 0.557, blue: 0.576)  // #8E8E93 两套一样
    static let textFaint   = Color(white: 0.62)

    static let accent = Color(red: 0.000, green: 0.478, blue: 1.000)  // #007AFF
    static let orange = Color(red: 1.000, green: 0.584, blue: 0.000)  // #FF9500
    static let red    = Color(red: 1.000, green: 0.231, blue: 0.188)  // #FF3B30
    static let green  = Color(red: 0.204, green: 0.780, blue: 0.349)  // #34C759
    static let purple = Color(red: 0.686, green: 0.322, blue: 0.871)  // #AF52DE
    static let pink   = Color(red: 1.000, green: 0.176, blue: 0.333)  // #FF2D55
    static let grey   = Color(white: 0.557)

    /// 没设头像时按名字取固定色
    static func avatarColors(_ name: String) -> [Color] {
        let palette: [(Double, Double, Double)] = [
            (0.35, 0.62, 0.95), (0.55, 0.45, 0.92), (0.95, 0.55, 0.65),
            (0.40, 0.78, 0.70), (0.95, 0.72, 0.35), (0.75, 0.60, 0.95),
        ]
        var sum = 0
        for u in name.unicodeScalars { sum = (sum &* 31 &+ Int(u.value)) & 0x7FFFFFFF }
        let a = palette[sum % palette.count]
        let b = palette[(sum / 7 + 3) % palette.count]
        return [Color(red: a.0, green: a.1, blue: a.2),
                Color(red: b.0, green: b.1, blue: b.2)]
    }
}

// MARK: - 每个阶段一个颜色

func stageColor(_ s: CommissionStatus) -> Color {
    switch s {
    case .quoting:     return Color(red: 0.557, green: 0.557, blue: 0.576) // #8E8E93
    case .depositPaid: return Color(red: 1.000, green: 0.624, blue: 0.039) // #FF9F0A
    case .drawing:     return Color(red: 0.039, green: 0.518, blue: 1.000) // #0A84FF
    case .delivered:   return Color(red: 0.188, green: 0.820, blue: 0.345) // #30D158
    }
}

// MARK: - 白卡容器（inset grouped：一整块 + 分割线）

struct GroupCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// 单张白卡（可以点）
struct SoftCard<Content: View>: View {
    var padding: CGFloat = 14
    var onTap: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .onTapGesture { onTap?() }
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(CBColor.line)
            .frame(height: 0.5)
            .padding(.leading, 16)
    }
}

// MARK: - 状态胶囊（淡底 + 同色文字，跟截图一致）

struct StatusChip: View {
    let status: CommissionStatus
    var mode: AppMode = .buyer
    var small: Bool = false

    var body: some View {
        Text(Terms.status(status, mode))
            .font(.system(size: small ? 11 : 12, weight: .medium))
            .foregroundStyle(stageColor(status))
            .padding(.horizontal, small ? 8 : 10)
            .padding(.vertical, small ? 3 : 4)
            .background(stageColor(status).opacity(0.15), in: Capsule())
    }
}

// MARK: - 阶段进度条（4 格，错开 55ms 亮起来）

struct StageBar: View {
    let status: CommissionStatus
    var height: CGFloat = 7

    @State private var lit: [Bool] = [false, false, false, false]

    var body: some View {
        let idx = status.ordinal
        let on = stageColor(status)
        HStack(spacing: 5) {
            ForEach(0..<CommissionStatus.stageCount, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(i <= idx ? on : CBColor.dyn(Color(white: 0.88), Color(white: 0.28)))
                    .frame(height: height)
                    .opacity(lit[i] ? 1 : (i <= idx ? 0.45 : 1))
            }
        }
        .animation(.easeOut(duration: 0.26), value: status)
        .onAppear { stagger() }
        .onChange(of: status) { _, _ in stagger() }
    }

    private func stagger() {
        let idx = status.ordinal
        lit = [false, false, false, false]
        for i in 0..<CommissionStatus.stageCount where i <= idx {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.055) {
                withAnimation(.easeOut(duration: 0.26)) {
                    if i < lit.count { lit[i] = true }
                }
            }
        }
    }
}

// MARK: - 头像

struct AvatarBubble: View {
    let name: String
    var size: CGFloat = 44

    private var initial: String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "？" : String(t.prefix(1))
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: CBColor.avatarColors(name),
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(initial)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

// MARK: - 日期

enum CBDate {
    private static let zh: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f
    }()

    private static let plain: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func text(_ d: Date) -> String {
        let isZh = Locale.current.language.languageCode?.identifier == "zh"
        return isZh ? zh.string(from: d) : plain.string(from: d)
    }

    static func short(_ d: Date) -> String { plain.string(from: d) }
}

// MARK: - 离屏渲染开关（截图用，App 里永远是 false）

enum CBRenderMode {
    static var staticFields = false
}
