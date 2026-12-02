//
//  CBModels.swift   ·   重建版数据模型
//
//  重建原则：**以安卓版 `Models.kt` 为准**，字段名 / JSON 键名 / 存盘值逐字对齐，
//  这样两端的备份文件可以互导（安卓已经把日期写成 Swift 参考日期秒数，就是为了这个）。
//
//  ⚠️ 三条铁律（踩过坑，别再犯）：
//   ① **存盘值不许本地化**。状态存的是中文字面量（`待报价`/`已付定金`/`绘制中`/`已交付`），
//      `usage`/`slot` 存的是英文 key。安卓那边同一个坑栽过两次（3.5.14、2026-10-03），
//      存了中文标签 → 换语言就再也显示不回来。
//   ② **JSON 键名一个字都不能改**，改了老备份读不出来（用户看到的是「我的数据没了」）。
//   ③ 界面上的字一律 `String(localized:)`，而且**中文原文就是 key** ——
//      3.9.48 的 Localizable.strings 是按中文原文当键的，照抄文案即可自动获得 5 种语言。
//

import Foundation

// MARK: - 使用模式

/// 同一个 App 两套身份。**两边用同一套字段**，只有叫法不同（见 `Terms`）。
enum AppMode: String, CaseIterable, Identifiable {
    case buyer
    case artist

    var id: String { rawValue }

    var label: String {
        switch self {
        case .buyer: return String(localized: "买家")
        case .artist: return String(localized: "画师")
        }
    }

    /// 模式是**分开的两摞**：切过去只看那一摞
    var emptyText: String {
        switch self {
        case .buyer: return String(localized: "还没有约稿")
        case .artist: return String(localized: "还没有接稿")
        }
    }

    static func from(_ key: String?) -> AppMode {
        AppMode(rawValue: key ?? "") ?? .buyer
    }
}

// MARK: - 进度状态

/// `rawValue` = **存盘值 = 安卓的 `CommissionStatus.label`**，一个字节都不许改。
enum CommissionStatus: String, CaseIterable, Identifiable {
    case quoting = "待报价"
    case depositPaid = "已付定金"
    case drawing = "绘制中"
    case delivered = "已交付"

    var id: String { rawValue }

    var stageIndex: Int { CommissionStatus.allCases.firstIndex(of: self) ?? 0 }
    static let stageCount = 4

    /// 显示名。⚠️ 画师模式下 `已付定金` 要显示成 `已收定金`（见 `Terms.status`）
    var display: String {
        switch self {
        case .quoting:   return String(localized: "待报价")
        case .depositPaid: return String(localized: "已付定金")
        case .drawing:   return String(localized: "绘制中")
        case .delivered: return String(localized: "已交付")
        }
    }

    var next: CommissionStatus? {
        let all = CommissionStatus.allCases
        let i = stageIndex
        return i + 1 < all.count ? all[i + 1] : nil
    }

    var previous: CommissionStatus? {
        let all = CommissionStatus.allCases
        let i = stageIndex
        return i > 0 ? all[i - 1] : nil
    }

    static func from(_ label: String?) -> CommissionStatus {
        CommissionStatus(rawValue: label ?? "") ?? .quoting
    }
}

// MARK: - 使用权等级

/// `rawValue` 是**存盘值**（英文小写，跟安卓 `UsageRight.key` 一致）。
enum UsageRight: String, CaseIterable, Identifiable {
    case none, personal, noncommercial, commercial, derivative

    var id: String { rawValue }

