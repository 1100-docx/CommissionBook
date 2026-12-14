//
//  Ledger.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 列表页

// 列表上方的三个筛选：进行中 / 已归档 / 全部
enum ListFilter: String, CaseIterable, Identifiable {
    case active   = "进行中"
    case archived = "已归档"
    case all      = "全部"
    var id: String { rawValue }

    /// 显示用（跟着语言走）。
    ///
    /// ⚠️ **别拿 `rawValue` 去显示** —— 那是「存下来的那个中文」。
    ///    2026-10-03 之前界面就是直接 `Text(f.rawValue)` 的，所以切了语言，
    ///    筛选那排胶囊还是中文（逸风真机反馈「有一部分没跟随语言切换」就是这类）。
    var label: String {
        switch self {
        case .active:   return String(localized: "进行中")
        case .archived: return String(localized: "已归档")
        case .all:      return String(localized: "全部")
        }
    }
}

// 排序：列表按什么顺序摆
enum SortOrder: String, CaseIterable, Identifiable {
    case dateNew   = "最近下单"
    case dateOld   = "最早下单"
    case moneyHigh = "金额从高到低"
    case deadline  = "截止日最近"

    var id: String { rawValue }

    /// 显示用，理由同上
    var label: String {
        switch self {
        case .dateNew:   return String(localized: "最近下单")
        case .dateOld:   return String(localized: "最早下单")
        case .moneyHigh: return String(localized: "金额从高到低")
        case .deadline:  return String(localized: "截止日最近")
        }
    }

    /// 把一串约稿按这个顺序排好
    func apply(_ list: [Commission]) -> [Commission] {
        switch self {
        case .dateNew:
            return list.sorted { $0.date > $1.date }
        case .dateOld:
            return list.sorted { $0.date < $1.date }
        case .moneyHigh:
            return list.sorted { $0.total > $1.total }
        case .deadline:
            // 没填截止日期的排到最后 —— 给个很远的未来当替身，
            // 这样它永远排在有截止日期的后面
            return list.sorted {
                ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture)
            }
        }
    }
}

/// 顶上那条「刚刚做了什么」的提示（2026-10-02 加）
/// 以前就是一个 String，飘在最上面**永远不清**；现在带自己的图标和颜色。
struct NoteToast: Equatable {
    var text: String
    var icon: String
    /// ⚠️ 2026-12-14：改成可选 —— 不传就是「当前主题主色」。
    ///    原来这里写死 `Color.accentColor`（跟着主题变不了），可它是**默认参数**，
    ///    默认值在函数签名那儿求值，那里读不到 Environment（读出来的是一条警告 + 冰蓝）。
    ///    所以改成「传 null，到 View 里再解析」（见 ActionPopup）。
    var tint: Color? = nil
}

/// 动作完了的**居中弹窗**（2026-10-02 加）
///
/// 学的是「已交付」那个小庆祝的样子：压一层淡黑底 + 中间一张卡，点哪儿都能提前收掉。
/// 但不撒碎光、图标也小一号 —— 归档 / 删除是天天要做的日常动作，闹太大反而吵。
private struct ActionPopup: View {
    let note: NoteToast
    @Environment(\.cbAccent) private var cbAccent

    var body: some View {
        ZStack {
            // 淡黑底：压一点点就够了，还能让底下「点哪儿都收掉」接得住手指
            Color.black.opacity(0.12)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                Image(systemName: note.icon)
                    .font(.system(size: 42))
                    .foregroundStyle(note.tint ?? cbAccent)
                Text(note.text)
                    .font(.system(size: 16, weight: .semibold))
            }
            .padding(.horizontal, 30)
            .padding(.vertical, 26)
            .background(Color(.systemBackground),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.20), radius: 22, y: 10)
        }
        .contentShape(Rectangle())
    }
}

