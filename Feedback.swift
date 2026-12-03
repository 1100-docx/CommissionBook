//
//  Feedback.swift
//  反馈与建议 —— 点一下就跳到你手机上的邮件 App
//
//  ⚠️ 2026-12-03 重写。旧版是「自己写一段、复制到剪贴板、你去 GitHub 提 Issue」，
//     逸风看了直接说「反馈功能应该是直接跳转到邮箱进行反馈」。
//     现在的做法（跟安卓 `FeedbackScreen.kt` 是同一套思路）：
//       · 点「复制邮箱，并打开邮件 App」→ 地址进剪贴板 + 打开系统邮件 App
//       · 主题和正文已经替他写好：版本号、机型、系统版本自动填，不想发可以删
//       · 手机上没装邮件 App 就只复制，给一句「粘到微信、QQ 都行」
//
//  App 自己不联网、没有服务器 —— 这一整套只是把 `mailto:` 递给系统，邮件从你的
//  邮箱里发出去，不经过这个 App。（这句也要露在界面最底下，别让人误会。）
//

import SwiftUI
import UIKit

struct FeedbackView: View {
    /// 完成（这是一个 Sheet，顶栏右上角那个胶囊）
    let onClose: () -> Void

    /// 收反馈的邮箱 —— 跟安卓 `FeedbackScreen.kt` 的 FEEDBACK_EMAIL 是同一个地址。
    /// 以后要换只改这一行。
    static let email = "error1100@icloud.com"

    @Environment(\.openURL) private var openURL
    @State private var note = ""

    // MARK: 自动填的那些行

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "?"
    }

    private var build: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "?"
    }

    /// 邮件主题：带上版本号，收到的人一眼知道是哪个包。
    /// 用的是原版那条 key（`约稿账本 反馈（iOS %@）`），别自己另起一个。
    private var subject: String {
        String(format: String(localized: "约稿账本 反馈（iOS %@）"), version)
    }

    /// 邮件正文。**故意不做本地化** —— 这封信是写给作者（中国人）看的，
    /// 用中文写反而对他最方便；替他填好的机型信息也一样。
    private var mailBody: String {
        let device = UIDevice.current
        var lines = [
            "说一下我想说的：",
            "（哪儿不对劲、想要什么功能、想夸想骂都行）",
            "",
            "",
            "——————————",
            "下面这几行是自动填的，不想发可以删掉：",
            "版本：约稿账本 iOS \(version)（\(build)）",
            "机型：\(device.model)",
            "系统：\(device.systemName) \(device.systemVersion)",
        ]
        // App 里的模式 / 记录条数 —— 排查问题常常就差这两行
        let mode = UserDefaults.standard.string(forKey: ModeStore.key) ?? "?"
        lines.append("模式：\(mode)")
        lines.append("条数：\(Storage.load().count)")
        return lines.joined(separator: "\n")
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

    // MARK: 动作

    /// 复制邮箱 + 打开邮件 App。打不开（没装 / 没配）就退化成「只复制」。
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
                // 系统里没有能接 mailto: 的 App —— 别让人卡在这儿
                note = String(localized: "邮箱已经帮你复制好了 —— 粘到微信、QQ、任何地方都行。")
            }
        }
    }

    // MARK: 界面（照逸风给的那张截图排的）

    var body: some View {
        List {
            // ① 邮箱 + 那颗主按钮
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "发给这个邮箱"))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.tint)
                    Text(Self.email)
                        .font(.body.weight(.semibold))
                        .textSelection(.enabled)
                }
                .padding(.vertical, 2)

                Button {
                    copyAndOpenMail()
                } label: {
                    Label(String(localized: "复制邮箱，并打开邮件 App"),
                          systemImage: "doc.on.doc")
                        .font(.body.weight(.medium))
                }

                if !note.isEmpty {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            // ② 为什么不能「点一下就传出去」
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "为什么得你手动发一下"))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.tint)
                    Text(String(localized: "这个 App 没有服务器、没有账号 —— 它没有「替你上报」的通道，所以反馈得你自己发一下。\n\n点上面那颗按钮，你的邮件 App 会打开，正文我替你写好了（版本、系统都填好了，不想发就删掉）。发不发、写什么，全由你定。"))
                        .font(.callout)
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 2)
            }

            // ③ 别的路子
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "别的路子也行"))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.tint)
                    Text(String(localized: "· 「复制邮箱」会把地址放进剪贴板 —— 粘到微信 / QQ 发给作者本人也行\n· 或者去 GitHub 提 Issue：github.com/1100-docx/CommissionBook/issues"))
                        .font(.callout)
                        .foregroundStyle(.primary)
                }
                .padding(.vertical, 2)
            }
        }
        .navigationTitle(String(localized: "反馈与建议"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "完成"), action: onClose)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Text(String(localized: "打开的是你手机上的邮件 App，不是本 App 在联网。"))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(.bar)
        }
    }
}
