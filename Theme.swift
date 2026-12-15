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
    case custom     // 自定义（2026-12-14 第二轮加）

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ice:    return String(localized: "冰蓝")
        case .mint:   return String(localized: "薄荷")
        case .sakura: return String(localized: "樱粉")
        case .violet: return String(localized: "紫罗")
        case .custom: return String(localized: "自定义")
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
        case .custom: return ThemeMath.accent(ThemeChoice.customArgb)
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
        case .custom:
            return ThemeMath.gradient(ThemeChoice.customArgb, ThemeMath.shareStops)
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
        case .custom:
            return ThemeMath.gradient(ThemeChoice.customArgb, ThemeMath.reportStops)
        }
    }

    // MARK: 存储

    /// 存的是 rawValue（"ice" 这种），不是显示名 —— 以后改叫法不会把存值读坏
    static let key = "themeColor"
    static let followIconKey = "themeFollowIcon"
    /// 自定义色（"#RRGGBB"）。**安卓同名同义** —— 改算法时两边一起改。
    static let customKey = "themeCustomColor"

    /// 自定义色（ARGB Int）。没设过 / 读不出来 → 落回冰蓝那支 #2E74CA
    static var customArgb: Int {
        let hex = UserDefaults.standard.string(forKey: customKey) ?? ""
        return ThemeMath.argb(fromHex: hex) ?? 0xFF2E74CA
    }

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
        let t = forIcon(icon)
        UserDefaults.standard.set(t.rawValue, forKey: key)
        ThemeStore.shared.applyChoice(t)   // 根视图当场换色（见 ThemeStore）
    }
}

// MARK: - 自定义色的护栏（2026-12-14 第二轮加）

/// 用户自己挑的颜色**不能直接用** —— 得先过一遍护栏。
///
/// 为什么（上一轮劝过、逸风还是要，那就把坑堵上）：
///   · 主色不只染按钮，还染**白底上的字**（胶囊字、链接、统计页那几个数字）。
///     挑个浅黄 → 白底上的浅黄字基本看不见。
///   · 主色太深也不行 —— 深色模式下压在深底上糊成一团。
///
/// ⚠️⚠️ **2026-12-14 第一版护栏是错的，别照抄那个思路**：
///      第一版夹的是「HSL 亮度 L」—— 纯黄 #FFFF00 的 HSL 亮度只有 0.50
///      （HSL 的 L 对任何饱和色都是 0.5 上下），于是它**没被夹住**，
///      可它在白底上的对比度只有 1.07:1 —— 等于看不见。
///      HSL 的 L 不是「看起来有多亮」。真正该夹的是**感知亮度**
///      （WCAG 相对亮度：红 0.2126 / 绿 0.7152 / 蓝 0.0722，且要先线性化）。
///      ⇒ 所以现在是：**二分求解 HSL 的 L，让感知亮度落到目标值**。
///
/// ⚠️⚠️ **安卓 `Theme.kt` 里 `shadeTo()` 是同一套算法和常数，改一边必须改另一边** ——
///      不然同一个自定义色，iOS 和安卓导出的分享卡颜色不一样。
enum ThemeMath {

    // ── 目标感知亮度（两端共用）──
    //
    // 这些值是照**现有的四套固定色**量出来的（不是拍的）：
    //   冰蓝 iOS #007AFF → 0.21 · 安卓 #2E74CA → 0.17
    //   分享卡渐变 #8FC9F7 → 0.55 · 底部 #2973DE → 0.18
    //   年度报告卡 #99D1F7 → 0.60 · 底部 #0F3385 → 0.04
    /// 主色的感知亮度区间 —— 白底上看得清（对比度 3.6–4.7:1），深底上也不糊
    static let accentY: ClosedRange<Double> = 0.13...0.22
    /// 分享卡渐变两头（浅 → 深）
    static let shareStops: [Double] = [0.55, 0.18]
    /// 年度报告卡渐变两头（比分享卡更深一档，原本就这么定的）
    static let reportStops: [Double] = [0.60, 0.04]

    /// 主色：色相/饱和度听用户的，亮度二分调到「感知亮度落在 accentY 里」
    static func accent(_ argb: Int) -> Color {
        let c = hsl(argb)
        let y = relativeLuminance(h: c.h, s: c.s, l: c.l)
        let target = clampL(y, accentY)
        return shade(argb, targetY: target)
    }

    /// 渐变：把同一个色相 / 饱和度按给定的**感知亮度档位**铺开
    static func gradient(_ argb: Int, _ stops: [Double]) -> [Color] {
        stops.map { shade(argb, targetY: $0) }
    }

