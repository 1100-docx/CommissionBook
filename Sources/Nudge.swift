//
//  Nudge.swift  ·  催稿 / 催尾款话术
//
//  三档语气（客气 / 正常 / 直接），文案照安卓 strings.xml 逐字搬：
//    买家模式 → 催交稿；画师模式 → 催尾款（跟「钱的方向」一起切）
//  全在本机拼，不联网、不上传 —— App 没有一行联网代码。
//

import SwiftUI

enum Nudge {

    static func title(_ mode: AppMode) -> String {
        mode == .artist ? String(localized: "催尾款") : String(localized: "催交稿")
    }

    /// 三档：(语气名, 正文)
    static func options(_ c: Commission, _ mode: AppMode) -> [(String, String)] {
        let name = c.artist.isEmpty ? Terms.otherBlank(mode) : c.artist
        let title = c.title.isEmpty ? String(localized: "这一单") : c.title
        let unpaid = Money.text(c.unpaid)
        let when = c.whenWord

        let polite = String(localized: "客气")
        let normal = String(localized: "正常")
        let direct = String(localized: "直接")

        if mode == .artist {
            return [
                (polite, String(format: String(localized: "%@ 你好～%@ 已经交稿啦，尾款 %@ 方便的时候结一下就好，不催的～"),
                                name, title, unpaid)),
                (normal, String(format: String(localized: "%@ 你好，%@ 已经交付，还差尾款 %@，方便这两天转一下吗？谢谢～"),
                                name, title, unpaid)),
                (direct, String(format: String(localized: "%@，%@ 的尾款 %@ 还没到账（%@），麻烦尽快结一下哈。"),
                                name, title, unpaid, when)),
            ]
        } else {
            return [
                (polite, String(format: String(localized: "%@ 老师好～想问问 %@ 的进度怎么样啦，%@，有空回我一下就行～"),
                                name, title, when)),
                (normal, String(format: String(localized: "%@ 你好，%@ %@，想确认一下交付时间，方便的话回我一下～"),
                                name, title, when)),
                (direct, String(format: String(localized: "%@，%@ %@，麻烦给我一个确切的交稿时间，谢谢。"),
                                name, title, when)),
            ]
        }
    }
}

// MARK: - 话术 Sheet

struct NudgeSheet: View {
    let commission: Commission
    let mode: AppMode
    var onCopied: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(String(localized: "挑一段复制，去微信发给他就行 · 全在手机上生成"))
                        .font(.system(size: 12))
                        .foregroundStyle(CBColor.textSecond)
                        .padding(.top, 4)

                    ForEach(Nudge.options(commission, mode), id: \.0) { tone, body in
                        SoftCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(tone)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(CBColor.accent)
                                    Spacer()
                                    Button {
                                        #if os(iOS)
                                        UIPasteboard.general.string = body
                                        #endif
                                        Haptics.tick()
                                        onCopied(tone)
                                        dismiss()
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "doc.on.doc")
                                                .font(.system(size: 13))
                                            Text(String(localized: "复制"))
                                                .font(.system(size: 13, weight: .semibold))
                                        }
                                        .foregroundStyle(CBColor.accent)
                                    }
                                    .buttonStyle(.plain)
                                }
                                Text(body)
                                    .font(.system(size: 13.5))
                                    .foregroundStyle(CBColor.textPrimary)
                                    .lineSpacing(5)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .background(CBColor.bg)
            .navigationTitle(Nudge.title(mode))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
