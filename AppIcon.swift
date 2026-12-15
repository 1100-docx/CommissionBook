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
    static var current: AppIconChoice {
        guard let name = UIApplication.shared.alternateIconName else { return .ice }
        return allCases.first { $0.rawValue == name } ?? .ice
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
        // ⚠️ 2026-12-15 改：已经就是这个图标时，原来直接 return —— 于是「图标早就是暗夜、
        //    主色没跟过来」这种状态永远修不好（逸风：「必须先切到别的图标才能切回暗夜」）。
        //    现在照样对一次「跟随图标」，只是不再麻烦系统。
        if choice == current {
            ThemeChoice.syncWithIcon(choice)
            return
        }
        guard UIApplication.shared.supportsAlternateIcons else {
            note = String(localized: "这台设备不支持换图标。")
            return
        }
        note = nil
        UIApplication.shared.setAlternateIconName(choice.alternateName) { err in
            DispatchQueue.main.async {
                if err != nil {
                    note = String(localized: "系统没让换，稍后再试一次。")
                    current = .current        // 以系统的实际状态为准，别把界面骗了
                } else {
                    current = choice
                    // 开着「跟随图标」的话，主色跟着换（2026-12-14）
                    ThemeChoice.syncWithIcon(choice)
                }
            }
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
