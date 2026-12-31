//
//  Editor.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 新增 / 编辑（同一个表单）
// 传了 editing = 改一条；不传 = 加一条

struct CommissionFormView: View {
    @Environment(\.cbAccent) private var cbAccent
    @Binding var items: [Commission]
    var editing: Commission? = nil
    /// 当前模式 —— 表单上的「画师 / 已付」跟着它换成「客户 / 已收定金」
    var mode: AppMode = .buyer
    /// 新单子的水印「起手值」（2026-10-07 加，方案 A）。
    ///
    /// 水印是**每条自己一套**，但让用户每建一单都重填一遍「筱晞 + 颜色」太累，
    /// 所以新建时拿**最近一条填过水印的单子**当模板（调用方传进来）。
    /// nil = 全默认（关、内容空、白、30%）。老单子（没有这几个字段）一律当「关」。
    var watermarkSeed: Commission? = nil
    @Environment(\.dismiss) private var dismiss

    @State private var artist = ""
    // 名字组合框 + 联系方式（2026-12-08 加）
    @State private var showNameList = false      // 点了箭头展开候选
    @State private var contactOpen = false       // 「补充联系方式」展开着没
    @State private var contactText = ""
    @State private var title = ""
    @State private var totalText = ""
    @State private var depositText = ""
    @State private var status: CommissionStatus = .quoting
    @State private var hasDeadline = false
    @State private var deadline = Date().addingTimeInterval(60 * 60 * 24 * 14)  // 默认两周后
    /// 交付时段（2026-10-16 加）：早 / 中 / 晚。老单子没有这个字段 → 未指定。
    @State private var slot: DeliverySlot = .none
    @State private var note = ""
    /// 使用权等级（2026-10-09 加，#6）。老单子没有这个字段 → 未指定。
    @State private var usage: UsageRight = .none
    /// 常用语（2026-10-09 加，#7）：进来时读一次就够 —— 这一屏开着的时候
    /// 用户不会跑去设置里改常用语（真要改了，下次开表单就是新的）。
    @State private var phrases: [String] = PhraseBook.load()
    // 参考图（2026-10-03 加）
    //
    // ⚠️ 这里存的是**文件名**，图在选择器回调那一下就已经压缩落盘了（见 PhotoStore.save）。
    //    「先落盘、后保存」是故意的：表单里能立刻看到缩略图（不然点了加图什么都没发生，
    //    像坏了）。代价是中途取消会留下一张没人引用的图 —— 那种孤儿图会在
    //    下一次删单 / 恢复备份时被清掉（PhotoStore.prune）。
    @State private var photos: [PhotoItem] = []
    @State private var viewing: PhotoViewRequest? = nil

    // 参考图水印（2026-10-07 加，方案 A：**每条自己一套**）。
    // 新单子取「最近填过水印的那一条」当起手值（见 watermarkSeed 的注释），
    // 老单子没有这几个字段 → 全默认 = 关，升级上来不会突然冒水印。
    @State private var wmOn = false
    @State private var wmText = ""
    @State private var wmColorArgb = Watermark.defaultColorArgb
    @State private var wmPercent = Watermark.defaultPercent
    /// 混合模式（2026-12-07 加，群里 星辉Xinghui 提的：正常 / 正片叠底）
    @State private var wmBlend: WatermarkBlend = .normal
    /// 字号刻度 / 倾斜角（2026-12-14 加的高级选项）
    @State private var wmSize: Double = Watermark.defaultSize
    @State private var wmAngle: Double = Watermark.defaultAngle
    /// 高级选项是否展开（默认收起 —— 常用那几项在上面就够了）
    @State private var wmAdvancedOpen = false
    /// 水印内容超字数时弹的那句提示
    @State private var wmToast: String?

