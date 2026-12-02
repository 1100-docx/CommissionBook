//
//  CBStyle.swift  ·  配色与小组件
//
//  对齐截图：纯黑底 / 深灰卡片 / 白字 / 次要灰 / 亮蓝强调 / 橙色金额
//

import SwiftUI

// MARK: - 颜色

enum CBColor {
    static let bg           = Color.black
    static let card         = Color(white: 0.11)
    static let chip         = Color(white: 0.16)
    static let chipActive   = Color(white: 0.24)
    static let line         = Color(white: 0.20)
    static let textPrimary  = Color.white
    static let textSecond   = Color(white: 0.56)
    static let accent       = Color(red: 0.04, green: 0.48, blue: 1.0)
    static let orange       = Color(red: 1.0,  green: 0.58, blue: 0.0)

    /// 状态胶囊的底色（低饱和蓝，跟截图一致）
    static let statusBlueBg = Color(red: 0.06, green: 0.20, blue: 0.42)

    /// 没设头像时按名字取一个固定色，同一名字永远是同一个颜色
    static func avatarColors(_ name: String) -> [Color] {
        let palette: [(Double, Double, Double)] = [
            (0.35, 0.62, 0.95), (0.55, 0.45, 0.92), (0.95, 0.55, 0.65),
            (0.40, 0.78, 0.70), (0.95, 0.72, 0.35), (0.75, 0.60, 0.95),
        ]
        // 用稳定的字符和当哈希（Swift 的 hashValue 每次启动会变，不能用来配色）
        var sum = 0
        for u in name.unicodeScalars { sum = (sum &* 31 &+ Int(u.value)) & 0x7FFFFFFF }
        let a = palette[sum % palette.count]
        let b = palette[(sum / 7 + 3) % palette.count]
        return [Color(red: a.0, green: a.1, blue: a.2),
                Color(red: b.0, green: b.1, blue: b.2)]
    }
}

// MARK: - 头像

struct CBAvatar: View {
    let name: String
    var size: CGFloat = 44

    private var initial: String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "?" : String(t.prefix(1))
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

// MARK: - 状态胶囊

struct CBStatusPill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(CBColor.accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(CBColor.statusBlueBg, in: Capsule())
    }
}

// MARK: - 四段进度条

struct CBProgressBar: View {
    /// 0...4
    let stage: Int
    var filled: Color = CBColor.accent

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<CommissionStatus.stageCount, id: \.self) { i in
                Capsule()
                    .fill(i < stage ? filled : CBColor.chipActive)
                    .frame(height: 4)
            }
        }
    }
}

// MARK: - 日期显示
enum CBDate {
    private static let zh: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f
    }()

    private static let other: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    static func text(_ d: Date) -> String {
        let isZh = Locale.current.language.languageCode?.identifier == "zh"
        return isZh ? zh.string(from: d) : other.string(from: d)
    }
}

// MARK: - 离屏渲染开关

/// `ImageRenderer` 画不出 `TextField`（会渲成黄底禁止符）。
/// 只用于我把界面渲成 PNG 给你看，App 里永远是 false。
enum CBRenderMode {
    static var staticFields = false
}
