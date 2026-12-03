//
//  ShareImage.swift
//
//  分享卡（2026-12-03 按逸风的截图重做）。
//
//  截图里的样子：一张从浅天蓝到深蓝的渐变卡，白字。
//    · 左上「约稿账本」/ 右上日期
//    · 中间大号名字 + 一行内容
//    · ¥总价 + 「总价」标签，下面「已付 ¥x · 未付 ¥y」
//    · 四格进度条（走到第几档就填几格）+ 当前档位 + 备注
//    · 底部「一单一记 · 清清楚楚」/「作者：筱樾」
//  卡下面两颗胶囊：存到相册（蓝）/ 分享出去（灰底蓝字）。
//  最底下一行小字：图片在你手机上生成，不上传任何地方。
//
//  ⚠️ 卡是**用同一份 SwiftUI 代码**截成图片的（ImageRenderer），
//     所以屏幕上看到的和存/发出去的是同一张，不会「预览和成品不一样」。
//

import SwiftUI
import Photos

// MARK: - 那张蓝卡

struct ShareCardView: View {
    let item: Commission
    let mode: AppMode

    private var name: String {
        item.artist.isEmpty ? mode.otherBlank : item.artist
    }

    private var dateText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f.string(from: item.date)
    }

    /// 走到第几格就填几格（待报价 = 1 格，已交付 = 4 格）
    private var filledStages: Int { item.status.stageIndex + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(localized: "约稿账本"))
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 8)
                Text(verbatim: dateText)
                    .font(.system(size: 13))
            }
            .foregroundStyle(.white.opacity(0.85))

            Text(name)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 20)

            if !item.title.isEmpty {
                Text(item.title)
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(2)
                    .padding(.top, 5)
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(cbMoney(item.total))
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                Text(mode.totalWord)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(.top, 22)

            // 「已付 ¥x  ·  未付 ¥y」——两边用的词跟着模式走（画师那边是「已收定金 / 待收尾款」）
            HStack(spacing: 8) {
                Text(verbatim: "\(mode.paidWord) \(cbMoney(item.deposit))")
                Text(verbatim: "·")
                    .foregroundStyle(.white.opacity(0.55))
                Text(verbatim: "\(mode.unpaidWord) \(cbMoney(item.unpaid))")
            }
            .font(.system(size: 14))
            .foregroundStyle(.white.opacity(0.88))
            .padding(.top, 8)

            // 四格进度：填满的是白，没走到的是半透明白
            HStack(spacing: 6) {
                ForEach(0..<CommissionStatus.allCases.count, id: \.self) { i in
                    Capsule()
                        .fill(i < filledStages ? Color.white : Color.white.opacity(0.32))
                        .frame(height: 6)
                }
            }
            .padding(.top, 20)

            Text(mode.statusText(item.status))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.top, 10)

            if !item.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(item.note)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(3)
                    .padding(.top, 4)
            }

            // 固定的空，不用可伸缩的 Spacer ——
            // 卡高改成**跟着内容走**：可伸缩的话，备注短的时候
            // 多出来的高度会全堆在底部，出来一个大黑洞（第一版就是这个毛病）
            Spacer().frame(height: 28)

            HStack {
                Text(String(localized: "一单一记 · 清清楚楚"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer(minLength: 8)
                Text(String(localized: "作者：筱樾"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.56, green: 0.79, blue: 0.97),
                    Color(red: 0.16, green: 0.45, blue: 0.87),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - 把卡变成图片

enum ShareImage {
    /// 同一份 SwiftUI 代码 → UIImage。scale 3 = 印刷级，存相册发微信都够
    @MainActor
    static func render<V: View>(_ view: V, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// 存相册。走 PHPhotoLibrary（能拿到成败），不用 UIImageWriteToSavedPhotosAlbum 那个没回执的老 API
    static func save(_ image: UIImage) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }
            return true
        } catch {
            return false
        }
    }

    /// 统计页「年度战绩」用：把整年的汇总排成一张图存相册。返回 nil 表示成了，否则是错误话术
    @MainActor
    static func saveToAlbum(items: [Commission], mode: AppMode) async -> String? {
        let total = items.reduce(0) { $0 + $1.total }
        let card = YearCardView(total: total, count: items.count, mode: mode)
        guard let image = render(card) else {
            return String(localized: "没生成出来，再试一次")
        }
        let ok = await save(image)
        return ok ? nil : String(localized: "存不进相册 —— 去「设置 → 隐私 → 照片」里把「添加照片」打开")
    }
}

// MARK: - 年度战绩那张卡（统计页用的简版）

struct YearCardView: View {
    let total: Double
    let count: Int
    let mode: AppMode

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "年度战绩"))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white.opacity(0.85))
            Text(cbMoney(total))
                .font(.system(size: 52, weight: .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
            Text(String(localized: "\(count) 单"))
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.9))
            Spacer(minLength: 0)
            HStack {
                Text(String(localized: "一单一记 · 清清楚楚"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.8))
                Spacer()
                Text(String(localized: "作者：筱樾"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .padding(24)
        .frame(width: 480, height: 600, alignment: .leading)
        .background(
            LinearGradient(colors: [
                Color(red: 0.56, green: 0.79, blue: 0.97),
                Color(red: 0.16, green: 0.45, blue: 0.87),
            ], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}
