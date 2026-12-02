//
//  CBMore.swift   ·   画师页 / 统计页 / 设置页（重建版 · 第一版）
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - 画师 / 客户

struct ArtistsView: View {
    @EnvironmentObject var app: AppState
    @State private var picked: String? = nil

    private var groups: [(CategoryDef, [String])] { grouped() }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups, id: \.0.id) { def, names in
                    Section(def.name) {
                        if names.isEmpty {
                            Text(String(localized: "这一档还没有画师"))
                                .font(.footnote).foregroundStyle(.tertiary)
                        } else {
                            ForEach(names, id: \.self) { name in
                                Button { picked = name } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(name).foregroundStyle(.primary)
                                            let note = app.note(for: name)
                                            if !note.isEmpty {
                                                Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Text(count(name)).font(.caption).foregroundStyle(.secondary)
                                        Image(systemName: "chevron.right")
                                            .font(.caption2).foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(Terms.other(app.mode))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: Binding(get: { picked.map { NameBox(name: $0) } },
                                 set: { picked = $0?.name })) { box in
                OtherDetailView(name: box.name)
                    .environmentObject(app)
            }
        }
    }

    private func grouped() -> [(CategoryDef, [String])] {
        let defs = app.mode == .buyer
            ? app.artistCategoryDefs
            : app.clientCategoryDefs.map { CategoryDef(id: $0.id, name: $0.name) }

        var out: [(CategoryDef, [String])] = []
        for d in defs {
            let names = app.otherNames.filter { app.categoryOf($0) == d.id }
            out.append((d, names))
        }
        // 分类被删了但归属还在 → 归到第一档（安卓同一个落点）
        let known = Set(defs.map { $0.id })
        let orphan = app.otherNames.filter { !known.contains(app.categoryOf($0)) }
        if !orphan.isEmpty, !out.isEmpty {
            out[0].1.append(contentsOf: orphan)
        }
        return out
    }

    private func count(_ name: String) -> String {
        let n = app.current.filter { $0.artist == name }.count
        return String(localized: "约过 \(n) 次")
    }
}

private struct NameBox: Identifiable {
    let name: String
    var id: String { name }
}

struct OtherDetailView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let name: String

    @State private var note = ""
    @State private var category = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "备注 / 联系方式")) {
                    TextEditor(text: $note).frame(minHeight: 80).font(.callout)
                }
                Section(String(localized: "分类")) {
                    Picker(String(localized: "分类"), selection: $category) {
                        ForEach(app.mode == .buyer ? app.artistCategoryDefs.map { ($0.id, $0.name) }
                                                   : app.clientCategoryDefs.map { ($0.id, $0.name) },
                                id: \.0) { id, nm in
                            Text(nm).tag(id)
                        }
                    }
                }
                Section {
                    let mine = app.current.filter { $0.artist == name }
                    ForEach(mine) { c in
                        HStack {
                            Text(c.title.isEmpty ? String(localized: "（没写内容）") : c.title)
                            Spacer()
                            Text(Money.text(c.total)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .font(.callout)
                    }
                } header: {
                    Text(String(localized: "跟他约过的"))
                }
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "返回")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存")) {
                        app.setNote(note, for: name)
                        if !category.isEmpty { app.setCategory(category, for: name) }
                        dismiss()
                    }.fontWeight(.semibold)
                }
            }
            .onAppear {
                note = app.note(for: name)
                category = app.categoryOf(name)
            }
        }
    }
}

// MARK: - 统计

struct StatsView: View {
    @EnvironmentObject var app: AppState

