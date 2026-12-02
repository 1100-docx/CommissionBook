//
//  CBManage.swift   ·   分类管理 / 话术帮助 / 隐私政策与同意 / 截止日提醒 / 加密备份
//
//  这五样在安卓那边都挂在设置里，这里保持一致。
//

import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

// MARK: - 分类管理

struct CategoryManagerView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var editingId: String? = nil
    @State private var editingName = ""
    @State private var showNew = false
    @State private var newName = ""

    private var isBuyer: Bool { app.mode == .buyer }

    private var defs: [(String, String, Bool)] {
        if isBuyer {
            return app.artistCategoryDefs.map { ($0.id, $0.name, $0.isBuiltIn) }
        } else {
            return app.clientCategoryDefs.map { ($0.id, $0.name, $0.isBuiltIn) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(defs, id: \.0) { id, name, builtIn in
                        HStack {
                            Text(name)
                            Spacer()
                            if builtIn {
                                Text(String(localized: "内置")).font(.caption2).foregroundStyle(.tertiary)
                            }
                            Text("\(count(id))").font(.caption).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            editingId = id
                            editingName = name
                        }
                        .swipeActions {
                            if !builtIn {
                                Button(role: .destructive) { remove(id) } label: {
                                    Label(String(localized: "删除"), systemImage: "trash")
                                }
                            }
                        }
                    }
                } footer: {
                    Text(String(localized: "内置那两档是「没标过」和「分类被删了」的落点，所以只能改名不能删。点一项可以改名。"))
                }

                Section {
                    HStack {
                        TextField(String(localized: "新分类名字"), text: $newName)
                        Button(String(localized: "加")) { add() }
                            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .navigationTitle(String(localized: "分类管理"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .alert(String(localized: "改名字"), isPresented: Binding(
                get: { editingId != nil },
                set: { if !$0 { editingId = nil } }
            )) {
                TextField(String(localized: "分类名字"), text: $editingName)
                Button(String(localized: "取消"), role: .cancel) { editingId = nil }
                Button(String(localized: "保存")) { rename() }
            }
        }
    }

    private func count(_ id: String) -> Int {
        app.otherNames.filter { app.categoryOf($0) == id }.count
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if isBuyer {
            app.artistCategoryDefs.append(CategoryDef(id: CategoryDef.newId(), name: name))
        } else {
            app.clientCategoryDefs.append(ClientCategoryDef(id: ClientCategoryDef.newId(), name: name))
        }
        app.saveCategories()
        newName = ""
    }

    private func rename() {
        let name = editingName.trimmingCharacters(in: .whitespaces)
        guard let id = editingId, !name.isEmpty else { editingId = nil; return }
        if isBuyer {
            if let i = app.artistCategoryDefs.firstIndex(where: { $0.id == id }) {
                app.artistCategoryDefs[i].name = name
            }
        } else {
            if let i = app.clientCategoryDefs.firstIndex(where: { $0.id == id }) {
                app.clientCategoryDefs[i].name = name
            }
        }
        app.saveCategories()
        editingId = nil
    }

    /// ⚠️ 删分类**不删记录**，只是把归属回落 —— 安卓同一个口径。
    /// 回落的活是 `app.categoryOf` 干的（找不到 id 就给第一档）。
    private func remove(_ id: String) {
        if isBuyer {
            app.artistCategoryDefs.removeAll { $0.id == id && !$0.isBuiltIn }
        } else {
            app.clientCategoryDefs.removeAll { $0.id == id && !$0.isBuiltIn }
        }
        app.saveCategories()
    }
}

// MARK: - 话术 / 帮助

struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    private struct Item: Identifiable {
        let id = UUID()
        let q: String
        let a: String
    }

    private var items: [Item] {
        [
            Item(q: String(localized: "怎么加一条约稿？"),
                 a: String(localized: "账本页右上角的 + ，填了名字和总价就能存。其他都能以后再补。")),
            Item(q: String(localized: "买家 / 画师模式有什么区别？"),
                 a: String(localized: "两摞记录是分开的，字段完全一样，只是叫法不同（画师↔客户、已付↔已收定金、约稿↔接稿）。切换不会动任何数据。")),
            Item(q: String(localized: "怎么跟画师开口催稿？"),
                 a: String(localized: "别一上来就问「画好了吗」。可以照这个说：「之前说的那份，现在还方便大概说个时间吗？我这边想排一下。」——给个台阶，对方更容易回。")),
            Item(q: String(localized: "定金给多少合适？"),
                 a: String(localized: "常见是 30%~50%。对方要求全款的话，可以先问能不能分两次，把「画完看稿再付尾款」写清楚。")),
            Item(q: String(localized: "换手机了怎么搬数据？"),
                 a: String(localized: "设置 → 二维码传输：旧机出码、新机扫码，两台连同一个 Wi-Fi 就行。也可以走备份文件（设置 → 立即备份）。")),
            Item(q: String(localized: "数据存在哪？会上传吗？"),
                 a: String(localized: "全部存在你手机本地（App 的 Documents 目录），不上传、不联网。唯一会出手机的时候是你自己点分享。")),
            Item(q: String(localized: "不小心删了能找回吗？"),
                 a: String(localized: "App 里没有回收站。所以建议隔一段时间点一次「立即备份」，把备份文件存到自己微信/网盘里。")),
        ]
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(items) { it in
                    DisclosureGroup {
                        Text(it.a).font(.callout).foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } label: {
                        Text(it.q).font(.callout.weight(.medium))
                    }
                }
            }
            .navigationTitle(String(localized: "话术 / 帮助"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
        }
    }
}

// MARK: - 隐私政策

enum Privacy {
    private static let agreeKey = "privacyAgreedVersion"
    static let version = 1

    static var agreed: Bool {
        UserDefaults.standard.integer(forKey: agreeKey) >= version
    }

    static var needsConsent: Bool { !agreed }

    static func agree() { UserDefaults.standard.set(version, forKey: agreeKey) }
}

struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss
    var needsAgree: Bool = false
    var onAgree: (() -> Void)? = nil

    private var sections: [(String, String)] {
        [
            (String(localized: "一句话"),
             String(localized: "这个 App 不联网、不要账号、不上传任何东西。你的账本只在这台手机上。")),
            (String(localized: "存了什么"),
             String(localized: "约稿记录（对方名字、内容、金额、状态、日期、备注）、你自己加的标签和常用语、参考图文件名。参考图本体也在这个 App 的目录里。")),
            (String(localized: "存在哪"),
             String(localized: "手机本地 App 沙盒（Documents 目录）。不经过任何服务器。")),
            (String(localized: "什么时候会离开手机"),
             String(localized: "只有你自己动手的三种情况：① 点「立即备份 / 分享」把文件发出去；② 用二维码传输搬到另一台手机；③ 导出带水印的图。除此之外没有任何自动上传。")),
            (String(localized: "相机和照片权限"),
             String(localized: "相机只用来扫二维码传输的码，不录不存。相册权限只在你自己点「添加参考图」时才读你选的那几张。")),
            (String(localized: "通知"),
             String(localized: "只有你自己开了「截止日提醒」才会发本地通知。通知内容只在你手机上生成，不发到任何服务器。")),
            (String(localized: "删数据"),
             String(localized: "设置最底下的「清空全部记录」会删掉全部账本和参考图，删了找不回来。卸载 App 也会一起删掉。")),
            (String(localized: "没有的东西"),
             String(localized: "没有账号、没有统计 SDK、没有广告、没有埋点、没有崩溃上报。")),
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(Array(sections.enumerated()), id: \.offset) { _, s in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(s.0).font(.callout.weight(.semibold))
                            Text(s.1).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle(String(localized: "隐私政策"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: needsAgree ? .confirmationAction : .cancellationAction) {
                    Button(needsAgree ? String(localized: "我知道了") : String(localized: "关闭")) {
                        if needsAgree { Privacy.agree(); onAgree?() }
                        dismiss()
                    }
                    .fontWeight(needsAgree ? .semibold : .regular)
                }
            }
        }
        .interactiveDismissDisabled(needsAgree)
    }
}

// MARK: - 截止日提醒

enum Reminder {
    private static let onKey = "remindEnabled"
    private static let hourKey = "remindHour"

    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: onKey) }
        set { UserDefaults.standard.set(newValue, forKey: onKey) }
    }

    static var hour: Int {
        get {
            let v = UserDefaults.standard.integer(forKey: hourKey)
            return v == 0 ? 9 : v
        }
        set { UserDefaults.standard.set(newValue, forKey: hourKey) }
    }

    static func requestAuth(_ done: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { ok, _ in
            DispatchQueue.main.async { done(ok) }
        }
    }

    /// 给每条有截止日、还没交付的记录排一条当天提醒。
    /// 先全清再重排 —— 简单、不会重复（安卓那边也是这个思路）。
    static func resync(_ list: [Commission], mode: AppMode) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }

        for c in list where !c.archived && c.status != .delivered {
            guard let d = c.deadline else { continue }
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: d)
            comps.hour = hour
            comps.minute = 0
            guard let fire = Calendar.current.date(from: comps), fire > Date() else { continue }

            let content = UNMutableNotificationContent()
            content.title = String(localized: "今天该交了")
            content.body = "\(c.otherName(mode))" + (c.title.isEmpty ? "" : " · \(c.title)")
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: c.id, content: content, trigger: trigger))
        }
    }
}

