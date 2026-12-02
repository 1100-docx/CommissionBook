//
//  CBEditor.swift   ·   新增 / 编辑一条（重建版）
//
//  字段顺序照安卓表单：对方 → 画什么 → 总价 / 已付 → 状态 → 下单日 / 截止日 + 时段
//  → 使用权 → 备注。图片、水印放后续版本（需要 PhotosUI 那一套）。
//

import SwiftUI

struct EditorView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    let existing: Commission?

    @State private var draft: Commission
    @State private var hasDeadline: Bool
    @State private var confirmDelete = false

    init(item: Commission?) {
        existing = item
        let base = item ?? {
            var c = Commission()
            c.mode = .buyer
            return c
        }()
        _draft = State(initialValue: base)
        _hasDeadline = State(initialValue: base.deadline != nil)
    }

    private var isNew: Bool { existing == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(Terms.otherBlank(app.mode), text: $draft.artist)
                        .textInputAutocapitalization(.never)
                    TextField(String(localized: "画什么"), text: $draft.title)
                }

                Section {
                    HStack {
                        Text(String(localized: "总价"))
                        Spacer()
                        TextField("0", value: $draft.total, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    HStack {
                        Text(Terms.paid(app.mode))
                        Spacer()
                        TextField("0", value: $draft.deposit, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .monospacedDigit()
                    }
                    if draft.unpaid > 0 {
                        HStack {
                            Text(Terms.unpaid(app.mode))
                            Spacer()
                            Text(Money.text(draft.unpaid)).foregroundStyle(.orange).monospacedDigit()
                        }
                    }
                } footer: {
                    Text(String(localized: "已付那格填 0 就是一分没付"))
                        .font(.caption2)
                }

                Section(String(localized: "进度")) {
                    Picker(String(localized: "状态"), selection: $draft.status) {
                        ForEach(CommissionStatus.allCases) { s in
                            Text(Terms.status(s, app.mode)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    DatePicker(String(localized: "下单日期"), selection: $draft.date, displayedComponents: .date)
                    Toggle(String(localized: "有截止日期"), isOn: $hasDeadline.animation())
                    if hasDeadline {
                        DatePicker(String(localized: "截止日期"),
                                   selection: Binding(
                                       get: { draft.deadline ?? Date().addingTimeInterval(86400 * 3) },
                                       set: { draft.deadline = $0 }),
                                   displayedComponents: .date)
                        Picker(String(localized: "交付时段"), selection: Binding(
                            get: { draft.slotKind },
                            set: { draft.slot = $0.rawValue })) {
                            ForEach(DeliverySlot.allCases) { s in
                                Text(s == .none ? String(localized: "未指定") : s.label).tag(s)
                            }
                        }
                    }
                }

                Section(String(localized: "使用权")) {
                    Picker(String(localized: "使用权"), selection: Binding(
                        get: { draft.usageRight },
                        set: { draft.usage = $0.rawValue })) {
                        ForEach(UsageRight.allCases) { u in
                            Text(u.label).tag(u)
                        }
                    }
                }

                PhotoSectionView(item: $draft)

                Section(String(localized: "备注 / 联系方式")) {
                    TextEditor(text: $draft.note)
                        .frame(minHeight: 70)
                        .font(.callout)
                    if !app.phrases.isEmpty {
                        Menu(String(localized: "插入常用语")) {
                            ForEach(app.phrases, id: \.self) { p in
                                Button(p) {
                                    draft.note = draft.note.isEmpty ? p : draft.note + "\n" + p
                                }
                            }
                        }
                        .font(.footnote)
                    }
                }

                if !isNew {
                    Section {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            HStack { Spacer(); Text(String(localized: "删除")); Spacer() }
                        }
                    }
                }
            }
            .navigationTitle(isNew ? Terms.newRecord(app.mode) : Terms.editRecord(app.mode))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "保存")) { save() }
                        .fontWeight(.semibold)
                }
            }
            .confirmationDialog(String(localized: "删了就找不回来了"),
                                isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(String(localized: "删除"), role: .destructive) {
                    if let id = existing?.id { app.delete([id]) }
                    dismiss()
                }
                Button(String(localized: "取消"), role: .cancel) {}
            }
            .onAppear {
                draft.mode = app.mode
                if draft.status == .quoting, draft.deposit > 0 { draft.status = .depositPaid }
            }
        }
    }

    private func save() {
        if !hasDeadline { draft.deadline = nil }
        draft.artist = draft.artist.trimmingCharacters(in: .whitespaces)
        draft.title  = draft.title.trimmingCharacters(in: .whitespaces)
        if draft.total < draft.deposit { draft.deposit = draft.total }
        app.upsert(draft)
        dismiss()
    }
}
