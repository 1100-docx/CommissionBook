//
//  main.swift
//
//  备份扫描回归测试（2026-12-03）。
//
//  起因：逸风报「软件总是会把 avatars.json 识别成备份文件」。
//  真机上没法断点，所以把 `Backup.scan` 拆出可传目录的版本，在这里用临时目录复现。
//
//  跑法（在工程根目录）：
//      swiftc -o /tmp/backup_scan_test Backup.swift BackupCrypto.swift PhotoBackup.swift \
//             ArtistPhotoBackup.swift tools/backup_scan_test/stubs.swift \
//             tools/backup_scan_test/main.swift
//      /tmp/backup_scan_test
//
//  ⚠️ 2026-12-06：`Backup.swift` 后来又要用到 `BackupCrypto` / `PhotoBackup` /
//     `ArtistPhotoBackup`，这三份都得一起编进来（原来那条命令只有 Backup.swift，
//     早就编不过了）。这三个文件都只依赖 Foundation，所以能在 macOS 上真跑。
//

import Foundation

var failures = 0

func check(_ ok: Bool, _ what: String, _ detail: String = "") {
    if ok {
        print("  ✅ \(what)")
    } else {
        failures += 1
        print("  ❌ \(what)\(detail.isEmpty ? "" : " — \(detail)")")
    }
}

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("cb_backup_test_\(UUID().uuidString)")
let docs = root.appendingPathComponent("Documents")
let backups = docs.appendingPathComponent("约稿账本备份")
try! fm.createDirectory(at: backups, withIntermediateDirectories: true)

