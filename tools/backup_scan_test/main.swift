//
//  main.swift
//
//  备份扫描回归测试（2026-12-03）。
//
//  起因：逸风报「软件总是会把 avatars.json 识别成备份文件」。
//  真机上没法断点，所以把 `Backup.scan` 拆出可传目录的版本，在这里用临时目录复现。
//
//  跑法（在工程根目录）：
//      swiftc Backup.swift tools/backup_scan_test/stubs.swift \
//             tools/backup_scan_test/main.swift -o /tmp/backup_scan_test
//      /tmp/backup_scan_test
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
// ⑨ 参考图进出备份（2026-12-03 补：以前 artistPhotos 写死成空字典）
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
// 非图片文件不该被打包
try! "not a photo".write(to: photosDir.appendingPathComponent("readme.txt"),
                         atomically: true, encoding: .utf8)

let payload = Backup.makePayload([])
let packed = payload["artistPhotos"] as? [String: String] ?? [:]
check(packed.count == 2, "打包时把 2 张图都收进去了", "实际 \(packed.count) 张：\(packed.keys.sorted())")
check(!packed.keys.contains("readme.txt"), "非图片文件没被打包")

// ⑨-a 老备份（artistPhotos 是 {}）绝不许把本地图删掉
let oldStyle = root.appendingPathComponent("老备份-空artistPhotos.json")
try! #"{"commissions":[],"artistPhotos":{}}"#.write(to: oldStyle, atomically: true, encoding: .utf8)
_ = Backup.restore(from: oldStyle)
let stillThere = (try? fm.contentsOfDirectory(atPath: photosDir.path)) ?? []
check(stillThere.contains("pA.jpg") && stillThere.contains("pB.jpg"),
      "老备份里 artistPhotos 是空字典时，本地图没被删",
      "现在剩 \(stillThere.sorted())")

// ⑨-b 换机场景：本地图没了，从带图的备份恢复 → 图回来、字节一致
try? fm.removeItem(at: photosDir.appendingPathComponent("pA.jpg"))
try? fm.removeItem(at: photosDir.appendingPathComponent("pB.jpg"))
let withPhotos = root.appendingPathComponent("带图备份.json")
let jsonData = try! JSONSerialization.data(withJSONObject: payload)
try! jsonData.write(to: withPhotos)
_ = Backup.restore(from: withPhotos)
let restoredA = try? Data(contentsOf: photosDir.appendingPathComponent("pA.jpg"))
let restoredB = try? Data(contentsOf: photosDir.appendingPathComponent("pB.jpg"))
check(restoredA == jpegA, "换机恢复后 pA.jpg 跟原文件字节完全一致",
      "落盘 \(restoredA?.count ?? -1) 字节 / 原 \(jpegA.count) 字节")
check(restoredB == jpegB, "换机恢复后 pB.jpg 跟原文件字节完全一致",
      "落盘 \(restoredB?.count ?? -1) 字节 / 原 \(jpegB.count) 字节")

// ⑨-c 备份是外部文件，里面的文件名不许把文件写到目录外面去
let evilDir = root.appendingPathComponent("evil")
try! fm.createDirectory(at: evilDir, withIntermediateDirectories: true)
let wrote = PhotoBackup.write(["../../escaped.jpg": jpegA.base64EncodedString()], into: evilDir)
let escaped = root.appendingPathComponent("escaped.jpg")
let landed = evilDir.appendingPathComponent("escaped.jpg")
check(wrote == 1 && fm.fileExists(atPath: landed.path) && !fm.fileExists(atPath: escaped.path),
      "带 ../ 的文件名被掐成纯文件名，没写到目录外面")

try? fm.removeItem(at: root)

print("")
if failures == 0 {
    print("全部通过 ✅")
    exit(0)
} else {
    print("\(failures) 项失败 ❌")
    exit(1)
}
