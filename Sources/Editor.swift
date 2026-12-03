//
//  Editor.swift  ·  新增 / 编辑一单
//
//  金额用 decimalPad（安卓老坑：numberPad 没有小数点键，¥8.75 敲不出来）。
//  中文输入框关掉首字母自动大写（老坑：拼音首字母被吃）。
//

import SwiftUI

struct EditorSheet: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let original: Commission?

    @State private var draft: Commission = Commission()
    @State private var totalText = ""
    @State private var depositText = ""
    @State private var hasDeadline = false
    @State private var ready = false

    private var mode: AppMode { store.mode }
    private var isNew: Bool { original == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row(String(localized: "画师名")) {
                        TextField(Terms.otherBlank(mode), text: $draft.artist)
                            .multilineTextAlignment(.trailing)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                    }
                    row(String(localized: "内容")) {
                        TextField(String(localized: "半身 / 头像…"), text: $draft.title)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section {
                    row(String(localized: "总价")) {
                        TextField("0", text: $totalText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    row(Terms.paid(mode)) {
                        TextField("0", text: $depositText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    row(String(localized: "还差")) {
                        Text(Money.text(max(parse(totalText) - parse(depositText), 0)))
                            .foregroundStyle(CBColor.orange)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }

                Section {
                    Picker(String(localized: "进度"), selection: $draft.status) {
                        ForEach(CommissionStatus.allCases) { s in
                            Text(Terms.status(s, mode)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    DatePicker(String(localized: "下单日"), selection: $draft.date, displayedComponents: .date)
                    Toggle(String(localized: "设截止日"), isOn: $hasDeadline)
                    if hasDeadline {
                        DatePicker(String(localized: "截止日"),
                                   selection: Binding(get: { draft.deadline ?? Date() },
                                                      set: { draft.deadline = $0 }),
                                   displayedComponents: .date)
                    }
                }

                Section {
                    Picker(String(localized: "使用权"), selection: Binding(
                        get: { draft.usageRight },
                        set: { draft.usage = $0.rawValue }
                    )) {
                        ForEach(UsageRight.allCases) { u in
                            Text(u.label).tag(u)
                        }
                    }
                    Picker(String(localized: "交付时段"), selection: Binding(
                        get: { draft.slotKind },
                        set: { draft.slot = $0.rawValue }
                    )) {
                        ForEach(DeliverySlot.allCases) { s in
                            Text(s.label.isEmpty ? String(localized: "不限") : s.label).tag(s)
                        }
                    }
                }

                Section {
                    TextField(String(localized: "备注"), text: $draft.note, axis: .vertical)
                        .lineLimit(2...6)
                }
            }
            .scrollContentBackground(.hidden)
            .background(CBColor.bg)
            .navigationTitle(isNew ? Terms.newRecord(mode) : String(localized: "编辑"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "保存")) { save() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear(perform: prepare)
    }

    private func row<C: View>(_ label: String, @ViewBuilder content: () -> C) -> some View {
        HStack {
            Text(label)
            Spacer()
            content()
        }
    }

    private func prepare() {
        guard !ready else { return }
        ready = true
        if let o = original {
            draft = o
            totalText = o.total == 0 ? "" : String(format: "%g", o.total)
            depositText = o.deposit == 0 ? "" : String(format: "%g", o.deposit)
            hasDeadline = o.deadline != nil
        } else {
            draft = Commission()
            draft.mode = store.mode
            draft.date = Date()
            hasDeadline = false
        }
    }

    private func parse(_ s: String) -> Double {
        Double(s.replacingOccurrences(of: "，", with: "").replacingOccurrences(of: ",", with: "")) ?? 0
    }

    private func save() {
        draft.total = parse(totalText)
        draft.deposit = parse(depositText)
        if !hasDeadline { draft.deadline = nil }
        draft.mode = store.mode
        store.upsert(draft)
        Haptics.tick()
        dismiss()
    }
}
