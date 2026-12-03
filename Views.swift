import SwiftUI
import Charts          // 统计页的柱状图用苹果自带的 Charts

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
    var tint: Color
}

/// 动作完了的**居中弹窗**（2026-10-02 加）
///
/// 学的是「已交付」那个小庆祝的样子：压一层淡黑底 + 中间一张卡，点哪儿都能提前收掉。
/// 但不撒碎光、图标也小一号 —— 归档 / 删除是天天要做的日常动作，闹太大反而吵。
private struct ActionPopup: View {
    let note: NoteToast

    var body: some View {
        ZStack {
            // 淡黑底：压一点点就够了，还能让底下「点哪儿都收掉」接得住手指
            Color.black.opacity(0.12)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                Image(systemName: note.icon)
                    .font(.system(size: 42))
                    .foregroundStyle(note.tint)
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
                                        .foregroundStyle((d ?? 0) < 0 ? Color.red : Color.accentColor)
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
            .overlay {
                if celebrate {
                    CelebrateOverlay(label: String(localized: "已交付")) { celebrate = false }
                        .transition(.opacity)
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
            .animation(.easeInOut(duration: 0.22), value: celebrate)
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
                .foregroundStyle(on ? Color.accentColor : Color.secondary)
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
                         tint: .accentColor) { batchArchive() }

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
                           tint: Color = .accentColor) {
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
                        items[i].status = next
                        // ③ 推到「已交付」→ ② 来一下小庆祝
                        if next == .delivered { celebrate = true }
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
                            percent: wmPercent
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

// MARK: - 底部标签栏（TabView）
// TabView 就是底下那一排「标签」，每个标签 = 一个页面。
// 写法：TabView { 页面A.tabItem { ... } ; 页面B.tabItem { ... } }

struct RootTabView: View {
    // 数据放在这儿（两个页面的共同「爸爸」），这样切来切去看到的是同一份
    @State private var items: [Commission] = Storage.load()

    // 锁：这个开关存在手机里，关掉 App 再开还记得
    @AppStorage("lockEnabled") private var lockEnabled = true
    // 后台模糊：切到后台时把内容糊住，免得被系统快照拍进后台卡片
    @AppStorage("blurInBackground") private var blurInBackground = true
    // 截止日提醒：开关（跟设置页共用同名 key）
    @AppStorage("deadlineReminders") private var deadlineReminders = true
    // 使用模式（2026-09-30 加）：设置页写的是同一个 key，
    // 那边一拨，这里立刻变，四个页面跟着重画。
    @AppStorage(ModeStore.key) private var appModeRaw = AppMode.buyer.rawValue
    private var appMode: AppMode { AppMode(rawValue: appModeRaw) ?? .buyer }

    // 「帮助在哪儿」这套提示（2026-10-01 加）。
    // ⚠️ 两个都是**新键** —— 老用户升级上来也会被补讲一次，底栏也会挂上那枚「新」。
    /// 帮助页看过没有 → 决定底栏「设置」那格挂不挂角标
    @AppStorage(HelpStore.seenKey) private var helpSeen = false
    /// 首启第二层「不会用？都在设置里」弹过没有
    @AppStorage(HelpStore.guideKey) private var guideShown = false
    /// 首启第一层「你是买家还是画师」问过没有（跟 App.swift 共用同一个 key）
    @AppStorage(ModeStore.chosenKey) private var modeChosen = false
    /// 当前页签（每一项都挂了 tag）—— 引导里点「现在去看」要**一步跳到设置页**
    @State private var tab = 0
    /// 帮助页：盖一层 sheets（状态放这儿，设置页、底栏角标、首启引导三处都够得着）
    @State private var showHelp = false
    /// 首启第二层那个弹窗要不要显示
    @State private var showGuide = false
    /// 当前模式那一摞：买家约的稿 / 画师接的单，各记各的
    private var modeItems: [Commission] { items.filter { $0.mode == appMode } }
    @State private var locked = false
    @State private var authenticating = false     // 防止连着弹两次刷脸界面
    // 只在「真的退到后台」之后自动弹一次刷脸。
    // 不加这个的话：刷脸界面一弹出来，App 会先变成非活跃/后台；
    // 你一点「取消」回来，scenePhase 又变回 active 且还锁着 → 又被自动弹一次，
    // 像鬼打墙一样永远出不来。
    @State private var shouldAutoPrompt = false
    @State private var openNote: String?          // 「用本 App 打开备份」的结果提示
    @Environment(\.scenePhase) private var scenePhase

    private static let guideMessage = "功能会越加越多，怕你摸不着 —— 每个功能干啥用、从哪儿点进去，都写在「设置 → 帮助」里，一条就两句话。"

    /// 恢复结果提示的显示绑定
    private var restoreNoteBinding: Binding<Bool> {
        Binding(get: { openNote != nil }, set: { if !$0 { openNote = nil } })
    }

    /// 帮助页 Sheet
    @ViewBuilder private func helpSheet() -> some View {
        NavigationStack {
            HelpView(mode: appMode)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { showHelp = false }
                    }
                }
        }
    }

    /// 锁屏 / 后台隐私遮罩（抽出来减轻编译器对 overlay 链的推断负担）
    @ViewBuilder private var lockOverlay: some View {
        ZStack {
            if locked {
                LockScreen(onFaceID: askUnlock)
                    .transition(.opacity)
            } else if lockEnabled && blurInBackground && scenePhase != .active {
                PrivacyBlur()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: locked)
        .animation(.easeInOut(duration: 0.15), value: scenePhase)
    }

    /// 引导弹窗「现在去看」：先跳设置页，推一帧再掀帮助 Sheet（否则会被吞）
    private func openGuideFromAlert() {
        guideShown = true
        helpSeen = true
        tab = 3
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            showHelp = true
        }
    }

    /// 底栏四页（从 body 抽出来，减轻整条修饰符链的推断负担）
    @ViewBuilder private var tabContent: some View {
        TabView(selection: $tab) {
            CommissionListView(items: $items, mode: appMode)
                .tabItem { Label("账本", systemImage: "list.bullet.rectangle") }
                .tag(0)

            ArtistListView(items: modeItems, allItems: $items, mode: appMode)
                .tabItem { Label(appMode.other, systemImage: "person.2") }
                .tag(1)

            // 统计页拿**全部**（含已归档）——归档只是收起来，不是没发生过
            StatsView(items: modeItems, mode: appMode)
                .tabItem { Label("统计", systemImage: "chart.pie") }
                .tag(2)

            SettingsView(onOpenHelp: {
                // 先掀 Sheet、再摘角标，两件事分开办，否则 Sheet 会被吞
                showHelp = true
                Task { @MainActor in helpSeen = true }
            }, onReminderTimeChanged: {
                Reminders.reschedule(items, enabled: deadlineReminders)
            })
            .tabItem { Label("设置", systemImage: "gear") }
            .badge(helpSeen ? nil : Text("新"))
            .tag(3)
        }
    }

    var body: some View {
        tabContent
            .onChange(of: items, perform: onItemsChanged)
            .task(loadReminders)
            .onChange(of: modeChosen, perform: onModeChosenChanged)
            .task(showGuideIfNeeded)
            .alert("不会用？都在设置里", isPresented: $showGuide) {
                Button("现在去看", action: openGuideFromAlert)
                Button("知道了", role: .cancel) { guideShown = true }
            } message: { Text(Self.guideMessage) }
            .sheet(isPresented: $showHelp, content: helpSheet)
            .onChange(of: deadlineReminders, perform: onDeadlineRemindersChanged)
            .onReceive(NotificationCenter.default.publisher(for: .dataRestored), perform: onDataRestored)
            .onOpenURL(perform: handleOpenURL)
            .alert("恢复备份", isPresented: restoreNoteBinding) {
                Button("好") { openNote = nil }
            } message: { Text(openNote ?? "") }
            .overlay { lockOverlay }
            .onAppear(perform: lockNow)
            .onChange(of: scenePhase, perform: onScenePhaseChanged)
    }

    // MARK: - body 内联动作（抽成方法，避免 SwiftUI 推断超时）

    private func onItemsChanged(_ new: [Commission]) {
        Storage.save(new)
        Reminders.reschedule(new, enabled: deadlineReminders)
    }

    private func loadReminders() async {
        Reminders.reschedule(items, enabled: deadlineReminders)
    }

    private func onModeChosenChanged(_ chosen: Bool) {
        guard chosen, !guideShown else { return }
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            showGuide = true
        }
    }

    private func showGuideIfNeeded() async {
        guard modeChosen, !guideShown else { return }
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        showGuide = true
    }

    private func onDeadlineRemindersChanged(_ isOn: Bool) {
        if isOn { Task { await Reminders.askPermission() } }
        Reminders.reschedule(items, enabled: isOn)
    }

    private func onDataRestored(_ note: Notification) {
        items = Storage.load()
    }

    private func handleOpenURL(_ url: URL) {
        if let n = Backup.restore(from: url) {
            openNote = String(localized: "已从「\(url.lastPathComponent)」恢复 \(n) 条约稿 ✅")
        } else {
            openNote = String(localized: "这个文件读不出来 —— 可能不是约稿账本的备份。")
        }
    }

    private func onScenePhaseChanged(_ phase: ScenePhase) {
        if phase == .background {
            if Biometrics.inFlight { return }
            guard lockEnabled else { return }
            locked = true
            if !authenticating { shouldAutoPrompt = true }
        } else if phase == .active && locked && shouldAutoPrompt {
            shouldAutoPrompt = false
            askUnlock()
        }
    }

    // MARK: - 锁

    private func lockNow() {
        guard lockEnabled else { return }
        // 设备压根没设 Face ID、也没设锁屏密码 → 干脆不锁。
        // 否则一旦锁上就永远进不来了（新手最常踩的坑）
        guard Biometrics.available() else { return }
        locked = true
        shouldAutoPrompt = true
        askUnlock()
    }

    // 用户可能抬手取消刷脸 —— 取消之后就停在锁屏，
    // 让他自己点「用 Face ID 解锁」或「用密码解锁」再试，别自动追着弹
    private func askUnlock() {
        guard !authenticating else { return }     // 已经在弹了，别叠第二个
        authenticating = true
        Biometrics.authenticate(reason: String(localized: "解锁约稿账本")) { ok in
            authenticating = false
            // ⚠️ 「别再自动弹一轮」这个标记要**当场**清掉，不能跟着下面一起延后：
            //    系统刷脸界面收走时 App 会回到前台，而上面 onChange(scenePhase)
            //    里挂着「回到前台且还锁着 → 自动弹一次」的逻辑 ——
            //    留着这个标记不放，用户会被自己的锁屏再拦一次。
            //
            // ⚠️⚠️ **成没成都要清**（2026-10-24 逸风报的 iOS bug：
            //    「刷脸不成功点取消会二次刷脸」）。
            //    这行原来写在 `if ok` 里面 —— 抬手取消（ok = false）时它压根没执行，
            //    标记还挂着；而系统刷脸界面收走会让 scenePhase 从 .inactive 回到 .active，
            //    正好命中上面 onChange 里那条「回前台 + 还锁着 + 武装过 → 自动弹一次」
            //    → 锁屏上立刻又弹一轮，像鬼打墙。
            //    取消的正确语义是「停在锁屏，等他自己点按钮」（见 askUnlock 上方那段注释），
            //    所以这里必须无条件清掉，不能留在分支里。
            shouldAutoPrompt = false
            if ok {

                // ⚠️⚠️ **锁屏要等一下再淡出**（2026-10-12 修筱晞报的
                //    「Face ID 解锁的时候刷的一下消失」）。
                //
                //    这里本来就有 `.transition(.opacity)` + `.animation(...)`，
                //    动画是写对了的 —— 看不见的原因是**时机**：
                //
                //      这个回调是「人脸刚认出来」那一刻回来的；
                //      而系统那个刷脸界面，还要再停零点几秒才自己收走。
                //      当场就把 `locked` 置 false，那 0.25 秒的淡出是在
                //      刷脸界面**底下**演完的 —— 等界面收走、App 回到可见，
                //      动画早跑完了，人看到的就只剩结果，感觉是「刷」的一下。
                //
                //    等界面收走再淡，这一下才真看得见。
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation(.easeInOut(duration: 0.3)) {
                        locked = false
                    }
                }
            }
        }
    }
}

