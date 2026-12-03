//
//  Models.swift  ·  数据模型
//
//  口径以安卓 Models.kt 为准：JSON 键名 / 存盘值逐字对齐，两端备份可互导。
//   ① 存盘值不许本地化（状态存中文字面量、usage/slot 存英文 key）
//   ② JSON 键名一个字都不能改
//

import Foundation

// MARK: - 使用模式

enum AppMode: String, CaseIterable, Identifiable {
    case buyer
    case artist

    var id: String { rawValue }

    static func from(_ key: String?) -> AppMode {
        AppMode(rawValue: key ?? "") ?? .buyer
    }

    var emptyText: String {
        self == .buyer ? String(localized: "还没有约稿") : String(localized: "还没有接稿")
    }
}

// MARK: - 进度状态

/// `rawValue` = 存盘值 = 安卓 `CommissionStatus.label`，一个字节都不许改。
enum CommissionStatus: String, CaseIterable, Identifiable {
    case quoting = "待报价"
    case depositPaid = "已付定金"
    case drawing = "绘制中"
    case delivered = "已交付"

    var id: String { rawValue }

    var ordinal: Int { CommissionStatus.allCases.firstIndex(of: self) ?? 0 }
    static let stageCount = 4

    var display: String {
        switch self {
        case .quoting:     return String(localized: "待报价")
        case .depositPaid: return String(localized: "已付定金")
        case .drawing:     return String(localized: "绘制中")
        case .delivered:   return String(localized: "已交付")
        }
    }

    var next: CommissionStatus? {
        let all = CommissionStatus.allCases
        let i = ordinal
        return i + 1 < all.count ? all[i + 1] : nil
    }

    var previous: CommissionStatus? {
        let i = ordinal
        return i > 0 ? CommissionStatus.allCases[i - 1] : nil
    }

    static func from(_ label: String?) -> CommissionStatus {
        CommissionStatus(rawValue: label ?? "") ?? .quoting
    }
}

// MARK: - 使用权等级

enum UsageRight: String, CaseIterable, Identifiable {
    case none, personal, noncommercial, commercial, derivative

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none:          return String(localized: "未指定")
        case .personal:      return String(localized: "个人")
        case .noncommercial: return String(localized: "非商用")
        case .commercial:    return String(localized: "商用")
        case .derivative:    return String(localized: "二创")
        }
    }

    static func from(_ key: String?) -> UsageRight {
        UsageRight(rawValue: key ?? "") ?? .none
    }
}

// MARK: - 交付时段

enum DeliverySlot: String, CaseIterable, Identifiable {
    case none, morning, noon, afternoon, evening

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none:      return ""
        case .morning:   return String(localized: "早上")
        case .noon:      return String(localized: "中午")
        case .afternoon: return String(localized: "下午")
        case .evening:   return String(localized: "晚上")
        }
    }

    static func from(_ key: String?) -> DeliverySlot {
        DeliverySlot(rawValue: key ?? "") ?? .none
    }
}

// MARK: - 参考图

struct PhotoItem: Codable, Identifiable, Hashable {
    var name: String
    var caption: String?

    var id: String { name }

    init(name: String, caption: String? = nil) {
        self.name = name
        self.caption = caption
    }
}

// MARK: - 一条约稿