    private var all: [Commission] { app.current }
    private var active: [Commission] { app.active }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    statRow(Terms.totalLabel(app.mode), Money.text(app.sum(all, { $0.total })))
                    statRow(Terms.paid(app.mode), Money.text(app.sum(all, { $0.deposit })))
                    statRow(Terms.unpaid(app.mode), Money.text(app.sum(all, { $0.unpaid })), .orange)
                    statRow(String(localized: "进行中"), String(localized: "\(app.pendingCount) 单"))
                }

                Section {
                    if let top = topOther() {
                        statRow(Terms.topSpender(app.mode), top.0)
                        statRow(String(localized: "约过"), String(localized: "约过 \(top.1) 次"))
                    }
                    if let big = all.max(by: { $0.total < $1.total }), big.total > 0 {
                        statRow(String(localized: "单笔最大"), Money.text(big.total))
                    }
                }

                Section(String(localized: "年度报告")) {
                    let cal = Calendar.current
                    let year = cal.component(.year, from: Date())
                    let thisYear = all.filter { cal.component(.year, from: $0.date) == year }
                    statRow(String(localized: "本年"), Money.text(app.sum(thisYear, { $0.total })))
                    Text(String(localized: "\(year) 年度报告"))
                        .font(.footnote).foregroundStyle(.tertiary)
                }
            }
            .navigationTitle(String(localized: "统计"))
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func statRow(_ title: String, _ value: String, _ tint: Color = .primary) -> some View {
        HStack {
            Text(title).font(.callout)
            Spacer()
            Text(value).font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
        }
    }

    private func topOther() -> (String, Int)? {
        var count: [String: Int] = [:]
        for c in all where !c.artist.isEmpty { count[c.artist, default: 0] += 1 }
        guard let best = count.max(by: { $0.value < $1.value }) else { return nil }
        return (best.key, best.value)
    }
}

// MARK: - 设置

