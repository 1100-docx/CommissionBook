//
//  Theme.swift
//  约稿账本 · 主题颜色（2026-12-14 加）
//
//  逸风：「要不要给 iOS 版的软件加一个换主题颜色的功能」→ 拍板：**双端一起做、
//  4 套固定色、加一个「跟随图标」开关、分享卡跟着变**。
//
//  ⚠️ 为什么是「4 套固定色」而不是随便取色：
//    主色不只染按钮，还染白底上的文字（链接、胶囊字）。用户自选一个浅黄，
//    白字就看不见了 —— 对比度得跟着算。固定 4 套，每套都是挑过对比度的，
//    省掉一堆算不过来的情况。
//
//  ⚠️ 存储键跟安卓**同名同义**：`themeColor`（"ice"/"mint"/"sakura"/"violet"）、
//    `themeFollowIcon`（Bool）。以后两端互导设置才对得上。
//
//  ⚠️ 主色不能写死成 `Color.accentColor` —— 那个读的是 Asset 里的 AccentColor，
//    编译期就定死了，运行时改不了（本工程还没有那个资产，等于系统蓝）。
//    所以主色走 **Environment** 往下传：根视图给一次，用到的地方自己读。
//

import SwiftUI
import UIKit

// MARK: - 四套配色

enum ThemeChoice: String, CaseIterable, Identifiable {
    case ice        // 冰蓝 —— 默认，跟以前长得一模一样
    case mint       // 薄荷
    case sakura     // 樱粉
    case violet     // 紫罗

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ice:    return String(localized: "冰蓝")
        case .mint:   return String(localized: "薄荷")
        case .sakura: return String(localized: "樱粉")
        case .violet: return String(localized: "紫罗")
        }
    }

    /// 界面主色：按钮、胶囊、链接、进度条
    ///
    /// ⚠️ 冰蓝这一档**故意写成系统蓝 #007AFF** —— 这个 App 以前从没设过
    ///    AccentColor 资产，`Color.accentColor` 落的就是系统蓝。
    ///    照抄过来，老用户升级上来观感一毫米不变。
    var accent: Color {
        switch self {
        case .ice:    return Color(red: 0.00, green: 0.478, blue: 1.00)   // #007AFF 系统蓝
        case .mint:   return Color(red: 0.10, green: 0.60, blue: 0.49)    // 偏深的薄荷，白底上扛得住
        case .sakura: return Color(red: 0.82, green: 0.32, blue: 0.54)    // 樱粉（比图标那版深一点，浅了看不清）
        case .violet: return Color(red: 0.42, green: 0.31, blue: 0.85)
        }
    }

    /// 分享卡 / 年度报告卡那张渐变的两端（上是浅的那头）
    ///
    /// ⚠️ 冰蓝这一档就是原来写死在 ShareImage.swift / YearReport.swift 里的两个值，
    ///    照抄 —— 换了主题色才会变，没换的导出来跟以前一模一样。
    /// ⚠️ 两张卡原来用的**不是同一对颜色**（年度报告那张更深），所以分两个属性，
    ///    别合并 —— 合并了老用户的年度报告卡会变样。
    var gradient: [Color] {
        switch self {
        case .ice:
            return [Color(red: 0.56, green: 0.79, blue: 0.97),
                    Color(red: 0.16, green: 0.45, blue: 0.87)]
        case .mint:
            return [Color(red: 0.62, green: 0.89, blue: 0.82),
                    Color(red: 0.10, green: 0.52, blue: 0.43)]
        case .sakura:
            return [Color(red: 0.98, green: 0.78, blue: 0.86),
                    Color(red: 0.80, green: 0.30, blue: 0.53)]
        case .violet:
            return [Color(red: 0.79, green: 0.74, blue: 1.00),
                    Color(red: 0.35, green: 0.24, blue: 0.78)]
        }
    }

    /// 年度报告卡那张（比分享卡深一档，原来就这么定的）
    var reportGradient: [Color] {
        switch self {
        case .ice:
            return [Color(red: 0.60, green: 0.82, blue: 0.97),
                    Color(red: 0.06, green: 0.20, blue: 0.52)]
        case .mint:
            return [Color(red: 0.66, green: 0.91, blue: 0.85),
                    Color(red: 0.04, green: 0.34, blue: 0.28)]
        case .sakura:
            return [Color(red: 0.99, green: 0.82, blue: 0.89),
                    Color(red: 0.60, green: 0.16, blue: 0.37)]
        case .violet:
            return [Color(red: 0.84, green: 0.80, blue: 1.00),
                    Color(red: 0.22, green: 0.14, blue: 0.55)]
        }
    }

    // MARK: 存储

    /// 存的是 rawValue（"ice" 这种），不是显示名 —— 以后改叫法不会把存值读坏
    static let key = "themeColor"
    static let followIconKey = "themeFollowIcon"

    /// 现在存着哪一套。读不出来（老用户没这个键）就落回冰蓝。
    static var current: ThemeChoice {
        ThemeChoice(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .ice
    }

    /// 「跟随图标」时，图标那四套对应到哪套主色
    ///
    /// ⚠️ 图标的「暗夜」是黑灰，当主色等于没颜色 → 给它落回冰蓝。
    static func forIcon(_ icon: AppIconChoice) -> ThemeChoice {
        switch icon {
        case .ice:    return .ice
        case .mint:   return .mint
        case .sakura: return .sakura
        case .dark:   return .ice
        }
    }

    /// 换了图标之后叫一声：开着「跟随图标」就把主色一起改掉。
    /// 图标选择器（AppIconPicker）换成功时调它。
    static func syncWithIcon(_ icon: AppIconChoice) {
        guard UserDefaults.standard.bool(forKey: followIconKey) else { return }
        UserDefaults.standard.set(forIcon(icon).rawValue, forKey: key)
    }
}

