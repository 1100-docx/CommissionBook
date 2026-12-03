//
//  SettingsSearch.swift
//  设置页的搜索
//
//  ⚠️ 2026-12-03 加（逸风：「给主页，画师/客户页，设置页加上搜索」）。
//
//  为什么不走「就地过滤 / 滚到那一行」那条路：
//    设置页那 400 行是一整块手写的 List —— 每一节的行都不一样（开关、分段选择器、
//    打开子页的按钮、纯文字诊断行）。在不动它的前提下既过滤不了、也没法可靠地
//    滚到某一行（List 里的行 id 在 Section / NavigationLink 里不稳定）。
//
//  这里的做法：搜索时盖一层结果面板，面板里给的**就是能用的控件本身** ——
//  开关能直接拨、选择器能直接选、子页能直接开。不用跳转、不用滚动，
//  搜完当场就能改。设置页主体一行都不用动。
//

import SwiftUI

// MARK: - 一条搜索结果

enum SettingsSearchKind {
    /// 直接能拨的开关
    case toggle(Binding<Bool>)
    /// 分段选择器（外观 / 使用模式 / 震感这种）
    case segment(Binding<String>, options: [(value: String, label: String)])
    /// 时间选择（提醒时间那一行）
    case time(Binding<Date>)
    /// 只读信息（版本、作者、备份文件夹这种诊断行 —— 看得到、改不了）
    case info(value: String)
    /// 点开就跳过去（子页 / 系统设置 / 系统弹窗）
    case open(() -> Void)
}

struct SettingsSearchEntry: Identifiable {
    let id: String
    /// 显示的名字（已本地化）
    let title: String
    /// 它原来在哪一节（结果里当小标题，让人知道这东西在设置里的位置）
    let section: String
    /// 额外的搜索词（同义词、俗称）—— **不显示**，所以不用进语言包
    let keywords: String
    let kind: SettingsSearchKind

    func matches(_ q: String) -> Bool {
        title.localizedCaseInsensitiveContains(q)
            || section.localizedCaseInsensitiveContains(q)
            || keywords.localizedCaseInsensitiveContains(q)
    }
}

// MARK: - 结果面板

struct SettingsSearchResults: View {
    let entries: [SettingsSearchEntry]
    let query: String
    /// 点了某条之后要收起搜索（先把搜索收了，再弹 Sheet，不然 Sheet 会被吞）
    let onPick: () -> Void

    private var hits: [SettingsSearchEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return entries.filter { $0.matches(q) }
    }

    var body: some View {
        Group {
            if hits.isEmpty {
                ContentUnavailableView.search(text: query)
            } else {
                List {
                    ForEach(hits) { e in
                        Section {
                            row(e)
                        } header: {
                            Text(e.section)
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .background(Color(.systemGroupedBackground))
    }

    @ViewBuilder
    private func row(_ e: SettingsSearchEntry) -> some View {
        switch e.kind {
        case .toggle(let binding):
            Toggle(e.title, isOn: binding)

        case .segment(let binding, let options):
            VStack(alignment: .leading, spacing: 9) {
                Text(e.title)
                    .font(.subheadline.weight(.medium))
                Picker("", selection: binding) {
                    ForEach(options, id: \.value) { o in
                        Text(o.label).tag(o.value)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(.vertical, 3)

        case .info(let value):
            LabeledContent(e.title, value: value)
                .font(.callout)

        case .time(let binding):
            DatePicker(e.title, selection: binding, displayedComponents: .hourAndMinute)
                .padding(.vertical, 3)

        case .open(let action):
            Button {
                onPick()
                // ⚠️ 等搜索栏收完再弹 —— 同一个 tick 里要 Sheet 会被系统吞
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { action() }
            } label: {
                HStack {
                    Text(e.title)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
