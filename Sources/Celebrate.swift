//
//  Celebrate.swift  ·  推进到「已交付」那一下的小庆祝
//
//  照安卓 `CelebrateOverlay`：圆底打勾 + 一圈碎光往外飘，950ms 后自己消失，
//  点一下屏幕也能提前收掉。做它的理由是他那句「界面出现/消失别硬切」——
//  顺手让「做完一件事」有个交代，而不是静默变个状态。
//

import SwiftUI

struct CelebrateOverlay: View {
    let show: Bool
    var label: String = String(localized: "已交付")
    var onDone: () -> Void

    @State private var t: CGFloat = 0

    var body: some View {
        Group {
            if show { content } else { EmptyView() }
        }
    }

    private var content: some View {
        // 出现：前 35% 从 0.70 弹到 1
        let pop = min(max(t / 0.35, 0), 1)
        let scale = 0.70 + 0.30 * (1 - (1 - pop) * (1 - pop))
        let fade = (1 - min(max(t / 0.55, 0), 1)) * 0.55 + 0.25

        return ZStack {
            Color.black.opacity(0.10 * Double(fade))
                .ignoresSafeArea()

            sparks

            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(CBColor.card)
                        .frame(width: 96, height: 96)
                    Image(systemName: "checkmark")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(stageColor(.delivered))
                }
                Text(label)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CBColor.textPrimary)
            }
            .scaleEffect(scale)
            .opacity(Double(pop))
        }
        .contentShape(Rectangle())
        .onTapGesture { onDone() }
        .onAppear {
            t = 0
            Haptics.success()
            withAnimation(.linear(duration: 0.95)) { t = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.06) { onDone() }
        }
    }

    /// 12 颗碎光沿 12 个方向往外飘、同时淡掉
    private var sparks: some View {
        let ease = 1 - (1 - t) * (1 - t)
        return ZStack {
            ForEach(0..<12, id: \.self) { i in
                Circle()
                    .fill(i % 2 == 0 ? CBColor.accent : CBColor.green)
                    .frame(width: 11 * (1 - t * 0.5), height: 11 * (1 - t * 0.5))
                    .opacity(Double((1 - t) * 0.85))
                    .offset(
                        x: cos(Double(i) * 30 * .pi / 180) * Double(48 + 88 * ease),
                        y: sin(Double(i) * 30 * .pi / 180) * Double(48 + 88 * ease)
                    )
            }
        }
        .frame(width: 240, height: 240)
    }
}
