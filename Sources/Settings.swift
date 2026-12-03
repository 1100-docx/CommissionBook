//
//  Settings.swift  ·  设置页
//
//  照安卓排布：使用模式 → 触感 → 截止日提醒 → 常用语 → 备份与恢复 → 关于。
//  ⚠️ 跟「钱的方向」有关的词一律走 Terms，别写死。
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

struct SettingsScreen: View {
    @EnvironmentObject private var store: Store

    @State private var showPhrases = false
    @State private var showRestore = false
    @State private var exportURL: URL? = nil
    @State private var showShare = false
    @State private var toast: String? = nil

    private var mode: AppMode { store.mode }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                Text(String(localized: "设置"))
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(CBColor.textPrimary)
                    .padding(.top, 12)

                // 使用模式
                section(String(localized: "使用模式")) {
                    HStack(spacing: 10) {
                        ForEach(AppMode.allCases) { m in
                            let on = m == mode
                            Text(m == .buyer ? String(localized: "买家") : String(localized: "画师"))
                                .font(.system(size: 14, weight: on ? .semibold : .regular))
                                .foregroundStyle(on ? Color.white : CBColor.textSecond)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background {
                                    if on { Capsule().fill(CBColor.chipActive) }
                                }
                                .contentShape(Capsule())
                                .onTapGesture {
                                    withAnimation(.easeOut(duration: 0.18)) { store.mode = m }
                                }
                        }
                    }
                    .padding(4)
                    .background(CBColor.chip, in: Capsule())
                    Text(mode == .buyer
                         ? String(localized: "「画师」那摞记的是你接的稿，钱的方向会反过来。")
                         : String(localized: "「买家」那摞记的是你下的单，钱的方向会反过来。"))
                        .font(.system(size: 12))
                        .foregroundStyle(CBColor.textSecond)
                        .padding(.top, 8)
                }

                // 触感
                section(String(localized: "触感")) {
                    HStack(spacing: 8) {
                        ForEach(Array(["关", "轻", "中", "重"].enumerated()), id: \.offset) { i, t in
                            let on = Haptics.level == i
                            Text(String(localized: String.LocalizationValue(t)))
                                .font(.system(size: 14, weight: on ? .semibold : .regular))
                                .foregroundStyle(on ? Color.white : CBColor.textSecond)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background {
                                    if on { Capsule().fill(CBColor.chipActive) }
                                }
                                .contentShape(Capsule())
                                .onTapGesture {
                                    Haptics.level = i
                                    Haptics.tick()
                                }
                        }
                    }
                    .padding(4)
                    .background(CBColor.chip, in: Capsule())
                }

