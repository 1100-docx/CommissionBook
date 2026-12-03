//
//  Popups.swift
//
//  从原版 Views*.swift 按功能拆出来的（2026-12-03 拆，逻辑一行没改）。
//

import SwiftUI
import Charts
import PhotosUI
import UniformTypeIdentifiers

// MARK: - 小弹层

struct CelebrateOverlay: View {
    let label: String
    let done: () -> Void
    @State private var scale: CGFloat = 0.8
    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea().onTapGesture(perform: done)
            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 48)).foregroundStyle(.green)
                Text(label).font(.headline)
            }
            .padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(scale).onAppear { withAnimation(.spring) { scale = 1 } }
        }
    }
}

struct ConfirmPopup: View {
    let title: String
    let message: String
    let confirm: () -> Void
    let cancel: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.3).ignoresSafeArea().onTapGesture(perform: cancel)
            VStack(spacing: 16) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    Button(String(localized: "取消"), action: cancel).buttonStyle(.bordered)
                    Button(String(localized: "确定"), role: .destructive, action: confirm).buttonStyle(.borderedProminent)
                }
            }
            .padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

/// 合计金额的滚动数字（重建版）。数值变化时旧数字滑出、新数字滑入。
struct RollingMoney: View {
    let value: Double
    var fontSize: CGFloat = 20
    var color: Color = .primary

    @State private var displayed: Double = 0

    var body: some View {
        Text(cbMoney(displayed))
            .font(.system(size: fontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(color)
            .monospacedDigit()
            .id(displayed)
            .transition(.move(edge: .top).combined(with: .opacity))
            .onAppear { displayed = value }
            .onChange(of: value) { _, newValue in
                withAnimation(.easeOut(duration: 0.3)) { displayed = newValue }
            }
            .accessibilityLabel("合计金额")
    }
}


// MARK: - 补齐：原始 Views.swift 引用的辅助符号

/// 7 天内 ≥3 单的那句提醒
struct CrowdNote: View {
    let count: Int
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill").foregroundStyle(.orange)
            Text(String(localized: "最近 7 天有 \(count) 单，忙不过来记得歇歇～"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// 右滑那颗橙色按钮的标题（跟着模式走）
