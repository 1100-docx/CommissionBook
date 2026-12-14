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
    // ⚠️ 2026-12-12：首行以前是硬编码中文（`"【报价】\(typeName) … × \(qty) 张"`），
    //    英文界面上会冒出中文。改成走资源 key，跟安卓 `script_quote_line` 对齐。
    lines.append(String(format: String(localized: "【报价】%1$@ %2$@ × %3$d 张"),
                        typeName, cbMoney(unit), qty))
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
    // 这屏是从设置里以 sheet 呈现的。以前它没被 NavigationStack 包起来，
    // 于是 `.navigationTitle` 和右上角「自己定」那颗工具栏按钮**根本不渲染** ——
    // 空清单那句「点右上『自己定』加一个」指向一个不存在的按钮，改加价项的入口等于断的。
    // 修法有两半：① Settings.swift 里给 `.calculator` 分支补 NavigationStack；
    //            ② 这里加一颗原生「完成」，不然进了 sheet 只能下滑关闭。
    @Environment(\.dismiss) private var dismiss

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
        // ⚠️ 2026-12-12 整屏改成**原生 Form**（筱樾要求：全部用原生组件，不要自己绘制）。
        //    以前这里是 ScrollView + VStack + 一堆自绘零件：
        //      · 「画什么」= 自己排一排 Button，再垫 RoundedRectangle 当选中态
        //      · 「几张」  = 自己画 −/+ 两颗圆形按钮
        //      · 「加价项」= 自绘 FlowChips 流式标签
        //      · 「报价」  = 自绘 LinearGradient 卡片
        //    现在换成系统组件：分段选择 Picker(.segmented)、张数 Stepper、
        //    加价项 Toggle、金额/结果 LabeledContent、复制走 Button + Label。
        //    好处不是「好看」，是**深浅色、动态字体、旁白、横屏、大字号全自动**，
        //    这些自绘的东西每一样都得自己补，而且总有一处漏。
        Form {
            Section(String(localized: "画什么")) {
                Picker(String(localized: "画什么"), selection: $typeIndex) {
                    ForEach(Array(types.enumerated()), id: \.offset) { i, t in
                        Text(t.0).tag(i)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: typeIndex) { _, i in
                    unit = cbMoneyNum(types[i].1)
                    tick()
                }

                LabeledContent(String(localized: "单价（可以自己改）")) {
                    HStack(spacing: 4) {
                        Text("¥").foregroundStyle(.secondary)
                        TextField("0", text: $unit)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                }

                Stepper(value: $qty, in: 1...99) {
                    HStack {
                        Text(String(localized: "几张"))
                        Spacer()
                        Text(String(format: String(localized: "%1$d 张"), qty))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: qty) { _, _ in tick() }
            }

            Section {
                ForEach(extraList) { e in
                    Toggle(isOn: onOff(e.name)) {
                        HStack {
                            Text(e.name)
                            Spacer()
                            Text(e.label()).foregroundStyle(.secondary)
                        }
                    }
                }
                if extraList.isEmpty {
                    Text(String(localized: "还没加价项 —— 点右上「自己定」加一个"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(String(localized: "加价项（可多选）"))
            }

            Section {
                LabeledContent(String(localized: "报价")) {
                    Text(cbMoney(total))
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.snappy(duration: 0.2), value: total)
                }
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    tick()
                    let text = cbQuoteText(typeName: types[typeIndex].0, unit: unitValue,
                                           qty: qty, extras: chosen, total: total)
                    UIPasteboard.general.string = text
                    showToast(String(localized: "报价文本已复制 ✓"))
                } label: {
                    Label(String(localized: "复制报价文本"), systemImage: "doc.on.doc")
                }
            }
        }
        .navigationTitle(String(localized: "报价计算器"))
        .navigationBarTitleDisplayMode(.inline)
        // 「自己定」放导航栏右上角 —— 原生位置，也正好对上空清单那句
        // 「点右上『自己定』加一个」（以前它是卡片里的一颗自绘按钮）
        .toolbar {
            // 原生「完成」放左上 —— sheet 的常规位置，跟这一屏其他 sheet 一致
            ToolbarItem(placement: .topBarLeading) {
                Button(String(localized: "完成")) { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    tick()
                    editing = true
                } label: {
                    Label(String(localized: "自己定"), systemImage: "slider.horizontal.3")
                }
            }
        }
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

    /// 某一项加价项的开关。`picked` 用名字当键，跟清单里的名字一一对应。
    private func onOff(_ name: String) -> Binding<Bool> {
        Binding(
            get: { picked.contains(name) },
            set: { on in
                if on { picked.insert(name) } else { picked.remove(name) }
                tick()
            }
        )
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
    @Environment(\.cbAccent) private var cbAccent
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
                                .foregroundStyle(cbAccent)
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

