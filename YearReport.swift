//
//  YearReport.swift
//
//  年度报告（2026-12-03 按逸风的截图重做）。
//
//  截图里的样子：
//    · 顶上「年度报告」+ 右上「完成」
//    · 年份那一行：‹ 上一年  2026  下一年 ›
//    · 一张蓝色渐变画报：今年花了多少（大号）、一共几单 / 已交付几单 / 平均每单，
//      下面四行明细（最常合作 / 单笔最大 / 最忙的月份 / 未付），
//      底角「本地生成 · 没有联网」和「作者：筱樾」
//    · 卡下面两颗胶囊：存到相册（蓝）、分享这张报告（灰底蓝字）
//    · 最底下一行小字：图片在你手机上生成，不上传任何地方
//
//  跟「分享这一单」用的是同一套出图/存相册/分享面板（ShareImage / ActivityView），
//  所以两张卡的质感是一样的。
//

import SwiftUI

// MARK: - 一年的账

struct YearStats {
    let year: Int
    let items: [Commission]

    var count: Int { items.count }
    var total: Double { items.reduce(0) { $0 + $1.total } }
    var delivered: Int { items.filter { $0.status == .delivered }.count }
    var unpaid: Double { items.reduce(0) { $0 + $1.unpaid } }
    var average: Double { count == 0 ? 0 : total / Double(count) }

    /// 最常合作：同一个「对方」出现次数最多的那个
    var mostFrequent: (name: String, count: Int)? {
        let d = Dictionary(grouping: items.filter { !$0.artist.isEmpty }) { $0.artist }
        guard let top = d.max(by: { $0.value.count < $1.value.count }) else { return nil }
        return (top.key, top.value.count)
    }

    /// 单笔最大
    var biggest: Commission? {
        items.max { $0.total < $1.total }
    }

    /// 最忙的月份：哪个月花（收）得最多
    var busiestMonth: (month: Int, money: Double)? {
        var byMonth: [Int: Double] = [:]
        for it in items {
            let m = Calendar.current.component(.month, from: it.date)
            byMonth[m, default: 0] += it.total
        }
        guard let top = byMonth.max(by: { $0.value < $1.value }) else { return nil }
        return (top.key, top.value)
    }
}

// MARK: - 画报

struct YearReportCard: View {
    let stats: YearStats
    let mode: AppMode

    /// 屏幕预览 24，导出成图片时给 0 —— 理由见 `ShareCardView.corner` 那段注释
    /// （圆角外侧透明，导出后 iOS 会被 isOpaque 填成黑角、安卓是白角）。
    var corner: CGFloat = 24

    /// 年份按截图那样带千位分隔（2,026）
    private var yearText: String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: stats.year)) ?? "\(stats.year)"
    }

    private var headline: String {
        mode == .buyer ? String(localized: "这一年花在约稿上的") : String(localized: "这一年收到的稿酬")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(localized: "约稿账本"))
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 8)
                Text(String(localized: "\(yearText) 年度报告"))
                    .font(.system(size: 13))
            }
            .foregroundStyle(.white.opacity(0.85))

            Text(headline)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.top, 20)

            Text(cbMoney(stats.total))
                .font(.system(size: 52, weight: .bold))
                .foregroundStyle(.white)
                .monospacedDigit()
                .padding(.top, 2)

            Text(String(localized: "一共 \(stats.count) 单 · 已交付 \(stats.delivered) 单 · 平均每单 \(cbMoney(stats.average))"))
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.top, 6)

            VStack(spacing: 10) {
                row(String(localized: "最常合作"), value: mostFrequentText)
                row(String(localized: "单笔最大"), value: biggestText)
                row(String(localized: "最忙的月份"), value: busiestText)
                row(String(localized: "未付"), value: cbMoney(stats.unpaid))
            }
            .padding(.top, 22)

            Spacer().frame(height: 26)

            HStack {
                Text(String(localized: "本地生成 · 没有联网"))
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
                    Color(red: 0.60, green: 0.82, blue: 0.97),
                    Color(red: 0.06, green: 0.20, blue: 0.52),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    private func row(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.82))
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
        }
    }

    private var mostFrequentText: String {
        guard let m = stats.mostFrequent else { return "—" }
        return String(localized: "\(m.name) (\(m.count) 单)")
    }

    private var biggestText: String {
        guard let b = stats.biggest, b.total > 0 else { return "—" }
        let who = b.artist.isEmpty ? mode.otherBlank : b.artist
        return "\(who) \(cbMoney(b.total))"
    }

    private var busiestText: String {
        guard let b = stats.busiestMonth else { return "—" }
        return String(localized: "\(b.month) 月") + " " + String(localized: "(\(cbMoney(b.money)))")
    }
}

// MARK: - 这一页

struct YearReportView: View {
    let items: [Commission]
    let mode: AppMode

    @Environment(\.dismiss) private var dismiss
    @State private var year = Calendar.current.component(.year, from: .now)
    @State private var shareImage: UIImage?
    @State private var saving = false
    @State private var note: String?

    /// 有字的年份范围 —— 只能在有数据的年份里翻，别让人翻到 1998 那种荒年
    private var yearRange: ClosedRange<Int> {
        let years = items.map { Calendar.current.component(.year, from: $0.date) }
        let now = Calendar.current.component(.year, from: .now)
        let low = min(years.min() ?? now, now)
        let high = max(years.max() ?? now, now)
        return low...high
    }

    private var stats: YearStats {
        YearStats(year: year, items: items.filter {
            Calendar.current.component(.year, from: $0.date) == year
        })
    }

    private var card: YearReportCard { YearReportCard(stats: stats, mode: mode) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // 年份那一行
                    HStack {
                        Button {
                            year -= 1
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "chevron.left")
                                    .font(.caption.weight(.semibold))
                                Text(String(localized: "上一年"))
                            }
                            .font(.footnote)
                        }
                        .disabled(year <= yearRange.lowerBound)

                        Spacer()

                        Text(verbatim: "\(year)")
                            .font(.title3.bold())
                            .monospacedDigit()

                        Spacer()

                        Button {
                            year += 1
                        } label: {
                            HStack(spacing: 3) {
                                Text(String(localized: "下一年"))
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                            }
                            .font(.footnote)
                        }
                        .disabled(year >= yearRange.upperBound)
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 4)
                    .padding(.bottom, 2)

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
                        .background(Color.accentColor, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(saving)

                    Button {
                        shareOut()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 17, weight: .semibold))
                            Text(String(localized: "分享这张报告")).font(.headline)
                        }
                        .foregroundStyle(Color.accentColor)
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
            .navigationTitle(String(localized: "年度报告"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
            .sheet(item: Binding(
                get: { shareImage.map { YearShareBox(image: $0) } },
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
            guard let image = ShareImage.render(card) else {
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
        guard let image = ShareImage.render(card) else {
            note = String(localized: "没生成出来，再试一次")
            return
        }
        shareImage = image
    }
}

private struct YearShareBox: Identifiable {
    let id = UUID()
    let image: UIImage
}
