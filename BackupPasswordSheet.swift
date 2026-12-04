//
//  BackupPasswordSheet.swift
//  设密码的那一屏（「分享备份」之前）
//
//  ⚠️ 2026-12-04 加。跟安卓 `SettingsScreen.kt` 里的 `askPwd` 对话框对齐：
//     **两个框**、≥6 位、两次必须一致。为什么非要两个 —— 密码打错一个字符，
//     这份备份就永久打不开了，没有找回。多问一次比事后哭便宜。
//
//  ⚠️ 密码**不存**（不进 UserDefaults、不进钥匙串），用完就丢，跟安卓一致：
//     每次导出去现设、每次恢复现输。存了反而多一个能被翻到的口子。
//
//  ⚠️ 加密/解密的实现在 `BackupCrypto.swift`（那个文件只许 Foundation + CryptoKit，
//     要在 macOS 上原样编译跑回归）。这个文件才是 SwiftUI。
//

import SwiftUI

struct BackupPasswordSheet: View {

    /// 确认后回调密码（非空、≥6 位、两次一致 —— 这些都已经在这儿校验过了）
    var onConfirm: (String) -> Void
    var onCancel: () -> Void

    @State private var pwd = ""
    @State private var pwd2 = ""
    @State private var err: String?

    @FocusState private var focus: Int?

    private var tooShort: Bool { pwd.count < BackupCrypto.minPasswordLength }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(String(localized: "密码（至少 6 位）"), text: $pwd)
                        .textContentType(.newPassword)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($focus, equals: 0)
                    SecureField(String(localized: "再输一次"), text: $pwd2)
                        .textContentType(.newPassword)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($focus, equals: 1)
                } header: {
                    Text("给这份备份设个密码")
                } footer: {
                    if let err {
                        Text(err)
                            .foregroundStyle(.red)
                    } else {
                        Text("加了密码的备份，只有知道密码的人才能打开。安卓版和 iOS 版是同一个加密格式，两边互解。")
                    }
                }

                Section {
                    Text("⚠️ 密码**没有找回**。忘了就永久打不开这份文件 —— 建议用你自己记得住、但别人猜不到的一串。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if tooShort && !pwd.isEmpty {
                    Section {
                        Text(String(localized: "还差 \(BackupCrypto.minPasswordLength - pwd.count) 位"))
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle("设个备份密码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onCancel() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("加密导出") { commit() }
                        .disabled(pwd.isEmpty || pwd2.isEmpty)
                }
            }
            .onAppear { focus = 0 }
            .onChange(of: pwd) { _, _ in err = nil }
            .onChange(of: pwd2) { _, _ in err = nil }
        }
    }

    private func commit() {
        if pwd.count < BackupCrypto.minPasswordLength {
            err = String(localized: "密码至少要 \(BackupCrypto.minPasswordLength) 位")
            focus = 0
            return
        }
        if pwd != pwd2 {
            err = String(localized: "两次输的不一样，再对一遍")
            focus = 1
            return
        }
        onConfirm(pwd)
    }
}
