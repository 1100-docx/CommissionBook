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

    var body: some View {
        NavigationStack {
            Form {
                // 画师 / 客户名、内容：**中文拼音正常 ＋ 英文首字母自动大写**（2026-10-17 修）。
                // 这两个框单独换回 UIKit —— 原因见文件末尾 `SaneTextField` 上的那段说明。
                SaneTextField(text: $artist, placeholder: mode.other)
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
                        TextField("请输入内容", text: $wmText)
                        // 颜色：**iOS 有系统取色器**（安卓没有，那边是手画的，见 ColorPickerDialog.kt）
                        ColorPicker("水印颜色", selection: wmColorBinding, supportsOpacity: false)
                        // 混合模式（2026-12-07 加）：正常 / 正片叠底。
                        // 两档都直接生效，下面那张小样当场能看出差别。
                        Picker("混合模式", selection: $wmBlend) {
                            ForEach(WatermarkBlend.allCases) { b in
                                Text(b.label).tag(b)
                            }
                        }
                        .pickerStyle(.segmented)
                        // 白字 + 正片叠底 = 看不见（白色乘任何颜色都不变）。
                        // 渲图核对过：那张对照图里第二格直接消失了，所以这里当场提醒。
                        if wmBlend == .multiply && Watermark.needsDarkerColorForMultiply(wmColorArgb) {
                            Label(String(localized: "这个颜色太浅，正片叠底会看不见 —— 换个深色"),
                                  systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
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
                            blend: wmBlend
                        )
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
                // 新单子：水印起手值取「最近填过水印的那一条」（见 watermarkSeed 的注释）——
                // 水印虽然每条一套，但不必每建一单都重填一遍。
                if editing == nil, let s = watermarkSeed {
                    wmOn = s.wmOn
                    wmText = s.wmText
                    wmColorArgb = s.wmColorArgb
                    wmPercent = s.wmPercent
                    wmBlend = s.wmBlend
                }
                guard let e = editing else { return }
                artist = e.artist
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
            }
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
                            percent: min(max(wmPercent, Watermark.minPercent), Watermark.maxPercent)
                          )
                        : nil
                )
            }
        }
    }

    private func save() {
        let t = Double(totalText) ?? 0
        let d = Double(depositText) ?? 0
        let dl: Date? = hasDeadline ? deadline : nil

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
            // 使用权等级（2026-10-09 加，#6）
            items[i].usage = usage
        } else {
            // 加一条新的 —— 归当前模式；编辑老条目时保持它原来的归属
            items.append(Commission(artist: artist, title: title, total: t,
                                    deposit: d, status: status, date: .now,
                                    deadline: dl, slot: hasDeadline ? slot : .none,
                                    note: note, mode: mode,
                                    photos: photos,
                                    wmOn: wmOn,
                                    wmText: wmText.trimmingCharacters(in: .whitespacesAndNewlines),
                                    wmColorArgb: wmColorArgb,
                                    wmPercent: wmPercent,
                                    usage: usage))
        }
        dismiss()
    }
}
