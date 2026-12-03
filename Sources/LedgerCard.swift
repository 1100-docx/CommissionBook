//
//  LedgerCard.swift  ·  账本里一张卡的正面
//
//  严格照 3.9.48 那一屏的卡片排布（从上到下）：
//    ① 头像 · 名字 · 内容 · 状态胶囊（胶囊在右上）
//    ② 总价 ¥X（「总价」灰、金额白） · 已付 ¥Y（橙色） · 日期（右对齐，年月日）
//    ③ 四段进度条（卡片最底部，全宽）
//  备注有的话插在第②行和第③行之间。
//

import SwiftUI

struct LedgerCardBody: View {
    let commission: Commission
    let mode: AppMode

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {

            // ① 头像 + 名字 + 内容 + 状态胶囊
            HStack(spacing: 12) {
                AvatarBubble(name: commission.artist.isEmpty ? "？" : commission.artist, size: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text(commission.artist.isEmpty ? Terms.otherBlank(mode) : commission.artist)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(CBColor.textPrimary)
                        .lineLimit(1)
                    Text(commission.title.isEmpty ? String(localized: "（没写内容）") : commission.title)
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                StatusChip(status: commission.status, mode: mode)
            }

            // 备注（有才显示）—— 在「总价/已付」上面，跟截图一致
            if !commission.note.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "text.bubble")
                        .font(.system(size: 11))
                        .foregroundStyle(CBColor.textSecond)
                    Text(commission.note)
                        .font(.system(size: 12))
                        .foregroundStyle(CBColor.textSecond)
                        .lineLimit(1)
                }
                .padding(.top, 9)
            }

            // ② 总价 · 已付 · 日期
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                HStack(spacing: 4) {
                    Text(String(localized: "总价"))
                        .font(.system(size: 14))
                        .foregroundStyle(CBColor.textSecond)
                    Text(Money.text(commission.total))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(CBColor.textPrimary)
                        .monospacedDigit()
                }

                HStack(spacing: 4) {
                    Text(Terms.paid(mode))
                        .font(.system(size: 14))
                        .foregroundStyle(CBColor.orange)
                    Text(Money.text(commission.deposit))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(CBColor.orange)
                        .monospacedDigit()
                }

                if !commission.photos.isEmpty {
                    photoBadge
                }

                Spacer(minLength: 8)

                Text(trailingText)
                    .font(.system(size: 13))
                    .foregroundStyle(trailingUrgent ? CBColor.red : CBColor.textSecond)
                    .monospacedDigit()
            }
            .padding(.top, 13)

            // ③ 四段进度条（最底部）
            StageBar(status: commission.status)
                .padding(.top, 14)
        }
        .padding(16)
    }

    /// 右下角那格：没填截止日就显示下单日（年月日）；填了就显示还剩几天 / 超期
    private var trailingText: String {
        if commission.status != .delivered, let (text, _) = commission.deadlineText() {
            return text
        }
        return CBDate.text(commission.date)
    }

    private var trailingUrgent: Bool {
        guard commission.status != .delivered,
              let (_, urgent) = commission.deadlineText() else { return false }
        return urgent
    }

    private var photoBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "photo")
                .font(.system(size: 9, weight: .semibold))
            Text("\(commission.photos.count)")
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(CBColor.textSecond)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(CBColor.chipActive, in: Capsule())
    }
}
