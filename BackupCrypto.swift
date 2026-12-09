//
//  BackupCrypto.swift
//  备份加密 —— AES-256-GCM + PBKDF2-SHA256 20 万次
//
//  ⚠️ 2026-12-04 补（逸风问：「为什么 iOS 导出/分享备份不要求输密码，安卓会」）。
//     答案是 iOS 这边**只写了一半**：`BackupCrypto` 只有 decrypt、没有 encrypt，
//     设置里也没有任何地方能设备份密码（`backupPassword` 这个 key 全工程只有读没有写，
//     `hasPassword` 永远是 false）。所以那条路走不到，导出的备份一律是明文。
//     更糟的是 `makePayload` 本来还会写 `encrypted: true` 而**不带密文** ——
//     哪天有人把密码塞进 UserDefaults，就会导出一份「自称加密了的明文」。
//     现在按安卓 `BackupCrypto.kt` 逐字节对齐补上，那个假标记也删了。
//
//  信封格式（跟安卓**一个字节都不能差**，两边要能互读）：
//
//      {"format":"commissionbook-backup","v":1,"enc":"AES-256-GCM",
//       "kdf":"PBKDF2-SHA256","iter":200000,
//       "salt":"<16 字节 base64>","nonce":"<12 字节 base64>","data":"<密文+16 字节 tag>"}
//
//  · 密钥 = PBKDF2-HmacSHA256(密码, salt, iter) → 256 位
//  · AES/GCM/NoPadding，IV 12 字节，tag 128 位，**tag 拼在密文末尾**（安卓 doFinal 就是这口径）
//  · base64 标准、带 padding、不换行（= 安卓 Base64.NO_WRAP = Data.base64EncodedString()）
//  · 密码按 **UTF-8** 取字节 —— 安卓 Conscrypt 也是 UTF-8。别改成 UTF-16：ASCII 密码
//    两边会立刻对不上（UTF-16 每字符两个字节，密钥全错）
//
//  ⚠️ 密码丢了 = 这份文件永久打不开，没有找回。界面上必须写清楚。
//  ⚠️ 只加密**手动分享出去**那一份；本机自动快照 / 「立即备份一份」留明文（跟安卓同口径）。
//
//  ⚠️ 这个文件**只许用 Foundation + CryptoKit + CommonCrypto + Security**，
//     别把 SwiftUI 拖进来 —— `tools/backup_crypto_test` 要在 macOS 上原样编译它跑回归。
//     设密码 / 输密码的那两屏在 `BackupPasswordSheet.swift`。
//

import Foundation
import CryptoKit
import CommonCrypto
import Security

enum BackupCrypto {

    /// 迭代次数 —— 跟安卓 `BackupCrypto.ITERATIONS` 是同一个数。
    /// 改它等于把两边所有老备份全废掉（读的时候会优先用文件里写的 `iter`，所以只废新文件）。
    static let iterations = 200_000

    /// 解密时允许的迭代次数上限（2026-12-09 加，跟安卓 `MAX_ITER` 同一个数）。
    ///
    /// ⚠️ `iter` / `salt` 都是**从别人递过来的文件里读出来的** —— 正常备份是 20 万次 / 16 字节盐，
    ///    但一份坏掉或故意做的文件可以写 20 亿次，让 App 在 PBKDF2 里算到天荒地老（界面看着就是「卡死」）。
    ///    上限只用来挡这种「拿参数当棍子」的情况，正常备份远低于它。
    static let maxIterations = 1_000_000

    /// 解密时允许的盐长度上限（字节）。安卓 `MAX_SALT` 也是 64。
    static let maxSaltLen = 64

    /// 密码最短长度（安卓 `SettingsScreen.kt` 里也是 6）
    static let minPasswordLength = 6

    private static let saltLen = 16
    private static let ivLen = 12
    private static let tagLen = 16

    // MARK: - 认信封

