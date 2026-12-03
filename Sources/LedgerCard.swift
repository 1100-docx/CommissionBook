//
//  LedgerCard.swift  ·  账本里一张卡的正面
//
//  结构照安卓 CommissionCard：头像 + 名字 + 内容 + 状态胶囊 → 四段阶段条
//  → 金额（总价当主角、已付降成小字）+ 截止天数 → 备注。
//  单独的卡背面（滑动按钮）在 SwipeCard.swift。
//

import SwiftUI

struct LedgerCardBody: View {
    let commission: Commission
    let mode: AppMode

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                AvatarBubble(name: commission.artist.isEmpty ? "？" : commission.artist, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(commission.artist.isEmpty ? Terms.otherBlank(mode) : commission.artist)
                        .font(.system(size: 16, weight: .semibold))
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

            StageBar(status: commission.status)
                .padding(.top, 12)

            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(Money.text(commission.total))
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(CBColor.textPrimary)
                Text("\(Terms.paid(mode)) \(Money.text(commission.deposit))")
                    .font(.system(size: 12))
                    .foregroundStyle(CBColor.textSecond)
                if !commission.photos.isEmpty {
                    photoBadge
                }
                Spacer(minLength: 6)
                deadlineLabel
            }
            .padding(.top, 11)

            if !commission.note.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "note.text")
                        .font(.system(size: 11))
                        .foregroundStyle(CBColor.textSecond.opacity(0.75))
                    Text(commission.note)
                        .font(.system(size: 12))
                        .foregroundStyle(CBColor.textSecond)
                        .lineLimit(1)
                }
                .padding(.top, 9)
            }
        }
        .padding(14)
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

    @ViewBuilder
    private var deadlineLabel: some View {
        if commission.status == .delivered {
            Text(String(localized: "已交付"))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(stageColor(.delivered))
        } else if let (text, urgent) = commission.deadlineText() {
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(urgent ? CBColor.red : CBColor.textSecond)
        } else {
            Text(CBDate.short(commission.date))
                .font(.system(size: 12))
                .foregroundStyle(CBColor.textSecond)
        }
    }
}
