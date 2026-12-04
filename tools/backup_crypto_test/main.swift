//
//  tools/backup_crypto_test/main.swift
//  备份加密回归测试 —— 直接在 macOS 上编译 `BackupCrypto.swift` 跑。
//
//  为什么能在 macOS 上跑：`BackupCrypto.swift` 只依赖 Foundation + CryptoKit +
//  CommonCrypto + Security，**故意不碰 SwiftUI**（界面在 BackupPasswordSheet.swift）。
//  所以 `swiftc BackupCrypto.swift main.swift` 就能验，不用开模拟器。
//
//  跑法（见 tools/run_backup_crypto_test.sh）：
//    1. Python 按**安卓算法**封一份 → /tmp/cb_android_envelope.json
//    2. 这个程序去解它（证明 Swift 解得开安卓的）
//    3. 这个程序再封一份 → /tmp/cb_ios_envelope.json
//    4. Python 去解它（证明安卓解得开 Swift 的）
//  两头都通，才算「互传」是真通了，而不是自己跟自己玩。
//

import Foundation

var failed = 0
func check(_ ok: Bool, _ what: String, _ detail: String = "") {
    if ok {
        print("  ✅ \(what)")
    } else {
        failed += 1
        print("  ❌ \(what)\(detail.isEmpty ? "" : " — \(detail)")")
    }
}

// MARK: - 输入

let plainPath = "/tmp/cb_plain.json"
let androidPath = "/tmp/cb_android_envelope.json"
let androidCJKPath = "/tmp/cb_android_envelope_cjk.json"
let outPath = "/tmp/cb_ios_envelope.json"

guard let plain = try? String(contentsOfFile: plainPath, encoding: .utf8) else {
    print("!! 先跑 Python 生成向量：/tmp/cbvenv/bin/python tools/backup_crypto_vector.py make")
    exit(2)
}
guard let androidEnvelope = try? String(contentsOfFile: androidPath, encoding: .utf8),
      let androidCJK = try? String(contentsOfFile: androidCJKPath, encoding: .utf8) else {
    print("!! 缺安卓向量文件，先跑 make")
    exit(2)
}

let ASCII_PWD = "hello123"
let CJK_PWD = "密码abc123"

// MARK: - 1. 认出信封

print("\n[1] 认信封")
check(BackupCrypto.isSealed(androidEnvelope), "安卓封的那份认得出来")
check(BackupCrypto.isSealed(androidCJK), "安卓（中文密码）那份认得出来")
check(!BackupCrypto.isSealed(plain), "明文备份**不**当成加密的")
check(!BackupCrypto.isSealed("{\"commissions\":[]}"), "普通 payload 不当成加密的")
check(!BackupCrypto.isSealed("这不是 JSON"), "坏文本不当成加密的")
check(!BackupCrypto.isSealed("{\"enc\":\"AES-256-GCM\",\"salt\":\"aa\"}"), "只有 enc+salt 没有 data 不算")

// MARK: - 2. 解安卓封的

print("\n[2] 解安卓封的那份（PBKDF2 20 万次 + AES-256-GCM，ct‖tag）")
let opened = BackupCrypto.open(androidEnvelope, password: ASCII_PWD)
check(opened != nil, "解开了")
check(opened == plain, "解出来的明文跟原文**逐字相同**",
      opened == nil ? "返回 nil" : "长度 \(opened!.count) vs \(plain.count)")
check(BackupCrypto.open(androidEnvelope, password: "hello124") == nil, "密码错一位 → nil")
check(BackupCrypto.open(androidEnvelope, password: "") == nil, "空密码 → nil")

print("\n[3] 中文密码（验 UTF-8 取字节，别退化成 UTF-16）")
let openedCJK = BackupCrypto.open(androidCJK, password: CJK_PWD)
check(openedCJK == plain, "中文密码也解得开", openedCJK == nil ? "返回 nil" : "内容不一致")

// MARK: - 4. 坏文件不许瞎解

