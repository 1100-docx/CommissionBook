//
//  main.swift
//
//  水印对照渲染（2026-12-03 起用于核对「铺满/不溢出」；2026-12-07 扩成三种模式并排）。
//
//  为什么要有这张图：混合模式这种东西光看代码看不出对不对 ——
//  特别是「视图层 blendMode vs GraphicsContext.blendMode」这个坑，
//  只有真渲出来才知道正片叠底到底有没有跟底下那张图合成。
//
//  跑法（工程根目录）：
//      swiftc Watermark.swift tools/watermark_render_test/stubs.swift \
//             tools/watermark_render_test/main.swift -o /tmp/wm_render
//      /tmp/wm_render
//  输出：~/Desktop/界面截图/水印模式对照-v3.png
//

import SwiftUI
import AppKit

/// 假装是一张「参考图」：深浅两半 + 一块亮色，正片叠底在这三种底上表现完全不同
struct FakeArt: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                Color(red: 0.93, green: 0.90, blue: 0.84)     // 浅米色（亮部）
                Rectangle()
                    .fill(Color(red: 0.13, green: 0.16, blue: 0.22))
                    .frame(width: w * 0.45, height: h)          // 左侧深色（暗部）
                    .offset(x: 0)
                Circle()
                    .fill(Color(red: 0.98, green: 0.78, blue: 0.25))   // 一块暖黄
                    .frame(width: w * 0.34)
                    .offset(x: w * 0.55, y: h * 0.55)
            }
        }
    }
}

struct Card: View {
    let title: String
    let colorArgb: Int
    let blend: WatermarkBlend

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12, weight: .semibold))
                Text(blend == .multiply ? "正片叠底" : "正常")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            ZStack {
                FakeArt()
                WatermarkOverlay(style: WatermarkStyle(text: "筱樾",
                                                       colorArgb: colorArgb,
                                                       percent: 80,
                                                       blend: blend))
            }
            .compositingGroup()          // 跟 App 里的调用方式保持一致
            .frame(width: 220, height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

struct Harness: View {
    private let white = Int(bitPattern: 0xFFFFFFFF)
    private let ink   = Int(bitPattern: 0xFF1B1B1F)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("水印混合模式对照（不透明度 80%）")
                .font(.system(size: 14, weight: .bold))
            HStack(alignment: .top, spacing: 12) {
                Card(title: "白字 · 正常", colorArgb: white, blend: .normal)
                Card(title: "白字 · 正片叠底", colorArgb: white, blend: .multiply)
                Card(title: "深字 · 正片叠底", colorArgb: ink, blend: .multiply)
            }
            Text("正片叠底只往「比它亮」的地方压：白字乘上去基本看不见，深字才显出「刻进图里」的感觉。")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .frame(width: 690, alignment: .leading)
        }
        .padding(18)
        .background(Color(white: 0.98))
    }
}

@MainActor
func render() {
    let renderer = ImageRenderer(content: Harness())
    renderer.scale = 2
    guard let img = renderer.nsImage,
          let tiff = img.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        print("渲不出来 ❌")
        exit(1)
    }
    let out = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Desktop/界面截图/水印模式对照-v3.png")
    try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(),
                                             withIntermediateDirectories: true)
    try! png.write(to: out)
    print("已写出 \(out.path)  \(Int(img.size.width))×\(Int(img.size.height))pt")
}

MainActor.assumeIsolated { render() }
