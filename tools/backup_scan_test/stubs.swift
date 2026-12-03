//
//  stubs.swift
//
//  `Backup.swift` 在真 App 里依赖存储层。这里给出最小替身，
//  让那个文件能单独在 macOS 上编译 —— 只为了测 `Backup.scan` 的筛选逻辑。
//

import Foundation

struct Commission: Codable, Equatable {
    var id: UUID = UUID()
    var title: String = ""
    var fee: Double = 0
    /// 参考图 —— 形状跟真工程 `Models.swift` 的 `PhotoItem` 一致：`{"name": "p1.jpg"}`
    var photos: [PhotoItem] = []
}

struct PhotoItem: Codable, Equatable {
    var name: String
}

enum Storage {
    static var items: [Commission] = []
    static var notes: [String: String] = [:]

    static func load() -> [Commission] { items }
    static func save(_ items: [Commission]) { self.items = items }
    static func loadNotes() -> [String: String] { notes }
    static func saveNotes(_ notes: [String: String]) { self.notes = notes }
}

struct CategoryDef: Codable, Hashable {
    var id: String = "x"
    var name: String = "x"
    var isBuiltIn: Bool = false
}

struct ClientCategoryDef: Codable, Hashable {
    var id: String = "x"
    var name: String = "x"
    var isBuiltIn: Bool = false
}

struct CategoryData: Codable, Equatable {
    var artistDefs: [CategoryDef] = []
    var artistMap: [String: String] = [:]
    var clientDefs: [ClientCategoryDef] = []
    var clientMap: [String: String] = [:]
}

enum CategoryStore {
    static var data = CategoryData()
    static func load() -> CategoryData { data }
    static func save(_ d: CategoryData) { data = d }
}

enum AvatarStore {
    static var map: [String: String] = [:]
    static func allBase64() -> [String: String] { map }
    static func replaceAll(_ incoming: [String: String]) { map = incoming }
}

enum PhraseBook {
    static func load() -> [String] { [] }
}

/// 真 App 里 `PhotoStore.dir` 是 `Documents/photos/`（Support.swift）。
/// 这里做成可改的，测试才能指到临时目录去。
enum PhotoStore {
    static var dir: URL = FileManager.default.temporaryDirectory
}