struct SettingsView: View {
    @EnvironmentObject var app: AppState
    @State private var newPhrase = ""
    @State private var backupURL: URL? = nil
    @State private var showBackup = false
    @State private var showSetPass = false
    @State private var askPass = false

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "使用模式")) {
                    Picker(String(localized: "使用模式"), selection: $app.mode) {
                        ForEach(AppMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section(String(localized: "常用语")) {
                    ForEach(app.phrases, id: \.self) { p in
                        Text(p).font(.callout)
                            .swipeActions {
                                Button(role: .destructive) { app.removePhrase(p) } label: {
                                    Label(String(localized: "删除"), systemImage: "trash")
                                }
                            }
                    }
                    HStack {
                        TextField(String(localized: "新增常用语"), text: $newPhrase)
                        Button(String(localized: "加一条")) {
                            app.addPhrase(newPhrase); newPhrase = ""
                        }
                        .disabled(newPhrase.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                Section(String(localized: "备份 / 恢复")) {
                    Button(String(localized: "立即备份一份")) {
                        backupURL = LedgerStore.exportBackup()
                        showBackup = backupURL != nil
                    }
                    if let backupURL {
                        ShareLink(item: backupURL) {
                            Text(String(localized: "分享备份（发给自己 / 微信）")).font(.callout)
                        }
                    }
                    Text(String(localized: "备份文件夹"))
                        .font(.caption2).foregroundStyle(.tertiary)
                }

                Section(String(localized: "工具")) {
                    NavigationLink { QuoteCalculatorView() } label: {
                        Label(String(localized: "报价计算器"), systemImage: "function")
                    }
                    NavigationLink { UnsettledView() } label: {
                        Label(String(localized: "未结清单"), systemImage: "exclamationmark.circle")
                    }
                    NavigationLink { YearReportView() } label: {
                        Label(String(localized: "年度报告"), systemImage: "calendar")
                    }
                    NavigationLink { TransferView() } label: {
                        Label(String(localized: "二维码传输"), systemImage: "qrcode")
                    }
                    NavigationLink { EncryptedBackupView() } label: {
                        Label(String(localized: "加密备份"), systemImage: "lock.doc")
                    }
                }

                Section(String(localized: "分类")) {
                    NavigationLink { CategoryManagerView() } label: {
                        Label(String(localized: "分类管理"), systemImage: "tag")
                    }
                }

                Section(String(localized: "保护")) {
                    Toggle(isOn: Binding(
                        get: { Passcode.enabled },
                        set: { want in
                            if want {
                                if Passcode.isSet { Passcode.enabled = true }
                                else { showSetPass = true }
                            } else {
                                askPass = true        // 关之前先验身（安卓 3.7.4 的规矩）
                            }
                        })) {
                        Label(String(localized: "开启保护"), systemImage: "lock.shield")
                    }
                    if Passcode.enabled {
                        Toggle(isOn: Binding(
                            get: { Passcode.bioEnabled },
                            set: { Passcode.bioEnabled = $0 })) {
                            Label(String(localized: "用指纹 / 面容解锁"), systemImage: "faceid")
                        }
                        Button {
                            showSetPass = true
                        } label: {
                            Label(String(localized: "改密码"), systemImage: "key")
                        }
                    }

                    Toggle(isOn: Binding(
                        get: { Reminder.enabled },
                        set: { on in
                            if on {
                                Reminder.requestAuth { ok in
                                    Reminder.enabled = ok
                                    Reminder.resync(app.active, mode: app.mode)
                                }
                            } else {
                                Reminder.enabled = false
                                Reminder.resync(app.active, mode: app.mode)
                            }
                        })) {
                        Label(String(localized: "截止日提醒"), systemImage: "bell")
                    }
                    if Reminder.enabled {
                        Picker(String(localized: "提醒时间"), selection: Binding(
                            get: { Reminder.hour },
                            set: { h in
                                Reminder.hour = h
                                Reminder.resync(app.active, mode: app.mode)
                            })) {
                            ForEach([8, 9, 10, 12, 18, 20], id: \.self) { h in
                                Text(String(localized: "\(h) 点")).tag(h)
                            }
                        }
                    }
                }

                Section(String(localized: "帮助")) {
                    NavigationLink { HelpView() } label: {
                        Label(String(localized: "话术 / 帮助"), systemImage: "questionmark.circle")
                    }
                    NavigationLink { PrivacyPolicyView() } label: {
                        Label(String(localized: "隐私政策"), systemImage: "hand.raised")
                    }
                }

                Section(String(localized: "关于")) {
                    HStack {
                        Text(String(localized: "版本"))
                        Spacer()
                        Text(Bundle.main.appVersionText).foregroundStyle(.secondary).monospacedDigit()
                    }
                    HStack {
                        Text(String(localized: "作者"))
                        Spacer()
                        Text("筱樾").foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        app.delete(Set(app.commissions.map { $0.id }))
                    } label: {
                        Text(String(localized: "清空全部记录"))
                    }
                }
            }
            .navigationTitle(String(localized: "设置"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showSetPass) {
                SetPasscodeSheet()
            }
            // 关保护先验身 —— 不然谁拿到手机都能直接把它关掉
            .sheet(isPresented: $askPass) {
                VerifyPasscodeSheet {
                    Passcode.enabled = false
                    Passcode.bioEnabled = false
                }
            }
        }
    }
}

// MARK: - 设 / 验 密码

struct SetPasscodeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var first = ""
    @State private var second = ""
    @State private var bad = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(String(localized: "4 位数字密码"), text: $first)
                        .keyboardType(.numberPad)
                    SecureField(String(localized: "再输一次"), text: $second)
                        .keyboardType(.numberPad)
                } footer: {
                    if bad {
                        Text(String(localized: "两次不一样，或者不是 4 位数字"))
                            .foregroundStyle(.red)
                    } else {
                        Text(String(localized: "忘了密码只能清空 App 数据重来，记牢。"))
                    }
                }
            }
            .navigationTitle(String(localized: "设置密码"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存")) {
                        guard first.count == 4, first == second,
                              first.allSatisfy({ $0.isNumber }) else {
                            bad = true
                            return
                        }
                        Passcode.set(first)
                        Passcode.enabled = true
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

struct VerifyPasscodeSheet: View {
    @Environment(\.dismiss) private var dismiss
    var onPass: () -> Void
    @State private var code = ""
    @State private var bad = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(String(localized: "输入当前密码"), text: $code)
                        .keyboardType(.numberPad)
                } footer: {
                    if bad { Text(String(localized: "密码不对")).foregroundStyle(.red) }
                }
            }
            .navigationTitle(String(localized: "确认是你"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "确认")) {
                        if Passcode.verify(code) { onPass(); dismiss() } else { bad = true; code = "" }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

extension Bundle {
    var appVersionText: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}
