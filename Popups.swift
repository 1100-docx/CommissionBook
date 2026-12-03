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

/// 推到「已交付」那一下的小庆祝。
///
/// ⚠️ 2026-12-03 修（逸风：「已交付小浮窗需要点击才会消失」→ 追问后定：「自动消失」）：
///    ① 原来 `onTapGesture` **只挂在背后那层黑底上** —— 卡片自己盖在它上面，
///       手指落在卡片上正好被吃掉，点半天没反应（人本能点的就是卡片）。
///       现在整块区域都能点：黑底、卡片、留白，点哪儿都是收掉。
///    ② 消失方式以**自动为主**：**两秒自己收掉**（定时器在 Ledger.swift 的
///       `.task(id: celebrate)` 里，那边才知道 celebrate 什么时候被置真）。
///       中途点一下可以提前收 —— 两条路都留着，别只留一条。
struct CelebrateOverlay: View {
    let label: String
    let done: () -> Void
    @State private var scale: CGFloat = 0.8

    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()

            VStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.green)
                Text(label)
                    .font(.headline)
                Text(String(localized: "点一下收起"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 26)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .scaleEffect(scale)
        }
        // 整块都能点 —— contentShape 把留白也算进可点区域
        .contentShape(Rectangle())
        .onTapGesture(perform: done)
        .onAppear {
            Haptics.fire(.medium)
            withAnimation(.spring(response: 0.34, dampingFraction: 0.66)) { scale = 1 }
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