    /// 二分 HSL 的 L，让这个颜色的感知亮度等于 targetY。
    /// （固定色相 / 饱和度时，L 越大所有通道都越大 → 感知亮度单调递增，可以二分。）
    static func shade(_ argb: Int, targetY: Double) -> Color {
        let c = hsl(argb)
        var lo = 0.0, hi = 1.0
        for _ in 0..<24 {
            let mid = (lo + hi) / 2
            if relativeLuminance(h: c.h, s: c.s, l: mid) < targetY { lo = mid } else { hi = mid }
        }
        return color(h: c.h, s: c.s, l: (lo + hi) / 2)
    }

    /// WCAG 相对亮度（0 = 黑，1 = 白）。先做 sRGB 线性化再按 0.2126/0.7152/0.0722 加权。
    static func relativeLuminance(h: Double, s: Double, l: Double) -> Double {
        let c = rgb(h: h, s: s, l: l)
        func lin(_ v: Double) -> Double {
            v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    static func clampL(_ l: Double, _ r: ClosedRange<Double>) -> Double {
        min(max(l, r.lowerBound), r.upperBound)
    }

    /// 原样的颜色（不过护栏）—— 只用来画取色器上那颗色卡和色盘回填。
    /// ⚠️ 界面主色**不许**用它，用 `accent(_:)`。
    static func rawColor(_ argb: Int) -> Color {
        Color(red: Double((argb >> 16) & 0xFF) / 255,
              green: Double((argb >> 8) & 0xFF) / 255,
              blue: Double(argb & 0xFF) / 255)
    }

    // MARK: hex ↔ ARGB

    static func argb(fromHex hex: String) -> Int? {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        return 0xFF000000 | v
    }

    static func hex(fromArgb argb: Int) -> String {
        String(format: "#%06X", argb & 0xFFFFFF)
    }

    // MARK: HSL

    static func hsl(_ argb: Int) -> (h: Double, s: Double, l: Double) {
        let r = Double((argb >> 16) & 0xFF) / 255
        let g = Double((argb >> 8) & 0xFF) / 255
        let b = Double(argb & 0xFF) / 255
        let mx = max(r, g, b), mn = min(r, g, b)
        let l = (mx + mn) / 2
        let d = mx - mn
        guard d > 0 else { return (0, 0, l) }
        let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
        var h: Double
        if mx == r {
            h = (g - b) / d + (g < b ? 6 : 0)
        } else if mx == g {
            h = (b - r) / d + 2
        } else {
            h = (r - g) / d + 4
        }
        return (h * 60, s, l)
    }

    /// HSL → RGB（0–1 三个分量）。**SwiftUI 的 Color 读不出分量**，所以中间这一步发元组。
    static func rgb(h: Double, s: Double, l: Double) -> (r: Double, g: Double, b: Double) {
        let c = (1 - abs(2 * l - 1)) * s
        let hp = h.truncatingRemainder(dividingBy: 360) / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        var r = 0.0, g = 0.0, b = 0.0
        switch hp {
        case ..<1: r = c; g = x
        case ..<2: r = x; g = c
        case ..<3: g = c; b = x
        case ..<4: g = x; b = c
        case ..<5: r = x; b = c
        default:   r = c; b = x
        }
        let m = l - c / 2
        return (r + m, g + m, b + m)
    }

    static func color(h: Double, s: Double, l: Double) -> Color {
        let c = rgb(h: h, s: s, l: l)
        return Color(red: c.r, green: c.g, blue: c.b)
    }
}

// MARK: - 根视图盯着主题色（2026-12-15 修「自定义色改了界面不动」）

/// 根视图（`CommissionBookApp`）挂这个 —— 主题色一改，整个 App 当场重画。
///
/// ⚠️⚠️ **为什么不能靠 `@AppStorage` 挂在 App 上**（2026-12-15 逸风报的 bug 就出在这）：
///     build37/39 时 `CommissionBookApp` 里写了
///       `@AppStorage(ThemeChoice.customKey) private var themeCustomHex`
///     还配了注释说「挂上就跟着重画」—— **可那个值从头到尾没在 body 里被读过**。
///     `@AppStorage` 只把「这次 body 求值里读过的值」算作依赖，没读到就等于没挂。
///     ⇒ 症状正是逸风说的：切到自定义之后再拖色盘，界面纹丝不动；先切到别的色
///       再切回来（那时 `themeRaw` 变了）才一下全变。
///     ⇒ 现在直接听 `UserDefaults.didChangeNotification`，用 `@Published` 往外推 ——
///       不再赌「有没有被读到」这种暗规则。
///     安卓那边（`AppState.themeCustomHex`）本来就是 Compose 的 `mutableStateOf`，
///     一脚踩不着这个坑 —— 所以只有 iOS 版有这个毛病。
final class ThemeStore: ObservableObject {
    static let shared = ThemeStore()

    /// 现在用的是哪一套
    @Published private(set) var choice: ThemeChoice
    /// 用户挑的自定义色（ARGB）。
    /// ⚠️ 必须单独发一次：一直停在 `.custom` 时再拖色盘，`choice` 一个字节都不变，
    ///    只有这个值在动 —— 靠它把根视图推着重算。
    @Published private(set) var customArgb: Int

    private var observer: NSObjectProtocol?

    private init() {
        choice = ThemeChoice.current
        customArgb = ThemeChoice.customArgb
        observer = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
    }

    /// 主色。`choice` / `customArgb` 哪个变了，根视图都会重算，这里就跟着给出新颜色。
    var accent: Color { choice.accent }

    /// 设置页点了某套色：**先把 `@Published` 改掉**（根视图当场重算），再落盘。
    /// 不等 UserDefaults 那条通知 —— 通知是异步的，能不等就不等。
    func applyChoice(_ c: ThemeChoice) {
        if choice != c { choice = c }
        UserDefaults.standard.set(c.rawValue, forKey: ThemeChoice.key)
    }

    /// 设置页拖了色盘：同理，先改 `@Published` 再落盘；顺手把当前这套切到 `.custom`
    /// （不然停在别的色上，拖完色盘界面不动 —— 那就是 bug 的另一半）。
    func applyCustom(hex: String) {
        if let argb = ThemeMath.argb(fromHex: hex), argb != customArgb { customArgb = argb }
        if choice != .custom { choice = .custom }
        UserDefaults.standard.set(hex, forKey: ThemeChoice.customKey)
        UserDefaults.standard.set(ThemeChoice.custom.rawValue, forKey: ThemeChoice.key)
    }

    private func refresh() {
        let c = ThemeChoice.current
        let a = ThemeChoice.customArgb
        if c != choice { choice = c }
        if a != customArgb { customArgb = a }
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
    @AppStorage(ThemeChoice.customKey) private var customHex = "#2E74CA"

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
                .fill(swatchColor(c))
                .frame(width: 38, height: 38)
            if on {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .overlay {
            Circle()
                .strokeBorder(swatchColor(c).opacity(on ? 0.28 : 0), lineWidth: 4)
                .padding(-5)
        }
    }

    /// 色卡上那颗圆用哪个颜色。
    /// 「自定义」那张**画用户挑的原色**（不然看不出自己挑的是啥），
    /// 其余四张就是各自的主色。
    private func swatchColor(_ c: ThemeChoice) -> Color {
        c == .custom ? ThemeMath.rawColor(ThemeChoice.customArgb) : c.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                ForEach(ThemeChoice.allCases) { c in
                    Button {
                        guard !followIcon else { return }
                        themeRaw = c.rawValue
                        // ⚠️ 2026-12-15：这句是「根视图当场换色」的正主（见 ThemeStore）
                        ThemeStore.shared.applyChoice(c)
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

            // 自定义颜色（2026-12-14 第二轮加）
            // ⚠️ 系统 ColorPicker（跟水印颜色那支同一个）—— 它没有预设槽，所以上面那排
            //    色卡还是留着当快选；拖这里就是「用自定义」，色卡自动跳到第 5 颗。
            // ⚠️ 挑的颜色**不会原样用**：亮度会被护栏夹一把（见 ThemeMath），
            //    所以拖完看到的界面颜色可能跟色盘上那个不完全一样 —— 那是故意的。
            ColorPicker(String(localized: "自定义颜色"),
                        selection: customBinding,
                        supportsOpacity: false)
                .disabled(followIcon)
                .opacity(followIcon ? 0.35 : 1)

            Divider()

            Toggle(String(localized: "跟随图标"), isOn: $followIcon)
                .onChange(of: followIcon) { _, on in
                    // 刚打开 → 立刻跟到当前图标那一套
                    if on {
                        let t = ThemeChoice.forIcon(AppIconChoice.current)
                        themeRaw = t.rawValue
                        ThemeStore.shared.applyChoice(t)   // 根视图当场换色（见 ThemeStore）
                    }
                }
        }
        .padding(.vertical, 2)
    }

    /// 系统取色器 ↔ 存下来的十六进制
    private var customBinding: Binding<Color> {
        Binding(
            get: { ThemeMath.rawColor(ThemeChoice.customArgb) },
            set: { c in
                let hex = ThemeMath.hex(fromArgb: Watermark.argb(from: c))
                customHex = hex
                // ⚠️⚠️ 2026-12-15 修（逸风报的 bug）：以前这里只写 `customHex` 和 `themeRaw`。
                //    已经停在「自定义」上时，`themeRaw` 没变 → 根视图不重算 → 界面不动，
                //    得先切到别的色再切回来。现在走 ThemeStore，`@Published` 一变必重画。
                ThemeStore.shared.applyCustom(hex: hex)
                // 拖了颜色 = 我要用自定义。跟随图标跟自定义互斥，直接关掉那个开关，
                // 不然会出现「开着跟随图标但显示的是我自己挑的色」这种看不懂的状态。
                if followIcon { followIcon = false }
                themeRaw = ThemeChoice.custom.rawValue
            }
        )
    }
}
