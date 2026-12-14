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

    /// 斜排平铺水印 —— **铺满它能拿到的整块地方**。
    ///
    /// ⚠️ 2026-12-03 改（逸风：「铺满中间的灰色区域」）：
    ///
    ///   原来是写死的 `5 行 × 3 列` VStack/HStack，格子数量跟容器尺寸**毫无关系**。
    ///   塞进预览卡（90pt 高）里，整体高度快 150pt —— 上下都溢出去，水印盖到了
    ///   深色表单背景上；而铺在大图上时又只占中间一小块。
    ///
    ///   现在改用 `Canvas`：按容器的**真实尺寸**算该铺多少行多少列，
    ///   容器给多大就铺多大。超出边界的那一圈由调用方裁（`clipShape`）。
    ///
    /// ⚠️ 2026-12-08 定版：**回到纯公式**（筱樾：「算法是结果=(上层×下层)/255，咱们再加个透明度」）。
    ///
    ///   正片叠底就是一道：`结果 = 底 × 上层 / 255`，再跟不透明度做 alpha 混合
    ///   （`最终 = 底 × (1-α) + 结果 × α`）。公式由系统实现，我们不多算一步。
    ///
    ///   ⚠️ 由此带来的两条**数学必然**，界面上必须讲清楚，别让用户以为坏了：
    ///     · 上层是白色（255）→ `底 × 255 / 255 = 底` → **水印消失**（编辑器里会提醒换深色）
    ///     · 深色背景上正片叠底只会更暗 → 亮色字在深底上本来就出不来（改用「正常」那档）
    ///   12-08 中途试过「自动压暗颜色 + 深底补一道滤色」，两头都能看见，
    ///   但那已经不是这个公式了，筱樾定了按公式来 ⇒ 已拆掉，代码里不留。
    var body: some View {
        glyphs(colorArgb: style.colorArgb, percent: style.percent)
            // 混合模式只能写在**视图层**，不能写进 `GraphicsContext.blendMode`：
            // Canvas 内部只跟「这块画布上已经画过的东西」合成，而画布一开始是空的 ——
            // 写在里面等于没写，「正片叠底」一点差别都看不到（12-07 第一版就是这么错）。
            .blendMode(style.blend == .multiply ? .multiply : .normal)
            // ⚠️ 调用方要把「图 + 水印」放进同一个合成组（`.compositingGroup()`），
            //    否则正片叠底会把更底下的黑背景一起乘进来 —— 白字乘黑 = 黑，直接消失。
            .allowsHitTesting(false)
    }

    /// 真正画字的那一层。抽出来是为了正片叠底能画两道（压暗一道 + 保底一道）
    private func glyphs(colorArgb: Int, percent: Double) -> some View {
        Canvas { ctx, size in
            guard !style.text.isEmpty, size.width > 1, size.height > 1 else { return }
            // ⚠️ 2026-12-14 修「iOS 预览跟导出的水印不一样」：
            //    以前字号写死 `.font(.caption)`（绝对 12pt）、倾角写死 -25°。
            //    预览卡只有一百来 pt 高，12pt 的字看着挺大；导出那张长边 1600pt，
            //    同一个 12pt 在上面小得像蚂蚁、铺得密密麻麻 —— 两边根本不是一回事。
            //    现在字号按**短边比例**算（短边 × size / 240），倾角跟着 style.angle 走，
            //    格子间距也改成按容器尺寸的 1/8、1/6（原来是写死的 30 / 26）。
            //    这样同一个参数在预览小样和导出大图上占的比例一致，才是真正的所见即所得。
            let short = min(size.width, size.height)
            let fontPx = Watermark.fontSize(shortSide: short, size: style.size)
            let resolved = ctx.resolve(
                Text(style.text)
                    .font(.system(size: fontPx, weight: .regular))
                    .foregroundColor(Watermark.color(colorArgb)
                        .opacity(percent / 100))
            )
            // 一格的宽高 = 字宽/字高 + 间距；字为空时量出来接近 0，下面兜住
            let textSize = resolved.measure(in: CGSize(width: 4000, height: 4000))
            let stepX = textSize.width + size.width / 8
            let stepY = textSize.height + size.height / 6
            guard stepX > 2, stepY > 2 else { return }

            // 往左上多铺一格、往右下多铺一格 —— 文字是斜的，
            // 四角那几格不这样补就会露出空白边
            var y = -stepY
            while y < size.height + stepY {
                var x = -stepX
                while x < size.width + stepX {
                    var cell = ctx
                    cell.translateBy(x: x + stepX / 2, y: y + stepY / 2)
                    cell.rotate(by: .degrees(-style.angle))
                    cell.draw(resolved, at: .zero, anchor: .center)
                    x += stepX
                }
                y += stepY
            }
        }
    }
}

struct WatermarkPreviewCard: View {
    let text: String
    let colorArgb: Int
    let percent: Double
    /// 混合模式（2026-12-07 加）：小样必须跟真水印用同一档，不然「预览和成品不一样」
    var blend: WatermarkBlend = .normal
    /// 字号刻度 / 倾角（2026-12-14 加）：小样必须跟着一起动，否则又变成「预览一个样、导出一个样」
    var size: Double = Watermark.defaultSize
    var angle: Double = Watermark.defaultAngle

    /// 预览卡高度。原来写 90，水印一改「铺满」之后按 90 只能看见两行多，
    /// 拉高一点才看得出真铺在图上是什么密度。
    private let cardHeight: CGFloat = 120

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.gray.opacity(0.15))
            if !text.isEmpty {
                WatermarkOverlay(style: WatermarkStyle(text: text,
                                                      colorArgb: colorArgb,
                                                      percent: percent,
                                                      blend: blend,
                                                      size: size,
                                                      angle: angle))
            }
        }
        .compositingGroup()   // 正片叠底只跟这张灰卡合成，别把表单背景乘进来
        .frame(height: cardHeight)
        // 超出灰卡的部分一律裁掉 —— 水印不许再盖到下面的表单背景上
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
