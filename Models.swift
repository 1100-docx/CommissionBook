import Foundation
import SwiftUI

// MARK: - 进度
// rawValue 就是存盘值，一个字节都不许改（跟安卓版一致）

enum CommissionStatus: String, CaseIterable, Identifiable {
    case quoting   = "待报价"
    case deposit   = "已付定金"
    case drawing   = "绘制中"
    case delivered = "已交付"

    var id: String { rawValue }

    /// 显示用（跟着语言走）
    var label: String { String(localized: LocalizedStringResource(stringLiteral: rawValue)) }

    /// 阶段走了几格：0 / 1 / 2 / 3
    var stageIndex: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    static var stageCount: Int { allCases.count }

    var color: Color {
        switch self {
        case .quoting:   return .orange
        case .deposit:   return .yellow
        case .drawing:   return .blue
        case .delivered: return .green
        }
    }

    init(label: String?) {
        self = Self.allCases.first { $0.rawValue == label } ?? .quoting
    }
}

// MARK: - 使用模式

enum AppMode: String, CaseIterable, Identifiable {
    case buyer  = "buyer"
    case artist = "artist"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .buyer:  return String(localized: "买家")
        case .artist: return String(localized: "画师")
        }
    }
    init(key: String?) { self = Self.allCases.first { $0.rawValue == key } ?? .buyer }

    /// 设置页「使用模式」下方的说明（原文来自 IPA 本地化）
    var blurb: String {
        switch self {
        case .buyer:
            return String(localized: "我出钱约别人的稿：记「约了谁、给到哪一步」。对方叫「画师」，钱那栏叫「已付 / 未付」。")
        case .artist:
            return String(localized: "别人找我画：记「谁找我、定金收没收、尾款还没收」。对方叫「客户」，钱那栏叫「已收定金 / 待收尾款」。")
        }
    }

    // MARK: 界面用词（跟安卓版 Terms 一一对应）
    /// 对方：买家模式是「画师」，画师模式是「客户」
    var other: String { self == .buyer ? String(localized: "画师") : String(localized: "客户") }
    var otherBlank: String { self == .buyer ? String(localized: "未填画师") : String(localized: "未填客户") }
    /// 已收/已付那格
    var paidWord: String { self == .buyer ? String(localized: "已付") : String(localized: "已收定金") }
    /// 还差多少那格（分享卡上「已付 ¥x · 未付 ¥y」右边那个词）
    var unpaidWord: String { self == .buyer ? String(localized: "未付") : String(localized: "待收尾款") }
    var unpaidNoneWord: String { self == .buyer ? String(localized: "全付清了") : String(localized: "全收齐了") }
    var emptyWord: String { self == .buyer ? String(localized: "还没有约稿") : String(localized: "还没有约稿") }
    var archivedEmptyWord: String { String(localized: "还没有归档的约稿") }
    var listTitle: String { self == .buyer ? String(localized: "我的约稿") : String(localized: "我的订单") }
    var totalWord: String { self == .buyer ? String(localized: "总价") : String(localized: "稿酬") }
    var topSpenderTitle: String { self == .buyer ? String(localized: "花得最多的画师") : String(localized: "赚得最多的客户") }
    var scheduleTitle: String { self == .buyer ? String(localized: "交付排期") : String(localized: "交稿排期") }
    var handWord: String { self == .buyer ? String(localized: "待交付") : String(localized: "待交稿") }
    var periodTitle: String { self == .buyer ? String(localized: "本月 / 本年支出") : String(localized: "本月 / 本年收入") }
    var searchHint: String { String(localized: "搜索\(other)") }
    func statusText(_ s: CommissionStatus) -> String {
        (self == .artist && s == .deposit) ? String(localized: "已收定金") : s.label
    }
}

// MARK: - 使用权等级

