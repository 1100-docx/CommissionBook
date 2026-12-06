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

/// 推到「已交付」那一下的小庆祝。**照安卓 `Extras.kt` 的 `CelebrateOverlay` 一比一重做**
/// （2026-12-06，逸风：「iOS 版已交付动画也按照 Android 版的来吧」）。
///
/// 安卓那版做了什么（逐条对上，别自己改参数）：
///   · 总进度 t 线性走 **950 毫秒**，走完再等 110 毫秒才收 —— 合计约 1.06 秒
///   · 出现：前 **35%** 的时间里从 0.70 弹到 1（`0.70 + 0.30 × (1-(1-pop)²)`），
///     透明度直接等于 pop（所以是一起淡入的，不是先透明再放大）
///   · 背后的淡黑：`0.10 × fade`，fade 从 0.80 收到 0.25（也就是越到后面底层越清楚）
///   · 碎光：**12 颗**，每 30° 一颗往外飘，半径 `0.16→0.46 × 短边`，
///     圆点半径 `5.5 × (1 - t/2)`，透明度 `(1-t) × 0.85`，颜色在冰蓝深浅两色间交替
///   · 中间：96 的圆底 + 64 的**空心**勾（`checkmark.circle`），勾用已交付的绿
///   · 刚开始震一下轻的（安卓 `lightTick`），点屏幕任何地方可以提前收掉
///
/// ⚠️ 跟原来 iOS 那版的差别（都是「照安卓」的必然结果）：
///    ① 原来是**材质卡片 + 一行「点一下收起」+ 实心绿勾**，现在是圆底空心勾，
///       没有卡片、没有提示字 —— 安卓就是干净的一个圆。
///    ② 原来靠 `Ledger.swift` 里一个 2 秒的 `.task` 计时；现在**计时归这个视图自己**
///       （1.06 秒），那边那根定时器删掉了，不然两套时间打架。
///    ③ 原来是 spring 弹一下（0.34s / 0.66 阻尼），现在按安卓的 35% 追赶曲线走。
///    ④ 碎光那圈原来根本没有 —— 这次照安卓补上，用 `TimelineView(.animation)` 逐帧算，
///       所以 `t` 是真连续量，跟安卓的 `Animatable` 一样。
struct CelebrateOverlay: View {
    let label: String
    let done: () -> Void

    // ⚠️ 除数写成 `255.0`：`0x2E / 255` 是 **Int / Int**，整数除法直接得 0 ——
    //    编得过、跑起来全黑，是最容易看漏的一种错。
    /// 安卓 `Theme.kt` 里那两个蓝，跟别处的冰蓝是同一对
    private let iceBlue = Color(red: Double(0x2E) / 255.0,
                                green: Double(0x74) / 255.0,
                                blue: Double(0xCA) / 255.0)
    private let iceBlueLight = Color(red: Double(0x8A) / 255.0,
                                     green: Double(0xB6) / 255.0,
                                     blue: Double(0xF0) / 255.0)
    /// 安卓 `statusColor(DELIVERED)` = #30D158（不是 iOS 默认那个 #34C759）
    private let delivered = Color(red: Double(0x30) / 255.0,
                                  green: Double(0xD1) / 255.0,
                                  blue: Double(0x58) / 255.0)

    /// 中间那个圆底的底色（安卓是 `colorScheme.surface`）。
    /// ⚠️ `Color(.systemBackground)` 是 UIKit 的名字，macOS 上没有 ——
    ///    为了让 `tools/celebrate_render_test` 能在 Mac 上真跑渲图，这里分了个平台。
    ///    iOS 那边行为一个字没变。
    #if canImport(UIKit)
    private let cardSurface = Color(.systemBackground)
    #else
    private let cardSurface = Color(.windowBackgroundColor)
    #endif

    /// 安卓 `tween(durationMillis = 950, easing = LinearEasing)`
    private let duration: Double = 0.95
    /// 起点。`TimelineView(.animation)` 每帧拿它算 t
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { ctx in
            let t = min(1, max(0, ctx.date.timeIntervalSince(start) / duration))
            content(t)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: done)      // 点哪儿都能提前收（安卓同）
        .task {
            Haptics.fire(.light)          // 安卓 lightTick
            start = Date()
            try? await Task.sleep(nanoseconds: 1_060_000_000)   // 950 + 110
            guard !Task.isCancelled else { return }
            done()
        }
    }

    /// `t` 是 0→1 的线性进度。**故意不写 private** —— `tools/celebrate_render_test`
    /// 要在 macOS 上把 t 钉在几个值上真渲成图，用来看曲线和碎光对不对
    /// （`TimelineView` 在 `ImageRenderer` 里推不动时间，只能从外面喂 t）。
    @ViewBuilder func content(_ t: Double) -> some View {
        // 前 35% 的追赶进度 → 缩放；透明度跟着它走
        let pop = min(1, max(0, t / 0.35))
        let scale = 0.70 + 0.30 * (1 - (1 - pop) * (1 - pop))
        // 底层淡黑：fade 0.80 → 0.25
        let fade = (1 - min(1, t / 0.55)) * 0.55 + 0.25
        // 碎光的缓出：1-(1-t)²
        let ease = 1 - (1 - t) * (1 - t)

        ZStack {
            Color.black.opacity(0.10 * fade)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ZStack {
                    // 碎光：12 颗小圆，沿 12 个方向往外飘、同时淡掉。
                    //
                    // ⚠️ 2026-12-06 改（逸风：「圆点圈跟对勾号圆形同心圆会更好看点」）：
                    //    原来碎光那一层是**外层 ZStack 的兄弟**，圆心是「勾 + 文字」整块的
                    //    中心 —— 文字在下面占了 14+行高，整块中心就比勾圆低了一截，
                    //    于是光点那圈跟勾圆偏心，看着像歪的。
                    //    现在塞进勾自己这个 ZStack 里，天然同心；再用 `.frame(96)` 把
                    //    这层压回勾的尺寸，240 的 Canvas 只往外溢、不撑高布局，
                    //    所以「勾」和「已交付」的间距跟以前一模一样。
                    Canvas { g, size in
                        let r = min(size.width, size.height) * (0.16 + 0.30 * ease)
                        let cx = size.width / 2
                        let cy = size.height / 2
                        let alpha = max(0, 1 - t) * 0.85
                        let radius = 5.5 * (1 - t * 0.5)
                        for i in 0..<12 {
                            let ang = Double(i) * 30 * Double.pi / 180
                            let x = cx + r * cos(ang)
                            let y = cy + r * sin(ang)
                            let dot = i % 2 == 0 ? iceBlue : iceBlueLight
                            g.fill(
                                Path(ellipseIn: CGRect(x: x - radius, y: y - radius,
                                                       width: radius * 2, height: radius * 2)),
                                with: .color(dot.opacity(alpha))
                            )
                        }
                    }
                    .frame(width: 240, height: 240)
                    .allowsHitTesting(false)

                    Circle()
                        .fill(cardSurface)
                        .frame(width: 96, height: 96)
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 64, weight: .regular))
                        .foregroundStyle(delivered)
                }
                .frame(width: 96, height: 96)

                Text(label)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .scaleEffect(scale)
            .opacity(pop)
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