func write(_ dir: URL, _ name: String, _ body: String) {
    try! body.write(to: dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
}

// —— Documents 根目录：「文件」App 里显示成「约稿账本」的那一层 ——
write(docs, "commissions.json", #"{"anything":1}"#)                 // App 家底
write(docs, "artistNotes.json", #"{"a":"b"}"#)                      // App 家底
write(docs, "categories.json", #"{"artistCategoryDefs":[]}"#)        // App 家底
write(docs, "crashlog.json", #"{"logs":[]}"#)                       // App 家底
write(docs, "avatars.json", #"{"画师甲":"QkFTRTY0","画师乙":"QkFTRTY0"}"#)  // ← 就是它被误列
write(docs, "qr-incoming-ABC.json", #"[{"title":"扫码来的"}]"#)       // 临时件，形状像备份
write(docs, "commissions-读不出来-1700000000.json", #"{"oops":1}"#)  // 坏文件病历本
write(docs, "约稿账本-20261203-120000.json",                        // 真备份（字典带 commissions）
      #"{"commissions":[{"title":"单1"},{"title":"单2"}],"artistNotes":{},"artistAvatars":{"画师甲":"QkFTRTY0"}}"#)
write(docs, "老备份.json", #"[{"title":"a"},{"title":"b"},{"title":"c"}]"#)  // 光秃秃数组
write(docs, "坏掉的.json", #"{"commissions":[{"title":"被截断""#)          // 非法 JSON

// —— 备份子文件夹 ——
write(backups, "最新快照.json", #"{"commissions":[]}"#)              // 固定名快照，不给选
write(backups, "约稿账本-20261201-100000.json", #"{"commissions":[]}"#)
write(backups, "avatars.json", #"{"画师甲":"QkFTRTY0"}"#)            // 内容闸要拦住它

let list = Backup.scan(docsRoot: docs, backupsDir: backups)
let names = Set(list.map { $0.url.lastPathComponent })

print("\n扫描结果（\(list.count) 条）：")
for c in list {
    print("  · \(c.url.lastPathComponent)  条数=\(c.count.map(String.init) ?? "读不出来")  加密=\(c.encrypted)")
}

print("\n检查项：")

// ① 报的那个 bug
check(!names.contains("avatars.json"),
      "avatars.json 不再出现在候选里",
      "它俩都在，说明名字闸或内容闸漏了")

// ② App 自己的家底一个都不许露
for n in ["commissions.json", "artistNotes.json", "categories.json", "crashlog.json"] {
    check(!names.contains(n), "\(n) 不出现", "这是 App 家底")
}

// ③ 临时件 / 病历本
check(!names.contains("qr-incoming-ABC.json"), "qr-incoming-*.json 不出现（形状像备份，靠名字挡住）")
check(!names.contains("commissions-读不出来-1700000000.json"), "commissions-读不出来-*.json 不出现（前缀挡住）")

// ④ 固定名快照不参与挑选
check(!names.contains("最新快照.json"), "最新快照.json 不出现（它只是给「文件」App 显形用的）")

// ⑤ 真备份必须在，而且要报对条数
if let c = list.first(where: { $0.url.lastPathComponent == "约稿账本-20261203-120000.json" }) {
    check(c.count == 2, "Documents 里的真备份在，条数 2", "实际 \(String(describing: c.count))")
} else {
    check(false, "Documents 里的真备份在", "被漏掉了")
}
if let c = list.first(where: { $0.url.lastPathComponent == "约稿账本-20261201-100000.json" }) {
    check(c.count == 0, "备份文件夹里的备份在，条数 0", "实际 \(String(describing: c.count))")
} else {
    check(false, "备份文件夹里的备份在", "被漏掉了")
}

// ⑥ 老格式（光秃秃数组）
if let c = list.first(where: { $0.url.lastPathComponent == "老备份.json" }) {
    check(c.count == 3, "光秃秃数组算备份，条数 3", "实际 \(String(describing: c.count))")
} else {
    check(false, "光秃秃数组算备份", "被漏掉了 —— 这是之前修过的第二个 bug")
}

// ⑦ 解析不出来的仍然列出（否则用户以为文件被吞了）
if let c = list.first(where: { $0.url.lastPathComponent == "坏掉的.json" }) {
    check(c.count == nil, "非法 JSON 仍然列出、条数标读不出来", "实际 \(String(describing: c.count))")
} else {
    check(false, "非法 JSON 仍然列出", "被悄悄丢掉了 —— 这是之前修过的 bug")
}

// ⑧ 备份子文件夹里的内容闸
check(list.allSatisfy { $0.url.lastPathComponent != "avatars.json" }, "备份文件夹里的假 avatars.json 也不出现")

// ─────────────────────────────────────────────────────────────
// ⑨ 参考图进出备份（2026-12-03 补；第二天按安卓源码改成
//    `commissions[].photos[].b64` 的形状，顶层 artistPhotos 不许碰）
// ─────────────────────────────────────────────────────────────
print("\n参考图进出备份：")

let photosDir = root.appendingPathComponent("photos")
try! fm.createDirectory(at: photosDir, withIntermediateDirectories: true)
PhotoStore.dir = photosDir

// 两张「假 jpg」—— 故意用二进制字节，验证 base64 往返一个字节都不差
let jpegA = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10] + (0..<300).map { UInt8($0 % 251) })
let jpegB = Data([0xFF, 0xD8, 0xFF, 0xE1] + (0..<77).map { UInt8(($0 * 7) % 253) })
try! jpegA.write(to: photosDir.appendingPathComponent("pA.jpg"))
try! jpegB.write(to: photosDir.appendingPathComponent("pB.jpg"))
// 没挂在任何单子上的野文件不该被打包（它的名字不在 photos 里）
try! Data([0x00, 0x01, 0x02]).write(to: photosDir.appendingPathComponent("orphan.jpg"))

var c1 = Commission(title: "带图的一条")
c1.photos = [PhotoItem(name: "pA.jpg"), PhotoItem(name: "pB.jpg")]
// 名字对不上实际文件的那种 —— 安卓也是「只留名字，图缺一张」
var c2 = Commission(title: "图丢了一条")
c2.photos = [PhotoItem(name: "丢失的.jpg")]

let payload = Backup.makePayload([c1, c2])
let recs = payload["commissions"] as? [Any] ?? []
func photosOf(_ i: Int) -> [[String: Any]] {
    guard i < recs.count, let r = recs[i] as? [String: Any],
          let p = r["photos"] as? [Any] else { return [] }
    return p.compactMap { $0 as? [String: Any] }
}

let p0 = photosOf(0)
check(p0.count == 2, "第一条的 2 张图都在", "实际 \(p0.count) 张")
check(p0.allSatisfy { $0["name"] != nil && $0["b64"] != nil },
      "每张图都带 name + b64（安卓 export 的形状）",
      "实际 \(p0.map { Array($0.keys).sorted() })")
check(p0.first.flatMap { ($0["b64"] as? String).flatMap { Data(base64Encoded: $0) } } == jpegA,
      "pA.jpg 的 b64 解码回去跟原文件字节一致")

let p1 = photosOf(1)
check(p1.count == 1 && p1[0]["name"] as? String == "丢失的.jpg" && p1[0]["b64"] == nil,
      "取不到图的照片只留 name、不带 b64（跟安卓一样，不让整份备份导不出去）")

check(payload["artistPhotos"] == nil,
      "一张画师图片备注都没挂时，连 artistPhotos 键都不写（跟安卓一个规矩）",
      "实际有 \(String(describing: payload["artistPhotos"]))")

// ⑨-b 换机场景：本地图没了，从「安卓导出的那种」备份恢复 → 图回来、字节一致
try? fm.removeItem(at: photosDir.appendingPathComponent("pA.jpg"))
try? fm.removeItem(at: photosDir.appendingPathComponent("pB.jpg"))
try? fm.removeItem(at: photosDir.appendingPathComponent("orphan.jpg"))
let androidStyle = root.appendingPathComponent("安卓导出的备份.json")
try! JSONSerialization.data(withJSONObject: payload).write(to: androidStyle)
_ = Backup.restore(from: androidStyle)
let restoredA = try? Data(contentsOf: photosDir.appendingPathComponent("pA.jpg"))
let restoredB = try? Data(contentsOf: photosDir.appendingPathComponent("pB.jpg"))
check(restoredA == jpegA, "从备份恢复后 pA.jpg 跟原文件字节完全一致",
      "落盘 \(restoredA?.count ?? -1) 字节 / 原 \(jpegA.count) 字节")
check(restoredB == jpegB, "从备份恢复后 pB.jpg 跟原文件字节完全一致",
      "落盘 \(restoredB?.count ?? -1) 字节 / 原 \(jpegB.count) 字节")
check(!fm.fileExists(atPath: photosDir.appendingPathComponent("丢失的.jpg").path),
      "只留名字没带 b64 的那张不会被凭空造出一个空文件")

// ⑨-c 备份是外部文件，里面的文件名不许把文件写到目录外面去
let evilDir = root.appendingPathComponent("evil")
try! fm.createDirectory(at: evilDir, withIntermediateDirectories: true)
let wrote = PhotoBackup.write(["../../escaped.jpg": jpegA.base64EncodedString()], into: evilDir)
let escaped = root.appendingPathComponent("escaped.jpg")
let landed = evilDir.appendingPathComponent("escaped.jpg")
check(wrote == 1 && fm.fileExists(atPath: landed.path) && !fm.fileExists(atPath: escaped.path),
      "带 ../ 的文件名被掐成纯文件名，没写到目录外面")

// ─────────────────────────────────────────────────────────────
// ⑩ 画师图片备注进出备份（2026-12-06 加，形状照安卓逐字节对齐）
//    `artistPhotos = { "画师名": [ {"name":"ap1.jpg","b64":"…"} ] }`
// ─────────────────────────────────────────────────────────────
print("\n画师图片备注进出备份：")

ArtistPhotoBackup.docsRoot = root
let apDir = ArtistPhotoBackup.dir
let apA = Data([0xFF, 0xD8, 0xFF, 0xE0] + (0..<200).map { UInt8(($0 * 3) % 249) })
let apB = Data([0xFF, 0xD8, 0xFF, 0xE2] + (0..<55).map { UInt8(($0 * 5) % 247) })
try! apA.write(to: apDir.appendingPathComponent("apAAA.jpg"))
try! apB.write(to: apDir.appendingPathComponent("apBBB.jpg"))
ArtistPhotoBackup.setNames(["apAAA.jpg", "apBBB.jpg"], for: "画师甲")
// 名字挂着但图没了的（手动清过沙盒那种）
ArtistPhotoBackup.setNames(["apCCC.jpg"], for: "画师乙")

let payload2 = Backup.makePayload([c1])
guard let apObj = payload2["artistPhotos"] as? [String: Any] else {
    print("  ❌ artistPhotos 键没写出来")
    exit(1)
}
let apA1 = apObj["画师甲"] as? [[String: Any]] ?? []
let apB1 = apObj["画师乙"] as? [[String: Any]] ?? []
check(apA1.count == 2, "画师甲的 2 张都进备份了", "实际 \(apA1.count) 张")
check(apA1.allSatisfy { $0["name"] != nil && $0["b64"] != nil },
      "形状是 {name,b64}（安卓 export 的形状）",
      "实际 \(apA1.map { Array($0.keys).sorted() })")
check(apA1.first.flatMap { ($0["b64"] as? String).flatMap { Data(base64Encoded: $0) } } == apA,
      "apAAA.jpg 的 b64 解码回去跟原文件字节一致")
check(apB1.count == 1 && apB1[0]["name"] as? String == "apCCC.jpg" && apB1[0]["b64"] == nil,
      "图丢了的只留 name、不带 b64（跟参考图一个兜底）")

// 换机：本地全删 → 从「安卓导出的那种」备份恢复 → 图回来、索引回来、字节一致
try? fm.removeItem(at: apDir.appendingPathComponent("apAAA.jpg"))
try? fm.removeItem(at: apDir.appendingPathComponent("apBBB.jpg"))
ArtistPhotoBackup.writeIndex([:])
let apBackup = root.appendingPathComponent("带画师图片备注的备份.json")
try! JSONSerialization.data(withJSONObject: payload2).write(to: apBackup)
_ = Backup.restore(from: apBackup)
let reA = try? Data(contentsOf: apDir.appendingPathComponent("apAAA.jpg"))
check(reA == apA, "恢复后 apAAA.jpg 跟原文件字节完全一致",
      "落盘 \(reA?.count ?? -1) 字节 / 原 \(apA.count) 字节")
check(ArtistPhotoBackup.names(for: "画师甲") == ["apAAA.jpg", "apBBB.jpg"],
      "恢复后索引回到「画师甲 → 两张」",
      "实际 \(ArtistPhotoBackup.names(for: "画师甲"))")
check(!fm.fileExists(atPath: apDir.appendingPathComponent("apCCC.jpg").path),
      "只留名字没带 b64 的那张不会被凭空造出一个空文件")

// 老备份没有 artistPhotos 键 → 本机挂着的那几张**不许被清空**
ArtistPhotoBackup.setNames(["apAAA.jpg"], for: "画师丙")
let oldBackup = root.appendingPathComponent("老式没有图片备注的备份.json")
try! JSONSerialization.data(withJSONObject: ["commissions": []]).write(to: oldBackup)
_ = Backup.restore(from: oldBackup)
check(ArtistPhotoBackup.names(for: "画师丙") == ["apAAA.jpg"],
      "老备份（没这个键）不会把本机的图片备注清空",
      "实际 \(ArtistPhotoBackup.names(for: "画师丙"))")

try? fm.removeItem(at: root)

print("")
if failures == 0 {
    print("全部通过 ✅")
    exit(0)
} else {
    print("\(failures) 项失败 ❌")
    exit(1)
}