struct CommissionListView: View {
    @Environment(\.cbAccent) private var cbAccent
    // 数据不再自己拿着，从「爸爸」RootTabView 传进来（@Binding）
    // 这样两个标签页看到的是同一份数据
    @Binding var items: [Commission]
    /// 当前使用模式（买家 / 画师）—— 界面上的用词和「只显示哪一摞」都看它
    let mode: AppMode
    @State private var showingAdd = false
    @State private var editingItem: Commission?      // 有值 = 正在编辑哪一条
    @State private var filter: ListFilter = .active
    @State private var search = ""                   // 搜索框里打的字
    @State private var sort: SortOrder = .dateNew    // 按什么顺序摆
    // 2026-09-30 第三批：② 交付那一下的小庆祝 / ⑤ 复制话术后的提示
    @State private var celebrate = false
    /// 顶上那条「刚刚做了什么」的小提示（2026-10-02 从 String 升级成带图标的小结构）
    @State private var toast: NoteToast?
    /// ⑤ 话术面板：有值 = 正在给这一条挑话术（2026-10-01 加，让它好找）
    @State private var nudgeItem: Commission?
    /// ② 分享面板：有值 = 正在看这一条的分享图（2026-10-01 加）
    @State private var shareItem: Commission?
    /// ④ 多选模式（2026-10-01 加）：进多选后点行 = 打勾，不弹编辑表单
    @State private var selecting = false
    @State private var picked = Set<UUID>()
    /// ④ 删除前先问一句 —— 删了不可逆，值得多一步（2026-10-03 扩到全部删除入口）
    ///
    /// ⚠️ 为什么合成一个 enum、而不是挂三个 `.alert`：
    ///    SwiftUI 在**同一个 view 上挂多个 `.alert`** 时只有最后那个稳 ——
    ///    其余的会在部分系统版本上静默不弹（这个坑在别处踩过）。
    ///    合成一个「现在要删什么」就没有这个问题。
    /// ⚠️ 归档 / 放回**不弹**（逸风 2026-10-03 定：可逆的东西别多拦一步）——
    ///    那两处保留事后的小提示当回话，不然滑完一点动静都没有。
    @State private var deleteAsk: DeleteAsk?

    /// 「要删了、得先问一句」的三种情况
    private enum DeleteAsk: Identifiable {
        case many(Int)          // 多选批量
        case one(Commission)    // 单条（右滑）
        case samples(Int)       // 首启那两条示例

        var id: String {
            switch self {
            case .many(let n):    return "many-\(n)"
            case .one(let c):     return "one-\(c.id)"
            case .samples(let n): return "samples-\(n)"
            }
        }

        /// 弹窗标题（都跟着语言走；「删掉这 %lld 条？」这条词条本来就存在）
        var title: String {
            switch self {
            case .many(let n):    return String(localized: "删掉这 \(n) 条？")
            case .one:            return String(localized: "删掉这 \(1) 条？")
            case .samples(let n): return String(localized: "清掉这 \(n) 条示例？")
            }
        }
    }

    // 筛 → 搜 → 排，三步走完才是最终要显示的那串
    private var filtered: [Commission] {
        // ⚠️ 先只看**当前模式**那一摞：买家约的稿、画师接的单，各记各的
        let mine = items.filter { $0.mode == mode }
        let base: [Commission]
        switch filter {
        case .active:   base = mine.filter { !$0.archived }
        case .archived: base = mine.filter { $0.archived }
        case .all:      base = mine
        }

        // 搜索：画师名、内容、备注都能搜
        // localizedCaseInsensitiveContains = 不分大小写、也不挑语言
        let q = search.trimmingCharacters(in: .whitespaces)
        let matched = q.isEmpty ? base : base.filter {
            $0.artist.localizedCaseInsensitiveContains(q)
                || $0.title.localizedCaseInsensitiveContains(q)
                || $0.note.localizedCaseInsensitiveContains(q)
        }

        return sort.apply(matched)
    }

    /// 首次打开时那两条**示例** —— 还在的话，列表顶上浮一条「点这里清掉」
    /// （2026-10-01 加）。认的是 id，不是名字：用户把示例改名也不影响。
    private var demoItems: [Commission] {
        let ids = Set(DemoStore.ids)
        return items.filter { ids.contains($0.id) }
    }

    // 合计只算「进行中」的（归档的不再占用视线）
    private var activeItems: [Commission] { items.filter { $0.mode == mode && !$0.archived } }
    private var total: Double { activeItems.reduce(0) { $0 + $1.total } }
    private var paid:  Double { activeItems.reduce(0) { $0 + $1.deposit } }

    /// 排期那行右边那句：「还剩 3 天 / 今天到期 / 超期 2 天」
    private func queueText(_ d: Int?) -> String {
        guard let d else { return "" }
        if d < 0 { return String(localized: "超期 \(-d) 天") }
        if d == 0 { return String(localized: "今天到期") }
        return String(localized: "还剩 \(d) 天")
    }

    // 正在搜索吗（有输入就算）—— 拿来把上面「合计」和「筛选」虚化掉。
    // 搜索的时候那两块跟你要找的东西没关系，留在上面就是一层字压一层字
    private var searching: Bool {
        !search.trimmingCharacters(in: .whitespaces).isEmpty
    }

    // 在搜索、而且一条都没搜着。
    // 这两种情况做法不一样：
    //   有结果 → 只把「合计」「筛选」虚化，搜索结果留清楚
    //   没结果 → 整页虚化，然后把「没搜到」那层清楚的字浮上来
    private var searchEmpty: Bool { searching && filtered.isEmpty }

