//
//  Stats.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 统计页（只算进行中的）

struct StatsView: View {
    @Environment(\.cbAccent) private var cbAccent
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
                                        Circle().fill(cbAccent.gradient)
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
