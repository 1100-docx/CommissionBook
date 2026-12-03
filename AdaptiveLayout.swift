//
//  AdaptiveLayout.swift
//  折叠屏 / 可变尺寸适配（2026-12-03 加，为 iPhone Duo 展开态）
//
//  ── 为什么要这个 ──
//  iOS 27 的 iPhone 设备档案里普遍带 `com.apple.CoreSimulator.display.resizableScene`
//  （连 iPhone 8 都有），所以「可改变尺寸」不能当折叠屏判据；但 Duo 展开后确实
//  是一块接近 iPad 宽的大屏。全屏页面如果老老实实按屏宽排版，会出现两件难看的事：
//    ① 一行字拉成一条长线，眼睛换行时找不到下一行开头；
//    ② 底部那颗「解锁」按钮横到离谱，手指都够不着（Duo 单手展开时更明显）。
//
//  所以给「单栏内容」一个可读宽度上限，超出就居中。窄屏（普通 iPhone 竖屏
//  ≈ 393pt）永远碰不到上限，等于原样不动。
//
//  ⚠️ 别往 List 上套这个东西 —— List 有自己的整宽背景和分割线，
//     套了会在两侧留出两块白边，比拉长更难看。List 交给系统处理。
//

import SwiftUI

enum AdaptiveLayout {
    /// 单栏内容（锁屏、卡片、表单）最大宽度
    static let readableWidth: CGFloat = 560
    /// 长文（隐私政策、帮助正文）宽一点更省滚动
    static let longTextWidth: CGFloat = 640
}

private struct ReadableWidth: ViewModifier {
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)      // 外层撑满，内层卡上限 → 自动居中
    }
}

extension View {
    /// 给单栏内容套一个可读宽度上限并居中（窄屏无影响）
    func readableWidth(_ maxWidth: CGFloat = AdaptiveLayout.readableWidth) -> some View {
        modifier(ReadableWidth(maxWidth: maxWidth))
    }
}
