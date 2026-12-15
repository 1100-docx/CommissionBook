//
//  AppIcon.swift
//
//  换图标（2026-12-03 接上真实现）。
//
//  四套图标一直躺在 Assets.car 里 —— 主图标 `AppIcon`（冰蓝）+ 三个 alternate
//  `AppIcon-Dark` / `AppIcon-Mint` / `AppIcon-Sakura`，Info.plist 的
//  `CFBundleIcons → CFBundleAlternateIcons` 也早就声明好了。之前设置页那格是
//  个 `Text("在设置里换图标")` 占位，等于白放着。
//
//  ⚠️ 预览图**不是**拿 AppIcon 显示的 —— 图标类资源 `UIImage(named: "AppIcon")`
//     取不到（那是 Icon Image，不给 App 自己读）。catalog 里另外有四张普通的
//     Image 资源 `PreviewIce` / `PreviewDark` / `PreviewMint` / `PreviewSakura`，
//     就是给这一页用的，直接 `Image("PreviewIce")`。
//

import SwiftUI

// MARK: - 四套图标

enum AppIconChoice: String, CaseIterable, Identifiable {
    /// 冰蓝 = 主图标。回到它要 `setAlternateIconName(nil)`，不是设个名字
    case ice    = ""
    case dark   = "AppIcon-Dark"
    case mint   = "AppIcon-Mint"
    case sakura = "AppIcon-Sakura"

    var id: String { rawValue }

    /// 传给 `setAlternateIconName` 的名字；主图标是 nil
    var alternateName: String? { self == .ice ? nil : rawValue }

    var label: String {
        switch self {
        case .ice:    return String(localized: "冰蓝")
        case .dark:   return String(localized: "暗夜")
        case .mint:   return String(localized: "薄荷")
        case .sakura: return String(localized: "樱粉")
        }
    }

    /// 预览图在 Assets.car 里的名字
    var previewAsset: String {
        switch self {
        case .ice:    return "PreviewIce"
        case .dark:   return "PreviewDark"
        case .mint:   return "PreviewMint"
        case .sakura: return "PreviewSakura"
        }
    }

    /// 名字那行小字跟着图标自己的配色走（跟截图一致）
    var accent: Color {
        switch self {
        case .ice:    return Color(red: 0.20, green: 0.42, blue: 0.92)
        case .dark:   return Color(red: 0.24, green: 0.27, blue: 0.33)
        case .mint:   return Color(red: 0.16, green: 0.65, blue: 0.53)
        case .sakura: return Color(red: 0.90, green: 0.45, blue: 0.62)
        }
    }

    /// 现在桌面上用的是哪套
    ///
    /// ⚠️⚠️ 2026-12-15 第五轮（逸风：「还是有 Bug」）：**不再以 `alternateIconName` 为准**。
    ///    它读不准 —— 刚启动可能读到 nil、换完那一会儿也可能读到旧值，而 nil 恰好等于「冰蓝」。
    ///    前四轮全栽在这上面（换完不跟色、重启掉回冰蓝）。
    ///    ⇒ 真相存在 `stored`（我们自己记的）里；系统读得到就参考一下，读不到不慌。
    static var current: AppIconChoice {
        if let name = UIApplication.shared.alternateIconName,
           let c = allCases.first(where: { $0.rawValue == name }) { return c }
        return stored
    }

    /// 用户选了哪套图标 —— **我们自己记**。
    ///
    /// 点哪个就记哪个（`pick` 里写），所以配色、设置页那句「现在是「暗夜」」都不再依赖系统那头的读数。
    /// iOS 只允许 App 自己换图标，所以这条记录天然是准的。
    static let storedKey = "appIconChoice"

    static var stored: AppIconChoice {
        get {
            if let s = UserDefaults.standard.string(forKey: storedKey),
               let c = allCases.first(where: { $0.rawValue == s }) { return c }
            // 老版本升上来还没记过 → 拿系统那头的值兜一次
            if let name = UIApplication.shared.alternateIconName,
               let c = allCases.first(where: { $0.rawValue == name }) { return c }
            return .ice
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: storedKey) }
    }
}

// MARK: - 设置页那一格

struct AppIconPicker: View {
    @State private var current: AppIconChoice = .current
    @State private var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                ForEach(AppIconChoice.allCases) { choice in
                    Button {
                        pick(choice)
                    } label: {
                        VStack(spacing: 8) {
                            Image(choice.previewAsset)
                                .resizable()
                                .aspectRatio(1, contentMode: .fit)
                                .frame(width: 58, height: 58)
                                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                                // 选中的那套描一圈自己的颜色 —— 一眼看出当前是哪个
                                .overlay {
                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                        .strokeBorder(current == choice ? choice.accent : .clear,
                                                      lineWidth: 2.5)
                                }
                                .opacity(current == choice ? 1 : 0.9)

                            Text(choice.label)
                                .font(.caption)
                                .fontWeight(current == choice ? .semibold : .regular)
                                .foregroundStyle(choice.accent)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(choice.label)
                    .accessibilityAddTraits(current == choice ? [.isSelected] : [])
                }
            }
            .padding(.vertical, 4)

            // 换失败（系统不给换）时说一句人话，别让人以为是点了没反应
            if let note {
                Label(note, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    private func pick(_ choice: AppIconChoice) {
        // ⚠️⚠️ 2026-12-15 第五轮（逸风：「还是有 Bug」）——**彻底不依赖系统回调**：
        //   点图标 = 我要这套图标，也要这套色。**颜色当场跟**（就在这儿做），
        //   系统那头换没换成只影响「要不要弹提示」，不再能拖住换色。
        //   前四轮的错都在「等回调 / 读 alternateIconName 再决定」，而这两样都读不准。
        let wasStored = AppIconChoice.stored == choice
        AppIconChoice.stored = choice
        if current != choice { current = choice }
        ThemeChoice.syncWithIcon(choice)

        guard UIApplication.shared.supportsAlternateIcons else {
            note = String(localized: "这台设备不支持换图标。")
            return
        }
        // 点的是已经选过的那套、系统那头也读得到同一套 → 别去麻烦系统
        // ⚠️ 两个条件都得成立才跳过：只凭「记过」就跳过的话，上一次真没换成时
        //    就再也没有机会重试了（逸风就是靠再点一下才换上的）。
        if wasStored, UIApplication.shared.alternateIconName == choice.alternateName {
            note = nil
            return
        }
        note = nil
        UIApplication.shared.setAlternateIconName(choice.alternateName) { err in
            DispatchQueue.main.async { settle(expected: choice, error: err) }
        }
        // 那个回调有时给得很晚、有时压根不来 → 再排一次自查
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.settle(expected: choice, error: nil) }
    }

    /// 只管「系统到底换没换成」这一句提示 —— **配色早在 `pick` 里当场跟完了，不归它管**。
    ///
    /// 判据也不敢全信：只有「报错」+「系统那头读到的是另一套图标」两个都成立才说话。
    /// 读到旧值 / 读不到，一律忍着不误报。
    private func settle(expected: AppIconChoice, error: Error?) {
        let sys = UIApplication.shared.alternateIconName
        if sys == expected.alternateName { note = nil; return }
        if error != nil, let sys, sys != expected.alternateName {
            note = String(localized: "系统没让换，稍后再试一次。")
        }
    }
}

// MARK: - 金额格式化（全局辅助）

func cbMoney(_ v: Double) -> String {
    if v.truncatingRemainder(dividingBy: 1) == 0 {
        return String(format: "¥%.0f", v)
    }
    return String(format: "¥%.2f", v)
}