// MARK: - 统计页（只算进行中的）

struct StatsView: View {
    let items: [Commission]
    /// 当前模式 —— 进度的显示名、标题里的用词都看它（数据本身由 RootTabView 按模式筛过）
    let mode: AppMode

    // 战绩图：存完给一句反馈，挂两秒半就还原
    @State private var saveNote: String?
    @State private var saving = false
    // ① 年度报告（2026-09-30 第三批）
    @State private var showReport = false

    // 顺手统计一下「快到期」的有几单
    private var urgent: [Commission] {
        items.filter { item in
            // 归档的不提醒 —— 归档就是「这事翻篇了」，别再天天催
            guard !item.archived,
                  item.status != .delivered,
                  let left = item.daysLeft() else { return false }
            return left <= 3          // 剩 3 天内，或者已经超期
        }
    }

    /// 一个月的合计
    struct MonthTotal: Identifiable {
        let month: Date
        let money: Double
        var id: Date { month }
    }

    /// 最近 6 个月，每月「约了多少钱」—— 给柱状图用
    private var monthly: [MonthTotal] {
        let calendar = Calendar.current
        let thisMonth = calendar.date(from: calendar.dateComponents([.year, .month], from: .now))!

        return (0..<6).reversed().compactMap { back -> MonthTotal? in
            guard let start = calendar.date(byAdding: .month, value: -back, to: thisMonth),
                  let end = calendar.date(byAdding: .month, value: 1, to: start)
            else { return nil }

            let money = items
                .filter { $0.date >= start && $0.date < end }
                .reduce(0) { $0 + $1.total }
            return MonthTotal(month: start, money: money)
        }
    }

