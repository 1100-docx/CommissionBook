//
//  main.swift
//
//  把水印预览卡真渲成 PNG，用来核对「水印有没有铺满、有没有溢出灰框」。
//  2026-12-03 加（逸风：「铺满中间的灰色区域」）—— 这种事光看代码看不出来，
//  渲出来一眼就知道。
//
//  跑法（工程根目录）：
//      swiftc Watermark.swift tools/watermark_render_test/stubs.swift \
//             tools/watermark_render_test/main.swift -o /tmp/wm_render
//      /tmp/wm_render
//  输出：~/Desktop/界面截图/水印预览-v2.png
//

import SwiftUI
import AppKit

/// 预览卡外面套一层深色表单底 —— 这样才能看出水印有没有溢到卡外
struct Harness: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("参考图水印")
                .font(.headline)
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 12) {
                Text("给参考图加水印").foregroundStyle(.white)
                HStack {
                    Text("不透明度").foregroundStyle(.white)
                    Spacer()
                    Text("80%").foregroundStyle(.secondary)
                }
                WatermarkPreviewCard(text: "筱樾",
                                     colorArgb: Int(bitPattern: 0xFF0A84FF),
                                     percent: 80)
                Text("水印只加在「看大图」和「分享出去」的那张上")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.13)))
        }
        .padding(20)
        .frame(width: 390)
        .background(Color(white: 0.07))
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
        .appendingPathComponent("Desktop/界面截图/水印预览-v2.png")
    try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(),
                                             withIntermediateDirectories: true)
    try! png.write(to: out)
    print("已写出 \(out.path)  \(Int(img.size.width))×\(Int(img.size.height))pt")
}

MainActor.assumeIsolated { render() }