                // 截止日提醒
                section(String(localized: "截止日提醒")) {
                    Toggle(isOn: $store.remindersOn) {
                        Text(String(localized: "到期前 3 天 / 1 天提醒我"))
                            .font(.system(size: 15))
                            .foregroundStyle(CBColor.textPrimary)
                    }
                    .tint(CBColor.accent)
                    if store.remindersOn {
                        HStack {
                            Text(String(localized: "提醒时间"))
                                .font(.system(size: 15))
                                .foregroundStyle(CBColor.textPrimary)
                            Spacer()
                            Picker("", selection: $store.reminderHour) {
                                ForEach(10..<23, id: \.self) { h in
                                    Text("\(h):00").tag(h)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(CBColor.accent)
                        }
                        Text(String(localized: "通知里不会出现名字、内容、状态和金额。"))
                            .font(.system(size: 12))
                            .foregroundStyle(CBColor.textSecond)
                    }
                }

                // 常用语
                section(String(localized: "常用语")) {
                    Button { showPhrases = true } label: {
                        HStack {
                            Text(String(localized: "管理常用语"))
                                .font(.system(size: 15))
                                .foregroundStyle(CBColor.textPrimary)
                            Spacer()
                            Text("\(store.phrases.count)")
                                .font(.system(size: 14))
                                .foregroundStyle(CBColor.textSecond)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(CBColor.textFaint)
                        }
                    }
                    .buttonStyle(.plain)
                }

                // 备份
                section(String(localized: "备份与恢复")) {
                    Button { doExport() } label: {
                        settingsRow(String(localized: "导出一份备份"), icon: "square.and.arrow.up")
                    }
                    .buttonStyle(.plain)
                    Divider().overlay(CBColor.line)
                    Button { showRestore = true } label: {
                        settingsRow(String(localized: "从备份恢复"), icon: "clock.arrow.circlepath")
                    }
                    .buttonStyle(.plain)
                    Text(String(localized: "备份是一份 JSON，安卓版也能读 —— 数据和安卓完全互通。"))
                        .font(.system(size: 12))
                        .foregroundStyle(CBColor.textSecond)
                        .padding(.top, 4)
                }

                // 关于
                section(String(localized: "关于")) {
                    HStack {
                        Text(String(localized: "版本"))
                            .font(.system(size: 15))
                            .foregroundStyle(CBColor.textPrimary)
                        Spacer()
                        Text(appVersion)
                            .font(.system(size: 14))
                            .foregroundStyle(CBColor.textSecond)
                    }
                    Divider().overlay(CBColor.line)
                    Text(String(localized: "全工程没有一行联网代码，权限只要相册和通知。"))
                        .font(.system(size: 12))
                        .foregroundStyle(CBColor.textSecond)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(CBColor.bg)
        .sheet(isPresented: $showPhrases) {
            PhraseEditor().environmentObject(store)
        }
        .sheet(isPresented: $showRestore) {
            RestoreSheet().environmentObject(store)
        }
        .sheet(isPresented: $showShare) {
            #if os(iOS)
            if let exportURL { ActivityView(items: [exportURL]) }
            #endif
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.system(size: 13))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(CBColor.chipActive, in: Capsule())
                    .padding(.bottom, 110)
                    .transition(.opacity)
            }
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "4.0.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(CBColor.textSecond)
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func settingsRow(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .foregroundStyle(CBColor.accent)
                .frame(width: 22)
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(CBColor.textPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CBColor.textFaint)
        }
    }

    private func doExport() {
        store.saveNow()
        exportURL = Backup.export(store.commissions,
                                  notes: store.artistNotes,
                                  avatars: store.artistAvatars)
        if exportURL == nil {
            toast = String(localized: "账本是空的，先存一单再备份")
            clearToast()
        } else {
            showShare = true
        }
    }

    private func clearToast() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            withAnimation(.easeOut(duration: 0.2)) { toast = nil }
        }
    }
}

// MARK: - 常用语

struct PhraseEditor: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField(String(localized: "写一句常用语"), text: $draft)
                        Button(String(localized: "加入")) {
                            let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !t.isEmpty else { return }
                            store.phrases.append(t)
                            draft = ""
                        }
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section {
                    ForEach(Array(store.phrases.enumerated()), id: \.offset) { i, p in
                        Text(p).font(.system(size: 14))
                    }
                    .onDelete { idx in
                        store.phrases.remove(atOffsets: idx)
                    }
                } footer: {
                    Text(String(localized: "写单时点备注下面的「插入常用语」，是追加不是覆盖。"))
                }
            }
            .scrollContentBackground(.hidden)
            .background(CBColor.bg)
            .navigationTitle(String(localized: "常用语"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - 恢复

struct RestoreSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var list: [URL] = []
    @State private var confirmURL: URL? = nil

    var body: some View {
        NavigationStack {
            List {
                if list.isEmpty {
                    Text(String(localized: "这个文件夹里还没有备份。先在设置里导出一次，或者把备份文件拖进「文件 → 约稿账本」。"))
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                } else {
                    ForEach(list, id: \.self) { url in
                        let n = Backup.count(in: url)
                        Button {
                            confirmURL = url
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(url.lastPathComponent)
                                    .font(.system(size: 13))
                                    .foregroundStyle(CBColor.textPrimary)
                                Text(n > 0
                                     ? String(format: String(localized: "%@ 条记录"), "\(n)")
                                     : String(localized: "0 条 —— 大概是空备份，别选它"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(n > 0 ? CBColor.textSecond : CBColor.orange)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(CBColor.bg)
            .navigationTitle(String(localized: "从备份恢复"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .alert(String(localized: "用这份备份覆盖现在的账本？"),
                   isPresented: Binding(get: { confirmURL != nil },
                                        set: { if !$0 { confirmURL = nil } })) {
                Button(String(localized: "恢复"), role: .destructive) {
                    if let u = confirmURL, let p = Backup.read(u) {
                        store.commissions = p.commissions
                        store.artistNotes = p.artistNotes
                        store.artistAvatars = p.artistAvatars
                        store.saveNow()
                        dismiss()
                    }
                }
                Button(String(localized: "取消"), role: .cancel) { confirmURL = nil }
            }
        }
        .onAppear { list = Backup.candidates() }
    }
}