    var body: some View {
        NavigationStack {
            List {
                // 搜索时：这两块**整块收走**（不是糊、不是淡、不留位置）。
                //
                // 走过三段弯路，记一笔：
                //   ① 盖上毛玻璃 → 玻璃盖不住导航栏那条，平地上多出一条横向分界线
                //   ② 只糊不撤  → 逸风：「还是会挡住」——糊了照样占半屏，把结果挤下去
                //   ③ 直接收走  → 干净。搜索就只留「搜索框 + 结果」这一件事
                if !searching {
                    // ① 首次打开那两条示例：顶上浮一条「点这里清掉」（2026-10-01 加）。
                    //    不想要就一键删干净，不用自己一条条右滑。
                    if !demoItems.isEmpty {
                        Section {
                            Button {
                                // 2026-10-03：清示例也是**删数据**，一样先问一句
                                deleteAsk = .samples(demoItems.count)
                            } label: {
                                Label("这 \(demoItems.count) 条是示例 · 点这里清掉",
                                      systemImage: "sparkles")
                                    .font(.subheadline)
                            }
                        }
                    }

                    Section("进行中合计") {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.totalWord).font(.caption).foregroundStyle(.secondary)
                                // ④ 会滚的数字（2026-09-30 第三批）
                                RollingMoney(value: total, fontSize: 20, color: .primary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(mode.paidWord).font(.caption).foregroundStyle(.secondary)
                                Text(cbMoney(paid))
                                    .font(.title3.bold())
                                    .foregroundStyle(.orange)
                            }
                        }
                    }

                    Section {
                        Picker("显示", selection: $filter) {
                            ForEach(ListFilter.allCases) { f in
                                Text(f.label).tag(f)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    // ② 排期（2026-09-30 第二刀）：手上还有几单、谁先交。
                    //    只看填了截止日的，按日期从近到远，最多列 3 条 ——
                    //    「记不全、排期乱」是接稿的人最头疼的两件事之一。
                    let queue = activeItems
                        .filter { $0.deadline != nil }
                        .sorted { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }
                    // ⑦ 挤堆提示（2026-09-30 第三批）：7 天内（含今天）要到的有几单 —— 不新增字段
                    let crowd = queue.filter { c in
                        guard let d = c.daysLeft() else { return false }
                        return d >= 0 && d <= 7
                    }.count
                    if !queue.isEmpty {
                        Section {
                            ForEach(Array(queue.prefix(3).enumerated()), id: \.element.id) { i, c in
                                HStack(spacing: 8) {
                                    Text("\(i + 1)")
                                        .font(.caption.bold())
                                        .foregroundStyle(.tint)
                                        .frame(width: 14, alignment: .leading)
                                    Text(c.artist.isEmpty ? mode.otherBlank : c.artist)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Text(c.title)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Spacer()
                                    let d = c.daysLeft()
                                    Text(queueText(d))
                                        .font(.caption.bold())
                                        .foregroundStyle((d ?? 0) < 0 ? Color.red : cbAccent)
                                }
                            }

                            // ⑦ 7 天内 ≥3 单 → 说一句
                            if crowd >= 3 {
                                CrowdNote(count: crowd)
                            }
                        } header: {
                            Text("\(mode.scheduleTitle) · \(mode.handWord) \(queue.count) 单")
                        }
                    }
                }

                Section(mode.listTitle) {
                    // 空状态分两种，但都放在列表「里面」的同一个位置：
                    //   没搜 → 「还没有约稿 / 还没有接稿」
                    //   搜了没搜着 → 「没搜到「xx」」
                    // 别用 .overlay 盖在整页上 —— 盖上去它就跑到整页正中间，
                    // 正好压住上面的「进行中 / 已归档 / 全部」，
                    // 还会把这行小标题挤成孤零零四个字
                    if filtered.isEmpty {
                        ContentUnavailableView(
                            searching ? String(localized: "没搜到「\(search.trimmingCharacters(in: .whitespaces))」")
                                      : (filter == .archived ? mode.archivedEmptyWord : mode.emptyWord),
                            systemImage: searching ? "magnifyingglass" : "paintbrush",
                            description: Text(searching ? String(localized: "换个词试试") : String(localized: "点右上角的 + 加一条"))
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    } else {
                        ForEach(filtered) { item in
                            // ④ 多选时就换成「带勾的行」：点一下 = 打勾，不弹编辑表单
                            if selecting {
                                pickRow(item)
                            } else {
                                row(item)
                            }
                        }
                    }
                }
            }
            // 收起来 / 放回去要滑过去，不要「啪」一下（硬切不好看）
            .animation(.easeInOut(duration: 0.22), value: searching)

            // ⚠️ 这里曾经盖过一层 .ultraThinMaterial 毛玻璃（想「整页虚化」）。
            //    结果：毛玻璃只盖得住 List 那块，盖不住导航栏那条 ——
            //    大标题底下出现一条清清楚楚的横向分界线（242 灰 / 238 灰），
            //    平地上一条边比什么都显眼。逸风 9/17：「去掉模糊吧」。
            //    现做法：不盖任何东西，「没搜到」直接放进列表里（见上面 Section）。
            //
            //    也记一笔：更早试过 .blur 糊整个 List，更糟 ——
            //    List 的行底色不归 .blur 管，糊出来是「几块模糊斑浮在干净底色上」。

            .animation(.easeInOut(duration: 0.25), value: searchEmpty)
            // 切排序 / 切「进行中↔已归档」：别硬切（他的老规矩「刷的一下不太美观」）——
            // 让列表自己过渡过去。2026-10-14 加，双端同批。
            .animation(.snappy(duration: 0.28), value: sort)
            .animation(.snappy(duration: 0.28), value: filter)
            .animation(.snappy(duration: 0.28), value: mode)
            .navigationTitle("约稿账本")
            // 搜索框：上划的时候跟着一起划走（.automatic）—— 逸风 9/17 定的。
            // 代价说清楚：顶上没滚过的时候它是**藏着**的，得往下拉一下才露出来。
            // 想让它一直钉在顶上就用 .always（但那样它就不跟着划走了）。
            .searchable(text: $search,
                        placement: .navigationBarDrawer(displayMode: .automatic),
                        prompt: mode.searchHint)
            // 搜索框里那条蓝色下划线 = 系统的拼写检查在「纠错」。
            // 但搜的常是画师 ID、生僻词，被系统改掉反而搜不到 —— 关掉。
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .toolbar {
                // 排序：点这个箭头弹出四种排法
                ToolbarItemGroup(placement: .topBarLeading) {
                    if selecting {
                        // ④ 多选中：左边那颗变成「取消」
                        Button("取消") { endPicking() }
                    } else {
                        Menu {
                            Picker("排序", selection: $sort) {
                                ForEach(SortOrder.allCases) { s in
                                    Text(s.label).tag(s)
                                }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down")
                        }
                        // ④ 多选入口（2026-10-01 加）
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { selecting = true }
                        } label: {
                            Image(systemName: "checklist")
                        }
                    }
                }
                // 注意：一旦用了 ToolbarItem，同一块 toolbar 里其他东西也得包成
                // ToolbarItem —— 裸 Button 混进来会报
                // 「requires that 'Button<Image>' conform to 'ToolbarContent'」
                ToolbarItem(placement: .topBarTrailing) {
                    if selecting {
                        Button(picked.count == filtered.count && !filtered.isEmpty
                               ? String(localized: "取消全选") : String(localized: "全选")) {
                            toggleAll()
                        }
                    } else {
                        Button {
                            showingAdd = true
                        } label: {
                            Image(systemName: "plus")
                        }
                    }
                }
            }
            // 新增
            .sheet(isPresented: $showingAdd) {
                CommissionFormView(
                    items: $items,
                    mode: mode,
                    // 新单子的水印起手值 = **最近一条填过水印的单子**（同模式里找）
                    // 水印是每条一套，但不必每建一单都重填一遍「筱晞 + 颜色」。
                    watermarkSeed: items.last { !$0.wmText.isEmpty && $0.mode == mode }
                )
            }
            // 编辑（点列表某一条就进来）
            .sheet(item: $editingItem) { item in
                CommissionFormView(items: $items, editing: item, mode: mode)
            }
            // ⑤ 话术面板。以前只有「长按卡片」这一条路，逸风 10/1 问「催交稿话术在哪里」
            //    —— 太藏了。现在右滑卡片也能叫出来（下面 swipeActions 里那个橙色按钮），
            //    长按菜单照旧留着，两条路都通。
            .sheet(item: $nudgeItem) { item in
                NudgeSheetView(item: item, mode: mode)
            }
            // ② 分享这一单（2026-10-01 加）：右滑那颗紫色按钮进来
            .sheet(item: $shareItem) { item in
                SharePreviewView(item: item, mode: mode)
            }
            // ② 交付那一下的小庆祝（2026-09-30 第三批）
            //
            // ⚠️ 2026-12-06 改成照安卓来（逸风：「iOS 版已交付动画也按照 Android 版的来吧」）：
            //    计时**归 `CelebrateOverlay` 自己**了 —— 安卓那边就是 950ms 动画 + 110ms
            //    停留后自己 `onDone()`，不是外面拿定时器掐。原来这里有个两秒的
            //    `.task(id: celebrate)`，跟视图里的 1.06 秒会打架（谁先到谁收，
            //    结果碎光还在飘就被外面掐断），所以整段删掉了。
            //    进出也不再套 `.transition` / 渐隐 —— 安卓是硬出现，
            //    柔和的部分全在视图内部（缩放 + 底层淡黑 + 碎光）。
            .overlay {
                if celebrate {
                    CelebrateOverlay(label: String(localized: "已交付")) { celebrate = false }
                }
            }
            // ⑤ 做完动作的**居中弹窗**
            //
            // 2026-10-02 改了两轮：
            //   ① 原来那句提示**根本没有「清掉」的代码** —— 只在下次改数据时被新内容覆盖，
            //      所以做完一次归档它就永远钉在屏幕上（逸风：「已归档一条这个提示可以优化一下，
            //      并且他一直赖着不走了」）。位置又正好压在「进行中合计」那行，像合计卡的角落标签。
            //   ② 逸风：「已归档一条可以用弹窗展示」→ 从「顶上飘一条小胶囊」改成
            //      **屏幕中间弹一下**，跟「已交付」那个小庆祝同一套语言，
            //      只是不撒碎光、小一号（日常动作别闹太大）。
            //   ③ 两秒都不到就走：1.4 秒自己收掉；点哪儿也能提前收掉。
            .overlay {
                if let note = toast {
                    ActionPopup(note: note)
                        .transition(.scale(scale: 0.88).combined(with: .opacity))
                        .onTapGesture { toast = nil }    // 想赶紧看底下？点一下就走
                }
            }
            // 弹完自己走：1.4 秒；中途又来一条新的，旧任务自动作废、重新计时
            // （Haptics 放在这里而不是 onAppear：onAppear 在过渡里会被叫好几次）
            .task(id: toast) {
                guard toast != nil else { return }
                Haptics.fire()
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.22)) { toast = nil }
            }
            .animation(.easeInOut(duration: 0.2), value: toast)
            // ④ 多选时底下浮出操作栏（2026-10-01 加）
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    batchBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.22), value: selecting)
            // ④ **所有删除**动手之前问一句 —— 删了不可逆（2026-10-03 统一）
            //
            // 2026-10-02 改了三轮，最后定在这儿：
            //   ① 最早：`.confirmationDialog` —— 从屏幕**底部**升起来的 action sheet，
            //      逸风不满意：「我想要的删除确认是中间弹窗」。
            //   ② 中间：自绘的 `ConfirmPopup` 居中卡片 —— 居中是对的，但样式是我自己捏的。
            //   ③ 接着：逸风发了张截图（系统那种居中弹窗），一句「用这样的原生弹窗」
            //      → 换回系统的 `.alert`：居中、圆角、半透明、两颗按钮并排、红字在右。
            //      **原生弹窗自带无障碍、动态字体、震动反馈和焦点管理**，这些自己捏要写一堆。
            //   ④ **2026-10-03**：逸风「每个删除操作都要弹这个弹窗确认一遍」→
            //      从「只有批量删除会问」扩到**全部三个入口**：批量 / 单条右滑 / 清示例。
            // ⚠️ `.alert` 的 `isPresented` 由系统复位，不用自己关（自绘那版才要）。
            .alert(deleteAsk?.title ?? "",
                   isPresented: Binding(get: { deleteAsk != nil },
                                        set: { if !$0 { deleteAsk = nil } }),
                   presenting: deleteAsk) { ask in
                Button("取消", role: .cancel) {}
                Button("删掉", role: .destructive) { performDelete(ask) }
            } message: { _ in
                Text("删了就找不回来了")
            }
        }
    }

    // MARK: - ④ 多选（2026-10-01 加）
    //
    // 单子攒多了，一条条右滑去归档 / 删除太烦。
    // 路径：右上角「清单」图标进多选 → 点行打勾 → 底下浮出操作栏。
    // 多选时**不做滑动手势**（那套按钮会跟打勾打架），也不弹编辑表单。

    /// 多选模式下的一行：左边一颗勾，点整行 = 选中 / 取消
    private func pickRow(_ item: Commission) -> some View {
        let on = picked.contains(item.id)
        return HStack(spacing: 12) {
            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(on ? cbAccent : Color.secondary)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.artist.isEmpty ? mode.otherBlank : item.artist)
                    .font(.headline)
                Text(item.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(cbMoney(item.total))
                .font(.subheadline.bold())
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            if on { picked.remove(item.id) } else { picked.insert(item.id) }
        }
    }

    /// 多选时底部那条操作栏
    ///
    /// 2026-10-02 改了五轮，最后定这版：
    ///   ① 两颗 15pt 小字标签 → 逸风「太小了，参考一下相册」；
    ///   ② 自绘「24pt 图标 + 小字」+ 垫一条 `.bar` 材质的底 → 「用系统原生的吧，不要黑色背景」；
    ///   ③ 系统 `.bordered`（宽宽一条灰底）→ 「我想要的是系统原生的**透明**的那种」；
    ///   ④ 默认样式（纯透明字按钮）→ 「我想要的是**类似添加按钮的那种**」；
    ///   ⑤ **现在**：照顶栏那颗「+」来 —— **圆形图标按钮**，一个圆底 + 中间一颗图标。
    ///      见下面 `circleAction`：iOS 26 起直接用系统 `.glass`（跟顶栏那颗同一套材质），
    ///      老系统退回 `.bordered` + 圆裁剪。中间的「已选 N 条」保留。
    /// ⚠️ 整条零底色。
    private var batchBar: some View {
        HStack(spacing: 12) {
            circleAction(filter == .archived ? String(localized: "放回去") : String(localized: "归档"),
                         icon: filter == .archived ? "arrow.uturn.backward" : "archivebox",
                         tint: cbAccent) { batchArchive() }

            Spacer(minLength: 8)

            Text("已选 \(picked.count) 条")
                .font(.subheadline)
                .foregroundStyle(picked.isEmpty ? Color.secondary : Color.primary)
                .fixedSize()          // 数字变了也别把两边按钮挤来挤去

            Spacer(minLength: 8)

            circleAction(String(localized: "删除"), icon: "trash", tint: .red) {
                deleteAsk = .many(picked.count)      // 2026-10-03：统一走那个确认弹窗
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        // 零底色 —— 圆底由按钮自己带
    }

    /// 操作栏里那颗**圆形图标按钮**（2026-10-02 加）
    /// 逸风：「我想要的是类似添加按钮的那种」= 顶栏那颗「+」的长相：圆底 + 一颗图标。
    /// iOS 26 起用系统的 `.glass`（跟工具栏里那颗是同一套材质，暗色下就是个灰圆）；
    /// 更老的系统退回系统 `.bordered` + 圆裁剪。
    @ViewBuilder
    private func circleAction(_ label: String, icon: String, tint: Color,
                              action: @escaping () -> Void) -> some View {
        let off = picked.isEmpty
        let content = Image(systemName: icon)
            .font(.system(size: 17, weight: .semibold))
            .frame(width: 30, height: 30)

        if #available(iOS 26.0, *) {
            Button(action: action) { content }
                .buttonStyle(.glass)
                .tint(tint)
                .disabled(off)
                .accessibilityLabel(label)
        } else {
            Button(action: action) { content }
                .buttonStyle(.bordered)
                .clipShape(Circle())
                .tint(tint)
                .disabled(off)
                .accessibilityLabel(label)
        }
    }

    /// 关掉「删掉这 N 条？」那个确认弹窗的旧代码已删（3.5.6 换回系统 `.alert`，系统自己复位）

    /// 弹一条小提示（2026-10-02 加）。自动消失，但**不是**在这里等 ——
    /// 清的理由只有一条：`.task(id: toast)` 那 1.4 秒到了。
    private func showToast(_ text: String, icon: String = "checkmark.circle.fill",
                           tint: Color? = nil) {
        toast = NoteToast(text: text, icon: icon, tint: tint)
    }

    private func endPicking() {
        withAnimation(.easeInOut(duration: 0.2)) {
            selecting = false
            picked.removeAll()
        }
    }

    private func toggleAll() {
        if picked.count == filtered.count { picked.removeAll() }
        else { picked = Set(filtered.map(\.id)) }
    }

    /// 选中的一起归档（在「已归档」页里 = 一起放回去）
    private func batchArchive() {
        let on = (filter != .archived)
        for i in items.indices where picked.contains(items[i].id) {
            items[i].archived = on
        }
        // 2026-10-03：事后那条「已归档 N 条 / 已放回 N 条」的小提示**撤了** ——
        // 逸风：「把所有已归档的提示去掉吧」。
        // 卡片当场从列表里收走 / 回来，眼睛看得见；删除那边也只留系统确认框当回话。
        endPicking()
    }

    /// 弹窗里点了「删掉」之后**真正干活**的地方（2026-10-03 加）
    ///
    /// 三个删除入口共用一个弹窗，所以动作也在这儿分派 —— 界面那边只管
    /// 「问不问」，怎么删是这一处的事。
    private func performDelete(_ ask: DeleteAsk) {
        switch ask {
        case .many:          batchDelete()
        case .one(let item): items.removeAll { $0.id == item.id }
        case .samples:       clearDemo()
        }
        // 删完顺手清掉没人引用的参考图（2026-10-03 加）——
        // 只删记录不清图的话，图片会永远堆在 App 目录里，用户看不见但空间实实在在少了。
        PhotoStore.prune(keeping: Set(items.flatMap { $0.photos.map(\.name) }))
    }

    /// ④ 多选一起删（**弹窗确认之后**才走到这里）
    private func batchDelete() {
        items.removeAll { picked.contains($0.id) }
        // 2026-10-03：事后那条「已删掉 N 条」的小提示**撤了** ——
        // 刚弹的那个确认框本身就是回话，再飘一条是重复；
        // 而列表少了几条、多选栏收回去，眼睛看得见。
        endPicking()
    }

    /// ① 清掉首次打开时那两条示例（2026-10-01 加；2026-10-03 起要先确认）
    private func clearDemo() {
        let ids = Set(DemoStore.ids)
        items.removeAll { ids.contains($0.id) }
        DemoStore.forget()
        // 同上：不再飘「示例已清掉」的小提示，确认框已经说过话了
    }

    // 单条长什么样
    private func row(_ item: Commission) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                // 头像（2026-10-08 加）：设过就出图，没设就是「首字 + 底色」那个圆。
                // ⚠️ 名字空着的条目照样给个「?」的圆 —— 一个洞比一个问号难看。
                AvatarCircle(name: item.artist, size: 30)
                Text(item.artist).font(.headline)
                if item.archived {
                    Text("已归档")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.gray.opacity(0.15))
                        .foregroundStyle(.secondary)
                        .clipShape(Capsule())
                }
                Spacer()
                Text(item.status.label)
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(item.status.color.opacity(0.15))
                    .foregroundStyle(item.status.color)
                    .clipShape(Capsule())
            }
            Text(item.title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            // 有备注才显示，空着就什么都不占
            if !item.note.isEmpty {
                Label(item.note, systemImage: "text.bubble")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            HStack(spacing: 12) {
                Text("总价 \(cbMoney(item.total))")
                Text("\(mode.paidWord) \(cbMoney(item.deposit))")
                    .foregroundStyle(.orange)
                // 有参考图就在这一行尾巴挂个小角标（没图什么都不画，布局一点不动）
                if !item.photos.isEmpty {
                    HStack(spacing: 3) {
                        Image(systemName: "photo.on.rectangle")
                        Text(verbatim: "\(item.photos.count)")
                    }
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("有 \(item.photos.count) 张参考图"))
                }
                Spacer()
                Text(item.date, style: .date)
                    .foregroundStyle(.secondary)
            }
            .font(.caption)

            // 第一条：阶段进度条（四小格，走到哪亮到哪）
            stageBar(item)

            // 第二条：时间进度条（只有填了截止日期才会出现）
            if let p = item.timeProgress(),
               let left = item.daysLeft(),
               let dl = item.deadline {
                timeBar(item, deadline: dl, progress: p, daysLeft: left)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        // 点一下 = 编辑
        .onTapGesture { editingItem = item }
        // 往右滑 = 归档 / 取消归档（+ 催尾款 / 催交稿，2026-10-01 加）
        .swipeActions(edge: .leading) {
            Button {
                if let i = items.firstIndex(where: { $0.id == item.id }) {
                    items[i].archived.toggle()
                    // 2026-10-03：单条这条回话也撤了（逸风「把所有已归档的提示去掉吧」）——
                    // 卡片当场滑走 / 回来就是回话，再飘一条字是重复。
                }
            } label: {
                // ⚠️ 两个状态必须**一眼分得开**。
                //    以前两边都用「归档箱」图标（archivebox），只有文字不一样 ——
                //    在「已归档」页滑出来看见一个箱子，很容易以为那是「归档」。
                //    逸风 9/28 就问过：「为什么在已归档页滑动还有归档选项」。
                //    现在：放回去用「后退箭头」+ 换个颜色，扫一眼就知道是反着来的。
                if item.archived {
                    Label("取消归档", systemImage: "arrow.uturn.backward")
                } else {
                    Label("归档", systemImage: "archivebox")
                }
            }
            .tint(item.archived ? .teal : .indigo)

            // ⑤ 话术。⚠️ 必须排在「归档」后面 —— swipeActions 里第一个是「滑到底自动触发」
            //    的那个，把话术放第一会变成「一滑就复制一段话」，太容易误触。
            Button {
                nudgeItem = item
            } label: {
                Label(Nudge.title(mode), systemImage: "text.bubble")
            }
            .tint(.orange)

            // ② 分享这一单（2026-10-01 加）：生成一张卡，存相册或直接发出去。
            //    排在最后 —— 也避免它当了「滑到底自动触发」那颗。
            Button {
                shareItem = item
            } label: {
                Label("分享", systemImage: "square.and.arrow.up")
            }
            .tint(.purple)
        }
        // 往左滑 = 推进进度 / 退回一档 / 删除（2026-09-30 第三批：推进放最前面）
        .swipeActions(edge: .trailing) {
            if let next = nextStatus(item) {
                Button {
                    if let i = items.firstIndex(where: { $0.id == item.id }) {
                        let before = items[i].status
                        items[i].status = next
                        // ③ 推到「已交付」→ ② 来一下小庆祝
                        if next == .delivered { celebrate = true }
                        // 已交付自动归档（2026-12-08 加，设置里可关）：
                        // 只在这一下「刚变成已交付」时归档，退回去再推回来也算一次新的
                        if AutoArchive.shouldArchive(from: before, to: next) {
                            items[i].archived = true
                        }
                    }
                } label: {
                    Label(mode.statusText(next), systemImage: "arrow.right.circle")
                }
                .tint(.blue)
            }
            // 退回一档（2026-10-01 加）。逸风：「建议出个推进进度返回的箭头，
            // 不然太容易误触了」—— 左滑推错了，再滑一下就退回来。
            //
            // ⚠️ 必须排在「推进」**后面**：swipeActions 里第一个是「滑到底自动触发」
            //    的那个，排在前面会变成「一滑就倒退」，那才是真误触。
            if let prev = prevStatus(item) {
                Button {
                    if let i = items.firstIndex(where: { $0.id == item.id }) {
                        items[i].status = prev
                    }
                } label: {
                    Label("退回\(mode.statusText(prev))", systemImage: "arrow.uturn.backward")
                }
                .tint(.gray)
            }
            Button(role: .destructive) {
                // 2026-10-03：单条删除也先弹确认（逸风「每个删除操作都要弹一遍」）
                deleteAsk = .one(item)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
        // ⑤ 催尾款 / 催交稿话术：**从「长按」改成「向右滑」**（2026-10-01 逸风提的）。
        //    原来只有长按卡片才弹，太藏了 —— 现在右滑一下出前面那个 NudgeSheetView，
        //    三段话术能先看全文、每段下面一个「复制」按钮，跟安卓版一样直观。
        //    （长按那套已按他说的撤掉；哪天想加回来就是往这里再挂一个 .contextMenu。）
    }

    /// 下一档进度（最后一档没有下一档）
    private func nextStatus(_ item: Commission) -> CommissionStatus? {
        let all = CommissionStatus.allCases
        guard let i = all.firstIndex(of: item.status), i + 1 < all.count else { return nil }
        return all[i + 1]
    }

    /// 上一档进度（第一档没有上一档）—— 退回一档用（2026-10-01 加）
    private func prevStatus(_ item: Commission) -> CommissionStatus? {
        let all = CommissionStatus.allCases
        guard let i = all.firstIndex(of: item.status), i > 0 else { return nil }
        return all[i - 1]
    }

    // MARK: - 两条进度条

    // 阶段条：四小格。走到的格子用状态色，还没走到的灰着。
    private func stageBar(_ item: Commission) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<Commission.stageCount, id: \.self) { i in
                Capsule()
                    .fill(i <= item.stageIndex ? item.status.color : Color.gray.opacity(0.22))
                    .frame(height: 5)
            }
        }
    }

    // 时间条：一条实心条，填多少 = 时间过了多少。
    // 越接近截止越红，超期变红到底。
    private func timeBar(_ item: Commission, deadline: Date,
                         progress: Double, daysLeft: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.gray.opacity(0.18))
                    Capsule()
                        .fill(dlColor(item, daysLeft))
                        // 至少留 6 点宽，0% 的时候也能看见这条
                        .frame(width: max(6, g.size.width * progress))
                }
            }
            .frame(height: 5)

            HStack {
                // 交付时段（2026-10-16 加）：有时段就缀在后面（「截止 10.20 · 晚上」）。
                // ⚠️ 两个分支各是一整句**带占位符的词条** —— 别用 `+` 拼字符串去接
                //    时段（`Text(String)` 那种写法根本不走本地化）。
                if item.slot == .none {
                    Text("截止 \(deadline.formatted(.dateTime.month().day()))")
                } else {
                    Text("截止 \(deadline.formatted(.dateTime.month().day())) · \(item.slot.label)")
                }
                Spacer()
                Text(daysLeftText(item, daysLeft))
                    .foregroundStyle(dlColor(item, daysLeft))
                    .bold()
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    // 颜色规矩：正常蓝 / 剩 3 天内橙 / 超期红；已交付一律绿，不再吓人
    private func dlColor(_ item: Commission, _ daysLeft: Int) -> Color {
        if item.status == .delivered { return .green }
        if daysLeft < 0 { return .red }
        if daysLeft <= 3 { return .orange }
        return .blue
    }

    private func daysLeftText(_ item: Commission, _ daysLeft: Int) -> String {
        if item.status == .delivered { return String(localized: "已交付") }
        if daysLeft < 0  { return String(localized: "已超期 \(-daysLeft) 天") }
        if daysLeft == 0 { return String(localized: "今天截止") }
        return String(localized: "还剩 \(daysLeft) 天")
    }
}
