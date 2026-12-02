//
//  CBSecurity.swift   ·   锁屏 / 备份加密 / 隐私政策与首次同意
//
//  对标安卓：
//   · 锁屏 = 4 位密码 + 生物识别（关了保护也要先验身才能关 —— 安卓 3.7.4 的规矩）
//   · 备份加密 = 口令 → PBKDF2-HMAC-SHA256（20 万次）→ AES-256-GCM
//   · 隐私政策 = 首次启动要同意，之后在设置里还能翻
//
//  ⚠️ 退出/切到后台立刻盖一层遮罩 —— 否则切应用时任务切换器里能截到账本内容，
//     那等于锁屏白做（安卓那边也是同一个处理）。
//

import SwiftUI
import LocalAuthentication
import CryptoKit
import CommonCrypto

// MARK: - 密码存盘（只存加盐哈希，不存明文）

enum Passcode {
    private static let hashKey = "passHash"
    private static let saltKey = "passSalt"
    private static let lockKey = "lockEnabled"
    private static let bioKey  = "bioUnlock"

    static var isSet: Bool { UserDefaults.standard.string(forKey: hashKey) != nil }

    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: lockKey) && isSet }
        set { UserDefaults.standard.set(newValue, forKey: lockKey) }
    }

    static var bioEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: bioKey) }
        set { UserDefaults.standard.set(newValue, forKey: bioKey) }
    }

    static func set(_ code: String) {
        let salt = Passcode.randomSalt()
        UserDefaults.standard.set(salt, forKey: saltKey)
        UserDefaults.standard.set(hash(code, salt: salt), forKey: hashKey)
    }

    static func verify(_ code: String) -> Bool {
        guard let salt = UserDefaults.standard.string(forKey: saltKey),
              let saved = UserDefaults.standard.string(forKey: hashKey) else { return false }
        return hash(code, salt: salt) == saved
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: hashKey)
        UserDefaults.standard.removeObject(forKey: saltKey)
        UserDefaults.standard.set(false, forKey: lockKey)
    }

    private static func randomSalt() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
    }

    /// 加盐 SHA-256。4 位数字本来就不强，加盐 + 迭代拉长一点暴力成本。
    private static func hash(_ code: String, salt: String) -> String {
        var data = Data((salt + code).utf8)
        for _ in 0..<2_000 {
            data = Data(SHA256.hash(data: data))
        }
        return data.base64EncodedString()
    }
}

// MARK: - 锁屏

struct LockScreen: View {
    var onUnlock: () -> Void

    @State private var code = ""
    @State private var wrong = false
    @State private var shake = false

    private var bioReady: Bool { Passcode.bioEnabled && Biometrics.available() }

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 46))
                .foregroundStyle(.tint)
            Text(String(localized: "输入密码解锁"))
                .font(.headline)
            HStack(spacing: 16) {
                ForEach(0..<4, id: \.self) { i in
                    Circle()
                        .fill(i < code.count ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(width: 14, height: 14)
                }
            }
            .offset(x: shake ? 8 : 0)
            .animation(.default, value: shake)

            if wrong {
                Text(String(localized: "密码不对，再试一次"))
                    .font(.footnote).foregroundStyle(.red)
            }

            keypad
            Spacer()
            if bioReady {
                Button {
                    Biometrics.authenticate(reason: String(localized: "解锁约稿账本")) { ok in
                        if ok { onUnlock() }
                    }
                } label: {
                    Label(String(localized: "用指纹 / 面容解锁"),
                          systemImage: Biometrics.symbol)
                        .font(.callout)
                }
            }
            Spacer().frame(height: 20)
        }
        .onAppear {
            if bioReady {
                Biometrics.authenticate(reason: String(localized: "解锁约稿账本")) { ok in
                    if ok { onUnlock() }
                }
            }
        }
    }

    private var keypad: some View {
        let keys: [[String]] = [["1","2","3"], ["4","5","6"], ["7","8","9"], ["", "0", "⌫"]]
        return VStack(spacing: 12) {
            ForEach(keys, id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(row, id: \.self) { k in
                        if k.isEmpty {
                            Color.clear.frame(width: 72, height: 52)
                        } else {
                            Button {
                                tap(k)
                            } label: {
                                Text(k)
                                    .font(.title3.weight(.medium))
                                    .frame(width: 72, height: 52)
                                    .background(Color.secondary.opacity(0.12),
                                                in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func tap(_ k: String) {
        wrong = false
        if k == "⌫" {
            if !code.isEmpty { code.removeLast() }
            return
        }
        guard code.count < 4 else { return }
        code += k
        if code.count == 4 {
            if Passcode.verify(code) {
                onUnlock()
            } else {
                wrong = true
                shake = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { shake = false }
                code = ""
            }
        }
    }
}

// MARK: - 锁状态（放在 AppState 外面，跟界面解耦）

final class LockGate: ObservableObject {
    @Published var locked: Bool = false

    func lockIfNeeded() {
        locked = Passcode.enabled
    }
}

// MARK: - 备份加密（PBKDF2 + AES-256-GCM）

/// 文件格式（自描述，方便两端以后对齐）：
///   magic  "CBBK1" (5B) | salt (16B) | nonce (12B) | ciphertext+tag
enum BackupCrypto {
    static let magic = Data("CBBK1".utf8)
    static let rounds: UInt32 = 200_000

    static func encrypt(_ plain: Data, passphrase: String) -> Data? {
        guard let salt = randomBytes(16) else { return nil }
        guard let key = derive(passphrase, salt: salt) else { return nil }
        guard let sealed = try? AES.GCM.seal(plain, using: key) else { return nil }
        let nonce = Data(sealed.nonce)

        var out = Data()
        out.append(magic)
        out.append(salt)
        out.append(nonce)
        out.append(sealed.ciphertext)
        out.append(sealed.tag)
        return out
    }

    static func decrypt(_ blob: Data, passphrase: String) -> Data? {
        let head = magic.count + 16 + 12
        guard blob.count > head + 16, blob.prefix(magic.count) == magic else { return nil }

        let salt = blob.subdata(in: magic.count..<(magic.count + 16))
        let nonceData = blob.subdata(in: (magic.count + 16)..<head)
        let rest = blob.suffix(from: head)
        guard rest.count > 16 else { return nil }

        let body = rest.prefix(rest.count - 16)
        let tag = rest.suffix(16)
        guard let key = derive(passphrase, salt: salt),
              let nonce = try? AES.GCM.Nonce(data: nonceData),
              let box = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: body, tag: tag),
              let plain = try? AES.GCM.open(box, using: key) else { return nil }
        return plain
    }

    // MARK: 内部

    private static func randomBytes(_ n: Int) -> Data? {
        var b = [UInt8](repeating: 0, count: n)
        guard SecRandomCopyBytes(kSecRandomDefault, n, &b) == errSecSuccess else { return nil }
        return Data(b)
    }

    /// PBKDF2-HMAC-SHA256（20 万次）→ 32 字节密钥
    static func derive(_ passphrase: String, salt: Data) -> SymmetricKey? {
        let pass = Array(passphrase.utf8)
        var out = [UInt8](repeating: 0, count: 32)

        let status = salt.withUnsafeBytes { saltPtr -> Int32 in
            guard let saltBase = saltPtr.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                pass, pass.count,
                saltBase, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                rounds,
                &out, out.count
            )
        }
        guard status == kCCSuccess else { return nil }
        return SymmetricKey(data: Data(out))
    }
}
