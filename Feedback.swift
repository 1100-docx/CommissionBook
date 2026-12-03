//
//  Feedback.swift
//  反馈与建议 —— 点一下就跳到你手机上的邮件 App
//
//  ⚠️ 2026-12-03 重写。旧版是「自己写一段、复制到剪贴板、你去 GitHub 提 Issue」，
//     逸风看了直接说「反馈应该是直接跳转到邮箱」，并给了截图。现在按截图排：
//       ① 发给这个邮箱（蓝色小标题 + 地址 + 「复制邮箱，并打开邮件 App」）
//       ② 为什么得你手动发一下
//       ③ 别的路子也行
//       ④ 页脚一句「打开的是你手机上的邮件 App，不是本 App 在联网。」
//
//  ⚠️ 版面刻意拆成两层：
//       `FeedbackContent` —— 纯 SwiftUI，不碰 UIKit（为了能离屏渲出对照图）
//       `FeedbackView`    —— 外壳：顶栏标题、完成按钮、复制 + 打开邮件这些副作用
//     改版面只动 FeedbackContent；那一层别引进 UIKit，不然渲不出图。
//

import SwiftUI
import UIKit

// MARK: - 反馈

// >>> RENDER:BEGIN —— 这一段要能被离屏渲染脚本原样抽走（只许用 Foundation + SwiftUI）
struct FeedbackContent: View {
    /// 收反馈的邮箱
    let email: String
    /// 按钮下面那行状态（点过之后才有字）
    let note: String
    /// 「复制邮箱，并打开邮件 App」
    let onPrimary: () -> Void

    private var pageBG: Color { Color(.systemGroupedBackground) }
    private var cardBG: Color { Color(.secondarySystemGroupedBackground) }

    private func card<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .background(cardBG, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 20) {
                    // ① 邮箱 + 主按钮
                    card {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(String(localized: "发给这个邮箱"))
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.tint)
                            Text(email)
                                .font(.title3.weight(.semibold))
                                .textSelection(.enabled)
                        }

                        Button(action: onPrimary) {
                            Label(String(localized: "复制邮箱，并打开邮件 App"),
                                  systemImage: "doc.on.doc")
                                .font(.callout.weight(.medium))
                        }
                        .padding(.top, 2)

                        if !note.isEmpty {
                            Text(note)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // ② 为什么不能「点一下就传出去」
                    card {
                        Text(String(localized: "为什么得你手动发一下"))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.tint)
                        Text(String(localized: "这个 App 没有服务器、没有账号 —— 它没有「替你上报」的通道，所以反馈得你自己发一下。\n\n点上面那颗按钮，你的邮件 App 会打开，正文我替你写好了（版本、系统都填好了，不想发就删掉）。发不发、写什么，全由你定。"))
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // ③ 别的路子
                    card {
                        Text(String(localized: "别的路子也行"))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.tint)
                        Text(String(localized: "· 「复制邮箱」会把地址放进剪贴板 —— 粘到微信 / QQ 发给作者本人也行\n· 或者去 GitHub 提 Issue：github.com/1100-docx/CommissionBook/issues"))
                            .font(.callout)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 24)
            }

            // ④ 页脚（这句很重要：让人知道不是这个 App 在联网）
            Text(String(localized: "打开的是你手机上的邮件 App，不是本 App 在联网。"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.bottom, 14)
                .padding(.top, 6)
        }
        .background(pageBG)
    }
}
// >>> RENDER:END

// MARK: - 反馈（外壳：顶栏 + 复制 + 打开邮件）

struct FeedbackView: View {
    /// 完成（Sheet 顶栏右上角那个胶囊）
    let onClose: () -> Void

    /// 收反馈的邮箱 —— 跟安卓 `FeedbackScreen.kt` 的 FEEDBACK_EMAIL 是同一个。
    /// 以后要换只改这一行。
    static let email = "error1100@icloud.com"

    @Environment(\.openURL) private var openURL
    @State private var note = ""

    // MARK: 自动填进邮件的那几行

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "?"
    }

    private var build: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "?"
    }

    /// 邮件主题：带上版本号，收到的人一眼知道是哪个包。
    /// 用原版那条 key（`约稿账本 反馈（iOS %@）`），别另起一个。
    private var subject: String {
        String(format: String(localized: "约稿账本 反馈（iOS %@）"), version)
    }

    /// 邮件正文。**故意不做本地化** —— 这封信是写给作者（中国人）看的，
    /// 用中文写对他最方便；替他填好的机型信息也一样。
    private var mailBody: String {
        let device = UIDevice.current
        let mode = UserDefaults.standard.string(forKey: ModeStore.key) ?? "?"
        return [
            "说一下我想说的：",
            "（哪儿不对劲、想要什么功能、想夸想骂都行）",
            "",
            "",
            "——————————",
            "下面这几行是自动填的，不想发可以删掉：",
            "版本：约稿账本 iOS \(version)（\(build)）",
            // 2026-12-03：原来这里写的是 device.model，它只会给「iPhone」三个字，
            // 等于没填。改成机型标识 + 机型名，谁看得出是哪台。
            "机型：\(DeviceModel.prettyDescription)",
            "系统：\(device.systemName) \(device.systemVersion)",
            // 2026-12-03：生物识别到底怎样，直接写进来 —— 省得来回猜
            "生物识别：\(Biometrics.describeForSupport)",
            "模式：\(mode)",
            "条数：\(Storage.load().count)",
        ].joined(separator: "\n")
    }

    private var mailURL: URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = Self.email
        c.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: mailBody),
        ]
        return c.url
    }

    // MARK: 复制 + 打开邮件

    /// 打不开邮件 App（没装 / 没配账号）就退化成「只复制」，别让人卡在这儿。
    private func copyAndOpenMail() {
        UIPasteboard.general.string = Self.email
        Haptics.fire()

        guard let url = mailURL else {
            note = String(localized: "邮箱已经帮你复制好了 —— 粘到微信、QQ、任何地方都行。")
            return
        }
        note = String(localized: "邮箱已复制，正在打开邮件 App…")
        openURL(url) { ok in
            if !ok {
                note = String(localized: "邮箱已经帮你复制好了 —— 粘到微信、QQ、任何地方都行。")
            }
        }
    }

    var body: some View {
        FeedbackContent(email: Self.email, note: note, onPrimary: copyAndOpenMail)
            .navigationTitle(String(localized: "反馈与建议"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成"), action: onClose)
                }
            }
    }
}
