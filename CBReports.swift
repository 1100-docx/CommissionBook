//
//  CBReports.swift   ·   未结清单 / 年度报告 / 分享卡（战绩图）
//
//  对标安卓：统计页 → 未结清单（谁欠我多少）、年度报告、分享卡。
//  分享卡用 `ImageRenderer` 渲染成图片，再走系统分享（跟安卓的做法一致：出图 + 分享）。
//

import SwiftUI

// MARK: - 未结清单

/// 「谁 / 哪单 / 还欠多少 / 什么时候该结」—— 安卓那边是统计页点进来的独立页。
struct UnsettledView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    /// 还没结清的：未付 > 0。已归档的也算（安卓同样含已归档）。
    private var rows: [Commission] {
        app.current
            .filter { $0.unpaid > 0.005 }
            .sorted { a, b in
                if let x = a.deadline, let y = b.deadline { return x < y }
                if a.deadline != nil { return true }
                if b.deadline != nil { return false }
                return a.date > b.date
            }
    }

    private var total: Double { rows.reduce(0) { $0 + $1.unpaid } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text(Terms.unpaid(app.mode)).font(.headline)
                        Spacer()
                        Text(Money.text(total))
                            .font(.title3.weight(.bold)).monospacedDigit()
                            .foregroundStyle(total > 0 ? Color.orange : Color.secondary)
                    }
                }

                Section {
                    if rows.isEmpty {
                        Text(String(localized: "都结清了，没有欠着的"))
                            .font(.footnote).foregroundStyle(.tertiary)
                    }
                    ForEach(rows) { c in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(c.otherName(app.mode)).font(.callout.weight(.medium))
                                Spacer()
                                Text(Money.text(c.unpaid))
                                    .font(.callout.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(.orange)
                            }
                            HStack(spacing: 6) {
                                Text(c.title.isEmpty ? String(localized: "（没写内容）") : c.title)
                                if let d = c.deadline {
                                    Text("·")
                                    Text(dueText(d))
                                }
                                Text("·")
                                Text(Terms.status(c.status, app.mode))
                            }
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                } header: {
                    Text(String(localized: "欠着的"))
                }
            }
            .navigationTitle(String(localized: "未结清单"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        UIPasteboard.general.string = plainText()
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? String(localized: "已复制")
                                     : String(localized: "复制成纯文字"),
                              systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    }
                    .disabled(rows.isEmpty)
                }
            }
        }
    }

    private func dueText(_ d: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "M月d日"
        return fmt.string(from: d)
    }

    /// 「复制成纯文字发微信」—— 安卓那一版的格式
    private func plainText() -> String {
        var lines = [String(localized: "【未结清单】还没结清 \(rows.count) 单，合计 \(Money.text(total))")]
        for c in rows {
            var one = "· \(c.otherName(app.mode))"
            if !c.title.isEmpty { one += " · \(c.title)" }
            one += " · " + Money.text(c.unpaid)
            if let d = c.deadline { one += " · " + dueText(d) }
            lines.append(one)
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - 年度报告

struct YearReportView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var year: Int = Calendar.current.component(.year, from: Date())
    @State private var shareImage: UIImage? = nil
    @State private var showShare = false

    private var years: [Int] {
        var set = Set(app.current.map { Calendar.current.component(.year, from: $0.date) })
        set.insert(Calendar.current.component(.year, from: Date()))
        return set.sorted(by: >)
    }

    private var list: [Commission] {
        let cal = Calendar.current
        return app.current.filter { cal.component(.year, from: $0.date) == year }
    }

    /// 12 个月的合计
    private var monthly: [Double] {
        var out = Array(repeating: 0.0, count: 12)
        let cal = Calendar.current
        for c in list {
            let m = cal.component(.month, from: c.date)
            if m >= 1 && m <= 12 { out[m - 1] += c.total }
        }
        return out
    }

    private var maxMonth: Double { monthly.max() ?? 0 }

    private var sum: Double { list.reduce(0) { $0 + $1.total } }

    private var topOther: (String, Double, Int)? {
        var money: [String: Double] = [:]
        var count: [String: Int] = [:]
        for c in list where !c.artist.isEmpty {
            money[c.artist, default: 0] += c.total
            count[c.artist, default: 0] += 1
        }
        guard let best = money.max(by: { $0.value < $1.value }) else { return nil }
        return (best.key, best.value, count[best.key] ?? 0)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker(String(localized: "年份"), selection: $year) {
                        ForEach(years, id: \.self) { y in
                            Text(String(y)).tag(y)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section {
                    stat(Terms.monthlyLabel(app.mode), Money.text(sum))
                    stat(String(localized: "一共"), String(localized: "\(list.count) 单"))
                    stat(Terms.paid(app.mode), Money.text(list.reduce(0) { $0 + $1.deposit }))
                    stat(Terms.unpaid(app.mode), Money.text(list.reduce(0) { $0 + $1.unpaid }), .orange)
                    if let (name, money, n) = topOther {
                        stat(Terms.topSpender(app.mode), "\(name) · \(Money.text(money))")
                        stat(String(localized: "跟他"), String(localized: "约过 \(n) 次"))
                    }
                } header: {
                    Text(String(localized: "\(year) 年"))
                }

                Section(String(localized: "每月")) {
                    ForEach(1...12, id: \.self) { m in
                        let v = monthly[m - 1]
                        HStack(spacing: 8) {
                            Text(String(localized: "\(m) 月"))
                                .font(.caption).frame(width: 44, alignment: .leading)
                                .foregroundStyle(v > 0 ? .primary : .tertiary)
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.secondary.opacity(0.12))
                                    Capsule().fill(Color.accentColor.opacity(0.75))
                                        .frame(width: maxMonth > 0 ? geo.size.width * (v / maxMonth) : 0)
                                }
                            }
                            .frame(height: 8)
                            Text(v > 0 ? Money.text(v) : "—")
                                .font(.caption2).monospacedDigit()
                                .frame(width: 74, alignment: .trailing)
                                .foregroundStyle(v > 0 ? .secondary : .tertiary)
                        }
                    }
                }

                Section {
                    Button {
                        shareImage = renderCard()
                        showShare = shareImage != nil
                    } label: {
                        Label(String(localized: "生成战绩图"), systemImage: "photo.badge.arrow.down")
                    }
                    .disabled(list.isEmpty)
                }
            }
            .navigationTitle(String(localized: "年度报告"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .sheet(isPresented: $showShare) {
                if let shareImage { ShareSheet(items: [shareImage]) }
            }
        }
    }

    private func stat(_ t: String, _ v: String, _ tint: Color = .primary) -> some View {
        HStack {
            Text(t).font(.callout)
            Spacer()
            Text(v).font(.callout.weight(.semibold)).monospacedDigit().foregroundStyle(tint)
        }
    }

    // MARK: 战绩图

    /// 用 ImageRenderer 把一张 SwiftUI 卡片渲成图片（iOS 16+）
    @MainActor
    private func renderCard() -> UIImage? {
        let card = YearCard(year: year, sum: sum, count: list.count,
                            top: topOther?.0, topMoney: topOther?.1,
                            monthly: monthly, maxMonth: maxMonth,
                            mode: app.mode)
            .frame(width: 720, height: 960)

        let renderer = ImageRenderer(content: card)
        renderer.scale = 2
        return renderer.uiImage
    }
}