// MARK: - 加密备份

struct EncryptedBackupView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var passphrase = ""
    @State private var confirm = ""
    @State private var busy = false
    @State private var msg = ""
    @State private var bad = false
    @State private var outURL: URL? = nil

    @State private var importing = false
    @State private var importURL: URL? = nil
    @State private var importPass = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(String(localized: "口令（自己记住）"), text: $passphrase)
                    SecureField(String(localized: "再输一次"), text: $confirm)
                    Button {
                        export()
                    } label: {
                        Label(busy ? String(localized: "正在加密…")
                                   : String(localized: "加密并导出"),
                              systemImage: "lock.doc")
                    }
                    .disabled(passphrase.count < 4 || passphrase != confirm || busy)
                    if let outURL {
                        ShareLink(item: outURL) {
                            Text(String(localized: "分享加密备份")).font(.callout)
                        }
                    }
                } header: {
                    Text(String(localized: "加密导出"))
                } footer: {
                    Text(String(localized: "口令丢了就再也解不开了 —— 这是加密的意义。建议存到你能记住的地方，或者跟密码管理器一起。"))
                }

                Section {
                    Button {
                        importing = true
                    } label: {
                        Label(String(localized: "选一个加密备份导入"), systemImage: "tray.and.arrow.down")
                    }
                } header: {
                    Text(String(localized: "加密导入"))
                }

                if !msg.isEmpty {
                    Section {
                        Text(msg).font(.footnote).foregroundStyle(bad ? .red : .green)
                    }
                }
            }
            .navigationTitle(String(localized: "加密备份"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .fileImporter(isPresented: $importing,
                          allowedContentTypes: [.data],
                          allowsMultipleSelection: false) { result in
                if case let .success(urls) = result, let u = urls.first {
                    importURL = u
                    importPass = ""
                    msg = ""
                    bad = false
                }
            }
            .alert(String(localized: "输入口令"), isPresented: Binding(
                get: { importURL != nil },
                set: { if !$0 { importURL = nil } }
            )) {
                SecureField(String(localized: "口令"), text: $importPass)
                Button(String(localized: "取消"), role: .cancel) { importURL = nil }
                Button(String(localized: "导入")) { doImport() }
            }
        }
    }

    private func export() {
        busy = true
        let pass = passphrase
        DispatchQueue.global(qos: .userInitiated).async {
            let f = LedgerStore.load()
            let enc = JSONEncoder()
            enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            guard let plain = try? enc.encode(f),
                  let blob = BackupCrypto.encrypt(plain, passphrase: pass) else {
                DispatchQueue.main.async { busy = false; bad = true; msg = String(localized: "加密失败") }
                return
            }
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd-HHmm"
            let name = "约稿账本-加密备份-\(fmt.string(from: Date())).cbbak"
            let url = LedgerStore.dir.appendingPathComponent(name)
            let ok = (try? blob.write(to: url, options: .atomic)) != nil

            DispatchQueue.main.async {
                busy = false
                bad = !ok
                msg = ok ? String(localized: "导出好了，点上面分享出去")
                         : String(localized: "写文件失败")
                outURL = ok ? url : nil
            }
        }
    }

    private func doImport() {
        guard let url = importURL else { return }
        let pass = importPass
        importURL = nil

        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let blob = try? Data(contentsOf: url) else {
            bad = true; msg = String(localized: "读不出这个文件"); return
        }
        busy = true
        DispatchQueue.global(qos: .userInitiated).async {
            guard let plain = BackupCrypto.decrypt(blob, passphrase: pass),
                  let f = try? JSONDecoder().decode(LedgerFile.self, from: plain) else {
                DispatchQueue.main.async {
                    busy = false; bad = true
                    msg = String(localized: "口令不对，或者文件坏了")
                }
                return
            }
            _ = LedgerStore.save(f)
            DispatchQueue.main.async {
                busy = false; bad = false
                msg = String(localized: "导入成功，共 \(f.commissions.count) 条")
                NotificationCenter.default.post(name: .ledgerReloaded, object: nil)
            }
        }
    }
}

extension Notification.Name {
    static let ledgerReloaded = Notification.Name("ledgerReloaded")
}