    var label: String {
        switch self {
        case .none:           return String(localized: "未指定")
        case .personal:       return String(localized: "个人")
        case .noncommercial:  return String(localized: "非商用")
        case .commercial:     return String(localized: "商用")
        case .derivative:     return String(localized: "二创")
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

// MARK: - 分类

/// 画师分类。预置两档 `regular`/`template` **能改名不能删**
/// （它们是「没标过」「分类被删了」的落点）。
struct CategoryDef: Codable, Identifiable, Hashable {
    var id: String
    var name: String

    static let regular = "regular"
    static let template = "template"

    var isBuiltIn: Bool { id == Self.regular || id == Self.template }

    static func newId() -> String {
        "c" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)
    }

    static var defaults: [CategoryDef] {
        [
            CategoryDef(id: regular,  name: String(localized: "常稿画师")),
            CategoryDef(id: template, name: String(localized: "模版画师")),
        ]
    }
}

/// 客户分类。预置 `frequent`/`infrequent`。
struct ClientCategoryDef: Codable, Identifiable, Hashable {
    var id: String
    var name: String

    static let frequent = "frequent"
    static let infrequent = "infrequent"

    var isBuiltIn: Bool { id == Self.frequent || id == Self.infrequent }

    static func newId() -> String {
        "c" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(10)
    }

    static var defaults: [ClientCategoryDef] {
        [
            ClientCategoryDef(id: frequent,   name: String(localized: "常约客户")),
            ClientCategoryDef(id: infrequent, name: String(localized: "不常约客户")),
        ]
    }
}

// MARK: - 参考图

/// 只存**文件名 + 说明**，图本体在沙盒 `Documents/photos/` 里。
/// ⚠️ 键名 `name`/`caption` 跟安卓一致，不看说明会丢。
struct PhotoItem: Codable, Identifiable, Hashable {
    var name: String
    var caption: String?

    var id: String { name }

    init(name: String, caption: String? = nil) {
        self.name = name
        self.caption = caption
    }

    enum CodingKeys: String, CodingKey { case name, caption }

    init(from decoder: Decoder) throws {
        // 老数据是纯字符串数组 `["p1.jpg"]` —— 那边安卓另走一条路，
        // 这里靠 `Commission` 的自定义解码兜（见 photos 的 decodeIfPresent 分支）
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        caption = try c.decodeIfPresent(String.self, forKey: .caption)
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
    /// 存 `UsageRight.rawValue`
    var usage: String = UsageRight.none.rawValue
    /// 存 `DeliverySlot.rawValue`
    var slot: String = DeliverySlot.none.rawValue
    var photos: [PhotoItem] = []
    // 参考图水印：**每条自己一套**
    var wm: Bool = false
    var wmText: String = ""
    var wmColor: Int = 0xFFFF3B30
    var wmPercent: Int = 40

    // ⚠️ 键名 = 安卓 `Json.encodeCommissions` 里那些 put()，逐字对照
    enum CodingKeys: String, CodingKey {
        case id, artist, title, total, deposit, status, date, archived, deadline
        case note, mode, usage, slot, photos
        case wm, wmText, wmColor, wmPercent
    }

    init() {}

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

        // 参考图：新格式 `[{name,caption}]`，老格式 `["p1.jpg"]`，两种都认
        // ⚠️ Swift 5 起 `try?` 会把可选扁平化，所以这里**只解一层**
        if let list = try? c.decodeIfPresent([PhotoItem].self, forKey: .photos) {
            photos = list
        } else if let names = try? c.decodeIfPresent([String].self, forKey: .photos) {
            photos = names.map { PhotoItem(name: $0) }
        } else {
            photos = []
        }
    }

    /// 手写 encode：跟安卓 `Json.encodeCommissions` 的键**逐字对齐**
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
        // 水印四个键：跟着这一单走。没开就不写（安卓那边同样只在开启时写）
        try c.encode(wm, forKey: .wm)
        try c.encode(wmText, forKey: .wmText)
        try c.encode(wmColor, forKey: .wmColor)
        try c.encode(wmPercent, forKey: .wmPercent)
    }

    // MARK: 算出来的东西

    var unpaid: Double { max(total - deposit, 0) }
    var usageRight: UsageRight { UsageRight.from(usage) }
    var slotKind: DeliverySlot { DeliverySlot.from(slot) }

    /// 还剩几天（负数 = 超期）。按本地时区对齐「当天 0 点」，避免差一小时算错一天
    func daysLeft(now: Date = Date()) -> Int? {
        guard let deadline else { return nil }
        let cal = Calendar.current
        let a = cal.startOfDay(for: now)
        let b = cal.startOfDay(for: deadline)
        return cal.dateComponents([.day], from: a, to: b).day
    }

    /// 时间走过几成
    func timeProgress(now: Date = Date()) -> Double? {
        guard let deadline else { return nil }
        let total = deadline.timeIntervalSince(date)
        if total <= 0 { return 1 }
        return min(max(now.timeIntervalSince(date) / total, 0), 1)
    }

    /// 显示用的对方名字（空的时候给占位）
    func otherName(_ mode: AppMode) -> String {
        artist.isEmpty
            ? (mode == .buyer ? String(localized: "（没写画师）") : String(localized: "（没写客户）"))
            : artist
    }
}

// MARK: - 两套叫法

/// 界面上跟「对方」「钱」有关的字**全从这里取**。
/// ⚠️ 跟钱方向有关的词必须跟着 mode 走（2026-10-09 站错队那次教训：
///    买家模式下说「钱都收齐了」= 我在往外付钱，站错边了）。
enum Terms {
    static func other(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "画师") : String(localized: "客户")
    }

    static func otherBlank(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "（没写画师）") : String(localized: "（没写客户）")
    }

    /// 已收 / 已付那格
    static func paid(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "已付") : String(localized: "已收定金")
    }

    /// 还差的那部分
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

    static func newRecord(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "新增约稿") : String(localized: "新增接稿")
    }

    static func editRecord(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "编辑约稿") : String(localized: "编辑接稿")
    }

    static func searchHint(_ m: AppMode) -> String {
        String(localized: "搜\(other(m))、内容或备注")
    }

    static func topSpender(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "花得最多的画师") : String(localized: "赚得最多的客户")
    }

    static func totalLabel(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "总支出") : String(localized: "总稿酬")
    }

    static func monthlyLabel(_ m: AppMode) -> String {
        m == .buyer ? String(localized: "每月约稿花销") : String(localized: "每月稿酬")
    }
}

// MARK: - 金额格式

/// 整数不写小数点，有小数才两位（跟安卓 `cbMoney` 一个口径）
enum Money {
    static func text(_ v: Double) -> String {
        if abs(v.rounded() - v) < 0.005 {
            return "¥" + String(format: "%.0f", v.rounded())
        }
        return "¥" + String(format: "%.2f", v)
    }
}
