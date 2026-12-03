//
//  Quotes.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 小工具页

struct QuoteCalculatorView: View {
    @State private var price = ""
    @State private var count = "1"
    private var each: Double {
        (Double(price) ?? 0) / max(1, Double(count) ?? 1)
    }
    var body: some View {
        Form {
            Section(String(localized: "总价")) { TextField("¥", text: $price).keyboardType(.decimalPad) }
            Section(String(localized: "分成几份")) { TextField("1", text: $count).keyboardType(.numberPad) }
            Section(String(localized: "每份")) { Text(cbMoney(each)).font(.title2.bold()).monospacedDigit() }
        }
        .navigationTitle(String(localized: "报价计算"))
    }
}
