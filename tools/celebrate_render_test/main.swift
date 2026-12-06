//
//  main.swift
//
//  把「已交付」小庆祝真渲成 PNG，看清 0 → 1 这条曲线到底长什么样。
//  2026-12-06 加（逸风：「iOS 版已交付动画也按照 Android 版的来吧」）——
//  缩放曲线、碎光半径、底层淡黑这种东西光看代码看不出来，渲出来一眼就知道。
//
//  跑法（工程根目录）：
//      swiftc Popups.swift tools/celebrate_render_test/stubs.swift \
//             tools/celebrate_render_test/main.swift -o /tmp/cb_celebrate
//      /tmp/cb_celebrate
//  输出：~/Desktop/界面截图/已交付动画-对照-v2.png
//
//  ⚠️ `TimelineView(.animation)` 在 ImageRenderer 里推不动时间，
//     所以这里直接把 `t` 喂给 `content(t)` —— 渲的是**真代码**，不是另写一份。
//

import SwiftUI
import AppKit

/// 假装底下是账本页（几行灰卡片），这样才能看出底层淡黑到底压了多少
struct FakeLedger: View {
    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<4, id: \.self) { i in
                HStack(spacing: 10) {
                    Circle().fill(Color.blue.opacity(0.25)).frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 4) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.75))
                            .frame(width: 90, height: 10)
                        RoundedRectangle(cornerRadius: 3).fill(Color.secondary.opacity(0.5))
                            .frame(width: 130, height: 8)
                    }
                    Spacer()
                    Text("¥\(i * 120 + 80)").font(.system(size: 13, weight: .semibold))
                }
                .padding(12)
                .background(Color(.textBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            Spacer()
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.95))
    }
}

struct Frame: View {
    let t: Double
    let caption: String

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                FakeLedger()
                CelebrateOverlay(label: "已交付", done: {}).content(t)
            }
            .frame(width: 260, height: 360)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.black.opacity(0.15)))

            Text(caption)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

struct Harness: View {
    /// 安卓那版的几个关键点：
    /// 0（刚出来，pop 还没跟上）、0.175（35% 的一半）、0.35（弹到 1）、
    /// 0.55（底层淡黑到底）、1（碎光飘到最远、几乎全淡掉）
    private let points: [(Double, String)] = [
        (0.0,   "t=0.00  刚弹出 0.70"),
        (0.175, "t=0.18  弹到 0.925"),
        (0.35,  "t=0.35  满 1.00"),
        (0.55,  "t=0.55  底层最清"),
        (1.0,   "t=1.00  碎光最远"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("「已交付」小庆祝 · 安卓曲线对照")
                .font(.system(size: 15, weight: .bold))
            Text("950ms 线性走完 + 110ms 停留；前 35% 从 0.70 弹到 1；12 颗碎光每 30° 一颗")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            HStack(alignment: .top, spacing: 10) {
                ForEach(points, id: \.0) { p in
                    Frame(t: p.0, caption: p.1)
                }
            }
        }
        .padding(16)
        .background(Color(white: 0.99))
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
        .appendingPathComponent("Desktop/界面截图/已交付动画-对照-v2.png")
    try? FileManager.default.createDirectory(at: out.deletingLastPathComponent(),
                                             withIntermediateDirectories: true)
    do {
        try png.write(to: out)
        print("✅ 渲出来了：\(out.path)")
        print("   尺寸 \(Int(img.size.width))×\(Int(img.size.height)) @2x")
    } catch {
        print("写不进去 ❌ \(error)")
        exit(1)
    }
}

MainActor.assumeIsolated { render() }