    /// 排行里的一行（2026-10-05 加）。
    /// ⚠️ 包个小结构体而不是用元组：`ForEach` 需要 `Identifiable` 或 `id:`，
    ///    而**元组元素取不了 keyPath**（`\.name` 编不过），所以只能这样。
    struct TopSpender: Identifiable {
        let name: String
        let money: Double
        var id: String { name }
    }

    /// 花得最多的人（2026-10-05 加，跟安卓版对齐）：按人分组、按总价从高到低取前 5。
    ///
    /// 买家模式 = 花得最多的画师；画师模式 = 赚得最多的客户（标题看 mode）。
    /// ⚠️ 名字空着的统一归到一个「（没写画师）」桶里 —— 不然会散成一堆无名项、
    ///    把真正的头部挤下去（跟安卓版 `groupBy` + `otherBlank` 一个口径）。
    private var topSpenders: [TopSpender] {
        var sums: [String: Double] = [:]
        for item in items {
            let key = item.artist.isEmpty ? mode.otherBlank : item.artist
            sums[key, default: 0] += item.total
        }
        return sums
            .map { TopSpender(name: $0.key, money: $0.value) }
            .sorted { $0.money > $1.money }
            .prefix(5)
            .map { $0 }
    }

    /// 某个期间里的单子：month = nil 表示整年
    /// （2026-09-30 第二刀：稿酬统计。数据本来就现成，不用加新字段）
    private func inPeriod(year: Int, month: Int?) -> [Commission] {
        items.filter { c in
            let y = Calendar.current.component(.year, from: c.date)
            let m = Calendar.current.component(.month, from: c.date)
            return y == year && (month == nil || m == month)
        }
    }
    private var monthItems: [Commission] {
        let now = Date.now
        return inPeriod(year: Calendar.current.component(.year, from: now),
                        month: Calendar.current.component(.month, from: now))
    }
    private var yearItems: [Commission] {
        inPeriod(year: Calendar.current.component(.year, from: .now), month: nil)
    }

