//
//  Quotes.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//
//  ⚠️ 2026-12-12 整页重做：**照安卓版重写**（筱樾要求）。
//     原来这一页只是个「总价 ÷ 份数」的小计算器，跟安卓那边画师向的
//     报价计算器完全不是一回事 —— 安卓有画什么/单价/张数/加价项/报价文本，
//     iOS 只有两个输入框。现在两端对齐：
//       · 画什么（头像 50 / 半身 100 / 全身 200 / 兽装全身 400，单价可改）
//       · 几张（1–99）
//       · 加价项：名字、数值、按比例还是固定金额**都画师自己定**，能增/改/删/恢复默认
//       · 出总价 + 明细
//       · 「复制报价文本」—— 一段能直接发给客户的话
//
//  ⚠️ 加价项存在 UserDefaults 的 `quoteExtras`，JSON 形状跟安卓 **一模一样**
//     （`[{"n":"加急","k":0,"v":30}]`）—— 两端换机时语义一致，但不进备份文件，
//     备份格式一个字节没动。
//

import SwiftUI
import UIKit

// MARK: - 加价项模型

/// 一条加价项 —— **画师自己定的**：叫什么、加多少、按比例还是固定金额。
///
/// `kind`：0 = 按比例（value 是百分数，30 就是 +30%）；1 = 固定金额（value 是元）。
/// 跟安卓 `QuoteExtra` 的字段顺序、含义完全一致。
struct QuoteExtra: Identifiable, Hashable {
    var name: String
    var kind: Int
    var value: Double

    var id: String { name }
    var isPercent: Bool { kind == 0 }

    /// 给界面看的一行小字：「+30%」/「+¥50」
    func label() -> String {
        isPercent ? "+\(cbMoneyNum(value))%" : "+\(cbMoney(value))"
    }

    /// 完整叫法：「按比例 +30%」/「固定金额 +¥50」
    func describe() -> String {
        (isPercent ? String(localized: "按比例 ") : String(localized: "固定金额 ")) + label()
    }
}

/// 没改过的时候用这三项（跟安卓同一套出厂值）
var cbDefaultQuoteExtras: [QuoteExtra] {
    [
        QuoteExtra(name: String(localized: "加急"), kind: 0, value: 30),
        QuoteExtra(name: String(localized: "商用授权"), kind: 0, value: 50),
        QuoteExtra(name: String(localized: "加背景"), kind: 0, value: 20),
    ]
}

/// 报价计算器的四种类型（名字 → 默认单价）
var cbQuoteTypes: [(String, Double)] {
    [
        (String(localized: "头像"), 50),
        (String(localized: "半身"), 100),
        (String(localized: "全身"), 200),
        (String(localized: "兽装全身"), 400),
    ]
}

// MARK: - 存取（跟安卓同一个键名、同一个 JSON 形状）

enum QuoteExtrasStore {
    static let key = "quoteExtras"

    /// 空 / 读坏了 → 用默认那三项（跟安卓 `loadQuoteExtras` 同一套兜底）
    static func load() -> [QuoteExtra] {
        guard let raw = UserDefaults.standard.string(forKey: key), !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return cbDefaultQuoteExtras }

        let parsed: [QuoteExtra] = arr.compactMap { o in
            let n = (o["n"] as? String) ?? ""
            guard !n.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            let k = (o["k"] as? Int) ?? 0
            let v = (o["v"] as? Double) ?? ((o["v"] as? Int).map(Double.init) ?? 0)
            return QuoteExtra(name: n, kind: k, value: v)
        }
        return parsed.isEmpty ? cbDefaultQuoteExtras : parsed
    }

    static func save(_ list: [QuoteExtra]) {
        let arr: [[String: Any]] = list.map { ["n": $0.name, "k": $0.kind, "v": $0.value] }
        guard let data = try? JSONSerialization.data(withJSONObject: arr),
              let raw = String(data: data, encoding: .utf8) else { return }
        UserDefaults.standard.set(raw, forKey: key)
    }
}

// MARK: - 报价文本

/// 一段能直接发给客户的话。安卓同名函数 `quoteText()` 逐行对齐。
func cbQuoteText(typeName: String, unit: Double, qty: Int,
                 extras: [QuoteExtra], total: Double) -> String {
    var lines: [String] = []
    lines.append("【报价】\(typeName) \(cbMoney(unit)) × \(qty) 张")
    if !extras.isEmpty {
        let items = extras.map { "\($0.name)\($0.label())" }.joined(separator: "、")
        lines.append(items + String(localized: "（已算进总价）"))
    }
    lines.append(String(localized: "合计 ") + cbMoney(total))
    lines.append("")
    lines.append(String(localized: "· 含 2 次小修改，大改另算"))
    lines.append(String(localized: "· 定金 50%，出草稿确认后付尾款"))
    lines.append(String(localized: "· 确认后大概 7 天内出草稿"))
    return lines.joined(separator: "\n")
}

