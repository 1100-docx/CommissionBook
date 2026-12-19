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
    case night      // 暗夜 —— 跟「暗夜」那张图标同一个深灰（2026-12-15 加）
    case custom     // 自定义（2026-12-14 第二轮加）

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ice:    return String(localized: "冰蓝")
        case .mint:   return String(localized: "薄荷")
        case .sakura: return String(localized: "樱粉")
        case .violet: return String(localized: "紫罗")
        case .night:  return String(localized: "暗夜")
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
        // 暗夜：**直接取那张图标自己的颜色**（AppIconChoice.dark.accent）——
        // 「跟随图标」时跟图标一个色，不是我们另外挑的灰。改图标配色这里自动跟着变。
        case .night:  return AppIconChoice.dark.accent
        case .custom: return ThemeMath.rawColor(ThemeChoice.customArgb)   // 原色直出（2026-12-15 逸风：选什么就用什么）
        }
    }

    /// 深色模式下那一档主色。
    ///
    /// ⚠️ 只有「暗夜」需要分开：它的深灰（#3D4554）压在深色底上对比度只有 1.8:1，等于看不见。
    ///    深色模式下提亮一档（同一个蓝灰），其余几套浅深都扛得住，原样用。
    var accentInDark: Color {
        switch self {
        case .night:  return Color(red: 0.56, green: 0.61, blue: 0.70)   // #8F9CB3，深底对比度 6.1:1
        default:      return accent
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
            return ThemeMath.cardGradient(ThemeChoice.customArgb, deep: false)
        case .night:
            return ThemeMath.cardGradient(0xFF3D4554, deep: false)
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
            return ThemeMath.cardGradient(ThemeChoice.customArgb, deep: true)
        case .night:
            return ThemeMath.cardGradient(0xFF3D4554, deep: true)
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
    /// ⚠️ 2026-12-15 改：「暗夜」以前落回冰蓝（注释写的是「黑灰当主色等于没颜色」）——
    ///    逸风报的：换到暗夜图标、开着「跟随图标」，主色没跟着变。
    ///    现在它对应 `.night`（就是那张图标自己的深灰）。深色模式下会提亮一档，见 `accentInDark`。
    static func forIcon(_ icon: AppIconChoice) -> ThemeChoice {
        switch icon {
        case .ice:    return .ice
        case .mint:   return .mint
        case .sakura: return .sakura
        case .dark:   return .night
        }
    }

    /// 换了图标之后叫一声。
    ///
    /// ⚠️★ 2026-12-19 第六轮（逸风：「iOS 版软件有一个 bug，就是切换图标之后会强制打开
    ///      跟随图标颜色的模式」）—— 把 12-15 那一轮的「换图标顺手把开关打开」撤掉。
    ///      当时是我为了让他「不用再点第二下」加的，结果成了替他做决定：
    ///      「跟随图标」这个开关是**他自己的选择**，App 不该替他按。
    ///      ⇒ 现在的规矩：
    ///        · 开关开着 → 换图标，主色跟着换（他要的「跟」就是这个意思）；
    ///        · 开关关着 → 换图标只换图标，主色一动不动，开关也不会被打开。
    ///      想换颜色，点一下那个开关，或者直接点色卡。
    static func syncWithIcon(_ icon: AppIconChoice) {
        ThemeStore.shared.followIconNow(icon)
    }
}

// MARK: - 自定义色的算法（2026-12-15 改成「原色直出 + 提一句」）

/// 用户挑的颜色**不再改写** —— 选什么就是什么（2026-12-15 逸风：「我还是觉得用户选什么颜色
/// 就显示什么颜色就好」→「加个提示就行了」）。
///
/// 之前那版护栏把亮度夹进一个能看清的区间，结果挑浅黄显示出来是橄榄黄 ——
/// 「我选的跟显示的不一样」，这比看不清更让人不舒服。**颜色是用户的**，我们只负责
/// 在他挑到看不清的颜色时**提一句**（`readability` 那组函数）。
///
/// ⚠️ 留着的教训（别再把亮度算错）：算「看起来有多亮」要用 **WCAG 相对亮度**
///      （红 0.2126 / 绿 0.7152 / 蓝 0.0722，且要先 sRGB 线性化），
///      不是 HSL 的 L —— 纯黄 #FFFF00 的 HSL 亮度只有 0.50，可它白底对比度只有 1.07:1。
///
/// ⚠️⚠️ **安卓 `Theme.kt` 里 `cardGradient` / `contrastOnWhite` 是同一套常数和算法，
///      改一边必须改另一边** —— 不然同一个自定义色，两端导出的分享卡颜色不一样。
enum ThemeMath {

    // ── 卡片渐变：跟白 / 跟黑线性混（两端共用同一组比例）──
    //
    // 分享卡：浅端 = 跟白混 55%，深端 = 跟黑混 30%
    // 年度报告卡：更深一档（原本两张卡就不一样，别合并）
    static let shareWhite = 0.55
    static let shareBlack = 0.30
    static let reportWhite = 0.62
    static let reportBlack = 0.45

    /// 自定义色的卡片渐变（浅端 → 深端）。
    /// `deep = true` 是年度报告卡那一张。
    static func cardGradient(_ argb: Int, deep: Bool) -> [Color] {
        [mix(argb, toWhite: deep ? reportWhite : shareWhite),
         mix(argb, toBlack: deep ? reportBlack : shareBlack)]
    }

    /// 跟白 / 跟黑线性混一把（sRGB 直接插值，别的地方都算「原色」不参与）。
    static func mix(_ argb: Int, toWhite w: Double = 0, toBlack b: Double = 0) -> Color {
        let r = Double((argb >> 16) & 0xFF) / 255
        let g = Double((argb >> 8) & 0xFF) / 255
        let bl = Double(argb & 0xFF) / 255
        func f(_ v: Double) -> Double { (v * (1 - w) + w) * (1 - b) }
        return Color(red: f(r), green: f(g), blue: f(bl))
    }

    // ── 提一句（不改颜色）──

    /// 白底上的对比度（WCAG）。1 = 完全看不见，21 = 纯黑压纯白。
    static func contrastOnWhite(_ argb: Int) -> Double {
        let c = hsl(argb)
        let y = relativeLuminance(h: c.h, s: c.s, l: c.l)
        return (1.0 + 0.05) / (y + 0.05)
    }

    /// 深色底（#1C1C1E，iOS 深色模式的底色）上的对比度。
    /// 0.0117 = #1C1C1E 相对亮度（照 0.2126/0.7152/0.0722 算出来的，不是拍的）。
    static func contrastOnDark(_ argb: Int) -> Double {
        let c = hsl(argb)
        let y = relativeLuminance(h: c.h, s: c.s, l: c.l)
        return (y + 0.05) / (0.0117 + 0.05)
    }

    /// 这个颜色是不是「在界面上可能看不太清」—— 浅底或深底有一头低于 3:1 就算。
    /// 3:1 是 WCAG 对大号字/图形的下限；这里不拦，只用来决定要不要提那一句。
    static func needsReadabilityHint(_ argb: Int) -> Bool {
        contrastOnWhite(argb) < 3.0 || contrastOnDark(argb) < 3.0
    }

    /// WCAG 相对亮度（0 = 黑，1 = 白）。先做 sRGB 线性化再按 0.2126/0.7152/0.0722 加权。
    static func relativeLuminance(h: Double, s: Double, l: Double) -> Double {
        let c = rgb(h: h, s: s, l: l)
        func lin(_ v: Double) -> Double {
            v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    /// 原样的颜色。**界面主色现在就用它**（2026-12-15 起不再改写用户挑的颜色），
    /// 也用来画取色器上那颗色卡和色盘回填。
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
        // 回到前台时再对一次「跟随图标」—— 有的状态只有那时候才看得准
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reconcileWithIcon()
        }
        // 启动时先对一次（`UIApplication.shared` 这时已经能读了，但保险起见放到下一拍）
        DispatchQueue.main.async { [weak self] in self?.reconcileWithIcon() }
    }

    /// 主色。`choice` / `customArgb` 哪个变了，根视图都会重算，这里就跟着给出新颜色。
    var accent: Color { choice.accent }

    /// 按当前是浅色还是深色，给出该用的那一档主色。
    /// ⚠️ 只有「暗夜」浅深不一样（深灰压在深底上等于看不见，见 `accentInDark`）。
    func accent(dark: Bool) -> Color { dark ? choice.accentInDark : choice.accent }

    /// 设置页点了某套色：**先把 `@Published` 改掉**（根视图当场重算），再落盘。
    /// 不等 UserDefaults 那条通知 —— 通知是异步的，能不等就不等。
    func applyChoice(_ c: ThemeChoice) {
        if choice != c { choice = c }
        UserDefaults.standard.set(c.rawValue, forKey: ThemeChoice.key)
    }

    /// 开着「跟随图标」就把它对齐一次。
    ///
    /// ⚠️⚠️ 2026-12-15 加（逸风第二次报：「切换到暗夜图标还是没有跟着变」）：
    ///     `syncWithIcon` **只在「换图标」那一下**被调用（AppIcon.swift 的 pick）。
    ///     可「跟随图标开着 + 桌面图标是暗夜 + 存下来的主色还是老的那套」这种不一致状态是能出现的：
    ///       · 先换了暗夜图标，之后才打开「跟随图标」（那条路是 `onChange` 里对，但当时图标已是暗夜）；
    ///       · 装了新版本，而图标早就换过 —— 新版本里没有任何东西去对新一次；
    ///       · 在桌面/设置里被系统改了图标。
    ///     那时没有任何东西把它对齐一次 → 看着就是「跟随图标开着，颜色没跟」。
    ///     ⇒ 现在启动时、回到前台时都过一遍这个函数。**只在「跟随图标」开着时才动**，
    ///       关着的时候用户手选的颜色一点都不会被改。
    func reconcileWithIcon() {
        guard UserDefaults.standard.bool(forKey: ThemeChoice.followIconKey) else { return }
        // ⚠️⚠️ 2026-12-15 第五轮：`AppIconChoice.current` 现在**先看我们自己记的**
        //    （`AppIconChoice.stored`），系统那个 `alternateIconName` 只当参考 ——
        //    因为它在刚启动那一刻可能读到 nil（= 冰蓝），照着「对齐」就
        //    把好好存着的主色改回冰蓝（逸风：「退出重进又会回到冰蓝那一套」）。
        //    另外「读到冰蓝一律不动」这个闸也留着：真回到冰蓝那条路走 AppIconPicker.pick，
        //    那里当场就 `syncWithIcon`，不用这里猜。
        let icon = AppIconChoice.current
        guard icon != .ice else { return }
        applyChoice(ThemeChoice.forIcon(icon))
    }

    /// 用户**自己点了某个图标** → **只在「跟随图标」开着时**把主色跟过去。
    ///
    /// ⚠️★ 2026-12-19 第六轮：这里原来会 `set(true, forKey: followIconKey)` ——
    ///    换一次图标就把开关替他打开了（逸风报的 bug）。开关不是我们的，是他的。
    ///    现在只是「读」这个开关，绝不写它。
    func followIconNow(_ icon: AppIconChoice) {
        guard UserDefaults.standard.bool(forKey: ThemeChoice.followIconKey) else { return }
        applyChoice(ThemeChoice.forIcon(icon))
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
    /// 色卡上的圆点和选中那行字，深色模式下要用提亮过的那一档（只有「暗夜」浅深不同）
    @Environment(\.colorScheme) private var scheme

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
        // 深色模式下用 `accentInDark`（只有「暗夜」跟浅色不同，其余一样）
        on ? (scheme == .dark ? c.accentInDark : c.accent) : Color.secondary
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
        if c == .custom { return ThemeMath.rawColor(ThemeChoice.customArgb) }
        return scheme == .dark ? c.accentInDark : c.accent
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

            // 2026-12-15 逸风：「用户选什么颜色就显示什么颜色就好」→「加个提示就行了」。
            // ⚠️ 颜色**照原样用**，一点都不改；只有挑到在浅底/深底上看不清的颜色时提一句。
            if picked == .custom, ThemeMath.needsReadabilityHint(ThemeChoice.customArgb) {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.footnote)
                    Text(String(localized: "这个颜色在界面上可能会看不太清 —— 颜色照你选的来，这里只提一句。"))
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(.secondary)
            }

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

            // 2026-12-15 加：开着「跟随图标」时，把「现在跟的是哪个图标」写出来。
            // ⚠️ 不为好看 —— 这个开关的状态和主色对不上时（「开着跟随图标却没跟着换」），
            //    光看色卡是看不出来的，写出来才知道到底是开关没开还是没跟过来。
            if followIcon {
                Text(String(format: String(localized: "正在跟图标同一套色（现在是「%@」）"),
                            AppIconChoice.current.label))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        // 2026-12-15 加：一进这块就把「跟随图标」对一次。
        // 万一图标是在别处换的（或者换图标那次回调没来得及对），进设置页也能自己修好。
        .onAppear { ThemeStore.shared.reconcileWithIcon() }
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