struct Commission: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString.uppercased()
    var artist: String = ""
    var title: String = ""
    var total: Double = 0
    var deposit: Double = 0
    var status: CommissionStatus = .quoting
    var date: Date = Date()
    var archived: Bool = false
    var deadline: Date? = nil
    var note: String = ""
    var mode: AppMode = .buyer
    var usage: String = UsageRight.none.rawValue
    var slot: String = DeliverySlot.none.rawValue
    var photos: [PhotoItem] = []
    var wm: Bool = false
    var wmText: String = ""
    var wmColor: Int = 0xFFFF3B30
    var wmPercent: Int = 40

    init() {}

    init(artist: String, title: String, total: Double = 0, deposit: Double = 0,
         status: CommissionStatus, date: Date, archived: Bool = false) {
        self.artist = artist
        self.title = title
        self.total = total
        self.deposit = deposit
        self.status = status
        self.date = date
        self.archived = archived
    }

    enum CodingKeys: String, CodingKey {
        case id, artist, title, total, deposit, status, date, archived, deadline
        case note, mode, usage, slot, photos
        case wm, wmText, wmColor, wmPercent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id      = (try c.decodeIfPresent(String.self, forKey: .id))?.uppercased() ?? UUID().uuidString.uppercased()
        artist  = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
        title   = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        total   = try c.decodeIfPresent(Double.self, forKey: .total) ?? 0
        deposit = try c.decodeIfPresent(Double.self, forKey: .deposit) ?? 0
        status  = CommissionStatus.from(try c.decodeIfPresent(String.self, forKey: .status))
        date    = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        deadline = try c.decodeIfPresent(Date.self, forKey: .deadline)
        note    = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        mode    = AppMode.from(try c.decodeIfPresent(String.self, forKey: .mode))
        usage   = UsageRight.from(try c.decodeIfPresent(String.self, forKey: .usage)).rawValue
        slot    = DeliverySlot.from(try c.decodeIfPresent(String.self, forKey: .slot)).rawValue
        wm      = try c.decodeIfPresent(Bool.self, forKey: .wm) ?? false
        wmText  = try c.decodeIfPresent(String.self, forKey: .wmText) ?? ""
        wmColor = try c.decodeIfPresent(Int.self, forKey: .wmColor) ?? 0xFFFF3B30
        wmPercent = try c.decodeIfPresent(Int.self, forKey: .wmPercent) ?? 40

        if let list = try? c.decodeIfPresent([PhotoItem].self, forKey: .photos) {
            photos = list
        } else if let names = try? c.decodeIfPresent([String].self, forKey: .photos) {
            photos = names.map { PhotoItem(name: $0) }
        } else {
            photos = []
        }
    }

    /// 手写 encode：跟安卓 `Json.encodeCommissions` 的键逐字对齐
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(artist, forKey: .artist)
        try c.encode(title, forKey: .title)
        try c.encode(total, forKey: .total)
        try c.encode(deposit, forKey: .deposit)
        try c.encode(status.rawValue, forKey: .status)
        try c.encode(date, forKey: .date)
        try c.encode(archived, forKey: .archived)
        if let deadline { try c.encode(deadline, forKey: .deadline) }
        try c.encode(note, forKey: .note)
        try c.encode(mode.rawValue, forKey: .mode)
        try c.encode(usage, forKey: .usage)
        try c.encode(slot, forKey: .slot)
        try c.encode(photos, forKey: .photos)
        try c.encode(wm, forKey: .wm)
        try c.encode(wmText, forKey: .wmText)
        try c.encode(wmColor, forKey: .wmColor)
        try c.encode(wmPercent, forKey: .wmPercent)
    }

    // MARK: 算出来的

    var unpaid: Double { max(total - deposit, 0) }
    var usageRight: UsageRight { UsageRight.from(usage) }
    var slotKind: DeliverySlot { DeliverySlot.from(slot) }

    /// 还剩几天（负数 = 超期）。按本地日历日对齐零点，避免差一小时算错一天
    func daysLeft(now: Date = Date()) -> Int? {
        guard let deadline else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day],
                                  from: cal.startOfDay(for: now),
                                  to: cal.startOfDay(for: deadline)).day
    }

    /// 时间走过几成
    func timeProgress(now: Date = Date()) -> Double? {
        guard let deadline else { return nil }
        let span = deadline.timeIntervalSince(date)
        guard span > 0 else { return 1 }
        return min(max(now.timeIntervalSince(date) / span, 0), 1)
    }

    /// 「还剩 3 天 / 今天到期 / 已经超期 2 天」
    func deadlineText() -> (String, Bool)? {
        guard let d = daysLeft() else { return nil }
        if d < 0 { return (String(format: String(localized: "已经超期 %@ 天"), "\(-d)"), true) }
        if d == 0 { return (String(localized: "今天到期"), true) }
        return (String(format: String(localized: "还剩 %@ 天"), "\(d)"), false)
    }

    /// 话术里那句时间状态
    var whenWord: String {
        guard let d = daysLeft() else { return String(localized: "约定时间快到了") }
        if d < 0 { return String(format: String(localized: "已经超期 %@ 天"), "\(-d)") }
        if d == 0 { return String(localized: "今天到期") }
        return String(format: String(localized: "还剩 %@ 天"), "\(d)")
    }
}

// MARK: - 两套叫法

/// 跟「对方」「钱」有关的字全从这里取。钱的方向必须跟着 mode 走。
enum Terms {
    static func other(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "画师") : String(localized: "客户")
    }

    static func otherBlank(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "（没写画师）") : String(localized: "（没写客户）")
    }

    static func paid(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "已付") : String(localized: "已收定金")
    }

    static func unpaid(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "未付") : String(localized: "待收尾款")
    }

    static func status(_ s: CommissionStatus, _ m: AppMode) -> String {
        if m == .artist && s == .depositPaid { return String(localized: "已收定金") }
        return s.display
    }

    static func record(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "约稿记录") : String(localized: "接稿记录")
    }

    static func totalLabel(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "总支出") : String(localized: "总稿酬")
    }

    static func topSpender(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "花得最多的画师") : String(localized: "赚得最多的客户")
    }

    static func searchHint(_ m: AppMode) -> String {
        String(localized: "搜\(other(m))、内容或备注")
    }

    static func newRecord(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "新增约稿") : String(localized: "新增接稿")
    }
}

// MARK: - 金额格式

enum Money {
    static func text(_ v: Double) -> String {
        if abs(v.rounded() - v) < 0.005 {
            return "¥" + String(format: "%.0f", v.rounded())
        }
        return "¥" + String(format: "%.2f", v)
    }
}
