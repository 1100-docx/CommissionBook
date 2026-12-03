//
//  YearReport.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 年度报表

struct YearReportView: View {
    let items: [Commission]
    let mode: AppMode
    @Environment(\.dismiss) private var dismiss
    private var year: Int { Calendar.current.component(.year, from: .now) }
    private var yearItems: [Commission] { items.filter { Calendar.current.component(.year, from: $0.date) == year } }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("\(year) 年").font(.title.bold())
                    HStack(spacing: 30) {
                        VStack { Text("\(yearItems.count)").font(.title.bold()); Text("单").font(.caption) }
                        VStack { Text(cbMoney(yearItems.reduce(0) { $0 + $1.total })).font(.title.bold()); Text("总额").font(.caption) }
                    }
                    Text(String(localized: "筱樾 · 约稿账本")).font(.caption).foregroundStyle(.tertiary)
                }
                .padding().frame(maxWidth: .infinity)
            }
            .navigationTitle(String(localized: "年度战绩"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
