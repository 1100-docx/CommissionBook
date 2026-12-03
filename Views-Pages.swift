import SwiftUI
import PhotosUI

// MARK: - 画师/客户列表（占位实现，功能等价）

struct ArtistListView: View {
    let items: [Commission]
    @Binding var allItems: [Commission]
    let mode: AppMode

    private var groups: [(name: String, count: Int, money: Double)] {
        let d = Dictionary(grouping: items) { $0.artist }
        return d.map { (name: $0.key.isEmpty ? mode.otherBlank : $0.key,
                        count: $0.value.count,
                        money: $0.value.reduce(0) { $0 + $1.total }) }
                .sorted { $0.money > $1.money }
    }

    var body: some View {
        NavigationStack {
            List {
                if groups.isEmpty {
                    ContentUnavailableView(mode.otherBlank, systemImage: "person.2",
                                           description: Text(String(localized: "记一单就有了")))
                }
                ForEach(groups, id: \.name) { g in
                    NavigationLink {
                        ArtistDetailView(name: g.name, items: items, allItems: $allItems, mode: mode)
                    } label: {
                        HStack {
                            AvatarCircle(name: g.name, size: 36)
                            VStack(alignment: .leading) {
                                Text(g.name).font(.headline)
                                Text(String(localized: "\(g.count) 单")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(cbMoney(g.money)).font(.subheadline.bold()).monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle(mode.other)
        }
    }
}

struct ArtistDetailView: View {
    let name: String
    let items: [Commission]
    @Binding var allItems: [Commission]
    let mode: AppMode
    @State private var notes = ""
    @State private var photoItems: [PhotosPickerItem] = []

    private var mine: [Commission] { items.filter { $0.artist == name } }

    var body: some View {
        List {
            Section(String(localized: "备注")) {
                TextEditor(text: $notes)
                    .frame(minHeight: 80)
                    .onAppear { notes = Storage.loadNotes()[name] ?? "" }
                    .onChange(of: notes) { _, v in
                        var n = Storage.loadNotes(); n[name] = v; Storage.saveNotes(n)
                    }
            }
            Section(String(localized: "记录")) {
                ForEach(mine) { c in
                    VStack(alignment: .leading) {
                        Text(c.title).font(.subheadline.bold())
                        HStack {
                            Text(cbMoney(c.total)).foregroundStyle(.secondary)
                            Text(c.status.label).font(.caption).foregroundStyle(c.status.color)
                        }
                    }
                }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 未结清单

struct UnpaidView: View {
    let items: [Commission]
    let mode: AppMode
    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView(mode.unpaidNoneWord, systemImage: "checkmark.circle",
                                       description: Text(String(localized: "没有待结的款项")))
            }
            ForEach(items) { c in
                HStack {
                    VStack(alignment: .leading) {
                        Text(c.title).font(.subheadline.bold())
                        Text(c.artist.isEmpty ? mode.otherBlank : c.artist)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(cbMoney(c.unpaid)).foregroundStyle(.red).monospacedDigit()
                }
            }
        }
        .navigationTitle(String(localized: "未结清单"))
    }
}

// MARK: - 催一催

struct NudgeSheetView: View {
    let item: Commission
    let mode: AppMode
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "bell.badge").font(.system(size: 44)).foregroundStyle(.orange)
                Text(String(localized: "催一催")).font(.headline)
                Text(item.artist.isEmpty ? mode.otherBlank : item.artist)
                Text(item.title).foregroundStyle(.secondary)
                Button(String(localized: "复制提醒文案")) {
                    UIPasteboard.general.string = String(localized: "你好，「\(item.title)」方便看一下进度吗？谢谢～")
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding().navigationTitle(String(localized: "催一催"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

// MARK: - 分享预览

struct SharePreviewView: View {
    let item: Commission
    let mode: AppMode
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                RoundedRectangle(cornerRadius: 16).fill(Color.accentColor.opacity(0.1))
                    .frame(height: 240)
                    .overlay {
                        VStack(spacing: 8) {
                            Text(item.artist.isEmpty ? mode.otherBlank : item.artist).font(.headline)
                            Text(item.title).font(.title3.bold())
                            Text(cbMoney(item.total)).font(.largeTitle.bold()).monospacedDigit()
                            Text(item.status.label).font(.caption).foregroundStyle(item.status.color)
                            Text("筱樾").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                Text(String(localized: "长按图片可以保存或分享")).font(.caption).foregroundStyle(.secondary)
            }
            .padding().navigationTitle(String(localized: "分享卡"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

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

// MARK: - 小工具页

struct QuoteCalculatorView: View {
    @State private var price = ""
    @State private var count = "1"
    private var each: Double {
        (Double(price) ?? 0) / max(1, Double(count) ?? 1)
    }
    var body: some View {
        Form {
            Section(String(localized: "总价")) { TextField("¥", text: $price).keyboardType(.decimalPad) }
            Section(String(localized: "分成几份")) { TextField("1", text: $count).keyboardType(.numberPad) }
            Section(String(localized: "每份")) { Text(cbMoney(each)).font(.title2.bold()).monospacedDigit() }
        }
        .navigationTitle(String(localized: "报价计算"))
    }
}

struct PhrasesView: View {
    @State private var list = PhraseBook.load()
    @State private var newPhrase = ""
    var body: some View {
        List {
            ForEach(list, id: \.self) { p in
                Text(p).contextMenu {
                    Button(role: .destructive) {
                        list.removeAll { $0 == p }; PhraseBook.save(list)
                    } label: { Label(String(localized: "删除"), systemImage: "trash") }
                }
            }
            Section {
                HStack {
                    TextField(String(localized: "新常用语"), text: $newPhrase)
                    Button(String(localized: "添加")) {
                        guard !newPhrase.isEmpty else { return }
                        list.append(newPhrase); PhraseBook.save(list); newPhrase = ""
                    }
                }
            }
        }
        .navigationTitle(String(localized: "常用语"))
    }
}

struct CrashLogView: View {
    @State private var records = CrashLog.allRecords()
    var body: some View {
        List {
            if records.isEmpty { Text(String(localized: "没有崩溃记录")).foregroundStyle(.secondary) }
            ForEach(records.indices, id: \.self) { i in
                Text(records[i]["reason"] as? String ?? "?").font(.caption)
            }
            Section { Button(String(localized: "清空全部记录"), role: .destructive) {
                CrashLog.clear(); records = []
            } }
        }
        .navigationTitle(String(localized: "崩溃记录"))
    }
}

// MARK: - 二维码传输（占位：用系统分享面板传备份文件）

struct QrShowView: View {
    let onClose: () -> Void
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "qrcode").font(.system(size: 80))
                Text(String(localized: "用「文件」App 把备份发到另一台设备，或用隔空投送。"))
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
            }
            .padding().navigationTitle(String(localized: "传数据"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成", action: onClose) } }
        }
    }
}

struct QrScanView: View {
    let onScanned: (Int) -> Void
    let onClose: () -> Void
    @State private var showingFiles = false
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "qrcode.viewfinder").font(.system(size: 80))
                Button(String(localized: "从文件选备份")) { showingFiles = true }
                    .buttonStyle(.borderedProminent)
                Text(String(localized: "选一份备份文件即可恢复")).font(.caption).foregroundStyle(.secondary)
            }
            .padding().navigationTitle(String(localized: "恢复数据"))
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消", action: onClose) } }
            .sheet(isPresented: $showingFiles) {
                BackupFilePicker { url in
                    let n = Backup.restore(from: url)
                    showingFiles = false
                    onScanned(n ?? 0)
                }
            }
        }
    }
}

struct BackupFilePicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let vc = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json, UTType.data])
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            guard url.startAccessingSecurityScopedResource() else { return }
            onPick(url)
            url.stopAccessingSecurityScopedResource()
        }
    }
}

// MARK: - 年度报表

struct YearReportView: View {
    let items: [Commission]
    let mode: AppMode
    @Environment(\.dismiss) private var dismiss
    private var year: Int { Calendar.current.component(.year, from: .now) }
    private var yearItems: [Commission] { items.filter { Calendar.current.component(.year, from: $0.date) == year } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("\(year) 年").font(.title.bold())
                    HStack(spacing: 30) {
                        VStack { Text("\(yearItems.count)").font(.title.bold()); Text("单").font(.caption) }
                        VStack { Text(cbMoney(yearItems.reduce(0) { $0 + $1.total })).font(.title.bold()); Text("总额").font(.caption) }
                    }
                    Text(String(localized: "筱樾 · 约稿账本")).font(.caption).foregroundStyle(.tertiary)
                }
                .padding().frame(maxWidth: .infinity)
            }
            .navigationTitle(String(localized: "年度战绩"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}

// MARK: - 分享图

enum ShareImage {
    @MainActor
    static func saveToAlbum(items: [Commission], mode: AppMode) async -> String? {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 750, height: 1000))
        let img = renderer.image { ctx in
            UIColor.systemBackground.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 750, height: 1000))
            let total = items.reduce(0) { $0 + $1.total }
            NSString(string: mode.periodTitle).draw(at: CGPoint(x: 60, y: 80),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 32), .foregroundColor: UIColor.label])
            NSString(string: cbMoney(total)).draw(at: CGPoint(x: 60, y: 160),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 72), .foregroundColor: UIColor.label])
            NSString(string: "筱樾 · 约稿账本").draw(at: CGPoint(x: 60, y: 920),
                withAttributes: [.font: UIFont.systemFont(ofSize: 22), .foregroundColor: UIColor.secondaryLabel])
        }
        guard UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil) != nil else { return nil }
        return nil
    }
}

// MARK: - 图标选择（占位：系统图标）

struct AppIconPicker: View {
    var body: some View {
        Text(String(localized: "在设置里换图标")).font(.caption).foregroundStyle(.secondary)
    }
}

// MARK: - 金额格式化（全局辅助）

func cbMoney(_ v: Double) -> String {
    if v.truncatingRemainder(dividingBy: 1) == 0 {
        return String(format: "¥%.0f", v)
    }
    return String(format: "¥%.2f", v)
}
