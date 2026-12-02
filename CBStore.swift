//
//  CBStore.swift   ·   存盘层（与安卓共用同一份 JSON 格式）
//
//  文件：`Documents/ledger.json`
//  格式：`{ "commissions": [...], "artistNotes": {...}, "phrases": [...],
//          "artistCategoryDefs": [...], "artistCategories": {...},
//          "clientCategoryDefs": [...], "clientCategories": {...} }`
//
//  ⚠️ 两个必须守的东西：
//   ① **日期是 Swift 参考日期秒数**（2001-01-01 UTC 起算的 Double）——安卓专门写了
//      `SwiftDate` 就为了对齐这个，iOS 用 JSONEncoder 默认的 `.deferredToDate` 天然一致。
//      改成 `.iso8601` 或 Unix 毫秒，两端的备份就互不认了。
//   ② 读的时候**两种格式都要认**：完整对象 `{commissions:[...]}`、和光秃秃一个数组 `[...]`。
//      只认一种的话，把一份对面的备份放进 App 目录就会「界面全空」，用户以为数据丢了。
//

import Foundation

/// 整份存档
struct LedgerFile: Codable {
    var commissions: [Commission] = []
    /// 画师/客户备注：`{ "名字": "米画师 ID / QQ / 喜欢画什么" }`
    var artistNotes: [String: String] = [:]
    var phrases: [String] = []
    var artistCategoryDefs: [CategoryDef] = []
    /// `{ "画师名": "分类 id" }` —— 存 **id** 不存名字（改名只动清单一条）
    var artistCategories: [String: String] = [:]
    var clientCategoryDefs: [ClientCategoryDef] = []
    var clientCategories: [String: String] = [:]

    enum CodingKeys: String, CodingKey {
        case commissions, artistNotes, phrases
        case artistCategoryDefs, artistCategories
        case clientCategoryDefs, clientCategories
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        commissions = try c.decodeIfPresent([Commission].self, forKey: .commissions) ?? []
        artistNotes = try c.decodeIfPresent([String: String].self, forKey: .artistNotes) ?? [:]
        phrases = try c.decodeIfPresent([String].self, forKey: .phrases) ?? []
        artistCategoryDefs = try c.decodeIfPresent([CategoryDef].self, forKey: .artistCategoryDefs) ?? []
        artistCategories = try c.decodeIfPresent([String: String].self, forKey: .artistCategories) ?? [:]
        clientCategoryDefs = try c.decodeIfPresent([ClientCategoryDef].self, forKey: .clientCategoryDefs) ?? []
        clientCategories = try c.decodeIfPresent([String: String].self, forKey: .clientCategories) ?? [:]
    }
}

enum LedgerStore {
    static var dir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return d
    }

    static var file: URL { dir.appendingPathComponent("ledger.json") }

    /// 参考图目录（图本体在这里，json 里只留文件名）
    static var photoDir: URL {
        let d = dir.appendingPathComponent("photos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: d.path) {
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        }
        return d
    }

    static func load() -> LedgerFile {
        guard let data = try? Data(contentsOf: file) else { return LedgerFile() }

        let dec = JSONDecoder()   // ⚠️ 别改 dateDecodingStrategy

        // 完整对象
        if let f = try? dec.decode(LedgerFile.self, from: data) {
            return f
        }
        // 光秃秃一个数组（对面直接拖过来的备份）
        if let list = try? dec.decode([Commission].self, from: data) {
            var f = LedgerFile()
            f.commissions = list
            return f
        }
        return LedgerFile()
    }

    @discardableResult
    static func save(_ f: LedgerFile) -> Bool {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? enc.encode(f) else { return false }

        // 先写临时文件再原子替换 —— 半路断电/被杀不会留下一份截断的账本
        let tmp = file.appendingPathExtension("tmp")
        do {
            try data.write(to: tmp, options: .atomic)
            _ = try FileManager.default.replaceItemAt(file, withItemAt: tmp)
            return true
        } catch {
            // 替换失败就退回直接写（至少数据还在）
            return (try? data.write(to: file, options: .atomic)) != nil
        }
    }

    /// 备份文件（跟安卓同一份格式），返回文件名
    static func exportBackup(suffix: String = "") -> URL? {
        let f = load()
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? enc.encode(f) else { return nil }

        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd-HHmm"
        let name = "约稿账本备份-\(fmt.string(from: Date()))\(suffix).json"
        let url = dir.appendingPathComponent(name)
        return (try? data.write(to: url, options: .atomic)) != nil ? url : nil
    }
}
