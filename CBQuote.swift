//
//  CBQuote.swift   ·   报价计算器（对标安卓 3.9.x「报价」功能）
//
//  流程跟安卓一致：选稿种 → 单价（能改，改一次记住）→ 张数 → 勾加价项 → 出总价 → 复制报价文本。
//
//  ⚠️ 加价项的存盘值同样是**英文 key + 数字**，不存本地化文案（跟 CBModels 铁律①一致）。
//

import SwiftUI

// MARK: - 加价项

struct QuoteExtra: Codable, Identifiable, Hashable {
    var id: String = "e" + UUID().uuidString.prefix(8).lowercased()
    /// 存盘用中文原文（它本身就是用户自己起的名字，跟界面语言无关）
    var name: String
    /// 比例加价：20 = +20%
    var percent: Int = 0
    /// 固定加价：¥
    var amount: Double = 0
    var enabled: Bool = true

    var isPercent: Bool { percent != 0 }

    /// 这一项按 base 算出来的钱
    func value(on base: Double) -> Double {
        if isPercent { return base * Double(percent) / 100.0 }
        return amount
    }

    /// 明细里显示的样子
    var summary: String {
        if isPercent { return "+\(percent)%" }
        return "+" + Money.text(amount)
    }
}

final class QuoteStore {
    static let shared = QuoteStore()
    private let key = "quoteExtras"
    private let unitKey = "quoteUnitPrices"

    /// 预置几档常用的（跟安卓预置一致）
    static let defaults: [QuoteExtra] = [
        QuoteExtra(name: "加急", percent: 30, amount: 0),
        QuoteExtra(name: "商用", percent: 50, amount: 0),
        QuoteExtra(name: "买断", percent: 100, amount: 0),
        QuoteExtra(name: "复杂设定", percent: 0, amount: 50),
    ]

    func load() -> [QuoteExtra] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([QuoteExtra].self, from: data),
              !list.isEmpty else { return Self.defaults }
        return list
    }

    func save(_ list: [QuoteExtra]) {
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: 单价记忆（每种稿种各记一个）

    func unitPrice(_ kind: String) -> Double {
        let map = UserDefaults.standard.dictionary(forKey: unitKey) as? [String: Double] ?? [:]
        return map[kind] ?? Self.defaultUnit(kind)
    }

    func setUnitPrice(_ v: Double, for kind: String) {
        var map = UserDefaults.standard.dictionary(forKey: unitKey) as? [String: Double] ?? [:]
        map[kind] = v
        UserDefaults.standard.set(map, forKey: unitKey)
    }

    static func defaultUnit(_ kind: String) -> Double {
        switch kind {
        case "头像": return 80
        case "半身": return 150
        case "全身": return 300
        default:     return 400   // 插画
        }
    }

    static let kinds = ["头像", "半身", "全身", "插画"]
}

// MARK: - 一次算出来的结果

struct QuoteResult {
    var kind: String
    var unit: Double
    var count: Int
    var extras: [QuoteExtra]

    var base: Double { unit * Double(max(count, 0)) }
    var extraTotal: Double { extras.reduce(0) { $0 + $1.value(on: base) } }
    var total: Double { base + extraTotal }

    /// 复制给客户的那段文字 —— 格式对齐安卓
    var shareText: String {
        var lines: [String] = []
        lines.append(String(localized: "【报价】\(kind) \(Money.text(unit)) × \(count) 张"))
        let picked = extras.filter { $0.enabled }
        if !picked.isEmpty {
            let detail = picked.map { "\($0.name) \($0.summary)" }.joined(separator: "，")
            lines.append(String(localized: "加价项：\(detail)"))
        }
        lines.append(String(localized: "总价 \(Money.text(total))"))
        return lines.joined(separator: "\n")
    }
}

// MARK: - 计算器

