//
//  Share.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 分享预览

struct SharePreviewView: View {
    let item: Commission
    let mode: AppMode
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                RoundedRectangle(cornerRadius: 16).fill(Color.accentColor.opacity(0.1))
                    .frame(height: 240)
                    .overlay {
                        VStack(spacing: 8) {
                            Text(item.artist.isEmpty ? mode.otherBlank : item.artist).font(.headline)
                            Text(item.title).font(.title3.bold())
                            Text(cbMoney(item.total)).font(.largeTitle.bold()).monospacedDigit()
                            Text(item.status.label).font(.caption).foregroundStyle(item.status.color)
                            Text("筱樾").font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                Text(String(localized: "长按图片可以保存或分享")).font(.caption).foregroundStyle(.secondary)
            }
            .padding().navigationTitle(String(localized: "分享卡"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
