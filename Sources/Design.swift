//
//  Design.swift  ·  配色 + 通用小组件
//
//  阶段配色逐字照安卓 `Ui.kt statusColor()`：
//    待报价 #8E8E93 · 已付定金 #FF9F0A · 绘制中 #0A84FF · 已交付 #30D158
//  进度条照安卓 `StageBar()`：4 格，走到的用当前阶段色，
//  并且是**一格一格错开 55ms、260ms 淡入**地亮起来，不是整排突然跳色。
//

import SwiftUI

// MARK: - 颜色

enum CBColor {
    static let bg          = Color.black
    static let card        = Color(white: 0.11)
    static let cardPressed = Color(white: 0.15)
    static let chip        = Color(white: 0.16)
    static let chipActive  = Color(white: 0.24)
    static let line        = Color(white: 0.20)
    static let textPrimary = Color.white
    static let textSecond  = Color(white: 0.56)
    static let textFaint   = Color(white: 0.38)
    static let accent      = Color(red: 0.04, green: 0.52, blue: 1.0)
    static let orange      = Color(red: 1.0,  green: 0.62, blue: 0.04)
    static let red         = Color(red: 1.0,  green: 0.27, blue: 0.23)
    static let green       = Color(red: 0.19, green: 0.82, blue: 0.35)

    /// 没设头像时按名字取固定色（同一名字永远同一个颜色）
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

// MARK: - 每个阶段一个颜色（跟安卓 statusColor 对齐）

func stageColor(_ s: CommissionStatus) -> Color {
    switch s {
    case .quoting:     return Color(red: 0.557, green: 0.557, blue: 0.576) // #8E8E93
    case .depositPaid: return Color(red: 1.000, green: 0.624, blue: 0.039) // #FF9F0A
    case .drawing:     return Color(red: 0.039, green: 0.518, blue: 1.000) // #0A84FF
    case .delivered:   return Color(red: 0.188, green: 0.820, blue: 0.345) // #30D158
    }
}

// MARK: - 卡片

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

// MARK: - 状态胶囊（小圆点 + 文字，底色同色淡版）

struct StatusChip: View {
    let status: CommissionStatus
    var mode: AppMode = .buyer
    var small: Bool = false

    var body: some View {
        let c = stageColor(status)
        HStack(spacing: small ? 4 : 5) {
            Circle()
                .fill(c)
                .frame(width: small ? 5 : 6, height: small ? 5 : 6)
            Text(Terms.status(status, mode))
                .font(.system(size: small ? 11 : 12, weight: .semibold))
                .foregroundStyle(c)
        }
        .padding(.horizontal, small ? 8 : 10)
        .padding(.vertical, small ? 3 : 4)
        .background(c.opacity(0.15), in: Capsule())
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
                    .fill(i <= idx ? on : Color.white.opacity(0.10))
                    .frame(height: height)
                    .opacity(lit[i] ? 1 : (i <= idx ? 0.45 : 1))
            }
        }
        .animation(.easeOut(duration: 0.26), value: status)
        .onAppear { stagger() }
        .onChange(of: status) { _, _ in stagger() }
    }

    /// 一格一格亮：第 i 格晚 i×55ms
    private func stagger() {
        let idx = status.ordinal
        lit = [false, false, false, false]
        for i in 0..<CommissionStatus.stageCount {
            guard i <= idx else { continue }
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
    var size: CGFloat = 42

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

// MARK: - 离屏渲染开关（我把界面渲成 PNG 用，App 里永远是 false）

enum CBRenderMode {
    static var staticFields = false
}