struct QuoteCalculatorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var extras: [QuoteExtra] = QuoteStore.shared.load()
    @State private var kind: String = QuoteStore.kinds[1]
    @State private var unit: String = ""
    @State private var count: Int = 1
    @State private var showExtras = false
    @State private var editing: QuoteExtra? = nil
    @State private var copied = false

    private var result: QuoteResult {
        QuoteResult(kind: kind,
                    unit: Double(unit) ?? 0,
                    count: count,
                    extras: extras)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "稿种")) {
                    Picker(String(localized: "稿种"), selection: $kind) {
                        ForEach(QuoteStore.kinds, id: \.self) { k in
                            Text(String(localized: String.LocalizationValue(k))).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section(String(localized: "单价 · 张数")) {
                    HStack {
                        Text("¥").foregroundStyle(.secondary)
                        TextField(String(localized: "单价"), text: $unit)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                    }
                    Stepper(value: $count, in: 0...999) {
                        HStack {
                            Text(String(localized: "张数"))
                            Spacer()
                            Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    ForEach($extras) { $e in
                        Toggle(isOn: $e.enabled) {
                            HStack {
                                Text(e.name)
                                Spacer()
                                Text(e.summary).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                    Button {
                        showExtras = true
                    } label: {
                        Label(String(localized: "自己定加价项"), systemImage: "slider.horizontal.3")
                    }
                } header: {
                    Text(String(localized: "加价项"))
                }

                Section(String(localized: "合计")) {
                    if result.extraTotal > 0 {
                        row(String(localized: "基础 ¥\(Money.text(result.base))"),
                            Money.text(result.extraTotal), .secondary)
                    }
                    HStack {
                        Text(String(localized: "总价")).font(.headline)
                        Spacer()
                        Text(Money.text(result.total))
                            .font(.title3.weight(.bold)).monospacedDigit()
                    }
                }

                Section {
                    Button {
                        UIPasteboard.general.string = result.shareText
                        copied = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                    } label: {
                        Label(copied ? String(localized: "已复制")
                                     : String(localized: "复制报价文本"),
                              systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    }
                    .disabled(result.total <= 0)

                    Text(result.shareText)
                        .font(.footnote).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            .navigationTitle(String(localized: "报价计算器"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .sheet(isPresented: $showExtras) {
                QuoteExtrasEditor(extras: $extras)
            }
            .onAppear { unit = trimmed(QuoteStore.shared.unitPrice(kind)) }
            .onChange(of: kind) { _, newValue in
                unit = trimmed(QuoteStore.shared.unitPrice(newValue))
            }
            .onChange(of: unit) { _, newValue in
                if let v = Double(newValue), v > 0 { QuoteStore.shared.setUnitPrice(v, for: kind) }
            }
            .onChange(of: extras) { _, newValue in
                QuoteStore.shared.save(newValue)
            }
        }
    }

    private func row(_ a: String, _ b: String, _ tint: Color) -> some View {
        HStack {
            Text(a).font(.callout).foregroundStyle(.secondary)
            Spacer()
            Text(b).font(.callout).monospacedDigit().foregroundStyle(tint)
        }
    }

    private func trimmed(_ v: Double) -> String {
        abs(v.rounded() - v) < 0.005 ? String(format: "%.0f", v) : String(format: "%.2f", v)
    }
}

// MARK: - 加价项管理

struct QuoteExtrasEditor: View {
    @Binding var extras: [QuoteExtra]
    @Environment(\.dismiss) private var dismiss
    @State private var editing: QuoteExtra? = nil
    @State private var showNew = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(extras) { e in
                        Button { editing = e } label: {
                            HStack {
                                Text(e.name).foregroundStyle(.primary)
                                Spacer()
                                Text(e.summary).font(.callout).foregroundStyle(.secondary).monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    .onDelete { idx in extras.remove(atOffsets: idx) }
                    .onMove { from, to in extras.move(fromOffsets: from, toOffset: to) }
                } footer: {
                    Text(String(localized: "点一项可以改名字和加价方式，左滑删除。"))
                }

                Section {
                    Button {
                        showNew = true
                    } label: {
                        Label(String(localized: "新增加价项"), systemImage: "plus.circle")
                    }
                    Button {
                        extras = QuoteStore.defaults
                    } label: {
                        Label(String(localized: "恢复默认"), systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle(String(localized: "加价项"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) {
                        QuoteStore.shared.save(extras)
                        dismiss()
                    }
                }
            }
            .sheet(item: $editing) { e in
                QuoteExtraForm(item: e) { updated in
                    if let i = extras.firstIndex(where: { $0.id == updated.id }) { extras[i] = updated }
                }
            }
            .sheet(isPresented: $showNew) {
                QuoteExtraForm(item: QuoteExtra(name: "", percent: 20, amount: 0)) { added in
                    extras.append(added)
                }
            }
        }
    }
}

struct QuoteExtraForm: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: QuoteExtra
    var onDone: (QuoteExtra) -> Void

    @State private var byPercent = true
    @State private var percentText = ""
    @State private var amountText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(String(localized: "名字")) {
                    TextField(String(localized: "比如 加急 / 商用 / 买断"), text: $item.name)
                }
                Section(String(localized: "怎么加价")) {
                    Picker(String(localized: "方式"), selection: $byPercent) {
                        Text(String(localized: "按比例")).tag(true)
                        Text(String(localized: "固定金额")).tag(false)
                    }
                    .pickerStyle(.segmented)

                    if byPercent {
                        HStack {
                            TextField(String(localized: "百分比"), text: $percentText)
                                .keyboardType(.numberPad).monospacedDigit()
                            Text("%").foregroundStyle(.secondary)
                        }
                    } else {
                        HStack {
                            Text("¥").foregroundStyle(.secondary)
                            TextField(String(localized: "金额"), text: $amountText)
                                .keyboardType(.decimalPad).monospacedDigit()
                        }
                    }
                }
            }
            .navigationTitle(String(localized: "加价项"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存")) {
                        var out = item
                        out.name = item.name.trimmingCharacters(in: .whitespaces)
                        if out.name.isEmpty { out.name = String(localized: "加价") }
                        if byPercent {
                            out.percent = Int(percentText) ?? 0
                            out.amount = 0
                        } else {
                            out.percent = 0
                            out.amount = Double(amountText) ?? 0
                        }
                        onDone(out)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(byPercent ? (Int(percentText) ?? 0) <= 0
                                       : (Double(amountText) ?? 0) <= 0)
                }
            }
            .onAppear {
                byPercent = item.percent != 0
                percentText = item.percent != 0 ? "\(item.percent)" : "20"
                amountText = item.amount > 0 ? String(format: "%.0f", item.amount) : ""
            }
        }
    }
}
