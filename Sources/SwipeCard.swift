//
//  SwipeCard.swift  ·  卡片左右滑动出按钮
//
//  照 3.9.48 的样子：露出来的是**圆形图标 + 下面一行小字**，不是整块长条。
//
//    · 往右滑 → 左边露出：归档 · 催交稿话术 · 分享（从左到右）
//    · 往左滑 → 右边露出：删除 · 退回 · 推进（从左到右）
//
//  拖到底时，**贴着屏幕边那一颗会被拉长**（圆形被撑成胶囊），松手自动执行：
//    · 右滑到底 → 归档（最左那颗）拉长 → 自动归档
//    · 左滑到底 → 推进（最右那颗）拉长 → 自动推进一档
//

import SwiftUI

// MARK: - 一个动作

struct SwipeAction: Identifiable {
    let id: String
    let title: String
    let icon: String
    let fill: Color          // 圆形底色
    /// 拖到底时是否被拉长并自动触发
    var stretches: Bool = false
    let run: () -> Void
}

// MARK: - 卡片容器

struct SwipeCard<Content: View>: View {
    /// 右滑露出（从左到右；**第一颗贴屏幕左边**，拖到底由它拉长）
    var leading: [SwipeAction] = []
    /// 左滑露出（从左到右；**最后一颗贴屏幕右边**，拖到底由它拉长）
    var trailing: [SwipeAction] = []
    var onTap: (() -> Void)? = nil
    /// 只给离屏渲染用：摆成「已经滑开」的样子截图。App 里永远是 0
    var initialOffset: CGFloat = 0
    @ViewBuilder var content: () -> Content

    private static var slotW: CGFloat { 62 }
    private static var armOver: CGFloat { 56 }

    @State private var offset: CGFloat = 0
    @State private var dragging = false
    @State private var armedLead = false
    @State private var armedTrail = false

    private var leadReveal: CGFloat { CGFloat(leading.count) * Self.slotW }
    private var trailReveal: CGFloat { CGFloat(trailing.count) * Self.slotW }

    // 超出的部分全给「贴屏幕边那颗」
    private var leadExtra: CGFloat { max(0, offset - leadReveal) }
    private var trailExtra: CGFloat { max(0, -offset - trailReveal) }

    var body: some View {
        ZStack {
            leadingRow
            trailingRow
            card
        }
        .clipped()
        .animation(dragging ? nil : .spring(response: 0.30, dampingFraction: 0.84), value: offset)
        .onAppear { if initialOffset != 0 { offset = initialOffset } }
    }

    // MARK: 右滑那排（从屏幕左边往右铺）

    private var leadingRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(leading.enumerated()), id: \.element.id) { i, a in
                button(a,
                       extra: (a.stretches && i == 0) ? leadExtra : 0,
                       active: (a.stretches && i == 0) && leadExtra > 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(offset > 1 ? 1 : 0)
    }

    // MARK: 左滑那排（靠屏幕右边）

    private var trailingRow: some View {
        HStack(spacing: 0) {
            ForEach(Array(trailing.enumerated()), id: \.element.id) { i, a in
                let last = (i == trailing.count - 1)
                button(a,
                       extra: (a.stretches && last) ? trailExtra : 0,
                       active: (a.stretches && last) && trailExtra > 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .opacity(offset < -1 ? 1 : 0)
    }

    // MARK: 一颗按钮（圆形 + 下面一行字）

    private func button(_ a: SwipeAction, extra: CGFloat, active: Bool) -> some View {
        Button {
            close()
            Haptics.tick()
            a.run()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: a.icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 50 + extra, height: 50)
                    .background(a.fill, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
                Text(a.title)
                    .font(.system(size: 11))
                    .foregroundStyle(CBColor.textSecond)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(width: Self.slotW + extra)
            .scaleEffect(active ? 1.02 : 1)
        }
        .buttonStyle(.plain)
    }

    // MARK: 卡片本体

    private var card: some View {
        content()
            .background(CBColor.card)
            .contentShape(Rectangle())
            .offset(x: offset)
            .simultaneousGesture(drag)
            .onTapGesture {
                if offset != 0 { close() } else { onTap?() }
            }
    }

    // MARK: 手势

    private var drag: some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { v in
                dragging = true
                offset = rubber(v.translation.width)
                let nowLead = offset > leadReveal + Self.armOver
                let nowTrail = -offset > trailReveal + Self.armOver
                if nowLead != armedLead || nowTrail != armedTrail {
                    armedLead = nowLead
                    armedTrail = nowTrail
                    if nowLead || nowTrail { Haptics.tick() }
                }
            }
            .onEnded { _ in
                dragging = false
                finish()
            }
    }

    private func rubber(_ raw: CGFloat) -> CGFloat {
        let hi = leadReveal + Self.armOver + 30
        let lo = -(trailReveal + Self.armOver + 30)
        if raw > hi { return hi + (raw - hi) * 0.16 }
        if raw < lo { return lo + (raw - lo) * 0.16 }
        return raw
    }

    private func finish() {
        // ① 右滑到底 → 归档
        if offset > leadReveal + Self.armOver,
           let a = leading.first(where: { $0.stretches }) {
            close(); Haptics.success(); a.run(); return
        }
        // ② 左滑到底 → 推进
        if -offset > trailReveal + Self.armOver,
           let a = trailing.last(where: { $0.stretches }) {
            close(); Haptics.tick(); a.run(); return
        }
        // ③ 没到底：过半停住，否则弹回
        if offset > leadReveal / 2 {
            offset = leadReveal
        } else if -offset > trailReveal / 2 {
            offset = -trailReveal
        } else {
            offset = 0
        }
        armedLead = false
        armedTrail = false
    }

    private func close() {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) { offset = 0 }
        armedLead = false
        armedTrail = false
    }
}