    /// 本月 / 本年 那一行
    private func periodRow(_ label: String, _ list: [Commission]) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 34, alignment: .leading)
            Text(cbMoney(list.reduce(0) { $0 + $1.total }))
                .bold()
            Spacer()
            Text("\(mode.paidWord) \(cbMoney(list.reduce(0) { $0 + $1.deposit }))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(list.count) 单")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // ① 本月 / 本年（2026-09-30 第二刀：稿酬统计）
                // 接稿的人最想知道「这个月挣了多少」；买家模式就是「这个月花了多少」。
                Section(mode.periodTitle) {
                    periodRow(String(localized: "本月"), monthItems)
                    periodRow(String(localized: "本年"), yearItems)
                }

                // ①.6 未结清单（2026-10-09 加，#1）。
                // 摆在统计页**靠上**的位置：统计页里别的都在「往回看」，
                // 只有这一行是**眼下要办的事**（谁的钱还没结），所以它得先被看见。
                Section {
                    let unpaid = unpaidList(items)
                    NavigationLink {
                        UnpaidView(items: unpaid, mode: mode)
                    } label: {
                        HStack {
                            Label(String(localized: "未结清单"), systemImage: "banknote")
                            Spacer()
                            Text(unpaid.isEmpty
                                 ? mode.unpaidNoneWord
                                 : String(format: String(localized: "共 %d 单 · 待结 %@"),
                                          unpaid.count,
                                          cbMoney(unpaid.reduce(0) { $0 + $1.unpaid })))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }

                // 脚注里把「含已归档」说清楚 —— 不然哪天看见「已交付 3 条」
                // 而列表里一条都没有，又要疑惑半天
                Section {
                    ForEach(CommissionStatus.allCases) { status in
                        // 挑出这个状态的约稿
                        let group = items.filter { $0.status == status }
                        let money = group.reduce(0) { $0 + $1.total }

                        HStack {
                            Circle()
                                .fill(status.color)
                                .frame(width: 10, height: 10)
                            Text(mode.statusText(status))
                            Spacer()
                            Text("\(group.count) 条")
                                .foregroundStyle(.secondary)
                            Text(cbMoney(money))
                                .bold()
                        }
                    }
                } header: {
                    Text("按进度")
                } footer: {
                    Text("已归档的也在这上面 —— 归档只是从列表收起来，账还记着")
                }

                Section(mode == .buyer ? String(localized: "每月约稿花销") : String(localized: "每月稿酬")) {
                    Chart(monthly) { row in
                        BarMark(
                            x: .value(String(localized: "月份"), row.month, unit: .month),
                            y: .value(String(localized: "金额"), row.money)
                        )
                        .foregroundStyle(.tint)
                        .cornerRadius(4)
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .month)) { _ in
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.month(.defaultDigits))
                        }
                    }
                    .frame(height: 150)
                    .padding(.vertical, 8)
                }

                // ④ 花得最多的人（2026-10-05 加）
                //
                // 安卓版早就有这一块（StatsScreen 的「④ 花得最多的人」），iOS 之前漏了 ——
                // 而 iOS 的帮助页却一直写着「…排行都在统计页往下翻」，等于许了个没做的愿。
                // 这次补上，两端就齐了（口径也一样：按总价、前 5、空名字归一个桶）。
                if !topSpenders.isEmpty {
                    Section {
                        ForEach(topSpenders) { row in
                            HStack(spacing: 10) {
                                // 头像（2026-10-08 换成跟别处同一套）：
                                // 设过就出图，没设就是「首字 + 按名字定出的底色」那个圆 ——
                                // 跟账本列表、画师页**同一个人同一个样**，一眼对得上是谁。
                                // ⚠️ 「（没写画师）」这种占位桶例外：它是「没写名字的那些人的合计」，
                                //    不是一个真人 —— 照旧用小人图标，别把「（」画上去。
                                if row.name.hasPrefix("（") {
                                    ZStack {
                                        Circle().fill(Color.accentColor.gradient)
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 12))
                                            .foregroundStyle(.white)
                                    }
                                    .frame(width: 28, height: 28)
                                } else {
                                    AvatarCircle(name: row.name, size: 28)
                                }

                                VStack(alignment: .leading, spacing: 5) {
                                    Text(row.name)
                                    // 进度条按「第一名 = 满格」算 —— 跟安卓版同一个口径
                                    ProgressView(value: row.money,
                                                 total: max(topSpenders[0].money, 1))
                                        .progressViewStyle(.linear)
                                }
                                Text(cbMoney(row.money))
                                    .font(.subheadline.bold())
                                    .monospacedDigit()
                            }
                        }
                    } header: {
                        Text(mode.topSpenderTitle)
                    } footer: {
                        Text("按总价排的前 5 名（已归档的也算在内）")
                    }
                }

                if !urgent.isEmpty {
                    Section("快到期了") {
                        ForEach(urgent) { item in
                            HStack {
                                Text(item.artist)
                                Text(item.title)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(daysText(item))
                                    .font(.caption.bold())
                                    .foregroundStyle(item.daysLeft()! < 0 ? .red : .orange)
                            }
                        }
                    }
                }
                // ① 年度报告（2026-09-30 第三批）：一张能存相册 / 发出去的年度卡
                if !items.isEmpty {
                    Section {
                        Button {
                            showReport = true
                        } label: {
                            HStack {
                                Label("看年度报告", systemImage: "doc.text.image")
                                Spacer()
                                Text("一张图看完一年")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())   // 2026-11-09：整行可点
                        }
                    }
                }

                // 战绩图（存相册）。做成一行**不像按钮**的字：
                //
                // 三个「不要」：不要 Section（List 里 Section 会带一块白卡片）、
                // 不要行的白底、不要分隔线 —— 就是一行字，不像个按钮
                if !items.isEmpty {
                    Button {
                        saveCard()
                    } label: {
                        Text(saveNote ?? String(localized: "保存战绩图到相册"))
                            .font(.footnote)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .buttonStyle(.plain)          // 整行都能点
                    .foregroundStyle(.tint)       // 保持蓝色
                    .disabled(saving)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .navigationTitle("统计")
            .sheet(isPresented: $showReport) {
                YearReportView(items: items, mode: mode)
            }
        }
    }

    /// 把战绩图存进相册
    @MainActor
    private func saveCard() {
        guard !saving else { return }
        saving = true
        Task {
            let err = await ShareImage.saveToAlbum(items: items, mode: mode)
            saveNote = err ?? String(localized: "已存到相册 ✓")
            saving = false
            try? await Task.sleep(for: .seconds(2.5))   // 提示挂一会儿就还原
            saveNote = nil
        }
    }

    private func daysText(_ item: Commission) -> String {
        guard let left = item.daysLeft() else { return "" }
        // 已交付的单子不报超期（2026-10-05 修，跟主列表的 daysLeftText 对齐）
        if item.status == .delivered { return String(localized: "已交付") }
        if left < 0  { return String(localized: "已超期 \(-left) 天") }
        if left == 0 { return String(localized: "今天截止") }
        return String(localized: "还剩 \(left) 天")
    }
}

