//
//  SwipeCard.swift  ·  卡片左右滑动出按钮
//
//  交互口径（这次定的）：
//    · 卡片往**右**滑 → 左边露出 3 颗：催稿话术 · 分享 · 归档
//    · 卡片往**左**滑 → 右边露出 3 颗：推进 · 退回 · 删除
//    · 右滑到底（超出三颗的宽度）→ **归档那颗被拉长**，松手自动归档
//    · 左滑到底 → **推进那颗被拉长**，松手自动推进到下一档
//
//  拉长的那颗永远贴着卡片边（右滑是最后一颗、左滑是第一颗），
//  所以「越拖越长、松手就生效」这件事在视觉上是有方向的。
//

import SwiftUI

// MARK: - 一个动作

struct SwipeAction: Identifiable {
    let id: String
    let title: String
    let icon: String
    let tint: Color          // 图标 + 文字颜色
    let fill: Color          // 底块颜色
    /// 拖到底时是否被拉长并自动触发
    var stretches: Bool = false
    let run: () -> Void
}

// MARK: - 卡片容器

struct SwipeCard<Content: View>: View {
    /// 右滑露出（顺序 = 从左到右，最后一颗贴卡片）
    var leading: [SwipeAction] = []
    /// 左滑露出（顺序 = 从左到右，第一颗贴卡片）
    var trailing: [SwipeAction] = []
    var onTap: (() -> Void)? = nil
    /// 只给离屏渲染用：把卡片摆成「已经滑开」的样子截个图。App 里永远是 0。
    var initialOffset: CGFloat = 0
    @ViewBuilder var content: () -> Content

    private static var buttonW: CGFloat { 68 }
    /// 拖到「三颗宽 + 这一截」才算到底
    private static var armOver: CGFloat { 58 }

    @State private var offset: CGFloat = 0
    @State private var dragging = false
    @State private var armed = false

    private var leadReveal: CGFloat { CGFloat(leading.count) * Self.buttonW }
    private var trailReveal: CGFloat { CGFloat(trailing.count) * Self.buttonW }
    private var armAt: CGFloat { leadReveal + Self.armOver }

    // 超出三颗宽度的部分 → 给「拉长那颗」
    private var leadExtra: CGFloat { max(0, offset - leadReveal) }
    private var trailExtra: CGFloat { max(0, -offset - trailReveal) }

    var body: some View {
        ZStack {
            leadingRow
            trailingRow
            card
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(dragging ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: offset)
        .onAppear { if initialOffset != 0 { offset = initialOffset } }
    }

    // MARK: 右滑那排（贴左）

    private var leadingRow: some View {
        HStack(spacing: 4) {
            ForEach(leading) { a in
                button(a, extra: a.stretches ? leadExtra : 0,
                       active: a.stretches && leadExtra > 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(offset > 1 ? 1 : 0)
        .padding(.leading, 0)
    }

    // MARK: 左滑那排（贴右）

    private var trailingRow: some View {
        HStack(spacing: 4) {
            ForEach(trailing) { a in
                button(a, extra: a.stretches ? trailExtra : 0,
                       active: a.stretches && trailExtra > 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .opacity(offset < -1 ? 1 : 0)
    }

    // MARK: 一颗按钮

    private func button(_ a: SwipeAction, extra: CGFloat, active: Bool) -> some View {
        Button {
            close()
            a.run()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: a.icon)
                    .font(.system(size: 17, weight: .semibold))
                Text(a.title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? Color.white : a.tint)
            .frame(width: Self.buttonW + extra)
            .frame(maxHeight: .infinity)
            .background(active ? a.fill : a.fill.opacity(0.18),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: 卡片本体

    private var card: some View {
        content()
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .offset(x: offset)
            .simultaneousGesture(drag)
            .onTapGesture {
                if offset != 0 { close() } else { onTap?() }
            }
    }

    // MARK: 手势

    private var drag: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { v in
                dragging = true
                let raw = v.translation.width
                // 滑到顶之后加阻尼，别让卡片飞出屏幕
                offset = rubber(raw)
                let nowArmed = (offset > armAt) || (-offset > trailReveal + Self.armOver)
                if nowArmed != armed {
                    armed = nowArmed
                    Haptics.tick()
                }
            }
            .onEnded { _ in
                dragging = false
                finish()
            }
    }

    private func rubber(_ raw: CGFloat) -> CGFloat {
        let limit = armAt + 34
        let trailLimit = trailReveal + Self.armOver + 34
        if raw > limit {
            return limit + (raw - limit) * 0.18
        }
        if raw < -trailLimit {
            return -trailLimit + (raw + trailLimit) * 0.18
        }
        return raw
    }

    private func finish() {
        // ① 右滑到底 → 触发归档那颗
        if offset > armAt, let a = leading.first(where: { $0.stretches }) {
            close()
            Haptics.success()
            a.run()
            return
        }
        // ② 左滑到底 → 触发推进那颗
        if -offset > trailReveal + Self.armOver, let a = trailing.first(where: { $0.stretches }) {
            close()
            Haptics.tick()
            a.run()
            return
        }
        // ③ 没到底：过半就停在露出态，否则弹回
        if offset > leadReveal / 2 {
            offset = leadReveal
        } else if -offset > trailReveal / 2 {
            offset = -trailReveal
        } else {
            offset = 0
        }
        armed = false
    }

    private func close() {
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { offset = 0 }
        armed = false
    }
}