// MARK: - 报价计算器

struct QuoteCalculatorView: View {
    @State private var typeIndex = 1
    @State private var unit = cbMoneyNum(100)
    @State private var qty = 1

    @State private var extraList: [QuoteExtra] = QuoteExtrasStore.load()
    @State private var picked: Set<String> = []
    @State private var editing = false
    @State private var toast: String?

    private let types = cbQuoteTypes

    private var unitValue: Double { Double(unit) ?? 0 }

    /// 选中的加价项（清单里被删掉的自然就不在里面了）
    private var chosen: [QuoteExtra] {
        extraList.filter { picked.contains($0.name) }
    }

    /// 先按比例加成（比例加在「单价 × 张数」上），再加固定金额
    private var total: Double {
        let percent = chosen.filter { $0.isPercent }.reduce(0) { $0 + $1.value } / 100
        let fixed = chosen.filter { !$0.isPercent }.reduce(0) { $0 + $1.value }
        return unitValue * Double(qty) * (1 + percent) + fixed
    }

    private var detail: String {
        var s = "\(types[typeIndex].0) × \(qty)"
        if !chosen.isEmpty {
            s += " · " + chosen.map { "\($0.name)\($0.label())" }.joined(separator: " / ")
        }
        return s
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                typeCard
                resultCard
                copyButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(localized: "报价计算器"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            QuoteExtrasSheet(list: extraList) { newList in
                extraList = newList
                QuoteExtrasStore.save(newList)
                // 清单里删掉的项，也要从「已选」里去掉 —— 不然它会一直算进总价
                let names = Set(newList.map(\.name))
                picked = picked.intersection(names)
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.black.opacity(0.78), in: Capsule())
                    .padding(.bottom, 28)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast)
    }

    // MARK: 画什么 / 单价 / 张数 / 加价项

    private var typeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "画什么"))
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 6) {
                ForEach(Array(types.enumerated()), id: \.offset) { i, t in
                    Button {
                        typeIndex = i
                        unit = cbMoneyNum(t.1)
                        tick()
                    } label: {
                        Text(t.0)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                typeIndex == i ? Color.accentColor : Color(.secondarySystemBackground),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                            )
                            .foregroundStyle(typeIndex == i ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(String(localized: "单价（可以自己改）"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Text("¥").foregroundStyle(.secondary)
                    TextField("0", text: $unit)
                        .keyboardType(.decimalPad)
                        .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "几张"))
                    .font(.subheadline.weight(.semibold))
                HStack(spacing: 6) {
                    stepButton("−", enabled: qty > 1) { if qty > 1 { qty -= 1 } }
                    Text("\(qty) 张")
                        .font(.headline)
                        .monospacedDigit()
                        .frame(minWidth: 62)
                    stepButton("+", enabled: qty < 99) { if qty < 99 { qty += 1 } }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(String(localized: "加价项（可多选）"))
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button {
                        tick()
                        editing = true
                    } label: {
                        Label(String(localized: "自己定"), systemImage: "slider.horizontal.3")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }

                if extraList.isEmpty {
                    Text(String(localized: "还没加价项 —— 点右上「自己定」加一个"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    // 跟安卓一样自动换行铺开
                    FlowChips(items: extraList.map { ("\($0.name) \($0.label())", picked.contains($0.name)) }) { idx in
                        // ⚠️ 按下标取，别拿标题去前缀匹配 —— 「加急」和「加急单」这种名字
                        //    会让 hasPrefix 撞车（2026-12-12 写的，避开这个坑）
                        guard extraList.indices.contains(idx) else { return }
                        let name = extraList[idx].name
                        if picked.contains(name) { picked.remove(name) } else { picked.insert(name) }
                        tick()
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: 结果

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "报价"))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
            Text(cbMoney(total))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.2), value: total)
            Text(detail)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.72)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private var copyButton: some View {
        Button {
            tick()
            let text = cbQuoteText(typeName: types[typeIndex].0, unit: unitValue,
                                   qty: qty, extras: chosen, total: total)
            UIPasteboard.general.string = text
            showToast(String(localized: "报价文本已复制 ✓"))
        } label: {
            Text(String(localized: "复制报价文本"))
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 16))
    }

    // MARK: 小零件

    private func stepButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            if enabled { tick() }
            action()
        } label: {
            Text(title)
                .font(.title3.weight(.semibold))
                .frame(width: 42, height: 42)
                .background(Color(.secondarySystemBackground), in: Circle())
                .foregroundStyle(enabled ? Color.primary : Color.secondary)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func tick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func showToast(_ s: String) {
        toast = s
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if toast == s { toast = nil }
        }
    }
}

