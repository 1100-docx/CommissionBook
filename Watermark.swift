//
//  Watermark.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

struct WatermarkOverlay: View {
    let style: WatermarkStyle
    var body: some View {
        VStack(spacing: 40) {
            ForEach(0..<5, id: \.self) { _ in
                HStack(spacing: 30) {
                    ForEach(0..<3, id: \.self) { _ in
                        Text(style.text)
                            .font(.caption)
                            .foregroundStyle(Watermark.color(style.colorArgb).opacity(style.percent / 100))
                            .rotationEffect(.degrees(-25))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct WatermarkPreviewCard: View {
    let text: String
    let colorArgb: Int
    let percent: Double
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.15))
                .frame(height: 90)
            if !text.isEmpty {
                WatermarkOverlay(style: WatermarkStyle(text: text, colorArgb: colorArgb, percent: percent))
            }
        }
    }
}