enum UsageRight: String, CaseIterable, Identifiable {
    case none         = "none"
    case personal     = "personal"
    case noncommercial = "noncommercial"
    case commercial   = "commercial"
    case derivative   = "derivative"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .none:           return String(localized: "未指定")
        case .personal:       return String(localized: "个人使用")
        case .noncommercial:  return String(localized: "非商用")
        case .commercial:     return String(localized: "商用")
        case .derivative:     return String(localized: "二创")
        }
    }
    init(key: String?) { self = Self.allCases.first { $0.rawValue == key } ?? .none }
}

// MARK: - 交付时段

enum DeliverySlot: String, CaseIterable, Identifiable {
    case none = "none"
    case morning = "morning"
    case noon = "noon"
    case afternoon = "afternoon"
    case evening = "evening"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .none:      return String(localized: "不指定")
        case .morning:   return String(localized: "早上")
        case .noon:      return String(localized: "中午")
        case .afternoon: return String(localized: "下午")
        case .evening:   return String(localized: "晚上")
        }
    }
    init(key: String?) { self = Self.allCases.first { $0.rawValue == key } ?? .none }
}

// MARK: - 一张参考图

struct PhotoItem: Codable, Identifiable, Hashable {
    var id: String { name }
    var name: String
}

struct PhotoViewRequest: Identifiable {
    let id = UUID()
    let index: Int
}

// MARK: - 水印

/// 水印的混合模式（2026-12-07 加，群里 星辉Xinghui 提的：「可以选择两种模式，
/// 一种正常，一种正片叠底」，筱樾回「行」）。
///
/// · `normal`  —— 就是原来那套：半透明字直接盖在图上
/// · `multiply` —— 正片叠底：只有比底色**深**的部分才显现，浅色会被吃掉。
///   白字 + 正片叠底 = 看不见（白色乘任何颜色都不变），所以这档要**配深色**用。
///
/// 存盘用英文 key（`normal` / `multiply`），跟 `usage` / `slot` 一个规矩：
/// 界面文案怎么改都不动数据。安卓认的是同名键。
enum WatermarkBlend: String, Codable, CaseIterable, Identifiable {
    case normal
    case multiply

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal:   return String(localized: "正常")
        case .multiply: return String(localized: "正片叠底")
        }
    }
}

struct WatermarkStyle {
    var text: String
    var colorArgb: Int
    var percent: Double
    /// 老数据 / 没设过 → 正常
    var blend: WatermarkBlend = .normal
    /// 字号（2026-12-14 加的高级选项）。**不是绝对 pt**，是「相对短边的比例刻度」：
    /// 实际字号 = 短边 × size / 240 —— 这样同一套参数在预览小样和导出大图上
    /// 占的比例一样，才谈得上「所见即所得」。默认 24 = 短边的 1/10（跟安卓原来那档一致）。
    var size: Double = Watermark.defaultSize
    /// 倾斜角（度，0…360），顺时针为正、我们取负值画（左低右高）。默认 45
    var angle: Double = Watermark.defaultAngle
}

enum Watermark {
    /// 默认颜色（2026-12-08 改）：浅蓝 #CFE6FF —— 筱樾指定的预设，浅底深底都比纯白稳
    static let defaultColorArgb: Int = 0xFFCFE6FF
    static let defaultPercent: Double = 30

    // MARK: 高级选项（2026-12-14 加，筱樾：「新增高级选项，里面是字号调节与倾斜角度控制」）

    /// 字号范围 12…72、默认 24。24 对应「短边的 1/10」，就是原来写死的那档
    static let minSize: Double = 12
    static let maxSize: Double = 72
    static let defaultSize: Double = 24

    /// 倾角范围 0…360、默认 45（原来是写死的 -25）
    static let minAngle: Double = 0
    static let maxAngle: Double = 360
    static let defaultAngle: Double = 45

    /// 快捷倾角（筱樾：「最好能提供一个 0°、45°、90° 的快捷选择」）
    static let quickAngles: [Double] = [0, 45, 90]

    /// 内容字数上限（筱樾：「水印输入内容上限为20字」）
    static let maxTextCount: Int = 20