// MARK: - 加价项编辑面板

/// 两种状态装在一个 Sheet 里：**列表**（增 / 改 / 删）和**表单**（填一条）。
/// 跟安卓 `QuoteExtrasSheet` 同一个结构 —— 安卓那边特意没做「Sheet 里再弹 Dialog」，
/// 套两层弹窗来回点会闪。
private struct QuoteExtrasSheet: View {
    let list: [QuoteExtra]
    let onChange: ([QuoteExtra]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var formOpen = false
    @State private var editIndex = -1          // -1 = 新加一条
    @State private var name = ""
    @State private var kind = 0
    @State private var value = ""

    private var valueV: Double { Double(value) ?? 0 }
    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && valueV > 0 }

    var body: some View {
        NavigationStack {
            Group {
                if formOpen { form } else { listView }
            }
            .navigationTitle(formOpen
                             ? (editIndex >= 0 ? String(localized: "改这一项") : String(localized: "加一项"))
                             : String(localized: "加价项"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) {
                        if formOpen { formOpen = false } else { dismiss() }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // ---------- 列表 ----------

    private var listView: some View {
        List {
            Section {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, e in
                    Button {
                        openForm(i)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).font(.subheadline.weight(.semibold))
                                Text(e.describe()).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "pencil").font(.footnote)
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            var nl = list
                            nl.remove(at: i)
                            onChange(nl)
                        } label: {
                            Label(String(localized: "删除"), systemImage: "trash")
                        }
                    }
                }
                if list.isEmpty {
                    Text(String(localized: "一条都还没有。点下面「添加一项」写第一条。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(String(localized: "叫什么、加多少、按比例还是固定金额 —— 都你自己定"))
                    .font(.caption2)
                    .textCase(nil)
            }

            Section {
                Button {
                    openForm(-1)
                } label: {
                    Text(String(localized: "添加一项")).font(.subheadline.weight(.semibold))
                }
                Button {
                    onChange(cbDefaultQuoteExtras)
                } label: {
                    Text(String(localized: "恢复默认那三项"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // ---------- 表单 ----------

    private var form: some View {
        Form {
            Section {
                TextField(String(localized: "叫什么"), text: $name)
                    .textInputAutocapitalization(.never)
            } header: {
                Text(String(localized: "写你实际会跟客户说的话就行（「急单」「买断」「加小人」…）"))
                    .font(.caption2)
                    .textCase(nil)
            }

            Section(String(localized: "怎么加")) {
                Picker("", selection: $kind) {
                    Text(String(localized: "按比例 %")).tag(0)
                    Text(String(localized: "固定金额 ¥")).tag(1)
                }
                .pickerStyle(.segmented)

                HStack(spacing: 6) {
                    Text(kind == 0 ? "%" : "¥").foregroundStyle(.secondary)
                    TextField(kind == 0 ? String(localized: "加百分之几")
                                        : String(localized: "加多少钱"),
                              text: $value)
                        .keyboardType(.decimalPad)
                        .monospacedDigit()
                }

                Text(kind == 0
                     ? String(localized: "例：单价 100、3 张、加急 30% → 100×3×(1+30%) = ") + cbMoney(390)
                     : String(localized: "例：固定 ") + cbMoney(50)
                       + String(localized: " —— 不管画几张、单价多少，都加这么多"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button {
                    guard canSave else { return }
                    let e = QuoteExtra(name: name.trimmingCharacters(in: .whitespaces),
                                       kind: kind, value: valueV)
                    var nl = list
                    if editIndex >= 0 { nl[editIndex] = e } else { nl.append(e) }
                    onChange(nl)
                    formOpen = false
                } label: {
                    Text(String(localized: "保存")).frame(maxWidth: .infinity)
                }
                .disabled(!canSave)
            }
        }
    }

    private func openForm(_ i: Int) {
        editIndex = i
        let e = i >= 0 ? list[i] : nil
        name = e?.name ?? ""
        kind = e?.kind ?? 0
        value = e.map { cbMoneyNum($0.value) } ?? ""
        formOpen = true
    }
}

// MARK: - 自动换行的 chip 组

/// 安卓那边是 `FlowRow`，SwiftUI 没有现成的 —— 用固定列数的网格近似：
/// chip 都很短（「加急 +30%」这种），两列或三列铺开，跟安卓观感一致。
private struct FlowChips: View {
    let items: [(String, Bool)]
    let onTap: (Int) -> Void

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 6)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                Button {
                    onTap(idx)
                } label: {
                    Text(item.0)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            item.1 ? Color.accentColor : Color(.tertiarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .foregroundStyle(item.1 ? Color.white : Color.primary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
