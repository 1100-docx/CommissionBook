//
//  NudgeSheet.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 催一催

struct NudgeSheetView: View {
    let item: Commission
    let mode: AppMode
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Image(systemName: "bell.badge").font(.system(size: 44)).foregroundStyle(.orange)
                Text(String(localized: "催一催")).font(.headline)
                Text(item.artist.isEmpty ? mode.otherBlank : item.artist)
                Text(item.title).foregroundStyle(.secondary)
                Button(String(localized: "复制提醒文案")) {
                    UIPasteboard.general.string = String(localized: "你好，「\(item.title)」方便看一下进度吗？谢谢～")
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding().navigationTitle(String(localized: "催一催"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }
}