    /// 取色器的绑定：Color ↔ 存盘的 ARGB Int 来回转
    /// （存成 Int 是为了跟安卓那份备份完全一致 —— 那边也是同一个打包方式）
    private var wmColorBinding: Binding<Color> {
        Binding(
            get: { Watermark.color(wmColorArgb) },
            set: { wmColorArgb = Watermark.argb(from: $0) }
        )
    }

    private var isEditing: Bool { editing != nil }
    private var canSave: Bool { !artist.isEmpty && !title.isEmpty }

    // MARK: - 「可输入 + 可选择」的名字框（2026-12-08 加，逸风提的）
    //
    // 原话：「字段做成『可输入可选择』的组合框：点一下弹出最近用过的 5 个人；
    //        开始打字实时筛选；打了个列表里没有的名字，底部出现「+ 新建联系人」；
    //        选完可以顺手展开补充联系方式」。
    //
    // 规则（跟安卓那边完全一样，别只改一边）：
    //   · 只列**当前模式**下的名字 —— 买家模式列画师、画师模式列客户。
    //     两边本来就是两拨人，混在一起只会选错。
    //   · 去重不分大小写（"Sora" 和 "sora" 当同一个人），保留最近一次的写法。
    //   · 顺序按**最后一次出现**的时间，新的在前 —— 常约的那几个自然浮到前面。
    //   · 框里空着 → 只给最近 5 个；开始打字 → 实时筛全表（最多 8 条）。
    //   · 打的名字谁都没用过 → 底部出现「+ 新建联系人"xxx"」（点一下 = 就用这个新名字）。
    //   · 结束输入后收起列表（见 nameListVisible）。
    private var knownNames: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for c in items.sorted(by: { $0.date > $1.date }) where c.mode == mode {
            let n = c.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty else { continue }
            let key = n.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            out.append(n)
        }
        return out
    }

    private var typedName: String {
        artist.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 打字时：包含这段字的所有人（正好等于输入的那个不重复列）
    private var nameMatches: [String] {
        guard !typedName.isEmpty else { return knownNames }
        return knownNames.filter {
            $0.lowercased().contains(typedName.lowercased()) && $0.lowercased() != typedName.lowercased()
        }
    }

    /// 空框 → 最近 5 个；打字 → 最多 8 个匹配
    private var menuNames: [String] {
        Array(nameMatches.prefix(typedName.isEmpty ? 5 : 8))
    }

    /// 打的名字正好就是名单里那个人（那就别再说「没有这个人」）
    private var exactNameMatch: Bool {
        knownNames.contains { $0.lowercased() == typedName.lowercased() }
    }

    /// 打的名字列表里没有 → 底部给「+ 新建联系人」
    private var isNewName: Bool {
        !typedName.isEmpty && !exactNameMatch
    }

    /// 「没有这个人 / 还没用过」这句提示什么时候该出现：
    /// 列表空着，而且不是「已经打成名单里那个人」的情况（那会自相矛盾）
    private var showEmptyHint: Bool {
        menuNames.isEmpty && !exactNameMatch
    }

    /// 列表什么时候露出来：点了箭头（哪怕框里空着），或者正在打字
    private var nameListVisible: Bool {
        showNameList || !typedName.isEmpty
    }

    private var hasContact: Bool {
        Storage.contact(for: typedName) != nil
    }

    /// 把联系方式写回去（按**人**记，不是按单记）。
    /// 保存时会写一次，表单关掉时（哪怕点了取消）再兜一次 ——
    /// 联系方式是这人的资料，不该因为「这单没建成」就丢。
    ///
    /// ⚠️⚠️ 2026-12-31 修（逸风：「存了联系方式过一段时间会自动消失」）：
    ///    以前这里拿的是**进表单那一刻读的 `contactsMap` 快照**，改一个键再整份写回去 ——
    ///    快照一旧，就是拿旧的全表覆盖新的，之后存进来的联系人全没了。
    ///    现在只走 `Storage.setContact`（从盘上读最新的、只改这一个人），
    ///    写完再把缓存刷一下，界面上的 ✓ 和候选列表跟着对。
    private func commitContact() {
        let name = typedName
        guard !name.isEmpty else { return }
        Storage.setContact(contactText, for: name)
    }

    /// 名字换了人（2026-12-31 改）。
    ///
    /// 原来的写法是 `contactText = contactsMap[newName] ?? ""` —— **一刀切清空**。
    /// 于是「先填了联系方式、之后又动了一下名字框」（补个空格、删一个字再打回去、
    /// 点了候选里同名那一项）就会把刚填的那串当场清掉；保存时
    /// `v == contactsMap[name]` 两边都是空，`commitContact` 直接 return ——
    /// **联系方式压根没存进去**，下次打开看就是「不见了」。
    ///
    /// 现在的规矩：
    ///   · 先把手上的写回**上一个人**（但只在 oldName 是个「认得的人」时才写，
    ///     不然打字打一半的「阿」「阿蓝」会被当成一个人存进去）；
    ///   · 新名字**有**记录 → 换成他那份；
    ///   · 新名字没记录、而刚才显示的是别人的 → 清掉（那是别人的，不能留在新名字上）；
    ///   · 新名字没记录、刚才本来也没记录（= 用户正在给新名字填）→ **保留他刚打的字**。
    private func nameChanged(from oldName: String, to newName: String) {
        if isKnownPerson(oldName) { Storage.setContact(contactText, for: oldName) }
        if let c = Storage.contact(for: newName) {
            contactText = c
        } else if isKnownPerson(oldName), Storage.contact(for: oldName) != nil {
            contactText = ""
        }
    }

    /// 这个名字是不是「已经认识的人」：现有单子里出现过，或者联系方式里已经有他
    private func isKnownPerson(_ name: String) -> Bool {
        guard !name.isEmpty else { return false }
        return knownNames.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
            || Storage.contact(for: name) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                // 画师 / 客户名、内容：**中文拼音正常 ＋ 英文首字母自动大写**（2026-10-17 修）。
                // 这两个框单独换回 UIKit —— 原因见文件末尾 `SaneTextField` 上的那段说明。
                // 名字：**可输入 + 可选择**（2026-12-08 加，见上面 knownNames 的说明）。
                // 右边那颗箭头 = 「弹出最近用过的 5 个人」；直接打字 = 实时筛选。
                HStack(spacing: 8) {
                    // .frame(maxWidth:) 是必须的：SaneTextField 背后是 UITextField，
                    // 不给约束的话它按「内在宽度」缩成一小截，右边留一大片空白
                    SaneTextField(text: $artist, placeholder: mode.other)
                        .frame(maxWidth: .infinity)
                    Button {
                        withAnimation(.snappy(duration: 0.16)) { showNameList.toggle() }
                    } label: {
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 30, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if nameListVisible {
                    Section {
                        if showEmptyHint {
                            Text(knownNames.isEmpty
                                    ? String(localized: "还没有用过的人，直接输入名字就好")
                                    : String(localized: "没有这个人，直接输入就行"))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(menuNames, id: \.self) { n in
                            Button {
                                artist = n
                                contactText = Storage.contact(for: n) ?? ""
                                withAnimation(.snappy(duration: 0.16)) {
                                    showNameList = false
                                    contactOpen = true
                                }
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "person.crop.circle")
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(n).foregroundStyle(.primary)
                                        let c = Storage.contact(for: n) ?? ""
                                        if !c.isEmpty {
                                            Text(c)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                }
                            }
                        }
                        // 名单里没有这个名字 → 就用这个新名字（不用专门跑去建档）
                        if isNewName {
                            Button {
                                withAnimation(.snappy(duration: 0.16)) {
                                    showNameList = false
                                    contactOpen = true
                                }
                            } label: {
                                // 文案跟模式走（买家=画师 / 画师=客户），不许写死「联系人」
                                Label(String(format: String(localized: mode == .buyer
                                                                ? "+ 新建画师「%@」"
                                                                : "+ 新建客户「%@」"), typedName),
                                      systemImage: "person.badge.plus")
                            }
                        }
                    } header: {
                        Text("最近用过")
                    }
                }
                // 联系方式（2026-12-08 加）：名字定了才出现 —— 没名字不知道挂给谁。
                // 按**人**记（不是按单记）：换个名字就换成那个人的那一份。
                if !typedName.isEmpty {
                    DisclosureGroup(isExpanded: $contactOpen) {
                        TextField(String(localized: "联系方式（QQ / 微信 / 邮箱…）"),
                                  text: $contactText, axis: .vertical)
                            .lineLimit(1...3)
                    } label: {
                        Label((hasContact ? "✓ " : "+ ") + String(localized: "补充联系方式"),
                              systemImage: "person.text.rectangle")
                            .font(.subheadline)
                    }
                }
                // 分类（2026-12-03 补回来）：分类是**挂在对方名字上**的，
                // 所以名字还空着的时候不显示这一行 —— 没名字没处挂。
                if !artist.trimmingCharacters(in: .whitespaces).isEmpty {
                    CategoryPickerRow(name: artist.trimmingCharacters(in: .whitespaces), mode: mode)
                }
                SaneTextField(text: $title, placeholder: String(localized: "内容"))
                // ⚠️ 2026-10-15：这里原本是 .numberPad —— **数字键盘上没有小数点键**，
                //    所以「总价 ¥8.75」这种根本敲不进去（逸风报的 bug）。改 .decimalPad。
                TextField("总价", text: $totalText)
                    .keyboardType(.decimalPad)
                    .onChange(of: totalText) { _, v in
                        let c = cbSanitizeMoney(v)
                        if c != v { totalText = c }
                    }
                TextField(mode.paidWord, text: $depositText)
                    .keyboardType(.decimalPad)
                    .onChange(of: depositText) { _, v in
                        let c = cbSanitizeMoney(v)
                        if c != v { depositText = c }
                    }
                Picker("进度", selection: $status) {
                    ForEach(CommissionStatus.allCases) { s in
                        Text(mode.statusText(s)).tag(s)
                    }
                }
                // 使用权等级（2026-10-09 加，#6）。
                // 摆这儿、用**系统原生 Picker**（不是自画的胶囊）：iOS 上这一套
                // 点一下弹列表、选完收起，最省事也最像系统。
                // 为什么要做成字段：这是**能搜、能确认的硬信息** ——
                // 「这张图到底能不能商用」在圈里最容易吵，躺在备注里等于没有。
                Section {
                    Picker(String(localized: "使用权"), selection: $usage) {
                        ForEach(UsageRight.allCases) { u in
                            Text(u.label).tag(u)
                        }
                    }
                } footer: {
                    Text("圈里最容易吵的一条：写清楚了，两边都省事")
                }
                // 截止日期：不一定每单都有，所以先给个开关
                Toggle("有截止日期", isOn: $hasDeadline)
                if hasDeadline {
                    DatePicker(String(localized: "截止日期"), selection: $deadline, displayedComponents: .date)
                    // 交付时段（2026-10-16 加，逸风要的「早 / 中 / 晚交付时间段」）。
                    // 摆在「有截止日期」里面：**没截止日就不该问时段**（问了也没意义）。
                    // 用**系统原生 Picker**（跟上面的「使用权」一个写法）：点一下弹列表、选完收起，
                    // 比自画三个胶囊省事，也更像系统。
                    Picker(String(localized: "交付时段"), selection: $slot) {
                        ForEach(DeliverySlot.allCases) { s in
                            Text(s.label).tag(s)
                        }
                    }
                }
                // 备注：想写什么写什么，可以留空
                // axis: .vertical = 字多了会自动往下一行长（不然一直往右跑）
                TextField("备注", text: $note, axis: .vertical)
                    .lineLimit(1...4)

                // 常用语（2026-10-09 加，#7）：有存过才显示这一行。
                // 用**系统原生 Menu**（点一下弹列表）而不是自己搭 sheet ——
                // 就挑一句话的事，多弹一屏反而慢。插进去是**追加**，不覆盖已写的内容。
                if !phrases.isEmpty {
                    Menu {
                        ForEach(phrases, id: \.self) { p in
                            Button(p) {
                                note = PhraseBook.append(p, to: note)
                            }
                        }
                    } label: {
                        Label(String(localized: "插入常用语"), systemImage: "text.badge.plus")
                    }
                }

                // 参考图（2026-10-03 加，逸风要的「买家约稿的时候可以添加图片」）
                Section {
                    PhotoStripView(photos: $photos) { idx in
                        viewing = PhotoViewRequest(index: idx)
                    }
                } header: {
                    HStack(spacing: 6) {
                        Text("参考图")
                        if !photos.isEmpty {
                            Text(verbatim: "\(photos.count) / \(PhotoStore.maxCount)")
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("选图用的是系统自带的图片选择器，不用相册权限；图只存在这台手机里，导出备份时会一起打包进去。")
                }

                // 参考图水印（2026-10-07 加，方案 A：每条自己一套）。
                //
                // 样式照着上面的「有截止日期」来：**一个开关，开了才展开下面几行**。
                // 摆在「参考图」这一节下面，是因为水印是**跟图走**的 —— 加图那一下顺手决定。
                Section {
                    Toggle("给参考图加水印", isOn: $wmOn)
                    if wmOn {
                        // ⚠️ 空着就是空着 —— 这只是**提示语**（他要的「默认提示文字为请输入内容」），
                        //    不是预填内容。内容空着 = 不加印（下面那行小字会说）。
                        // 字数上限 20（2026-12-14 筱樾：「水印输入内容上限为20字，超出时给出 Toast 提示」）
                        TextField("请输入内容", text: $wmText)
                            .onChange(of: wmText) { _, newValue in
                                let limit = Watermark.maxTextCount
                                if newValue.count > limit {
                                    wmText = String(newValue.prefix(limit))
                                    wmToast = String(localized: "水印内容最多20字")
                                }
                            }
                        // 颜色：**iOS 有系统取色器**（安卓没有，那边是手画的，见 ColorPickerDialog.kt）
                        ColorPicker("水印颜色", selection: wmColorBinding, supportsOpacity: false)
                        // 常用颜色预设（2026-12-08 加）：系统取色器没有「预设」这回事，
                        // 所以在下面摆一排色块，点一下直接换（浅蓝 #CFE6FF 是默认那支）
                        HStack(spacing: 12) {
                            Text("常用颜色").font(.caption).foregroundStyle(.secondary)
                            ForEach(Watermark.presetColorArgb, id: \.self) { argb in
                                Button {
                                    wmColorArgb = argb
                                } label: {
                                    Circle()
                                        .fill(Watermark.color(argb))
                                        .frame(width: 24, height: 24)
                                        .overlay(
                                            Circle().strokeBorder(Color.secondary.opacity(0.35),
                                                                  lineWidth: 1)
                                        )
                                        .overlay {
                                            if (argb & 0xFFFFFF) == (wmColorArgb & 0xFFFFFF) {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundStyle(
                                                        Watermark.brightness(argb) > 0.6 ? .black : .white
                                                    )
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                        }
                        // 混合模式（2026-12-07 加）：正常 / 正片叠底。
                        // 两档都直接生效，下面那张小样当场能看出差别。
                        Picker("混合模式", selection: $wmBlend) {
                            ForEach(WatermarkBlend.allCases) { b in
                                Text(b.label).tag(b)
                            }
                        }
                        .pickerStyle(.segmented)
                        // 换模式时把不透明度拉回推荐区间（2026-12-08 加）：
                        // 正常 20–40、正片叠底 50–70 —— 不拉的话切过去会「看起来没印上」
                        .onChange(of: wmBlend) { _, newValue in
                            wmPercent = Watermark.snapToRecommended(wmPercent, blend: newValue)
                        }
                        // 说明 + 推荐区间（2026-12-08 定版）：
                        //  · 正片叠底是 `底 × 上层 / 255`，白色乘上去等于没画 → 颜色太浅要提醒换深色
                        //  · 两档各标一个推荐不透明度区间（筱樾：「标注推荐透明度区间」）
                        if wmBlend == .multiply && Watermark.needsDarkerColorForMultiply(wmColorArgb) {
                            Label(String(localized: "这个颜色太浅，正片叠底会看不见 —— 换个深色"),
                                  systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Label(wmBlend == .multiply
                                ? String(localized: "推荐不透明度 50–70%")
                                : String(localized: "推荐不透明度 20–40%"),
                              systemImage: "sparkles")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        // 判断那句话（2026-12-08 加，筱樾：「把判断那句话也写进 App」）：
                        // 告诉用户什么时候该用哪一档，而不是让他自己试
                        Text("正片叠底只把底压暗：浅色区域最清楚、深色区域会淡掉；想要整张图都看得清，用「正常」配浅色。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        // 不透明度：滑块 + 右边把数值写出来（他要「滑块或者数值」→ 两个都给：
                        // 拖着看效果，也能一眼读到具体百分之几）
                        HStack(spacing: 10) {
                            Text("不透明度")
                            Slider(value: $wmPercent,
                                   in: Watermark.minPercent...Watermark.maxPercent,
                                   step: 1)
                            Text(verbatim: "\(Int(wmPercent))%")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 44, alignment: .trailing)
                        }
                        // 小样：灰底 + 一层真水印（跟看图页、分享出去那张是**同一个函数**画的）
                        WatermarkPreviewCard(
                            text: wmText.trimmingCharacters(in: .whitespacesAndNewlines),
                            colorArgb: wmColorArgb,
                            percent: wmPercent,
                            blend: wmBlend,
                            size: wmSize,
                            angle: wmAngle
                        )
                        // 高级选项（2026-12-14 加，筱樾：「新增高级选项，里面是字号调节与倾斜角度控制」）
                        //
                        // 收在 DisclosureGroup 里：字号和角度是「调一次就定下来」的东西，
                        // 而颜色 / 浓淡是常改的 —— 全摊开会让这一节长得没边。
                        // ⚠️ 展开后小样在**上面**，拖滑块时眼睛不用来回跑。
                        DisclosureGroup(isExpanded: $wmAdvancedOpen) {
                            VStack(alignment: .leading, spacing: 10) {
                                // 字号 12…72，默认 24
                                HStack(spacing: 10) {
                                    Text("字号")
                                    Slider(value: $wmSize,
                                           in: Watermark.minSize...Watermark.maxSize,
                                           step: 1)
                                    Text(verbatim: "\(Int(wmSize))")
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .frame(width: 34, alignment: .trailing)
                                }
                                // 倾斜角 0…360，默认 45
                                HStack(spacing: 10) {
                                    Text("倾斜角度")
                                    Slider(value: $wmAngle,
                                           in: Watermark.minAngle...Watermark.maxAngle,
                                           step: 5)
                                    Text(verbatim: "\(Int(wmAngle))°")
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                // 快捷角度（筱樾：「最好能提供一个 0°、45°、90° 的快捷选择」）
                                HStack(spacing: 8) {
                                    Text("快捷").font(.caption).foregroundStyle(.secondary)
                                    ForEach(Watermark.quickAngles, id: \.self) { a in
                                        Button {
                                            wmAngle = a
                                        } label: {
                                            Text(verbatim: "\(Int(a))°")
                                                .font(.footnote)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    Capsule().fill(
                                                        Int(wmAngle) == Int(a)
                                                            ? cbAccent.opacity(0.22)
                                                            : Color.secondary.opacity(0.14)
                                                    )
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Spacer()
                                }
                                Text("字号按图片短边的比例算，所以预览和导出的图长得一样；角度 45° 是常见的斜排。")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.top, 4)
                        } label: {
                            Label(String(localized: "高级选项"), systemImage: "slider.horizontal.3")
                                .font(.subheadline)
                        }
                    }
                } header: {
                    Text("参考图水印")
                } footer: {
                    Text(
                        wmText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? "还没填内容，这张图不会加水印"
                            : "水印只加在「看大图」和「分享出去」的那张上，原图一直是干净的 —— 改内容、颜色、浓淡，所有图立刻跟着变。"
                    )
                }
            }
            .navigationTitle(
                mode == .buyer
                    ? (isEditing ? String(localized: "编辑约稿") : String(localized: "新增约稿"))
                    : (isEditing ? String(localized: "编辑接稿") : String(localized: "新增接稿"))
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
            // 是编辑的话，把原来的内容填进输入框
            .onAppear {
                // ⚠️ 2026-12-31：原来这里读一份 contactsMap 当快照、写的时候整份写回去 ——
                //    快照一旧就把别人新存的抹了（逸风报的「联系方式会消失」）。
                //    现在读写都走 Storage.contact / Storage.setContact，不留快照。
                // 新单子：水印起手值取「最近填过水印的那一条」（见 watermarkSeed 的注释）——
                // 水印虽然每条一套，但不必每建一单都重填一遍。
                if editing == nil, let s = watermarkSeed {
                    wmOn = s.wmOn
                    wmText = s.wmText
                    wmColorArgb = s.wmColorArgb
                    // ⚠️ 2026-12-09 修（筱樾：新建单子一打开水印，不透明度总是 80%）：
                    //    以前起手值是**原样照抄**上一条的。他早期那几条存的是 80%，
                    //    而现在的推荐区间是 正常 20–40 / 正片叠底 50–70 —— 于是每新建一单
                    //    都从 80% 起，只有手动切一次混合模式才会被 onChange 拉回推荐区间。
                    //    这里改成**先落进推荐区间再给**（区间按那一条自己的混合模式算）。
                    wmPercent = Watermark.snapToRecommended(s.wmPercent, blend: s.wmBlend)
                    wmBlend = s.wmBlend
                    wmSize = s.wmSize
                    wmAngle = s.wmAngle
                }
                guard let e = editing else { return }
                artist = e.artist
                contactText = Storage.contact(for: e.artist) ?? ""
                title = e.title
                // ⚠️ 原来是 "%.0f" —— 编辑一条 ¥8.75 的单子会回填成「9」，
                //    一按保存就把小数额**静默改坏**。改用统一口径（整数不带小数点）。
                totalText = e.total == 0 ? "" : cbMoneyNum(e.total)
                depositText = e.deposit == 0 ? "" : cbMoneyNum(e.deposit)
                status = e.status
                if let d = e.deadline {
                    hasDeadline = true
                    deadline = d
                }
                slot = e.slot
                note = e.note
                usage = e.usage
                photos = e.photos
                wmOn = e.wmOn
                wmText = e.wmText
                wmColorArgb = e.wmColorArgb
                wmPercent = e.wmPercent
                wmBlend = e.wmBlend
                wmSize = e.wmSize
                wmAngle = e.wmAngle
            }
            // 名字一变，联系方式跟着换成那个人的（没留过 = 空）
            .onChange(of: typedName) { oldName, newName in
                nameChanged(from: oldName, to: newName)
            }
            // 表单关掉时兜一次（点了取消也写）—— 联系方式是这人的资料，
            // 不该因为「这单没建成」就丢
            .onDisappear { commitContact() }
            // 点缩略图 → 弹 Sheet 看大图（左右翻，顶栏 ✕ / ✓ 都是系统原生按钮）
            // ⚠️ 2026-10-07：原来是 `.fullScreenCover`（整屏盖住），自搭按钮总往系统栏上撞 ——
            //    逸风改成「弹 Sheet，里面是大图，这样就可以用原生按钮了」。
            .sheet(item: $viewing) { req in
                PhotoViewerView(
                    photos: $photos,
                    startIndex: req.index,
                    // 这一单的水印（开关没开 / 内容空着 → nil，看图页就什么都不盖）
                    watermark: Watermark.active(enabled: wmOn, text: wmText)
                        ? WatermarkStyle(
                            text: wmText.trimmingCharacters(in: .whitespacesAndNewlines),
                            colorArgb: wmColorArgb,
                            percent: min(max(wmPercent, Watermark.minPercent), Watermark.maxPercent),
                            blend: wmBlend,
                            size: wmSize,
                            angle: wmAngle
                          )
                        : nil
                )
            }
            // 水印内容超 20 字时的那一句提示（2026-12-14 加，筱樾要的 Toast）
            .overlay(alignment: .bottom) {
                if let t = wmToast {
                    Text(t)
                        .font(.footnote)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Color.black.opacity(0.82)))
                        .padding(.bottom, 28)
                        .transition(.opacity)
                }
            }
            .task(id: wmToast) {
                guard wmToast != nil else { return }
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                withAnimation(.easeOut(duration: 0.2)) { wmToast = nil }
            }
        }
    }

    private func save() {
        let t = Double(totalText) ?? 0
        let d = Double(depositText) ?? 0
        let dl: Date? = hasDeadline ? deadline : nil

        // 已交付自动归档（2026-12-08 加）：**只在刚变成已交付**那一刻归档 ——
        // 改别的字段不会把人手动放回列表的单子又收起来
        let autoArchiveNow = AutoArchive.shouldArchive(from: editing?.status, to: status)

        if let e = editing, let i = items.firstIndex(where: { $0.id == e.id }) {
            // 改原来那条
            items[i].artist = artist
            items[i].title = title
            items[i].total = t
            items[i].deposit = d
            items[i].status = status
            items[i].deadline = dl
            // 交付时段（2026-10-16 加）：没截止日 → 强制 .none（不留下「没日期只有时段」的怪状态）
            items[i].slot = hasDeadline ? slot : .none
            items[i].note = note
            items[i].photos = photos
            // 参考图水印（2026-10-07）：这一单自己带一套
            items[i].wmOn = wmOn
            items[i].wmText = wmText.trimmingCharacters(in: .whitespacesAndNewlines)
            items[i].wmColorArgb = wmColorArgb
            items[i].wmPercent = wmPercent
            items[i].wmBlend = wmBlend
            items[i].wmSize = wmSize
            items[i].wmAngle = wmAngle
            // 使用权等级（2026-10-09 加，#6）
            items[i].usage = usage
            if autoArchiveNow { items[i].archived = true }
        } else {
            // 加一条新的 —— 归当前模式；编辑老条目时保持它原来的归属
            items.append(Commission(artist: artist, title: title, total: t,
                                    deposit: d, status: status, date: .now,
                                    // 新建时就直接标成「已交付」→ 一样按开关归档
                                    archived: AutoArchive.shouldArchive(from: nil, to: status),
                                    deadline: dl, slot: hasDeadline ? slot : .none,
                                    note: note, mode: mode,
                                    photos: photos,
                                    wmOn: wmOn,
                                    wmText: wmText.trimmingCharacters(in: .whitespacesAndNewlines),
                                    wmColorArgb: wmColorArgb,
                                    wmPercent: wmPercent,
                                    wmSize: wmSize,
                                    wmAngle: wmAngle,
                                    usage: usage))
        }
        // 联系方式按人记（跟这条单走不走没关系）
        commitContact()
        dismiss()
    }
}
