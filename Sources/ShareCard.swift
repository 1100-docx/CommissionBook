//
//  ShareCard.swift  ·  分享这一单
//
//  把一单排成一张卡（谁、内容、多少钱、走到哪一步），图片在手机上生成，
//  直接发出去或存下来 —— 不经过任何服务器。
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct ShareCardView: View {
    let commission: Commission
    let mode: AppMode

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AvatarBubble(name: commission.artist.isEmpty ? "？" : commission.artist, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(commission.artist.isEmpty ? Terms.otherBlank(mode) : commission.artist)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(commission.title.isEmpty ? String(localized: "（没写内容）") : commission.title)
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                }
                Spacer()
                StatusChip(status: commission.status, mode: mode)
            }

            StageBar(status: commission.status, height: 8)

            HStack(alignment: .firstTextBaseline) {
                Text(Money.text(commission.total))
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.white)
                Text("\(Terms.paid(mode)) \(Money.text(commission.deposit))")
                    .font(.system(size: 13))
                    .foregroundStyle(CBColor.orange)
                Spacer()
                Text(CBDate.text(commission.date))
                    .font(.system(size: 12))
                    .foregroundStyle(CBColor.textSecond)
            }

            Text(String(localized: "由「约稿账本」生成 · 数据只在手机上"))
                .font(.system(size: 10))
                .foregroundStyle(CBColor.textFaint)
        }
        .padding(20)
        .frame(width: 360, alignment: .leading)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

#if os(iOS)
/// 把卡渲成图片，交给系统分享面板
@MainActor
func shareCardImage(_ c: Commission, mode: AppMode) -> UIImage? {
    let r = ImageRenderer(content: ShareCardView(commission: c, mode: mode))
    r.scale = 3
    return r.uiImage
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
#endif