    /// 这段文本是不是加密信封（不是的话 = 老明文备份，照常导）
    static func isSealed(_ text: String) -> Bool {
        guard let d = text.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return false }
        return isSealed(o)
    }

    /// 这个字典是不是加密信封。
    /// 只看 `enc` / `salt` / `data` 三个键 —— 安卓 `isSealed` 也是这个判据。
    static func isSealed(_ obj: [String: Any]) -> Bool {
        guard let enc = obj["enc"] as? String, !enc.isEmpty,
              let salt = obj["salt"] as? String, !salt.isEmpty,
              let data = obj["data"] as? String, !data.isEmpty else { return false }
        return true
    }

    // MARK: - 加密

    /// 明文 JSON 文本 → 信封 JSON 文本。
    /// - Returns: 密码空 / 环境异常 → nil
    static func seal(_ plain: String, password: String) -> String? {
        guard !password.isEmpty else { return nil }

        let salt = randomBytes(saltLen)
        let iv = randomBytes(ivLen)
        guard salt.count == saltLen, iv.count == ivLen else { return nil }

        let key = deriveKey(password: password, salt: salt, iterations: iterations)
        guard let nonce = try? AES.GCM.Nonce(data: iv),
              let box = try? AES.GCM.seal(Data(plain.utf8), using: key, nonce: nonce) else { return nil }

        // 安卓的密文 = ct 后面直接跟 16 字节 tag（Cipher.doFinal 的返回形状）
        var blob = box.ciphertext
        blob.append(box.tag)

        return envelopeJSON(salt: salt, iv: iv, data: blob)
    }

    // MARK: - 解密

    /// 信封 JSON 文本 → 明文 JSON 文本。
    /// **密码不对 / 文件坏了都返回 nil**（不区分 —— 别给猜密码的人递线索，跟安卓一个口径）
    static func open(_ envelope: String, password: String) -> String? {
        guard let d = envelope.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              isSealed(o),
              let saltB64 = o["salt"] as? String, let salt = Data(base64Encoded: saltB64),
              let ivB64 = o["nonce"] as? String, let iv = Data(base64Encoded: ivB64),
              let dataB64 = o["data"] as? String, let blob = Data(base64Encoded: dataB64),
              iv.count == ivLen, blob.count > tagLen else { return nil }

        // `iter` 听文件里写的（安卓 open 也是照读，不写死）
        let iter = (o["iter"] as? Int) ?? iterations
        // ⚠️ 2026-12-09 加（跟安卓 BackupCrypto.open 同一口径）：
        //    这两个数来自**别人递过来的文件**（可能是损坏的、也可能是故意做的），不能照单全收。
        //    以前只检查 `iter > 0` —— 一份写着 `iter = 2000000000` 的备份会让 PBKDF2 算好几分钟，
        //    界面看着就是「卡死」，用户只会一直点、一直重试。上限给 100 万次：正常备份 20 万，留足余量。
        guard iter > 0, iter <= maxIterations else { return nil }
        guard salt.count >= 1, salt.count <= maxSaltLen else { return nil }

        let key = deriveKey(password: password, salt: salt, iterations: iter)
        let ct = blob.prefix(blob.count - tagLen)
        let tag = blob.suffix(tagLen)
        guard let box = try? AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv),
                                               ciphertext: ct, tag: tag),
              let plain = try? AES.GCM.open(box, using: key) else { return nil }
        return String(data: plain, encoding: .utf8)
    }

    // MARK: - 零件

    /// 手拼 JSON，不用 `JSONSerialization`：键顺序跟安卓 `JSONObject().put(...)` 一模一样，
    /// 两边 diff 起来能一眼对上。JSON 本身对顺序不敏感，纯粹为了好读。
    /// （值全是固定 ASCII 和 base64，不含引号反斜杠，不需要转义。）
    private static func envelopeJSON(salt: Data, iv: Data, data: Data) -> String {
        let parts = [
            "\"format\": \"commissionbook-backup\"",
            "\"v\": 1",
            "\"enc\": \"AES-256-GCM\"",
            "\"kdf\": \"PBKDF2-SHA256\"",
            "\"iter\": \(iterations)",
            "\"salt\": \"\(salt.base64EncodedString())\"",
            "\"nonce\": \"\(iv.base64EncodedString())\"",
            "\"data\": \"\(data.base64EncodedString())\"",
        ]
        return "{\n  " + parts.joined(separator: ",\n  ") + "\n}"
    }

    static func randomBytes(_ n: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: n)
        let status = SecRandomCopyBytes(kSecRandomDefault, n, &bytes)
        guard status == errSecSuccess else { return Data() }
        return Data(bytes)
    }

    /// PBKDF2-HmacSHA256 → AES-256 密钥（32 字节）
    static func deriveKey(password: String, salt: Data, iterations: Int) -> SymmetricKey {
        SymmetricKey(data: Data(deriveRaw(password: password, salt: salt, iterations: iterations)))
    }

    // MARK: - 给「二维码传输」复用的原语（2026-12-09 加）
    //
    // 逸风 2026-12-09 的要求：二维码传输别自己造一套加密，**直接复用**备份这套
    // AES-256-GCM + PBKDF2-SHA256 20 万次。所以这里把底层抠出来公开，两处用同一份参数
    // —— 改 `iterations` 就是两边一起变，不会出现「备份 20 万、传输 1 万」这种错配。
    // 跟安卓 `BackupCrypto.deriveRaw / sealRaw / openRaw / hmac / b64url` 一一对应。
    //
    // ⚠️ 这里给的密钥是**可清零的 `[UInt8]`**（不是 `SymmetricKey`）：
    //    传输结束 / 超时要把它抹掉，`SymmetricKey` 抹不了。

    /// 二维码传输用的迭代次数（跟备份文件同一套）
    static var transferIterations: Int { iterations }

    /// 密码 + 盐 → 32 字节密钥。`iterations` 会被夹到 `[1, maxIterations]`，挡住外面塞进来的怪值。
    /// ⚠️ 密码按 **UTF-8** 取字节（`withCString` 就是 UTF-8），跟安卓 Conscrypt 同口径。
    static func deriveRaw(password: String, salt: Data,
                          iterations: Int = BackupCrypto.iterations) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 32)
        let iter = max(1, min(iterations, maxIterations))
        _ = password.withCString { pwd in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),
                                 pwd, strlen(pwd),
                                 [UInt8](salt), salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                 UInt32(iter), &bytes, bytes.count)
        }
        return bytes
    }

    /// AES-256-GCM 加密 → `[12 字节 IV][密文 + 16 字节 tag]`（每次都是新 IV）。
    /// 形状跟安卓 `sealRaw` 一模一样 —— 扫码端 `openRaw` 直接吃这个 blob。
    static func sealRaw(_ plain: Data, key: [UInt8]) -> Data? {
        guard key.count == 32 else { return nil }
        let iv = randomBytes(ivLen)
        guard iv.count == ivLen,
              let nonce = try? AES.GCM.Nonce(data: iv),
              let box = try? AES.GCM.seal(plain, using: SymmetricKey(data: Data(key)), nonce: nonce) else {
            return nil
        }
        var out = iv
        out.append(box.ciphertext)
        out.append(box.tag)
        return out
    }

    /// 解密 `[12 字节 IV][密文 + tag]`。密码 / 数据不对返回 nil。
    static func openRaw(_ blob: Data, key: [UInt8]) -> Data? {
        guard key.count == 32, blob.count > ivLen + tagLen else { return nil }
        let iv = blob.prefix(ivLen)
        let ct = blob.dropFirst(ivLen).dropLast(tagLen)
        let tag = blob.suffix(tagLen)
        guard let nonce = try? AES.GCM.Nonce(data: iv),
              let box = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: ct, tag: tag) else { return nil }
        return try? AES.GCM.open(box, using: SymmetricKey(data: Data(key)))
    }

    /// HMAC-SHA256(key, msg) —— 二维码里的 verifier 和确认包都是拿它算的
    static func hmac(_ key: [UInt8], _ msg: String) -> [UInt8] {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(msg.utf8),
                                                  using: SymmetricKey(data: Data(key)))
        return Array(mac)
    }

    /// base64url、不带 `=` 填充：二维码里的盐和 verifier 用它
    /// （JSON + 二维码都安全，不会被转义坑到）。跟安卓 `Base64.URL_SAFE or NO_PADDING` 同口径。
    static func b64url(_ bytes: [UInt8]) -> String {
        Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func unb64url(_ s: String) -> Data? {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        t = t.replacingOccurrences(of: "-", with: "+")
             .replacingOccurrences(of: "_", with: "/")
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t)
    }

    /// 把密钥抹掉（`[UInt8]` 是值类型，只能就地清零 —— 调用方必须传同一个变量进来）
    static func zeroize(_ bytes: inout [UInt8]) {
        for i in bytes.indices { bytes[i] = 0 }
        bytes.removeAll()
    }
}

/// 一把「能抹掉的密钥」。
///
/// ⚠️ 为什么不用裸 `[UInt8]`：Swift 的数组是值类型，随手传一次就多一份拷贝，
///    清掉手里那份不等于清掉所有副本。这里用**引用类型**把它包起来，所有用它的地方
///    共享同一块内存，`wipe()` 一次就真的抹掉了；`deinit` 再兜一道底
///    （传输结束 / 超时 / 出错随便哪条路走掉，都不会留一把明文密钥在内存里）。
final class TransferKey {
    private(set) var bytes: [UInt8]

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    var isEmpty: Bool { bytes.isEmpty }

    func wipe() {
        for i in bytes.indices { bytes[i] = 0 }
        bytes.removeAll()
    }

    deinit { wipe() }
}