// MARK: - 「像微信那样」的单行输入框（2026-10-17 加）

/// 中文拼音正常 ＋ **英文首字母自动大写** —— 两个都要。
///
/// **为什么要绕回 UIKit**（2026-10-17 逸风报的第二个 bug）：
/// · 前一天为修「拼音第一个字母被当成英文字母」，在根视图上全局设了
///   `.textInputAutocapitalization(.never)`（见 `App.swift`）。
/// · 但那是 SwiftUI 的**一刀切**：`autocapitalizationType` 是**输入框自己的属性**，
///   它不区分键盘语言 ⇒ 英文键盘的「句首自动大写」也被一起砍掉了。
///   他原话：「這樣子切換到英文輸入法就不自動大写第一個字母了」。
/// · UIKit 的 `UITextField` 跟**微信 / QQ 是同一个行为**：`autocapitalizationType = .sentences`
///   在**中文拼音键盘下系统会自动忽略**（中文本来没有大小写），**英文键盘下照常开 shift**。
///   ⇒ 所以只把「既可能打中文、也可能打英文画师名」的那两个框换回来，别处不动。
///
/// ⚠️ 只用于**单行**输入。多行（备注）仍用 SwiftUI 的 `TextField(axis: .vertical)`。
struct SaneTextField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String

    func makeUIView(context: Context) -> UITextField {
        let tf = UITextField()
        tf.borderStyle = .none
        // 关键就是这一行：英文句首大写；中文键盘由系统自动忽略
        tf.autocapitalizationType = .sentences
        tf.returnKeyType = .done
        tf.font = .preferredFont(forTextStyle: .body)
        tf.adjustsFontForContentSizeCategory = true
        tf.textColor = .label
        tf.delegate = context.coordinator
        tf.addTarget(context.coordinator,
                     action: #selector(Coordinator.editingChanged(_:)),
                     for: .editingChanged)
        return tf
    }

    func updateUIView(_ tf: UITextField, context: Context) {
        // ⚠️ 只在真的不一样时回写 —— 每次写都会把光标挪到末尾，打字中途会跳
        if tf.text != text { tf.text = text }
        if tf.placeholder != placeholder { tf.placeholder = placeholder }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        private let parent: SaneTextField
        init(_ parent: SaneTextField) { self.parent = parent }

        @objc func editingChanged(_ tf: UITextField) {
            parent.text = tf.text ?? ""
        }

        func textFieldShouldReturn(_ tf: UITextField) -> Bool {
            tf.resignFirstResponder()
            return true
        }
    }
}
