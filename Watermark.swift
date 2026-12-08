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
    var body: some View {
        Canvas { ctx, size in
            guard !style.text.isEmpty, size.width > 1, size.height > 1 else { return }
            let resolved = ctx.resolve(
                Text(style.text)
                    .font(.caption)
                    .foregroundColor(Watermark.color(style.colorArgb)
                        .opacity(style.percent / 100))
            )
            // 一格的宽高 = 字宽/字高 + 间距；字为空时量出来接近 0，下面兜住
            let textSize = resolved.measure(in: CGSize(width: 4000, height: 4000))
            let stepX = textSize.width + 30
            let stepY = textSize.height + 26
            guard stepX > 2, stepY > 2 else { return }

            // 往左上多铺一格、往右下多铺一格 —— 文字转了 -25°，
            // 四角那几格不这样补就会露出空白边
            var y = -stepY
            while y < size.height + stepY {
                var x = -stepX
                while x < size.width + stepX {
                    var cell = ctx
                    cell.translateBy(x: x + stepX / 2, y: y + stepY / 2)
                    cell.rotate(by: .degrees(-25))
                    cell.draw(resolved, at: .zero, anchor: .center)
                    x += stepX
                }
                y += stepY
            }
        }
        // 混合模式（2026-12-07 加，群里 星辉Xinghui 提的「正常 / 正片叠底」）。
        //
        // ⚠️ 必须写在**视图层**，不能写进 `GraphicsContext.blendMode`：
        //    Canvas 内部只跟「这块画布上已经画过的东西」合成，而画布一开始是空的 ——
        //    写在里面等于没写，「正片叠底」一点差别都看不到（第一版就是这么错）。
        //    写在视图上才会跟**下面那层**合成。
        // ⚠️ 调用方要把「图 + 水印」放进同一个合成组（`.compositingGroup()`），
        //    否则正片叠底会把更底下的黑背景一起乘进来 —— 白字乘黑 = 黑，直接消失。
        .blendMode(style.blend == .multiply ? .multiply : .normal)
        .allowsHitTesting(false)
    }
}

struct WatermarkPreviewCard: View {
    let text: String
    let colorArgb: Int
    let percent: Double
    /// 混合模式（2026-12-07 加）：小样必须跟真水印用同一档，不然「预览和成品不一样」
    var blend: WatermarkBlend = .normal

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
                                                      blend: blend))
            }
        }
        .compositingGroup()   // 正片叠底只跟这张灰卡合成，别把表单背景乘进来
        .frame(height: cardHeight)
        // 超出灰卡的部分一律裁掉 —— 水印不许再盖到下面的表单背景上
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