    /// 把实际字号算出来：短边 × size / 240。
    /// ⚠️ 预览与导出**必须**都调这一个函数，否则又会「预览一个样、导出一个样」。
    static func fontSize(shortSide: Double, size: Double) -> Double {
        max(1, shortSide * size / 240)
    }

    /// 常用颜色预设（2026-12-08 加，筱樾：「把浅蓝 #CFE6FF 设成取色器里的一个默认预设」）。
    /// iOS 的系统 `ColorPicker` **没有**预设槽，所以编辑器里另摆一排色块，点一下就换。
    /// ⚠️ 顺序就是界面上的顺序：浅蓝（默认）、白、深墨。
    static let presetColorArgb: [Int] = [0xFFCFE6FF, 0xFFFFFFFF, 0xFF1B1B1F]

    /// 推荐不透明度区间（2026-12-08 加）：拿真图六档各渲一遍挑出来的 ——
    /// 正常 20–40%（30 最稳）、正片叠底 50–70%（60 最稳，因为它只会压暗、天生弱一截）。
    static func recommendedPercentRange(_ blend: WatermarkBlend) -> ClosedRange<Double> {
        blend == .multiply ? 50...70 : 20...40
    }

    /// 换模式时把不透明度拉回推荐区间里；已经在区间内就不动（不跟用户抢滑块）。
    static func snapToRecommended(_ percent: Double, blend: WatermarkBlend) -> Double {
        let r = recommendedPercentRange(blend)
        if r.contains(percent) { return percent }
        return blend == .multiply ? 60 : 30
    }

    static let minPercent: Double = 5
    static let maxPercent: Double = 100

    static func active(enabled: Bool, text: String) -> Bool {
        enabled && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 这个颜色有多亮（0…1）。用来判断「白字配正片叠底 = 看不见」这种搭配
    /// 2026-12-07 加：渲图核对时发现，白字选正片叠底会**完全消失**
    /// （白乘任何颜色都不变），所以编辑器里要当场提示换深色。
    static func brightness(_ argb: Int) -> Double {
        let r = Double((argb >> 16) & 0xFF) / 255
        let g = Double((argb >> 8) & 0xFF) / 255
        let b = Double(argb & 0xFF) / 255
        return 0.299 * r + 0.587 * g + 0.114 * b
    }

    /// 白色 / 接近白色 + 正片叠底 → 看不见
    static func needsDarkerColorForMultiply(_ argb: Int) -> Bool {
        brightness(argb) > 0.72
    }

    static func color(_ argb: Int) -> Color {
        Color(red:   Double((argb >> 16) & 0xFF) / 255,
              green: Double((argb >> 8) & 0xFF) / 255,
              blue:  Double(argb & 0xFF) / 255,
              opacity: Double((argb >> 24) & 0xFF) / 255)
    }
    static func argb(from color: Color) -> Int {
        let r = UIColor(color)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        r.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return (Int(alpha * 255) << 24) | (Int(red * 255) << 16) | (Int(green * 255) << 8) | Int(blue * 255)
    }
}

// MARK: - 一条约稿

struct Commission: Identifiable, Codable, Equatable {
    /// onChange 需要判等；按全部存储字段比较，任何改动都触发存盘
    static func == (l: Commission, r: Commission) -> Bool {
        l.id == r.id && l.artist == r.artist && l.title == r.title &&
        l.total == r.total && l.deposit == r.deposit && l.status == r.status &&
        l.date == r.date && l.archived == r.archived && l.deadline == r.deadline &&
        l.slot == r.slot && l.note == r.note && l.mode == r.mode &&
        l.photos == r.photos && l.wmOn == r.wmOn && l.wmText == r.wmText &&
        l.wmColorArgb == r.wmColorArgb && l.wmPercent == r.wmPercent && l.usage == r.usage
            && l.wmBlend == r.wmBlend
            && l.wmSize == r.wmSize && l.wmAngle == r.wmAngle
    }

