//
//  Help.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 帮助 / 隐私政策 / 反馈

struct HelpView: View {
    let mode: AppMode
    var body: some View {
        List {
            Section(String(localized: "这个 App 是做什么的")) {
                Text(String(localized: "记录约稿：谁、多少钱、做到哪一步、什么时候交付。数据只存在你的手机上。"))
            }
            Section(String(localized: "怎么用")) {
                Text(String(localized: "点右下角「＋」记一单；底部三个标签分别是账本、\(mode.other)、统计。设置里有备份、提醒、外观等。"))
            }
            Section(String(localized: "数据")) {
                NavigationLink(String(localized: "隐私政策")) { PrivacyPolicyView() }
                Text(String(localized: "首次打开会有两条「示例 ·」的假数据，可以在列表顶上一键清掉。"))
            }
        }
        .navigationTitle(String(localized: "帮助"))
    }
}

struct PrivacyPolicyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(String(localized: "隐私政策")).font(.title2.bold())
                Text(String(localized: "本 App 是个人做的小工具，免费分享，不盈利，不为商业目的收集任何数据。"))
                Text(String(localized: "你的约稿记录、画师备注、参考图只存在这台设备上，不会上传到任何服务器。"))
                Text(String(localized: "备份文件由你自己导出、自己保存；如果设置了密码，备份会用 AES-256-GCM 加密。"))
                Text(String(localized: "App 不使用任何统计或广告 SDK，不申请通讯录、定位等无关权限。"))
            }
            .padding()
        }
        .navigationTitle(String(localized: "隐私政策"))
    }
}

struct FeedbackView: View {
    @State private var text = ""
    @State private var sent = false
    var body: some View {
        List {
            Section {
                TextEditor(text: $text).frame(minHeight: 120)
                Button(String(localized: "复制反馈内容")) {
                    UIPasteboard.general.string = text
                    sent = true
                }
                if sent { Text(String(localized: "已复制，可以贴到 GitHub Issue 发给我")).font(.caption).foregroundStyle(.secondary) }
            } footer: {
                Text("github.com/1100-docx/CommissionBook/issues")
            }
        }
        .navigationTitle(String(localized: "反馈"))
    }
}
