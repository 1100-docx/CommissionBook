//
//  Unpaid.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 未结清单

struct UnpaidView: View {
    let items: [Commission]
    let mode: AppMode
    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView(mode.unpaidNoneWord, systemImage: "checkmark.circle",
                                       description: Text(String(localized: "没有待结的款项")))
            }
            ForEach(items) { c in
                HStack {
                    VStack(alignment: .leading) {
                        Text(c.title).font(.subheadline.bold())
                        Text(c.artist.isEmpty ? mode.otherBlank : c.artist)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(cbMoney(c.unpaid)).foregroundStyle(.red).monospacedDigit()
                }
            }
        }
        .navigationTitle(String(localized: "未结清单"))
    }
}