    var id: UUID = UUID()
    var artist: String = ""
    var title: String = ""
    var total: Double = 0
    var deposit: Double = 0
    var status: CommissionStatus = .quoting
    var date: Date = .now
    var archived: Bool = false
    var deadline: Date? = nil
    var slot: DeliverySlot = .none
    var note: String = ""
    var mode: AppMode = .buyer
    var photos: [PhotoItem] = []
    var wmOn: Bool = false
    var wmText: String = ""
    var wmColorArgb: Int = Watermark.defaultColorArgb
    var wmPercent: Double = Watermark.defaultPercent
    /// 水印混合模式（2026-12-07 加）。老数据没有这个键 → 正常，界面不会突然变样
    var wmBlend: WatermarkBlend = .normal
    /// 字号刻度 / 倾斜角（2026-12-14 加的高级选项）。老数据没有这两个键 → 取默认值
    var wmSize: Double = Watermark.defaultSize
    var wmAngle: Double = Watermark.defaultAngle
    var usage: UsageRight = .none

    /// 编辑表单新增条目时用的构造（Views.swift 里带标签传参）
    init(id: UUID = UUID(), artist: String = "", title: String = "", total: Double = 0,
         deposit: Double = 0, status: CommissionStatus = .quoting, date: Date = .now,
         archived: Bool = false, deadline: Date? = nil, slot: DeliverySlot = .none,
         note: String = "", mode: AppMode = .buyer, photos: [PhotoItem] = [],
         wmOn: Bool = false, wmText: String = "", wmColorArgb: Int = Watermark.defaultColorArgb,
         wmPercent: Double = Watermark.defaultPercent, wmBlend: WatermarkBlend = .normal,
         wmSize: Double = Watermark.defaultSize, wmAngle: Double = Watermark.defaultAngle,
         usage: UsageRight = .none) {
        self.id = id; self.artist = artist; self.title = title; self.total = total
        self.deposit = deposit; self.status = status; self.date = date; self.archived = archived
        self.deadline = deadline; self.slot = slot; self.note = note; self.mode = mode
        self.photos = photos; self.wmOn = wmOn; self.wmText = wmText
        self.wmColorArgb = wmColorArgb; self.wmPercent = wmPercent; self.usage = usage
        self.wmBlend = wmBlend
        self.wmSize = wmSize; self.wmAngle = wmAngle
    }

    var unpaid: Double { max(0, total - deposit) }

    /// 阶段条：总格数 / 当前走到第几格（Views.swift 的 stageBar 用）
    static var stageCount: Int { CommissionStatus.allCases.count }
    var stageIndex: Int { status.stageIndex }

    var watermark: WatermarkStyle? {
        Watermark.active(enabled: wmOn, text: wmText)
            ? WatermarkStyle(text: wmText.trimmingCharacters(in: .whitespacesAndNewlines),
                             colorArgb: wmColorArgb, percent: wmPercent, blend: wmBlend,
                             size: wmSize, angle: wmAngle)
            : nil
    }

    func daysLeft(now: Date = .now) -> Int? {
        guard let d = deadline else { return nil }
        var cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let target = cal.startOfDay(for: d)
        return cal.dateComponents([.day], from: today, to: target).day
    }

    func timeProgress(now: Date = .now) -> Double? {
        guard let d = deadline else { return nil }
        let span = d.timeIntervalSince(date)
        guard span > 0 else { return 1 }
        return min(max(now.timeIntervalSince(date) / span, 0), 1)
    }

    // MARK: 自定义 Codable —— 键名跟安卓/备份格式严格一致