/// 分享用的那张卡（⚠️ 别放 @Environment，ImageRenderer 里没有环境）
struct YearCard: View {
    let year: Int
    let sum: Double
    let count: Int
    let top: String?
    let topMoney: Double?
    let monthly: [Double]
    let maxMonth: Double
    let mode: AppMode

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.10, green: 0.12, blue: 0.18),
                                    Color(red: 0.18, green: 0.20, blue: 0.30)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 24) {
                Text(String(localized: "\(year) 年度报告"))
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
                Text(Terms.record(mode))
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.6))

                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(Money.text(sum))
                        .font(.system(size: 60, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(String(localized: "共 \(count) 单"))
                        .font(.system(size: 20))
                        .foregroundStyle(.white.opacity(0.65))
                }

                if let top {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Terms.topSpender(mode))
                            .font(.system(size: 16))
                            .foregroundStyle(.white.opacity(0.55))
                        Text("\(top) · \(Money.text(topMoney ?? 0))")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }

                // 12 个月柱状
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(1...12, id: \.self) { m in
                        let v = monthly[m - 1]
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.accentColor.opacity(0.85))
                                .frame(height: maxMonth > 0 ? max(3, 120 * (v / maxMonth)) : 3)
                            Text(String(m))
                                .font(.system(size: 10))
                                .foregroundStyle(.white.opacity(0.45))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 150, alignment: .bottom)

                Spacer()

                Text(String(localized: "约稿账本 · 画师版"))
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(44)
        }
    }
}

// MARK: - 系统分享（UIKit 那一层，SwiftUI 没现成的）

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
