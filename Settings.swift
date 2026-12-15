import SwiftUI
import UIKit

// MARK: - 设置页
//
// 这里是第三个标签页。
// 三件事：隐私开关、做这个 App 的初衷、版本和作者。

/// 系统分享面板（UIActivityViewController）。
///
/// ⚠️ 2026-10-05 为什么不用 `ShareLink`：分享备份要先弹一句隐私提醒、确认了才开面板 ——
///    `ShareLink` 点一下就直接开，中间插不进确认框。所以自己包一层，
///    由 `.alert` 的「继续分享」把 `sheet` 设成 `.shareBackup` 再打开。
///    用法：塞进**已有的那个** `sheet` 开关里，别在设置页再挂第二个 `.sheet`
///    （9/29 那条教训：三个 sheet 挂一起会出「第一次点没反应」的时序怪事）。
struct ActivityView: UIViewControllerRepresentable {
    /// 要分享的东西：可以是 URL（备份文件），也可以是 UIImage（分享卡）
    let items: [Any]

    init(url: URL) { items = [url] }
    init(items: [Any]) { self.items = items }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct SettingsView: View {
    /// 帮助页由**外面**（RootTabView）掀开（2026-10-01 改）。
    ///
    /// 为什么不放这儿自己弹了：底栏那枚「新」角标、还有首启那层引导里
    /// 的「现在去看」，都得**跳到设置页再把帮助掀开** —— 状态提到外面，
    /// 才只有一个源头，不会两边各弹一次。
    var onOpenHelp: () -> Void = {}
    /// 提醒时间被改了 → 让外面（RootTabView）按新时点重排一遍通知。
    ///
    /// 为什么不在这儿直接排：排通知要 `items`，而数据在 RootTabView 手上（单一份，
    /// 别处拿不到）。跟 `onOpenHelp` 一个路子：状态留在上面，这儿只喊一声。
    var onReminderTimeChanged: () -> Void = {}
    // 和锁屏那边是同一个存储位置（同名 key），
    // 所以在这儿一关，锁屏立刻就跟着变
    @AppStorage("lockEnabled") private var lockEnabled = true
    // 生物识别的诊断需要「点一下重新检测」—— 这个计数器一变，body 就重算一遍，
    // 把 Biometrics.trouble 的缓存结果换掉（2026-12-03）
    @State private var bioTick = 0
    // 切到后台时糊一层 —— 挡的是系统给 App 拍的那张后台快照
    @AppStorage("blurInBackground") private var blurInBackground = true
    // 触感：点按钮时震不震、震多重（跟 RootTabView 共用同名 key）
    // ⚠️ 2026-10-07：**不再有**「开关 + 档位」两个来源了，只留档位一个。
    //    原来那个 `hapticsEnabled` 已经废掉（`Haptics.migrateLegacySwitchIfNeeded()`
    //    在启动时把它搬进档位、再把 key 删掉）。
    //    原因见 Haptics.fire() 那段注释：两个来源一定会打架。
    @AppStorage("hapticStrength") private var hapticStrengthRaw = HapticStrength.medium.rawValue

    // 截止日提醒：开关（跟 RootTabView 共用同名 key）
    @AppStorage("deadlineReminders") private var deadlineReminders = true
    // 提醒时间（2026-10-05 加，iOS 3.5.28）：存小时 / 分钟两个整数 ——
    // ⚠️ key 跟 Reminders.swift 里读的**同名**（`Reminders.hour` / `.minute`），
    //    这样"设置页存的"和"排通知时读的"天然是同一个值，不用互相传。
    //    ⚠️ @AppStorage 的 `integer` 默认值只在「没存过」时生效，正好保证老用户还是 19:00。
    @AppStorage("reminderHour") private var reminderHour = Reminders.defaultHour
    @AppStorage("reminderMinute") private var reminderMinute = Reminders.defaultMinute

    /// 「提醒时间」那一行用的桥：`DatePicker` 只认 `Date`，而我们存的是两个整数。
    ///
    /// ⚠️ 用 `DateComponents` 拼「今天 + 这个时点」，**别拿 `Date()` 去改时分** ——
    ///    那样会把日期部分也带上，跨夏令时/跨天时容易跳。
    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                var c = DateComponents()
                c.hour = reminderHour
                c.minute = reminderMinute
                return Calendar.current.date(from: c) ?? Date()
            },
            set: { newValue in
                let c = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                reminderHour = c.hour ?? Reminders.defaultHour
                reminderMinute = c.minute ?? Reminders.defaultMinute
                // 改完立刻按新时点重排（不然得等下次改数据 / 重开 App 才生效）
                onReminderTimeChanged()
            }
        )
    }
    // 使用模式（2026-09-30 加）：跟 RootTabView 共用同名 key ——
    // 在这儿一拨，账本/画师/统计三个页面立刻跟着换成另一套用词
    @AppStorage(ModeStore.key) private var appModeRaw = AppMode.buyer.rawValue
    private var appMode: AppMode { AppMode(rawValue: appModeRaw) ?? .buyer }

    // 深浅色：跟随系统 / 浅色 / 暗色（2026-10-03 加）——
    // 跟 App.swift 共用同名 key，这儿一拨，整个 App 立刻变
    @AppStorage(AppAppearance.key) private var appearanceRaw = AppAppearance.system.rawValue

    // 自动备份：开关。存的是 UserDefaults，BackupScheduler 读的是同一个 key ——
    // 这样设置页只管「拨开关」，排期/取消交给它去做。
    @AppStorage("autoBackupEnabled") private var autoBackup = false

    /// 已交付自动归档（2026-12-08 加）。默认 **true** ——
    /// `@AppStorage` 的默认值只在「没存过这个键」时生效，正好保证老用户升级上来就是开着。
    /// 真正的读口在 `AutoArchive.enabled`（那边还得处理「没存过 = true」这个语义）。
    @AppStorage(AutoArchive.key) private var autoArchiveDelivered = true
    /// 不显示功能描述（2026-11-05 加，逸风要的总开关）
    ///
    /// 他原话：「给功能描述加一个总开关，显示为不显示功能描述，默认开启，
    /// 开启状态下不显示功能描述」。
    ///
    /// ⚠️ 语义是**反的**：开关叫「不显示功能描述」，默认 `true` = 默认把
    ///    设置页里那些灰色说明全收起来，界面只留功能名 / 开关 / 数值。
    ///    关掉它才把说明放出来。
    /// ⚠️ 只藏「功能描述」这一类：段落脚注（footer）、行尾小字。
    ///    **不藏**：告警（隐私那段的 guardNote）、运行时状态（backupNote /
    ///    importNote）、数量角标、版本号这些值 —— 那些不是描述，藏了会出事。
    @AppStorage("hideSettingDescriptions") private var hideDescriptions = true

    // 关保护前先验身，没通过时的提醒（验过了就清掉）
    @State private var guardNote: String? = nil
    // 备份：要分享的文件、恢复结果提示、自动备份开关的提示
    @State private var exportURL: URL? = nil
    /// 「分享备份」前的隐私提醒（2026-10-05 加）
    @State private var askSharePrivacy = false
    /// 二维码传输（2026-10-08 加）：先问「这台手机是新手机还是旧手机」
    @State private var askQrRole = false
    @State private var importNote: String? = nil
    @State private var backupNote: String? = nil
    /// 「备份文件夹」那一行右边显示的字（2026-12-03 改成算好存这儿，见 `backupSummaryText()`）
    @State private var backupSummary = ""

    // A 方案（2026-09-29 加）：恢复时把候选列出来让逸风自己挑，不再默默取「最新」那份。
    // 起因是他为了截屏删光条目后恢复不回来 —— 空备份的时间永远最新，一直被选中。
    @State private var restoreCandidates: [BackupCandidate] = []

    /// 恢复一份**加密**备份时，等他输密码（2026-12-04 加）。
    /// 用原生 `.alert` 挂在「选一份恢复」那一屏上 —— 不另开 Sheet，
    /// 免得在一张 Sheet 还没关掉的时候又弹第二张（那正是 9 月踩过的坑）。
    @State private var askRestorePwd = false
    @State private var enterPwd = ""
    @State private var pendingSealed: BackupCandidate?

    /// 这个 Sheet 关掉之后要接着弹哪一个（2026-12-04 加）。
    /// 「设密码 → 分享面板」必须分成两步：同一次 runloop 里换 item，
    /// SwiftUI 会把第二张吞掉（弹出来是空白）。
    @State private var pendingSheet: SettingsSheet?

    /// 设置页上的几个 Sheet —— **一个开关 + 一个 enum**，别拿三个布尔各管一个。
    ///
    /// 2026-09-29 晚重构。起因是逸风报：「划掉 App 重新进，第一次点『从文件夹恢复』，
    /// 那张单子是空的，得点第二次才有」—— 一个页面上挂着三个 `.sheet(isPresented:)`，
    /// 本来就容易出这种时序怪事。合成一个之后：同一时刻至多一个弹窗，
    /// 谁弹出来、弹什么，全写在一处。
    private enum SettingsSheet: String, Identifiable {
        case restore    // 恢复：从文件夹里挑一份
        case privacy    // 隐私政策
        case feedback   // 反馈与建议
        case calculator // 报价计算器（2026-09-30 第三批）
        case shareBackup // 分享那份 JSON 备份（2026-10-05 加）
        case setPassword // 分享前给备份设个密码（2026-12-04 加，跟安卓对齐）
        case easter     // 彩蛋（2026-10-06 加）：连点七下版本号
        case crashLog   // 崩溃记录（2026-10-07 加）：手动翻 / 发
        case phrases    // 常用语（2026-10-09 加，#7）：增删改
        case qrShow     // 二维码传输（2026-10-08 加）：旧手机出码（**原生 Sheet**）
        case qrScan     // 二维码传输（2026-10-08 加）：新手机扫码（**全屏黑底相机**）
        // ⚠️ 2026-12-03 加的这三条，是给**设置搜索**用的入口。
        //    分类和换图标本来是页内的一节（NavigationLink / 内嵌网格），
        //    搜索面板里点到了得有个地方去 —— 于是各包一层 Sheet。
        //    「为什么做这个」本来就是一段死文字，包一层能看全。
        case categories // 画师 / 客户分类
        case appIcon    // 换个图标
        case theme      // 主题颜色（2026-12-14 加）
        case purpose    // 为什么做这个
        // ⚠️ 帮助页原来也在这儿有个 case，2026-10-01 挪出去了：
        //    底栏角标和首启引导都要「跳设置页 + 掀开帮助」，只好把它的状态提到 RootTabView。
        var id: String { rawValue }

        /// 全屏那一类 —— `.sheet` 放不下，走 fullScreenCover（见下面 `fullScreenSheet`）。
        ///
        /// ⚠️ 2026-10-08 晚改：**只剩扫码是全屏**。出码那张逸风要「用原生 Sheet 弹」，
        ///    所以它挪回普通的 `.sheet`，靠 `.presentationDetents([.large])` 撑到接近满屏 ——
        ///    看着像满屏，但顶上是系统那张圆角卡 + 抓手、能往下拽关掉，这才是 iOS 的味道。
        var isFullScreen: Bool { self == .qrScan }
    }
    @State private var sheet: SettingsSheet?

    /// 设置搜索框里打的字（2026-12-03 加，见 SettingsSearch.swift）
    @State private var query = ""

    /// 彩蛋（2026-10-06 加）：版本号被连点了多少下 —— 满 7 下弹那张小单子。
    @State private var versionTaps = 0

    /// 崩溃记录（2026-10-07 加）：本机存着几条 —— 「关于」那一行右边显示个数，
    /// 有记录时标成橙色，一眼能看出来「有东西可以发」。
    /// ⚠️ 关掉那一屏时要**重新数一遍**（用户可能在里头清空了），见下面的 `.onChange(of: sheet)`。
    @State private var crashCount = 0


    // 隐私政策 / 反馈与建议都是 Sheet 弹出 —— 开关在上面的 `sheet` 里，这里不用再各留一个布尔。

    // 版本号不写死 —— 从 App 自己的信息里读。
    // 以后在 Xcode 里改了版本号，这一行自动跟着变，不用回来改代码。
    // ⬇️ 打包时间戳 —— 直接读 App 二进制的修改时间，**不用每次手工改**。
    //    用途：逸风装上以后，看到「版本」那行就知道自己装的是不是最新那份。
    //    2026-09-29 改成自动的，因为手工那版真的栽过一次：
    //    他装到的包里没有新功能，我还在说「已经加进去了」—— 两个人对着两份
    //    不同的包争论。以后这个数字骗不了人。
    private var buildStamp: String {
        let target = Bundle.main.executableURL ?? Bundle.main.bundleURL
        let when = (try? target.resourceValues(forKeys: [.contentModificationDateKey])
            .contentModificationDate) ?? .now
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: when)
    }

    /// 版本那一行：`4.0.0 (46) · 2026-12-15 10:03`
    ///
    /// ⚠️⚠️ 2026-12-15 改：**必须带上 build 号**（`CFBundleVersion`）。
    ///      原来只有「短版本号 + `buildStamp`」，而 `buildStamp` 读的是**可执行文件的修改时间** ——
    ///      那个时间在装进手机时会被 iOS 改成「安装时间」，**不是打包时间**。
    ///      结果就是：逸风手机上装的是 build42 的老包，那一行却显示着刚刚的 10:03，
    ///      我照着这个时间判断「新包已经装上了」，连着改了三版都没对症。
    ///      build 号是写死在包里的，骗不了人 —— 以后先看括号里那个数。
    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build)) · \(buildStamp)"
    }

    /// 「单 sheet 模式」的两个派生绑定（2026-10-08 加，见 `SettingsSheet.isFullScreen`）。
    ///
    /// 全屏那一类（出码 / 扫码）单独挑出来走 fullScreenCover，其余走上面那个 `.sheet`。
    /// 两边**共用一个状态源 `sheet`** —— 同一时刻只有一处拿到非 nil，不会两处同时弹，
    /// 也就没有「三个 .sheet 挂一起」那种时序怪事（见 `SettingsSheet` 那段注释）。
    private var compactSheet: Binding<SettingsSheet?> {
        Binding(get: { sheet?.isFullScreen == true ? nil : sheet }, set: { sheet = $0 })
    }
    private var fullScreenSheet: Binding<SettingsSheet?> {
        Binding(get: { sheet?.isFullScreen == true ? sheet : nil }, set: { sheet = $0 })
    }

    /// 二维码传输恢复成功后，那行提示里显示的「来源」名字
    private var qrLabel: String { String(localized: "二维码传输") }

    /// 彩蛋（2026-10-06 加）：版本号连点七下。
    ///
    /// 为什么是七下：安卓查「开发者选项」就是连点版本号七下，借这个老规矩当暗门 ——
    /// 界面上不加任何提示，愿意乱点的人自己会发现。
    ///
    /// ⚠️ 这里**不补震动**：窗口级那只耳朵（Haptics）对每一次点击都已经震过了，
    ///    在这儿再 fire 一下会变成「点一下、震两下」。
    private func tapVersion() {
        versionTaps += 1
        guard versionTaps >= 7 else { return }
        versionTaps = 0
        sheet = .easter
    }

    /// 「备份文件夹」那一行的内容。
    ///
    /// ⚠️ 2026-12-03 修（逸风：「软件内显示备份有 4 份，但是实际只有 2 份」）：
    ///
    ///   以前这里是**数 Documents 根目录下所有 .json**（`jsons.count`），
    ///   连 App 自己的 `commissions.json` / `artistNotes.json` / `categories.json` /
    ///   `crashlog.json` / `avatars.json` 都算成「备份」了 —— 他手机上就是这么数出
    ///   4 份来的，而「文件」App 里只看得见 2 份真备份。
    ///   现在改成**直接问 `Backup.candidates()`**，跟恢复页同一份单子：
    ///   两边永远一致，不会再出现「这里 4 份、那里 2 份」。
    ///
    ///   顺便把计算从「每次重绘都算」挪到 `.task` / 备份后这几处（见调用点）——
    ///   这函数要读盘 + 解析 JSON，挂在 body 里等于每帧都读一遍。
    private static func backupSummaryText() -> String {
        let list = Backup.candidates()
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        guard !list.isEmpty else {
            // 没手动备份过，但自动快照可能还在 —— 照实说，别写「空的」骗人
            if FileManager.default.fileExists(atPath: Backup.snapshotURL.path) {
                return String(localized: "只有自动快照")
            }
            return String(localized: "空的")
        }
        let newest = list.map(\.modified).max() ?? .distantPast
        return String(localized: "\(list.count) 份 · 最新 \(f.string(from: newest))")
    }

    var body: some View {
        NavigationStack {
            List {
                // MARK: 不显示功能描述（2026-11-05 加）
                // 逸风：「给功能描述加一个总开关，显示为不显示功能描述，默认开启」。
                // 摆在**最顶上**：默认是开着（= 说明全藏着），他得一眼找得到怎么放回来。
                // ⚠️ 这一节自己那段说明**不跟着藏** —— 它解释的是开关本身，
                //    藏了就成了「一个没有上下文的开关」。
                Section {
                    Toggle("不显示功能描述", isOn: $hideDescriptions)
                } header: {
                    Text("显示")
                } footer: {
                    Text("打开着，设置页只留功能名和开关，灰色的说明文字都收起来。想让说明回来，把它关掉。")
                }

                // MARK: 使用模式（2026-09-30 加）
                // 同一套数据模型、两套叫法。切一下：界面用词、列表、底栏、统计全都跟着换。
                // 两边账本各记各的 —— 当买家约的稿、当画师接的单，是两摞。
                Section {
                    Picker("使用模式", selection: $appModeRaw) {
                        ForEach(AppMode.allCases) { m in
                            Text(m.label).tag(m.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("使用模式")
                } footer: {
                    if !hideDescriptions {
                        Text("\(appMode.blurb)\n\n两边的记录是分开的两摞，切过去只看那一摞。改模式不会动任何一条数据 —— 老记录都归「买家」。")
                    }
                }

                // MARK: 分类（2026-12-03 补回来）
                // 逸风报「设置页画师（或客户）分类也没了」—— 原版这块在，重建时丢了。
                // 摆在使用模式**正下面**：分类是「按谁分组」，跟模式是同一件事的两面
                // （买家模式管画师分类、画师模式管客户分类），挨着放最省心。
                Section {
                    NavigationLink {
                        CategoryManagerView(mode: appMode)
                    } label: {
                        HStack {
                            Label(appMode.other + String(localized: "分类"), systemImage: "tag")
                            Spacer()
                            Text(verbatim: "\(CategoryStore.defs(mode: appMode).count)")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                } header: {
                    Text("分类")
                } footer: {
                    if !hideDescriptions {
                        Text("给\(appMode.other)分组：常稿的、模版的、不常约的……画师页会按分类分开列。点进去能改名、加新的、删自己加的。")
                    }
                }

                // MARK: 外观（2026-10-03 加）
                // 深浅色三选一。**为什么不跳系统设置**：深浅色是这个 App
                // 自己就能定的事，`.preferredColorScheme` 一句话搞定；
                // 语言才必须跳出去（iOS 规定 per-App 语言只能系统改）。
                Section {
                    Picker("外观", selection: $appearanceRaw) {
                        ForEach(AppAppearance.allCases) { a in
                            Text(a.label).tag(a.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("外观")
                } footer: {
                    if !hideDescriptions {
                        Text("""
                        「跟随系统」= 手机切深色，App 跟着深色；选「浅色 / 暗色」就固定不变。

                        桌面上的图标也会跟着走：系统深色时，自动换成深蓝那一版。
                        """)
                    }
                }

                // MARK: 语言（2026-10-03 加）
                //
                // ⚠️ 为什么是「跳系统设置」而不是像深浅色那样 App 内选：
                //    iOS 从 13 起就规定 **per-App 语言只能由系统改**，App 自己
                //    调 API 换语言是不被允许的（换了也得重启）。所以能做的只有一件事：
                //    把用户送到系统里「设置 → 约稿账本 → 语言」那一页。
                //
                // ⚠️ 还有一层，别以为是坏了：系统设置里那一项**只有当 App 真带
                //    多语言资源（.lproj）时才会出现**。语言包没做出来之前，
                //    点进去是看不到「语言」这一项的。
                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        HStack {
                            Text("语言")
                            Spacer(minLength: 8)
                            if !hideDescriptions {
                                Text("去系统设置改")
                                    .foregroundStyle(.secondary)
                            }
                            Image(systemName: "arrow.up.forward.app")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        // ⚠️ 2026-11-09：整行可点。3.9.38 把「去系统设置改」那行小字默认藏起来之后，
                        //    右边只剩一个空的 Spacer —— Spacer 是透明的，不吃点击，
                        //    于是「点在行右半边没反应」被当成 bug 报上来（原话「点击之后不会弹出Sheet了」）。
                        //    contentShape 把整行矩形都算进命中区，跟安卓 GroupRow 的 fillMaxWidth+clickable 对齐。
                        .contentShape(Rectangle())
                    }
                } header: {
                    Text("语言")
                } footer: {
                    if !hideDescriptions {
                        Text("""
                        简体中文 · 繁體中文（香港 / 台灣）· English (UK / US)

                        点一下会跳到手机的「设置 → 约稿账本」，在那儿选语言。iOS 规定 App 不能自己改语言，只能回系统里改。
                        """)
                    }
                }

                // MARK: 隐私
                Section {
                    // 要关掉？先验一次本人。
                    // 不验的话：手机借人看一眼、或者被谁拿到，打开设置一拨就关了 ——
                    // 保护开关能随手关掉，等于门没锁
                    // ⚠️ 2026-12-03：「关掉前先验一次」这个 onChange 挪到 List 上了
                    //    （见 body 末尾）—— 搜索面板里也能拨这个开关，
                    //    行为挂在行上就只对那一行生效，两处迟早打架。
                    // ⚠️ 2026-12-03：标题不能再写「用 Face ID 保护」——
                    //    iPhone Duo 是指纹机，写死就是喊错话。走 Biometrics.kind()。
                    Toggle(isOn: $lockEnabled) {
                        Text(Biometrics.kind().protectTitle)
                    }

                    // 后台模糊只在「保护开着」的时候才有意义 ——
                    // 保护一关，就既不锁也不糊，所以这个开关也跟着藏起来
                    if lockEnabled {
                        Toggle("切到后台时模糊", isOn: $blurInBackground)
                    }
                } header: {
                    Text("隐私")
                } footer: {
                    // ⚠️ guardNote 是「关保护没验过」的告警，不是功能描述 —— 不能跟着藏
                    VStack(alignment: .leading, spacing: 8) {
                        // 关保护前没验过 → 在这儿给一句人话，别让人以为是 App 坏了
                        if let guardNote {
                            Label(guardNote, systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }

                        // 生物识别跑不起来（没录面容 / 本 App 权限被关 / 被锁住）→
                        // 把原因和下一步写出来。不然用户只看到锁屏那句「用密码解锁」，
                        // 完全不知道是手机没开面容还是 App 坏了（2026-12-03 逸风 iPhone 13 上踩到）
                        if let trouble = Biometrics.trouble {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(trouble, systemImage: "exclamationmark.circle")
                                    .foregroundStyle(.orange)
                                Button {
                                    Biometrics.refresh()
                                    bioTick += 1
                                } label: {
                                    Label(String(localized: "重新检测"), systemImage: "arrow.clockwise")
                                        .font(.footnote)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.tint)
                            }
                            .id(bioTick)
                        }

                        if !hideDescriptions {
                        // ⚠️ 2026-12-03：这段原来写死「用 Face ID 保护 / 刷脸 / 设备没设 Face ID」，
                        //    在指纹机上三句话全是错的。改用语言包里那条通用的 %@ 文案
                        //    （「要验证本人（面容 / 指纹 / 密码）」那种），开关名按机型动态填。
                        Text(String(
                            format: String(localized: "关闭「%@」之前，要先验一次本人——免得手机在别人手上被随手关掉。\n\n打开 App、或从后台切回来时，要验证本人（面容 / 指纹 / 密码）。\n\n「切到后台时模糊」挡的是系统给 App 拍的那张后台快照——不糊的话，金额会被印在后台任务卡片上。\n\n设备没设面容 / 指纹、也没设锁屏密码的话，这项不会生效——免得把自己锁在外面。\n\n生物识别数据一直待在手机的安全芯片里，App 拿不到，只会收到一个「是 / 否」。"),
                            Biometrics.kind().protectTitle))
                        }
                    }
                }

                // MARK: 换个图标（2026-10-02 加）
                Section {
                    AppIconPicker()
                } header: {
                    Text("换个图标")
                } footer: {
                    if !hideDescriptions {
                        Text("四套配色随便挑，点一下桌面上的图标就跟着换。换完系统会自己弹一句「你已更改图标」—— 那是 iOS 的提示，点掉就行。")
                    }
                }

                // MARK: 主题颜色（2026-12-14 加）
                Section {
                    ThemeColorPicker()
                } header: {
                    Text(String(localized: "主题颜色"))
                } footer: {
                    if !hideDescriptions {
                        Text(String(localized: "五套配色加一个自定义，挑一套整个界面的主色跟着换 —— 按钮、胶囊、开关、分享卡和年度报告卡都算在内。「暗夜」那一套跟暗夜图标同一个深灰。打开「跟随图标」就自动跟桌面上的图标同一套色。自定义的颜色选什么就用什么，不会被偷偷改深改浅。"))
                    }
                }

                // MARK: 触感
                //
                // 2026-10-07 改：原来是「一个开关 + 开关开着才显示的三档」，两行。
                // 逸风说「建议双端振动都做四个档，关/轻/中/重」——
                // 于是「关」并成第一格，独立开关撤掉，只剩一行（跟安卓那行对齐）。
                Section {
                    // 直接绑档位本身 —— 不用再中转（原来那个 `strengthBinding` 是为了
                    // 同步老开关才存在的，老开关已经没了）。
                    Picker("震动强度", selection: $hapticStrengthRaw) {
                        ForEach(HapticStrength.allCases) { s in
                            Text(s.label).tag(s.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("触感")
                } footer: {
                    if !hideDescriptions {
                        Text("选「关」就完全不震；轻 / 中 / 重 管的是震多重。点 App 里任意一个按钮都会震，不用一个一个去开。")
                    }
                }

                // MARK: 账本
                //
                // 2026-12-08 加（逸风提的）：「已交付自动归档」。
                // 默认**开** —— 交付完自动收进归档，账本页少一条；不想这样的关掉就还是手动归档。
                Section {
                    Toggle("已交付自动归档", isOn: $autoArchiveDelivered)
                } header: {
                    Text("账本")
                } footer: {
                    if !hideDescriptions {
                        Text("推到「已交付」的单子会自动收进归档，不用再自己点一次。关掉它就还是老样子 —— 什么时候归档由你决定。")
                    }
                }

                // MARK: 提醒
                Section {
                    Toggle("截止日前提醒我", isOn: $deadlineReminders)
                    // 提醒时间（2026-10-05 加，iOS 3.5.28）——逸风要的「时间让用户自己决定」。
                    //
                    // 用系统的 `DatePicker`（只显示时分）：点一下弹的就是 iOS 自己的时间选择器，
                    // 完全原生、24 小时制跟着系统走，不用自己画（跟安卓那边自绘表盘的做法不同，
                    // 但两端**存的口径一样**：reminderHour / reminderMinute 两个整数）。
                    //
                    // ⚠️ 只在开关打开时出现（跟安卓版一致）：提醒关着的时候这行没意义。
                    if deadlineReminders {
                        DatePicker("提醒时间", selection: reminderTime, displayedComponents: .hourAndMinute)
                    }
                } header: {
                    Text("提醒")
                } footer: {
                    if !hideDescriptions {
                        Text("""
                        有截止日期的单子，会在到期前 3 天和 1 天各提醒你一次，时间由你定（默认晚上 7 点）。已经交付的、归档的不提醒。

                        第一次打开会问你要不要允许通知。万一没收到提醒，去手机的「设置 → 通知 → 约稿账本」里看看是不是关掉了。
                        """)
                    }
                }

                // MARK: 数据
                Section {
                    // 自动备份 —— **放在第一位**。
                    // 2026-09-29 挪上来的：它原先排在最后，逸风翻遍了设置也没看见，
                    // 以为新功能没上（我们俩对着两份包争论了半天）。以后新开关一律往前提。
                    // ⚠️ 2026-12-03：排期那个 onChange 也挪到 List 上了，理由同上。
                    Toggle("自动备份（每周）", isOn: $autoBackup)

                    // 诊断行：直接告诉你那个文件夹里到底有没有东西。
                    // 逸风报「文件夹里什么都没有」的时候，光猜没意义 —— 把事实摆出来。
                    LabeledContent("备份文件夹", value: backupSummary.isEmpty ? "…" : backupSummary)

                    // 备份按钮分两个，**默认那个完全不碰分享面板**。
                    //
                    // 逸风 9/29 报：走分享面板 →「存储到文件」→ 存进「约稿账本」文件夹时失败。
                    // 根因八成是**同名文件已经在那儿了** —— makeFile 一早就把这份备份写进文件夹了，
                    // 再往同一个文件夹存同名的，系统当然失败（而且他看到的还是空的缓存视图）。
                    // 所以主按钮改成「App 自己写进文件夹」：一步到位、不过系统 UI；
                    // 分享面板降级成次要按钮，只负责「发出去」。
                    Button {
                        backupNow()
                    } label: {
                        Label("立即备份一份", systemImage: "externaldrive.badge.plus")
                    }

                    // 2026-10-05：`ShareLink` 点一下就开面板，中间插不进确认框 ——
                    //   逸风要「分享前提醒请妥善保管」，所以换成 Button → 原生 .alert → 面板。
                    // 2026-12-04：中间再加一道**设密码**（跟安卓一致）。所以这条路是
                    //   .alert（提醒）→ .setPassword（设密码、现场生成加密文件）→ .shareBackup（面板）。
                    //   ⚠️ 分享面板别用它存回本 App 的文件夹 —— 同名文件已经在那儿，会失败。
                    //   ⚠️ 这一行不再挂在 `exportURL != nil` 下面：加密文件是点的时候才生成的，
                    //      跟「有没有导出过」无关。
                    Button {
                        askSharePrivacy = true
                    } label: {
                        Label("分享备份（加密 · 发给自己 / 微信）", systemImage: "square.and.arrow.up")
                    }

                    // 导出 Excel 报表（2026-10-07 加）→ **2026-10-07 当天就撤了**，
                    // 逸风说「算了，撤掉这个功能，双端」。撤回清单见
                    // tools/已撤掉-导出Excel报表-2026-10-07.md

                    // 恢复**只有这一条路**：完全不碰系统文件选择器。
                    //
                    // 2026-09-28 加、09-29 定型。起先还有一条「从备份恢复」走系统
                    // 文件选择器，但在逸风手机上反复出现「点文件没反应、选择器关不掉」
                    // （主线程被卡 / 权限申请 / 文件在 iCloud 还没下载下来……连着修了
                    // 两轮都没好）。与其继续猜，不如**把那条路整个删掉**：
                    // 文件在哪我自己翻，根本不经过选择器。逸风 9/29 拍板删的。
                    Button {
                        importFromOwnFolder()
                    } label: {
                        Label("从「我的 iPhone」文件夹恢复", systemImage: "folder")
                    }

                    // 两条状态行统一放最后（逸风 9/29 建议）——
                    // 夹在两个按钮中间，会让人以为是「从文件夹恢复」的结果；
                    // 而且状态字长度每次都变，按钮位置跟着上下跳，点起来别扭。
                    if let backupNote {
                        Text(backupNote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if let importNote {
                        Text(importNote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    // 二维码传输（2026-10-08 加，见 QrTransfer.swift）——
                    // 逸风要的「局域网扫码传输」。摆在这一节最后一行：
                    // 前面几条都是「跟文件打交道」，这条是「跟另一台手机打交道」。
                    // 点它先问「这台手机是？」，再分新手机（扫码）/ 旧手机（出码）。
                    Button {
                        askQrRole = true
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Label("二维码传输", systemImage: "qrcode")
                            if !hideDescriptions {
                                Text("旧手机出码、新手机扫一下 —— 只在同一个 Wi-Fi 内走，不出网、不经服务器。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } header: {
                    Text("备份与恢复")
                } footer: {
                    if !hideDescriptions {
                        Text("""
                        备份里是全部约稿 + 画师备注。都按时间命名（手动那份多一个「-手动」），存在这里：

                        「文件」App → 浏览 → 位置 → 我的 iPhone → 约稿账本

                        最多留 10 份，旧的自动清。恢复的时候把备份文件拖进上面那个文件夹，再点「从文件夹恢复」——
                        它会先把文件夹里的备份列出来，你自己挑要哪一份（空的会标成橙色）。
                        """)
                    }
                }

                // MARK: 小工具（2026-09-30 第三批）
                // ⚠️ 只在**画师模式**出现：报价计算器是画师向的（算价、报给客户）。
                //    2026-10-01 逸风：「买家模式不应出现这个」。
                if appMode == .artist {
                    Section("小工具") {
                        Button {
                            sheet = .calculator
                        } label: {
                            HStack {
                                Label("报价计算器", systemImage: "function")
                                Spacer()
                                if !hideDescriptions {
                                    Text("算个价，复制一段报给客户")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .contentShape(Rectangle())   // 2026-11-09：整行可点（同下面「帮助」那行）
                        }
                        .buttonStyle(.plain)
                    }
                }

                // MARK: 常用语（2026-10-09 加，#7）
                //
                // ⚠️ 单独一节、**两种模式都显示**：买家和画师都要写备注，
                //    所以不能塞进上面那个「只在画师模式出现」的小工具里。
                // 为什么管理放设置、插入放表单：管理是「偶尔整理一次」，
                // 写单时才是天天要用的那一下。
                Section("常用语") {
                    Button {
                        sheet = .phrases
                    } label: {
                        HStack {
                            Label(String(localized: "常用语"), systemImage: "text.badge.plus")
                            Spacer()
                            let n = PhraseBook.load().count
                            if n > 0 {
                                Text(verbatim: "\(n)")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                // MARK: 帮助（2026-10-01 加）
                // 逸风：「建议出帮助选项，因为后续功能越多，用户越难以自己摸索」。
                // 两种模式都显示 —— 买家也有不会用的时候。
                Section("帮助") {
                    Button {
                        onOpenHelp()
                    } label: {
                        HStack {
                            Label("怎么用 · 功能一览", systemImage: "questionmark.circle")
                            Spacer()
                            if !hideDescriptions {
                                Text("每条两句话：干啥用、从哪儿进")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        // 🔴 2026-11-09 修的就是这一行：逸风报「功能概览点击之后不会弹出 Sheet」。
                        //    3.9.38 起「每条两句话…」那行小字默认藏起来 ⇒ 右边只剩空 Spacer，
                        //    Spacer 透明、不吃点击 ⇒ 点在行右半截毫无反应，看着像 Sheet 坏掉。
                        //    加 contentShape 之后整行（含右侧空白）都能点，跟安卓 GroupRow 一致。
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                // MARK: 初衷
                Section("为什么做这个") {
                    Text(purpose)
                        .font(.callout)
                        .lineSpacing(5)
                        .padding(.vertical, 4)
                }

                // MARK: 关于
                Section("关于") {
                    // 彩蛋入口（2026-10-06 加）：这一行平时看着就是个死值，
                    // 连点七下才弹单子 —— 不是按钮样式，所以不抢眼。
                    LabeledContent("版本", value: version)
                        .contentShape(Rectangle())
                        .onTapGesture { tapVersion() }
                    LabeledContent("作者", value: String(localized: "筱樾"))
                    LabeledContent("写在", value: String(localized: "2026 年 9 月"))
                    // 崩溃记录（2026-10-07 加）：逸风报「iOS 版设置里没有发送崩溃日志功能」。
                    // 原来只在崩过之后自己弹单子 —— 功能在，但**入口找不到**，等于没写。
                    // 这一行是手动那条路：本机存着什么记录全摆出来，想发哪条发哪条。
                    Button {
                        sheet = .crashLog
                    } label: {
                        HStack {
                            Text("崩溃记录")
                            Spacer()
                            // 有记录才显示数字，标橙色；没记录就什么也不显示（不给红点压力）
                            if crashCount > 0 {
                                Text("\(crashCount)")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.orange)
                                    .monospacedDigit()
                            }
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // 首次启动已经强制读过一遍，这里留个入口随时能翻回来（离线文本）
                    // 2026-09-29 起改成 Sheet 弹出，不再往右推一层（推页签会把「设置」整页带走，回来时容易迷路）
                    Button {
                        sheet = .privacy
                    } label: {
                        HStack {
                            Text("隐私政策")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    // 反馈渠道（2026-09-29 加）：App 不联网，所以是「帮你写好，你自己发」
                    Button {
                        sheet = .feedback
                    } label: {
                        HStack {
                            Text("反馈与建议")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle("设置")
            // 进设置页时先把备份文件备好 —— 这样点一下就分享，不用先「准备」
            .task {
                // 2026-12-04 改：以前进设置页就默默写一份**带时间戳的明文**备份 ——
                // 每进一次设置就多一个文件，而且那份是明文的。
                // 现在只刷固定名快照（不出手机），真正要发出去的那份由
                // 「分享备份」现场加密生成（`Backup.makeSealedFile`）。
                if exportURL == nil { exportURL = Backup.refreshSnapshot() }
                crashCount = CrashLog.allRecords().count
                // 「备份文件夹」那行：读盘 + 解析 JSON，别挂在 body 里每帧算
                backupSummary = Self.backupSummaryText()
            }
            // 崩溃记录那一屏关上时重新数一遍 —— 用户可能在里头点了「清空全部记录」，
            // 不重数的话「关于」右边会一直挂着一个已经清掉的数字。
            .onChange(of: sheet) { _, now in
                if now == nil { sheetDidDismiss() }
            }
            // 三个 Sheet 合成一个（2026-09-29 晚重构）。见 `SettingsSheet` 那段注释：
            // 逸风报「划掉 App 重进，第一次点开那张单子是空的、点第二次才有」——
            // 三个 `.sheet(isPresented:)` 挂在一起容易出这种时序怪事，合成一个开关最稳。
            .sheet(item: compactSheet) { which in
                switch which {
                case .restore:
                    restorePicker
                case .categories:
                    NavigationStack {
                        CategoryManagerView(mode: appMode)
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("完成") { sheet = nil }
                                }
                            }
                    }
                case .appIcon:
                    NavigationStack {
                        ScrollView {
                            AppIconPicker()
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                        }
                        .navigationTitle("换个图标")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { sheet = nil }
                            }
                        }
                    }
                case .theme:
                    NavigationStack {
                        ScrollView {
                            ThemeColorPicker()
                                .padding(.horizontal, 16)
                                .padding(.top, 8)
                        }
                        .navigationTitle(String(localized: "主题颜色"))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { sheet = nil }
                            }
                        }
                    }
                case .purpose:
                    NavigationStack {
                        ScrollView {
                            Text(purpose)
                                .font(.callout)
                                .lineSpacing(5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(20)
                        }
                        .navigationTitle("为什么做这个")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { sheet = nil }
                            }
                        }
                    }
                case .privacy:
                    NavigationStack {
                        PrivacyPolicyView()
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("完成") { sheet = nil }
                                }
                            }
                    }
                case .feedback:
                    // 反馈：点一下就跳到系统邮件 App（见 Feedback.swift）
                    NavigationStack {
                        FeedbackView { sheet = nil }
                    }
                case .calculator:
                    // ⚠️ 2026-12-12 修：这屏以前**没有包 NavigationStack**（别的 sheet 分支都包了）。
                    //    后果不是「难看」而是「功能断」：`QuoteCalculatorView` 里那句
                    //    `.navigationTitle` 和右上角「自己定」工具栏按钮都依赖导航容器才渲染，
                    //    所以「改加价项」的入口根本不存在，而空清单还在指「点右上『自己定』」。
                    NavigationStack {
                        QuoteCalculatorView()
                    }
                case .setPassword:
                    // 设密码 → 现场封一份 → 关掉这屏再弹分享面板（见 `pendingSheet`）。
                    // 内容抽到 `setPasswordSheet` —— 直接写在这儿会把整个 `body` 的
                    // 类型检查压超时（编译器原话：unable to type-check in reasonable time）。
                    setPasswordSheet
                case .shareBackup:
                    if let exportURL {
                        ActivityView(url: exportURL)
                    }
                case .easter:
                    EasterEggView()
                case .crashLog:
                    NavigationStack {
                        CrashLogView()
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button("完成") { sheet = nil }
                                }
                            }
                    }
                case .phrases:
                    // 常用语（2026-10-09 加，#7）：进 NavigationStack 才有顶栏那个「+」
                    NavigationStack {
                        PhrasesView()
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button(String(localized: "完成")) { sheet = nil }
                                }
                            }
                    }
                case .qrShow:
                    // 出码：**原生 Sheet**（2026-10-08 晚改，逸风要的）。
                    // ⚠️ 它是「全高但不占满」—— `.large` 是系统允许的最高档，
                    //    顶上留圆角和抓手，能往下拽关。**别改回 fullScreenCover。**
                    QrShowView { sheet = nil }
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                case .qrScan:
                    // 扫码是**全屏**的，走下面的 fullScreenCover（compactSheet 取不到它）；
                    // 列在这儿只是为了让 switch 穷尽。
                    EmptyView()
                }
            }
            // 二维码传输那两张**全屏**页（2026-10-08 加）。
            // ⚠️ 仍然只有一个状态源 `sheet` —— 用 fullScreenSheet 这个派生绑定把
            //    「全屏那一类」单独挑出来走 fullScreenCover，`sheet` 那边（compactSheet）
            //    对同一批参数返回 nil，不会两处同时弹。这就是「单 sheet 模式」的延用。
            .fullScreenCover(item: fullScreenSheet) { which in
                switch which {
                case .qrScan:
                    QrScanView { n in
                        exportURL = Backup.refreshSnapshot()
                        importNote = String(localized: "已恢复 \(n) 条约稿 ✅（来自「\(qrLabel)」）")
                        sheet = nil
                    } onClose: {
                        sheet = nil
                    }
                default:
                    // 出码（.qrShow）不走这里了 —— 它在上面当**原生 Sheet**弹。
                    EmptyView()
                }
            }
            // 二维码传输：先问「这台手机是？」（原生弹窗，两个动作）
            .alert("这台手机是？", isPresented: $askQrRole) {
                Button("新手机（扫码）") { sheet = .qrScan }
                Button("旧手机（出码）") { sheet = .qrShow }
                Button("取消", role: .cancel) {}
            } message: {
                Text("新手机负责扫，旧手机负责出码。")
            }
            // 分享备份前的隐私提醒（2026-10-05 加，逸风要的）—— 用**原生弹窗**。
            // 备份里是画师联系方式、金额、备注、参考图（base64）—— 发出去就等于全交出去。
            // 2026-12-04 起下一步会让人**设个密码**再封包，所以这里只说清「发的是什么」，
            // 别再说「明文」了（设了密码就不是明文）。
            .alert("分享前先看一眼", isPresented: $askSharePrivacy) {
                Button("取消", role: .cancel) {}
                Button("继续") { sheet = .setPassword }
            } message: {
                Text("这份备份里有你的约稿记录、金额、备注、画师联系方式和参考图。\n\n下一步给它设个密码（跟安卓版同一个加密格式），设好之后只有知道密码的人能打开 —— 请把密码记牢。")
            }
            // （导报表前那句提醒已随功能撤掉，2026-10-07）
            //
            // ⚠️ 2026-12-03：下面这两个 onChange 原来挂在各自那一行上（Toggle(...).onChange），
            //    现在搜索面板里也能拨这两个开关 —— 行为挂在行上就只对那一行生效，
            //    两处各管一半必然打架。挪到 List 上：不管从哪儿拨，都走同一条路。
            .onChange(of: lockEnabled) { _, isOn in
                guard !isOn else { return }          // 只在「被关掉」的时候拦
                verifyIdentity(Biometrics.kind().protectTitle,
                               refused: { lockEnabled = true })
            }
            .onChange(of: autoBackup) { _, on in
                // @AppStorage 直接写 UserDefaults，绕过 BackupScheduler 的 setter ——
                // 排期得手动叫一次，不然拨了开关其实什么都没发生
                if on { BackupScheduler.schedule() } else { BackupScheduler.cancel() }
                backupNote = on
                    ? String(localized: "已开 —— 手机充电 + 锁屏的时候，系统会挑时间每周备一份")
                    : String(localized: "已关（已经存好的备份不会删）")
            }
            // 搜索（2026-12-03 加，见 SettingsSearch.swift）
            // .always：设置页不像账本页那样天天刷，搜索框就该一直露着。
            .searchable(text: $query,
                        placement: .navigationBarDrawer(displayMode: .always),
                        prompt: String(localized: "搜设置"))
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            // 有字就盖一层结果面板（面板里是能直接用的控件，不是一堆死链接）
            .overlay {
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    SettingsSearchResults(entries: searchEntries, query: query) { query = "" }
                        .transition(.opacity)
                }
            }
        }
    }

    // MARK: - 搜索索引（2026-12-03 加）

    /// 设置页里「值得被搜到」的东西。
    ///
    /// ⚠️ 加新设置项时**记得回来补一条** —— 不补就搜不到（不会崩，只是搜不着）。
    ///    `keywords` 是给人用的别名（深色 / 换机 / 闪退……），它**不显示**，
    ///    所以不用进语言包。
    private var searchEntries: [SettingsSearchEntry] {
        var list: [SettingsSearchEntry] = [
            .init(id: "hideDesc",
                  title: String(localized: "不显示功能描述"),
                  section: String(localized: "显示"),
                  keywords: "说明 描述 隐藏 简洁 干净 收起",
                  kind: .toggle($hideDescriptions)),

            // 已交付自动归档（2026-12-08 加）—— 新设置项必须登记，不然搜不到
            .init(id: "autoArchive",
                  title: String(localized: "已交付自动归档"),
                  section: String(localized: "账本"),
                  keywords: "归档 自动 已交付 收起 收起来 隐藏 archive auto delivered",
                  kind: .toggle($autoArchiveDelivered)),

            .init(id: "mode",
                  title: String(localized: "使用模式"),
                  section: String(localized: "使用模式"),
                  keywords: "买家 画师 切换 身份 模式",
                  kind: .segment($appModeRaw,
                                 options: AppMode.allCases.map { (value: $0.rawValue, label: $0.label) })),

            // ⚠️ 2026-12-03 补（逸风：「搜分类搜不出来啊」）：
            //    第一版我把「分类」「换个图标」「为什么做这个」漏了 —— 它们不是开关也不是
            //    子页按钮（一个是 NavigationLink、一个是内嵌网格、一段死文字），
            //    当时图省事跳过了。现在各自包了一层 Sheet，一并收进索引。
            .init(id: "categories",
                  title: appMode.other + String(localized: "分类"),
                  section: String(localized: "分类"),
                  keywords: "分类 分组 标签 归类 常稿 模版 tag category",
                  kind: .open { sheet = .categories }),

            .init(id: "appearance",
                  title: String(localized: "外观"),
                  section: String(localized: "外观"),
                  keywords: "深色 暗色 浅色 主题 黑夜 白天 dark light theme",
                  kind: .segment($appearanceRaw,
                                 options: AppAppearance.allCases.map { (value: $0.rawValue, label: $0.label) })),

            .init(id: "language",
                  title: String(localized: "语言"),
                  section: String(localized: "语言"),
                  keywords: "简体 繁体 english 中文 语言 language",
                  kind: .open {
                      if let url = URL(string: UIApplication.openSettingsURLString) {
                          UIApplication.shared.open(url)
                      }
                  }),

            .init(id: "lock",
                  title: Biometrics.kind().protectTitle,
                  section: String(localized: "隐私"),
                  keywords: "面容 指纹 锁 密码 加锁 保护 face id touch id 刷脸 指纹解锁",
                  kind: .toggle($lockEnabled)),

            .init(id: "blur",
                  title: String(localized: "切到后台时模糊"),
                  section: String(localized: "隐私"),
                  keywords: "后台 模糊 快照 隐私 遮挡",
                  kind: .toggle($blurInBackground)),

            .init(id: "appIcon",
                  title: String(localized: "换个图标"),
                  section: String(localized: "换个图标"),
                  keywords: "图标 桌面 配色 换图标 icon logo 封面",
                  kind: .open { sheet = .appIcon }),

            .init(id: "themeColor",
                  title: String(localized: "主题颜色"),
                  section: String(localized: "主题颜色"),
                  keywords: "主题 颜色 配色 主色 换色 蓝 绿 粉 紫 冰蓝 薄荷 樱粉 紫罗 自定义 取色 theme color accent custom",
                  kind: .open { sheet = .theme }),

            .init(id: "haptics",
                  title: String(localized: "震动强度"),
                  section: String(localized: "触感"),
                  keywords: "振动 震感 触感 反馈 震",
                  kind: .segment($hapticStrengthRaw,
                                 options: HapticStrength.allCases.map { (value: $0.rawValue, label: $0.label) })),

            .init(id: "reminder",
                  title: String(localized: "截止日前提醒我"),
                  section: String(localized: "提醒"),
                  keywords: "通知 提醒 截止 到期 告警",
                  kind: .toggle($deadlineReminders)),

            .init(id: "reminderTime",
                  title: String(localized: "提醒时间"),
                  section: String(localized: "提醒"),
                  keywords: "提醒 时间 几点 几点钟 晚上",
                  kind: .time(reminderTime)),

            .init(id: "backupFolder",
                  title: String(localized: "备份文件夹"),
                  section: String(localized: "备份与恢复"),
                  keywords: "备份 文件夹 几份 位置 在哪",
                  kind: .info(value: backupSummary.isEmpty ? "…" : backupSummary)),

            .init(id: "autoBackup",
                  title: String(localized: "自动备份（每周）"),
                  section: String(localized: "备份与恢复"),
                  keywords: "备份 自动 每周 排期",
                  kind: .toggle($autoBackup)),

            .init(id: "backupNow",
                  title: String(localized: "立即备份一份"),
                  section: String(localized: "备份与恢复"),
                  keywords: "备份 导出 json 保存 存一份",
                  kind: .open { backupNow() }),

            .init(id: "shareBackup",
                  title: String(localized: "分享备份（加密 · 发给自己 / 微信）"),
                  section: String(localized: "备份与恢复"),
                  keywords: "分享 发出去 微信 隔空投送 备份 密码 加密 设密码 上锁",
                  kind: .open { askSharePrivacy = true }),

            .init(id: "restore",
                  title: String(localized: "从「我的 iPhone」文件夹恢复"),
                  section: String(localized: "备份与恢复"),
                  keywords: "恢复 导入 还原 备份 读回来 密码 解密 加密",
                  kind: .open { importFromOwnFolder() }),

            .init(id: "qr",
                  title: String(localized: "二维码传输"),
                  section: String(localized: "备份与恢复"),
                  keywords: "二维码 扫码 换机 新手机 wifi 传数据",
                  kind: .open { askQrRole = true }),

            .init(id: "phrases",
                  title: String(localized: "常用语"),
                  section: String(localized: "常用语"),
                  keywords: "话术 短语 快捷 常用语",
                  kind: .open { sheet = .phrases }),

            .init(id: "help",
                  title: String(localized: "怎么用 · 功能一览"),
                  section: String(localized: "帮助"),
                  keywords: "帮助 说明 教程 怎么用 引导",
                  kind: .open { onOpenHelp() }),

            .init(id: "version",
                  title: String(localized: "版本"),
                  section: String(localized: "关于"),
                  keywords: "版本 版本号 更新 第几版 version build",
                  kind: .info(value: version)),

            .init(id: "author",
                  title: String(localized: "作者"),
                  section: String(localized: "关于"),
                  keywords: "作者 谁做的 做的 筱樾",
                  kind: .info(value: String(localized: "筱樾"))),

            .init(id: "purpose",
                  title: String(localized: "为什么做这个"),
                  section: String(localized: "为什么做这个"),
                  keywords: "为什么 初衷 作者 来历 缘由",
                  kind: .open { sheet = .purpose }),

            .init(id: "privacy",
                  title: String(localized: "隐私政策"),
                  section: String(localized: "关于"),
                  keywords: "隐私 政策 数据 收集",
                  kind: .open { sheet = .privacy }),

            .init(id: "feedback",
                  title: String(localized: "反馈与建议"),
                  section: String(localized: "关于"),
                  keywords: "反馈 建议 邮件 联系 作者",
                  kind: .open { sheet = .feedback }),

            .init(id: "crash",
                  title: String(localized: "崩溃记录"),
                  section: String(localized: "关于"),
                  keywords: "崩溃 闪退 记录 日志 报错",
                  kind: .open { sheet = .crashLog }),
        ]

        // 报价计算器只在画师模式有那一节 —— 搜索也得跟着藏，不然搜出来点不动
        if appMode == .artist {
            list.insert(.init(id: "calculator",
                              title: String(localized: "报价计算器"),
                              section: String(localized: "小工具"),
                              keywords: "报价 算价 价格 计算 加价",
                              kind: .open { sheet = .calculator }),
                        at: 13)
        }
        return list
    }

    /// 立即备份一份。抽成方法是因为**搜索面板里也能点它**
    /// （2026-12-03；原来这段逻辑直接写在那个 Button 里）。
    private func backupNow() {
        let url = Backup.makeFile(manual: true)
        exportURL = url
        backupSummary = Self.backupSummaryText()   // 刚写了一份，份数得跟着变
        backupNote = url.map { String(localized: "已存到文件夹 ✓ \($0.lastPathComponent)") }
                     ?? String(localized: "写入失败 —— 看看下面那行「备份文件夹」里有几份")
    }

    // MARK: - 备份加密（2026-12-04 加，跟安卓对齐）

    /// 「设密码」那一屏。抽成属性而不是直接写在 body 的 switch 里 ——
    /// 塞进去之后整个 `body` 会编译超时（unable to type-check in reasonable time）。
    private var setPasswordSheet: some View {
        BackupPasswordSheet(onConfirm: { pwd in
            sealAndShare(pwd)
        }, onCancel: {
            sheet = nil
        })
    }

    /// 现场封一份加密备份，然后接着弹分享面板
    private func sealAndShare(_ password: String) {
        if let url = Backup.makeSealedFile(password: password) {
            exportURL = url
            backupSummary = Self.backupSummaryText()
            backupNote = String(localized: "已加密写出 ✓ \(url.lastPathComponent)")
            // 分享面板得等这一屏收完再弹（同一次 runloop 里换 item 会被吞掉）
            pendingSheet = .shareBackup
        } else {
            backupNote = String(localized: "加密写出失败 —— 看一眼存储空间还剩多少")
        }
        sheet = nil
    }

    /// Sheet 收起来之后要做的三件事：重数崩溃记录、重算备份份数、接着弹下一张。
    private func sheetDidDismiss() {
        crashCount = CrashLog.allRecords().count
        backupSummary = Self.backupSummaryText()
        if let next = pendingSheet {
            pendingSheet = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { sheet = next }
        }
    }

    // MARK: - 备份

    // MARK: - 恢复
    //
    // ⚠️ 2026-09-26 修的一个真 bug：「点了文件没反应、选择器关不掉」。
    //
    //   根因：原来是在 fileImporter 的回调里**直接** Data(contentsOf:)
    //   ① 那个回调跑在**主线程**上
    //   ② 如果文件在 iCloud 云盘里还没下载下来，这一读就会**卡在那里等网络**
    //   → 主线程被堵住，界面冻住：看着就是「点不动、关不掉」。
    //
    //   改法两条：
    //   ① 回调里只做一件事 —— 把活派到后台线程，让选择器先关掉
    //   ② 读之前先用 NSFileCoordinator 拷一份到 App 自己的临时目录
    //      （「文件」App / iCloud / 网盘来的文件都得这么读，苹果的规定）
    /// 第二条路：不碰系统文件选择器，直接翻 App 自己的文件夹
    /// （「文件」App → 位置 → 我的 iPhone → 约稿账本 → 把备份拖进来）。
    ///
    /// 2026-09-28 加。为什么这么做：选择器那条路在真机上「点文件没反应、
    /// 选择器关不掉」，已经把主线程/权限该修的修了两轮还是不行 ——
    /// 与其继续猜，不如给一条**根本不用选择器**的路：文件在哪我自己翻。
    /// 前提是 Info.plist 里开了 UIFileSharingEnabled（已开）。
    ///
    /// 2026-09-29 **A 方案**：以前是自动挑「最新那份」，而空备份的时间永远最新 ——
    /// 删光条目之后就永远恢复不到有数据的那份（真丢过一次）。现在改成把候选**全摆出来**，
    /// 他自己点哪份恢复哪份。
    private func importFromOwnFolder() {
        // 2026-09-29 晚改：**扫描挪进那一屏自己去做**（见 `restorePicker` 的 `.task`）。
        //
        // 原因：逸风报「划掉 App 重进，第一次点开这张单子是空的，得点第二次才有」。
        // 原来是「先在按钮里扫完、再把单子弹出来」—— 单子出现的那一瞬间它拿到的
        // 还是上一轮的空数组。现在**谁显示谁负责去扫**：每次弹出来都重扫一遍。
        //
        // 顺带还白捡一个好处：他刚把备份文件拖进文件夹、马上点开，也能立刻看见，
        // 不用像以前那样点两次。
        importNote = nil
        // 顺手先扫一遍：绝大多数情况下单子一露头就是满的（不闪那一下空列表）。
        // 单子自己还会再扫一次（`.task`）—— 两处都扫，是为了让「第一次点开」和
        // 「第二次点开」走**同一条路**，不再看按钮和弹窗谁先谁后。
        restoreCandidates = Backup.candidates()
        sheet = .restore
    }

    // MARK: - 挑一份恢复（A 方案）
    //
    // 为什么要有这一屏：恢复原来只认「修改时间最新」的那份，而 App 每次启动都会写一份
    // 新备份 —— 数据一旦被删空，之后每次启动产生的空备份时间都更新，于是
    // 「最新那份」永远是空的，能救命的那份旧备份永远轮不到。这一屏把选择权交回给人。

    /// 候选单：每行写明「文件名 + 什么时候 + 几条约稿」，空的那几份标橙色劝退。
    private var restorePicker: some View {
        NavigationStack {
            List {
                // 上一把的结果（比如「密码不对」）留在这张单子上 —— 别让人输错密码后
                // 什么都看不到（2026-12-04）
                if let importNote {
                    Section {
                        Text(importNote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    // 空的时候别给一张白单子 —— 说清「为什么空、下一步干什么」
                    if restoreCandidates.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("这里还没有找到备份文件")
                                .font(.footnote.weight(.semibold))
                            Text("「文件」App → 浏览 → 位置 → 我的 iPhone → 约稿账本：文件放到这一层，或者放进里面的「约稿账本备份」文件夹，都算。放好再回到这里，单子会自己刷新。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    ForEach(restoreCandidates) { c in
                        Button {
                            restore(c)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.url.lastPathComponent)
                                    .font(.footnote)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                HStack(spacing: 6) {
                                    Text(Self.stampText.string(from: c.modified))
                                        .foregroundStyle(.secondary)
                                    Text("·")
                                        .foregroundStyle(.secondary)
                                    Text(countText(c))
                                        .foregroundStyle(c.warn ? Color.orange : Color.secondary)
                                }
                                .font(.caption)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                } header: {
                    Text("找到的备份（新 → 旧）")
                } footer: {
                    Text("点哪一份就恢复哪一份。「约稿账本」这一层和里面的「约稿账本备份」文件夹都会扫。标橙色的：空的（0 条）、读不出来的，或者**加密的**（下一步会让你输密码）。")
                }
            }
            .navigationTitle("选一份恢复")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { sheet = nil }
                }
            }
            // 加密备份要密码（2026-12-04）。挂在**这一屏**上、不开新 Sheet：
            // 原生 `.alert` 能叠在 Sheet 上面，输错了还能原地重试。
            .alert("这份备份加密了", isPresented: $askRestorePwd) {
                SecureField(String(localized: "备份密码"), text: $enterPwd)
                    .textContentType(.password)
                Button("取消", role: .cancel) { pendingSealed = nil }
                Button("解密") {
                    guard let c = pendingSealed else { return }
                    // 成功就收起来；失败就留在这一屏，让他改一遍再试
                    if applyRestore(c, password: enterPwd) { sheet = nil }
                }
            } message: {
                Text("用导出这份备份时设的那个密码来打开。密码不对就什么都读不出来 —— **现有数据不会被改动**。")
            }
            // ⚠️ 关键的一行（2026-09-29 晚加）：**每次弹出来都自己重扫一遍文件夹**。
            //
            // 逸风报的毛病：划掉 App 重进后，第一次点开这张单子是空的，得点第二次才有。
            // 根子在于「数据是按钮先扫好、单子后弹出来」—— 单子出现时拿到的是上一轮的值。
            // 现在把扫描放在单子自己身上（`.task` 每次出现都跑）：
            //   ① 空的那一下只是极短的一瞬，随即就把列表填上；
            //   ② 他刚拖进来的文件也立刻能看见，不用再点第二次。
            .task {
                restoreCandidates = Backup.candidates()
            }
        }
    }

    /// 候选行里的时间（几月几号 几点）
    private static let stampText: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    /// 候选行里的条数
    private func countText(_ c: BackupCandidate) -> String {
        // 加密备份（2026-12-04）：没密码就数不出条数，别写成「读不出来」——那是另一回事
        if c.encrypted { return String(localized: "加密备份 · 要密码") }
        if let n = c.count { return String(localized: "\(n) 条约稿") }
        return String(localized: "读不出来（可能不是本 App 的备份）")
    }

    /// 导出 Excel 报表（2026-10-07 加，**同日撤掉**）
    ///
    /// 逸风原话：「算了，撤掉这个功能，双端」。原来是导成 `.xlsx` 走分享面板，
    /// 实现见 git 里删掉的 `Report.swift` / `XlsxWriter.swift`；
    /// 捡回来的清单在 tools/已撤掉-导出Excel报表-2026-10-07.md。

    /// 真去恢复某一份
    private func restore(_ c: BackupCandidate) {
        // 加密备份：先在这张 Sheet 里问密码（原生 `.alert`，不另开一层）
        if c.encrypted {
            pendingSealed = c
            enterPwd = ""
            askRestorePwd = true
            return
        }
        sheet = nil
        applyRestore(c, password: nil)
    }

    /// 真落库。返回 true 表示成功了（恢复页据此决定要不要收起来）
    @discardableResult
    private func applyRestore(_ c: BackupCandidate, password: String?) -> Bool {
        if let n = Backup.restore(from: c.url, password: password) {
            exportURL = Backup.refreshSnapshot()   // 快照跟着更新（不再多攒文件）
            backupSummary = Self.backupSummaryText()
            importNote = String(localized: "已恢复 \(n) 条约稿 ✅（来自「\(c.url.lastPathComponent)」）")
            return true
        }
        if c.encrypted {
            // 密码不对 / 文件坏了 —— 一个口径，不区分（跟安卓一致，别给猜密码的人递线索）
            importNote = String(localized: "密码不对，或者这份文件坏了 —— **现有数据一点都没动**")
        } else {
            importNote = String(localized: "「\(c.url.lastPathComponent)」读不出来 —— 可能不是本 App 的备份")
        }
        return false
    }

    // MARK: - startImport（已删除）
    //
    // 原来这里有一个 `startImport(_:)`：处理「从备份恢复」那条路 ——
    // 系统文件选择器回调 → 后台线程申请沙盒权限 + NSFileCoordinator 拷一份
    // → 读 → 写回。
    //
    // 2026-09-29 逸风拍板：**整个删掉**。理由是修不动 ——
    // 在真机上一直「点文件没反应、选择器关不掉」，主线程、权限、iCloud
    // 未下载都排查过两轮，还是每次都以「选择器关不掉」告终。
    // 现在恢复只剩「从「我的 iPhone」文件夹恢复」一条路，那条根本不碰选择器。
    //
    // 教训记一笔：**碰到反复修不好的系统集成点，删掉它比继续修便宜。**

    // MARK: - 关保护之前，先验一次本人

    /// 关掉重要开关之前，先让本人验一次（刷脸 / 锁屏密码）。
    ///
    /// - `verb`：这件事叫什么（现在都是「关闭」）—— 会写进系统弹窗，要通顺
    /// - `onPassed`：验过了才做的事（开关类不用传，开关已经拨过去了）
    /// - `refused`：没验过时，把界面拨回原样
    private func verifyIdentity(_ what: String,
                                verb: String = String(localized: "关闭"),
                                onPassed: @escaping () -> Void = {},
                                refused: @escaping () -> Void = {}) {
        // 设备连 Face ID、锁屏密码都没设 → 没什么可验的（保护本来也不生效），直接放行
        guard Biometrics.available() else {
            onPassed()
            return
        }

        Biometrics.authenticate(reason: String(localized: "验证后才能\(verb)「\(what)」")) { ok in
            if ok {
                guardNote = nil
                onPassed()
            } else {
                refused()
                guardNote = String(localized: "没通过验证，没有\(verb)「\(what)」")
            }
        }
    }

    // ⬇️ 这段话是草稿，改成你自己的话。
    //    这是这个 App 里唯一一处「只有你能写」的地方，别客气。
    private var purpose: String {
        String(localized: """
        约稿这件事，细节都散在聊天记录里：
        画师是谁、约的什么、多少钱、付了多少、画到哪一步了。

        时间一长就对不上账——想回头看看自己约过些什么，得翻半天聊天记录。

        所以想自己做一个：一次约稿记成一条，清清楚楚。
        钱和进度摆在一起，不用再靠脑子记。

        顺便，这也是我第一次给自己写 App。
        """)
    }
}

// MARK: - 外观（2026-10-03 加）
//
// 深浅色三选一：跟随系统 / 浅色 / 暗色。
// 真正「变颜色」的是 App.swift 里那句 `.preferredColorScheme(...)` ——
// 这里只管「用户选了哪一档」，存进 UserDefaults。
//
// ⚠️ 默认值必须是 `.system`，不能留空字符串。
//    「跟随系统」交出去的 colorScheme 是 `nil`，而这个 `nil` 是**有意义**的：
//    它表示「不表态、听系统的」。空字符串同样解不出枚举、同样落回 nil，
//    看起来一模一样，但设置页那一排高亮会**一个都选不中** ——
//    用户就看不到自己现在选的是哪档。
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    /// UserDefaults 的 key。App.swift 和设置页读的是同一个。
    static let key = "appearanceMode"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return String(localized: "跟随系统")
        case .light:  return String(localized: "浅色")
        case .dark:   return String(localized: "暗色")
        }
    }

    /// 交给 `.preferredColorScheme()`。`nil` = 听系统的。
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light:  return .light
        case .dark:   return .dark
        }
    }
}

// MARK: - 彩蛋（2026-10-06 加）
//
// 逸风 2026-10-06 原话：「还是弹一个 Sheet，标题是你真的很闲，内容居中，
// 是"看来你真的很闲了"」—— 文案就这两句，别自作聪明往里加东西。
//
// ⚠️ 别再挂第二个 `.sheet`：这一页的规矩是「一个开关 + 一个 enum」（见 `SettingsSheet`）——
//    三个 `.sheet(isPresented:)` 挂一起出过时序怪事（单子空着、得点第二次才有）。
//    彩蛋直接并进那个 enum 里走。
// ⚠️ 高度给死 200：就两行字。别让它长成半屏，一句玩笑撑不起半屏。
struct EasterEggView: View {
    var body: some View {
        VStack(spacing: 0) {
            Text("你真的很闲")
                .font(.headline)
                .foregroundStyle(.secondary)

            Spacer(minLength: 0)

            Text("看来你真的很闲了")
                .font(.title3.weight(.medium))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
        .padding(.bottom, 26)
        .presentationDetents([.height(200)])
        .presentationDragIndicator(.visible)
    }
}