    enum CodingKeys: String, CodingKey {
        case id, artist, title, total, deposit, status, date, archived
        case deadline, note, mode, photos, wm, wmText, wmColor, wmPercent, wmBlend
        case wmSize, wmAngle
        case usage, slot
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let idStr = try c.decodeIfPresent(String.self, forKey: .id),
           let parsed = UUID(uuidString: idStr) {
            id = parsed
        } else {
            id = UUID()
        }
        artist   = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
        title    = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        total    = try c.decodeIfPresent(Double.self, forKey: .total) ?? 0
        deposit  = try c.decodeIfPresent(Double.self, forKey: .deposit) ?? 0
        status   = CommissionStatus(label: try c.decodeIfPresent(String.self, forKey: .status))
        date     = try c.decodeIfPresent(Date.self, forKey: .date) ?? .now
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        deadline = try c.decodeIfPresent(Date.self, forKey: .deadline)
        note     = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        mode     = AppMode(key: try c.decodeIfPresent(String.self, forKey: .mode))
        usage    = UsageRight(key: try c.decodeIfPresent(String.self, forKey: .usage))
        slot     = DeliverySlot(key: try c.decodeIfPresent(String.self, forKey: .slot))
        // 老数据 photos 是纯字符串数组，两种都认
        if let names = try? c.decodeIfPresent([String].self, forKey: .photos) {
            photos = (names ?? []).map { PhotoItem(name: $0) }
        } else if let items = try? c.decodeIfPresent([PhotoItem].self, forKey: .photos) {
            photos = items ?? []
        }
        wmOn       = try c.decodeIfPresent(Bool.self, forKey: .wm) ?? false
        wmText     = try c.decodeIfPresent(String.self, forKey: .wmText) ?? ""
        wmColorArgb = try c.decodeIfPresent(Int.self, forKey: .wmColor) ?? Watermark.defaultColorArgb
        let p = try c.decodeIfPresent(Double.self, forKey: .wmPercent) ?? Watermark.defaultPercent
        wmPercent = p
        // 混合模式（2026-12-07 加）。老数据/安卓旧包没有这个键 → 正常
        wmBlend = WatermarkBlend(rawValue: try c.decodeIfPresent(String.self, forKey: .wmBlend) ?? "") ?? .normal
        // 字号 / 倾角（2026-12-14 加）。老数据没有这两个键 → 用默认值，界面不变样
        wmSize  = try c.decodeIfPresent(Double.self, forKey: .wmSize) ?? Watermark.defaultSize
        wmAngle = try c.decodeIfPresent(Double.self, forKey: .wmAngle) ?? Watermark.defaultAngle
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id.uuidString.uppercased(), forKey: .id)
        try c.encode(artist, forKey: .artist)
        try c.encode(title, forKey: .title)
        try c.encode(total, forKey: .total)
        try c.encode(deposit, forKey: .deposit)
        try c.encode(status.rawValue, forKey: .status)
        try c.encode(date, forKey: .date)
        try c.encode(archived, forKey: .archived)
        if let d = deadline { try c.encode(d, forKey: .deadline) }
        try c.encode(note, forKey: .note)
        try c.encode(mode.rawValue, forKey: .mode)
        try c.encode(usage.rawValue, forKey: .usage)
        try c.encode(slot.rawValue, forKey: .slot)
        if !photos.isEmpty { try c.encode(photos, forKey: .photos) }
        if wmOn || !wmText.isEmpty {
            try c.encode(wmOn, forKey: .wm)
            try c.encode(wmText, forKey: .wmText)
            try c.encode(wmColorArgb, forKey: .wmColor)
            try c.encode(wmPercent, forKey: .wmPercent)
            // ⚠️ 只在**不是正常**的时候才写这个键 —— 保持老备份/安卓那份 JSON 一字不差，
            //    正常模式写进去等于给安卓塞一个它不认识的键（它虽然会忽略，但没必要）
            if wmBlend != .normal {
                try c.encode(wmBlend.rawValue, forKey: .wmBlend)
            }
            // 同理：只有**偏离默认值**才写，默认 24 / 45 不写 ——
            // 老版本安卓不认这两个键（会忽略），但没必要求把 JSON 弄胖
            if wmSize != Watermark.defaultSize { try c.encode(wmSize, forKey: .wmSize) }
            if wmAngle != Watermark.defaultAngle { try c.encode(wmAngle, forKey: .wmAngle) }
        }
    }
}
