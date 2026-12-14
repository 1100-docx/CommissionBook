//
//  Share.swift
//
//  「分享这一单」这一页（2026-12-03 按逸风的截图重做）。
//
//  截图里：顶上标题「分享这一单」+ 右上「完成」，中间那张蓝渐变卡，
//  卡下面两颗胶囊（存到相册 / 分享出去），最底下一行小字
//  「图片在你手机上生成，不上传任何地方」。
//
//  之前这页是个占位：一块灰方块里排几行字，底下写「长按图片可以保存或分享」——
//  既不能存也不能发。现在两个按钮都是真的：
//    · 存到相册 → ImageRenderer 出图 → PHPhotoLibrary 写相册（能拿到成败）
//    · 分享出去 → 同一张图走系统分享面板（微信 / 隔空投送 / 存到文件都行）
//

import SwiftUI
import UniformTypeIdentifiers

struct SharePreviewView: View {
    @Environment(\.cbAccent) private var cbAccent
    let item: Commission
    let mode: AppMode

    @Environment(\.dismiss) private var dismiss
    /// 准备分享的那张图（有值就弹系统分享面板）
    @State private var shareImage: UIImage?
    @State private var saving = false
    @State private var note: String?

    private var card: ShareCardView { ShareCardView(item: item, mode: mode) }

    /// 导出成图片的那一份：**圆角给 0**（方角满版，渐变铺满整张）。
    /// 屏幕上那张仍然是圆角，原因是圆角外侧是透明的，导出后会变成黑角/白角。
    private var exportCard: ShareCardView { ShareCardView(item: item, mode: mode, corner: 0) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    card
                        .shadow(color: .black.opacity(0.12), radius: 18, x: 0, y: 10)

                    Button {
                        saveToAlbum()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.down.to.line.compact")
                                .font(.system(size: 17, weight: .semibold))
                            Text(String(localized: "存到相册")).font(.headline)
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(cbAccent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)

                    Button {
                        shareOut()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 17, weight: .semibold))
                            Text(String(localized: "分享出去")).font(.headline)
                        }
                        .foregroundStyle(cbAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(Color(.secondarySystemBackground), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Text(String(localized: "图片在你手机上生成，不上传任何地方"))
                        .font(.footnote)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 2)
                }
                .padding(20)
            }
            .navigationTitle(String(localized: "分享这一单"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            // 系统分享面板（拿到图才弹）
            .sheet(item: Binding(
                get: { shareImage.map { ShareBox(image: $0) } },
                set: { if $0 == nil { shareImage = nil } }
            )) { box in
                ActivityView(items: [box.image])
                    .presentationDetents([.medium, .large])
            }
            .alert(note ?? "", isPresented: Binding(
                get: { note != nil },
                set: { if !$0 { note = nil } }
            )) {
                Button(String(localized: "好")) { note = nil }
            }
        }
    }

    // MARK: 动作

    private func saveToAlbum() {
        guard !saving else { return }
        saving = true
        Task {
            guard let image = ShareImage.render(exportCard) else {
                saving = false
                note = String(localized: "没生成出来，再试一次")
                return
            }
            let ok = await ShareImage.save(image)
            saving = false
            note = ok ? String(localized: "已存到相册 ✓")
                      : String(localized: "存不进相册 —— 去「设置 → 隐私 → 照片」里把「添加照片」打开")
        }
    }

    private func shareOut() {
        guard let image = ShareImage.render(exportCard) else {
            note = String(localized: "没生成出来，再试一次")
            return
        }
        shareImage = image
    }
}

/// `.sheet(item:)` 要一个 Identifiable —— 给 UIImage 套一层壳
private struct ShareBox: Identifiable {
    let id = UUID()
    let image: UIImage
}