// MARK: - 主色往下传

private struct CbAccentKey: EnvironmentKey {
    static let defaultValue: Color = ThemeChoice.ice.accent
}

extension EnvironmentValues {
    /// 当前主题主色。根视图（CommissionBookApp）给一次，下面各处
    /// `@Environment(\.cbAccent) private var cbAccent` 读。
    var cbAccent: Color {
        get { self[CbAccentKey.self] }
        set { self[CbAccentKey.self] = newValue }
    }
}

// MARK: - 设置页那一格

struct ThemeColorPicker: View {
    @AppStorage(ThemeChoice.key) private var themeRaw = ThemeChoice.ice.rawValue
    @AppStorage(ThemeChoice.followIconKey) private var followIcon = false

    private var picked: ThemeChoice { ThemeChoice(rawValue: themeRaw) ?? .ice }

    /// 一颗色卡。
    ///
    /// ⚠️ 2026-12-14：这一坨原来是**内联写在 Button 的 label 里**的，编译器直接
    ///    报「unable to type-check this expression in reasonable time」（ZStack +
    ///    overlay + 三元混在一起推不动）。拆成方法就好 —— 以后别再往里塞。
    @ViewBuilder
    private func chip(_ c: ThemeChoice) -> some View {
        let on = picked == c
        VStack(spacing: 8) {
            swatch(c, on: on)
            Text(c.label)
                .font(.caption)
                .fontWeight(on ? .semibold : .regular)
                .foregroundStyle(labelColor(c, on: on))
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private func labelColor(_ c: ThemeChoice, on: Bool) -> Color {
        on ? c.accent : Color.secondary
    }

    @ViewBuilder
    private func swatch(_ c: ThemeChoice, on: Bool) -> some View {
        ZStack {
            Circle()
                .fill(c.accent)
                .frame(width: 38, height: 38)
            if on {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .overlay {
            Circle()
                .strokeBorder(c.accent.opacity(on ? 0.28 : 0), lineWidth: 4)
                .padding(-5)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                ForEach(ThemeChoice.allCases) { c in
                    Button {
                        guard !followIcon else { return }
                        themeRaw = c.rawValue
                        Haptics.fire()
                    } label: {
                        chip(c)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(c.label)
                    .accessibilityAddTraits(picked == c ? [.isSelected] : [])
                }
            }
            .padding(.top, 4)
            // 跟着图标走的时候手点色卡没用 —— 淡下去，别让人以为点了没反应
            .opacity(followIcon ? 0.35 : 1)
            .disabled(followIcon)

            Divider()

            Toggle(String(localized: "跟随图标"), isOn: $followIcon)
                .onChange(of: followIcon) { _, on in
                    // 刚打开 → 立刻跟到当前图标那一套
                    if on {
                        themeRaw = ThemeChoice.forIcon(AppIconChoice.current).rawValue
                    }
                }
        }
        .padding(.vertical, 2)
    }
}
