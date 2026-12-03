//
//  Stats.swift  ·  统计页
//
//  口径跟安卓一致：合计只算「进行中」（归档的不进账），
//  阶段分布用各阶段自己的颜色，近 6 个月柱状图按稿酬/支出。
//

import SwiftUI

struct StatsScreen: View {
    @EnvironmentObject private var store: Store

    private var mode: AppMode { store.mode }

    private var all: [Commission] { store.commissions.filter { $0.mode == mode } }
    private var ongoing: [Commission] { all.filter { !$0.archived } }

    private var totalSum: Double { ongoing.reduce(0) { $0 + $1.total } }
    private var paidSum: Double  { ongoing.reduce(0) { $0 + $1.deposit } }
    private var unpaidSum: Double { ongoing.reduce(0) { $0 + $1.unpaid } }

    private var byStatus: [(CommissionStatus, Int)] {
        CommissionStatus.allCases.map { s in (s, all.filter { $0.status == s }.count) }
    }

    private var topSpender: (String, Double)? {
        var map: [String: Double] = [:]
        for c in all {
            let k = c.artist.isEmpty ? Terms.otherBlank(mode) : c.artist
            map[k, default: 0] += c.total
        }
        guard let best = map.max(by: { $0.value < $1.value }) else { return nil }
        return (best.key, best.value)
    }

    /// 近 6 个月
    private var months: [(String, Double)] {
        let cal = Calendar.current
        let now = Date()
        var out: [(String, Double)] = []
        for back in stride(from: 5, through: 0, by: -1) {
            guard let base = cal.date(byAdding: .month, value: -back, to: now) else { continue }
            let comp = cal.dateComponents([.year, .month], from: base)
            let sum = all.filter {
                let c = cal.dateComponents([.year, .month], from: $0.date)
                return c.year == comp.year && c.month == comp.month
            }.reduce(0) { $0 + $1.total }
            out.append(("\(comp.month ?? 0)月", sum))
        }
        return out
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                Text(String(localized: "统计"))
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(CBColor.textPrimary)
                    .padding(.top, 12)

                // 三个数
                HStack(spacing: 12) {
                    statBox(Terms.totalLabel(mode), Money.text(totalSum), CBColor.textPrimary)
                    statBox(Terms.paid(mode), Money.text(paidSum), CBColor.orange)
                    statBox(Terms.unpaid(mode), Money.text(unpaidSum), CBColor.red)
                }

                // 阶段分布
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(localized: "进度分布"))
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                    ForEach(byStatus, id: \.0) { s, n in
                        HStack(spacing: 10) {
                            Circle().fill(stageColor(s)).frame(width: 8, height: 8)
                            Text(Terms.status(s, mode))
                                .font(.system(size: 14))
                                .foregroundStyle(CBColor.textPrimary)
                            Spacer()
                            Text("\(n)")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(n > 0 ? stageColor(s) : CBColor.textFaint)
                        }
                    }
                }
                .padding(16)
                .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                // 近 6 个月
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(localized: "近 6 个月"))
                        .font(.system(size: 13))
                        .foregroundStyle(CBColor.textSecond)
                    bars
                }
                .padding(16)
                .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                // 花得最多的人
                if let (name, amount) = topSpender {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(Terms.topSpender(mode))
                            .font(.system(size: 13))
                            .foregroundStyle(CBColor.textSecond)
                        HStack(spacing: 12) {
                            AvatarBubble(name: name, size: 40)
                            Text(name)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(CBColor.textPrimary)
                            Spacer()
                            Text(Money.text(amount))
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(CBColor.textPrimary)
                        }
                    }
                    .padding(16)
                    .background(CBColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 120)
        }
        .background(CBColor.bg)
    }

    private func statBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(CBColor.textSecond)
            Text(value)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(color)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CBColor.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var bars: some View {
        let data = months
        let maxV = max(data.map(\.1).max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(data, id: \.0) { label, v in
                VStack(spacing: 6) {
                    Text(v > 0 ? Money.text(v) : "")
                        .font(.system(size: 9))
                        .foregroundStyle(CBColor.textSecond)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(v > 0 ? CBColor.accent : CBColor.chipActive)
                        .frame(height: max(6, CGFloat(v / maxV) * 90))
                    Text(label)
                        .font(.system(size: 10))
                        .foregroundStyle(CBColor.textSecond)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 130, alignment: .bottom)
    }
}