print("\n[4] 坏信封一律 nil（不许崩、不许返回半截）")
if var obj = (try? JSONSerialization.jsonObject(with: Data(androidEnvelope.utf8))) as? [String: Any] {
    // 密文截断
    var truncated = obj
    var blob = Data(base64Encoded: obj["data"] as! String)!
    blob = blob.prefix(blob.count - 4)
    truncated["data"] = blob.base64EncodedString()
    let t = (try? JSONSerialization.data(withJSONObject: truncated)).flatMap { String(data: $0, encoding: .utf8) }
    check(t == nil || BackupCrypto.open(t!, password: ASCII_PWD) == nil, "密文被截断 → nil")

    // nonce 长度不对
    var badNonce = obj
    badNonce["nonce"] = Data(repeating: 1, count: 8).base64EncodedString()
    let n = (try? JSONSerialization.data(withJSONObject: badNonce)).flatMap { String(data: $0, encoding: .utf8) }
    check(n == nil || BackupCrypto.open(n!, password: ASCII_PWD) == nil, "nonce 只有 8 字节 → nil")

    // 改掉 iter（模拟被人乱改）
    obj["iter"] = 1000
    let i = (try? JSONSerialization.data(withJSONObject: obj)).flatMap { String(data: $0, encoding: .utf8) }
    check(i == nil || BackupCrypto.open(i!, password: ASCII_PWD) == nil, "iter 被改成 1000 → nil")
}

// MARK: - 5. 自己封一份给安卓解

print("\n[5] 封一份出来（等下让 Python 按安卓算法解）")
let sealed = BackupCrypto.seal(plain, password: CJK_PWD)
check(sealed != nil, "封成功")
if let sealed {
    check(BackupCrypto.isSealed(sealed), "自己封的认得出是信封")
    check(BackupCrypto.open(sealed, password: CJK_PWD) == plain, "自己封的自己解得开")
    check(BackupCrypto.open(sealed, password: "错的密码") == nil, "自己封的换密码解不开")

    if let obj = (try? JSONSerialization.jsonObject(with: Data(sealed.utf8))) as? [String: Any] {
        check(obj["format"] as? String == "commissionbook-backup", "format 键对")
        check(obj["v"] as? Int == 1, "v = 1")
        check(obj["enc"] as? String == "AES-256-GCM", "enc 键对")
        check(obj["kdf"] as? String == "PBKDF2-SHA256", "kdf 键对")
        check(obj["iter"] as? Int == 200_000, "iter = 200000")
        let salt = Data(base64Encoded: obj["salt"] as? String ?? "")
        let nonce = Data(base64Encoded: obj["nonce"] as? String ?? "")
        let blob = Data(base64Encoded: obj["data"] as? String ?? "")
        check(salt?.count == 16, "salt 16 字节", "\(salt?.count ?? -1)")
        check(nonce?.count == 12, "nonce 12 字节", "\(nonce?.count ?? -1)")
        check(blob?.count == plain.utf8.count + 16, "密文长度 = 明文 + 16 字节 tag",
              "\(blob?.count ?? -1) vs \(plain.utf8.count + 16)")
        // 两次封的 salt / nonce 不许一样
        let again = BackupCrypto.seal(plain, password: CJK_PWD)
        if let a2 = again.flatMap({ (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }) {
            check(a2["salt"] as? String != obj["salt"] as? String, "两次封的 salt 不同（随机）")
            check(a2["nonce"] as? String != obj["nonce"] as? String, "两次封的 nonce 不同（GCM 不能复用）")
        }
    }
    try? sealed.write(toFile: outPath, atomically: true, encoding: .utf8)
    print("  → 写到 \(outPath)")
}

check(BackupCrypto.seal(plain, password: "") == nil, "空密码拒绝封包")
check(BackupCrypto.minPasswordLength == 6, "最短密码 6 位（跟安卓一致）")
check(BackupCrypto.iterations == 200_000, "迭代次数 200000（跟安卓一致）")

// MARK: - 结果

print("")
if failed == 0 {
    print("全部通过")
    exit(0)
} else {
    print("有 \(failed) 项没过")
    exit(1)
}
