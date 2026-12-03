import SwiftUI
import CryptoKit
import CommonCrypto
import Security
import LocalAuthentication

// MARK: - App 独立密码（2026-11-17 加，逸风给的参考图）
//
// 他要的是「另设一组 6 位数字，跟手机密码分开」——挡的是**知道手机密码的人**
// （家里人、借手机的、朋友），现有那套「面容 / 指纹 → 退回系统密码」挡不住这一档。
//
// 设计口径（照他发来的截图）：
//   · 标题「请输入密码解锁」，下面 6 个短横
//   · 数字键盘 3×4：左下 = 面容 / 指纹，中下 = 0，右下 = 删除
//   · 底部「无法解锁」= **唯一的出口**（见下）
//
// 🔴 **密码忘了必须有出口，否则就是把人锁在自己账本外面**（这 App 没有服务器、没有找回）。
//    出口 = 用系统验身（面容 / 指纹 / 手机密码）把 App 密码**清掉**并直接进 App。
//    代价也要说清：知道手机密码的人，也能用这条口子把密码清掉 —— 这是「能自救」换来的一点点弱。
//    设备连生物识别都没设 → 实话告诉他：只能卸载重装 + 用备份恢复。
//
// ⚠️ 密码**不进备份**：备份里一个字节都没有它。恢复备份不会带回来，也不会被清掉。
// ⚠️ 只存哈希（PBKDF2-SHA256 10 万次 + 16 字节随机盐，Keychain）—— 云备份、越狱都读不出原密码。

enum Passcode {

    private static let service = "com.xiaoxi.commissionbook.passcode"
    private static let account = "appPasscode"
    private static let iterations = 100_000
    static let length = 6

    // MARK: 存取

    static var isSet: Bool { loadRaw() != nil }

    static func set(_ code: String) {
        var salt = Data(count: 16)
        _ = salt.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        guard let hash = derive(code, salt: salt) else { return }
        let blob = "\(salt.base64EncodedString()):\(hash.base64EncodedString())"
        writeRaw(blob.data(using: .utf8)!)
    }

    static func clear() { deleteRaw() }

    static func verify(_ code: String) -> Bool {
        guard let raw = loadRaw(),
              let text = String(data: raw, encoding: .utf8) else { return false }
        let parts = text.split(separator: ":")
        guard parts.count == 2,
              let salt = Data(base64Encoded: String(parts[0])),
              let want = Data(base64Encoded: String(parts[1])),
              let got = derive(code, salt: salt) else { return false }
        // 定长比较，别用 == 提前返回（虽然这不是网络场景，规矩一样照办）
        return got.count == want.count && zip(got, want).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    /// PBKDF2-SHA256：6 位数字只有 100 万种组合，不加迭代就等着被离线爆破
    private static func derive(_ code: String, salt: Data) -> Data? {
        let pw = Array(code.utf8)
        guard !pw.isEmpty else { return nil }
        var out = Data(count: 32)
        let st: Int32 = out.withUnsafeMutableBytes { o in
            salt.withUnsafeBytes { s in
                pw.withUnsafeBufferPointer { p in
                    p.baseAddress!.withMemoryRebound(to: Int8.self, capacity: pw.count) { pp in
                        CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pp, pw.count,
                                             s.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                             CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                             UInt32(iterations),
                                             o.bindMemory(to: UInt8.self).baseAddress, 32)
                    }
                }
            }
        }
        return st == kCCSuccess ? out : nil
    }

    // MARK: Keychain 读写（这个小工具只在这里用）

    private static func writeRaw(_ data: Data) {
        deleteRaw()
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            // 只在本机、解锁后可读：不进 iCloud 钥匙串（换了手机也读不到，本来就是本机锁）
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        SecItemAdd(q as CFDictionary, nil)
    }

    private static func loadRaw() -> Data? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private static func deleteRaw() {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - 设置 / 修改 / 关闭 App 密码（设置页里那个 Sheet）

struct PasscodeSetupSheet: View {
    var onChanged: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var oldCode = ""
    @State private var first = ""
    @State private var second = ""
    @State private var error: String? = nil
    /// 已设过密码时，先验旧密码才允许改 —— 不然拿到手机的人能直接把锁换掉
    @State private var unlockedToEdit = false

    private var editing: Bool { Passcode.isSet && unlockedToEdit }
    private var needOld: Bool { Passcode.isSet && !unlockedToEdit }

    var body: some View {
        NavigationStack {
            Form {
                if needOld {
                    Section {
                        SecureField("旧密码（6 位）", text: $oldCode)
                            .keyboardType(.numberPad)
                    } header: {
                        Text("先验一下旧密码")
                    } footer: {
                        Text("改密码、关密码之前要先输一次旧的。")
                    }
                    Section {
                        Button("继续") {
                            guard oldCode.count == Passcode.length, Passcode.verify(oldCode) else {
                                error = String(localized: "旧密码不对")
                                return
                            }
                            error = nil
                            unlockedToEdit = true
                        }
                    }
                } else {
                    Section {
                        SecureField("新密码（6 位数字）", text: $first)
                            .keyboardType(.numberPad)
                        SecureField("再输一次", text: $second)
                            .keyboardType(.numberPad)
                    } header: {
                        Text("设置 App 密码")
                    } footer: {
                        Text("这串密码跟手机密码是分开的，只存在这台手机上（只存哈希，读不出来），也不会写进备份。忘了的话，锁屏上点「无法解锁」，用面容 / 指纹把它清掉。")
                    }

                    Section {
                        Button("保存密码") {
                            guard first.count == Passcode.length,
                                  first.allSatisfy(\.isNumber) else {
                                error = String(localized: "密码得是 6 位数字")
                                return
                            }
                            guard first == second else {
                                error = String(localized: "两次输入不一致")
                                return
                            }
                            Passcode.set(first)
                            error = nil
                            onChanged()
                            dismiss()
                        }

                        if Passcode.isSet {
                            Button("关闭 App 密码", role: .destructive) {
                                Passcode.clear()
                                onChanged()
                                dismiss()
                            }
                        }
                    }
                }

                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle("App 密码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 输密码的锁屏（照他给的参考图画的）

struct PasscodeLockScreen: View {
    /// 解开了 —— 让外层把锁摘掉
    var onUnlock: () -> Void

    @State private var entered = ""
    @State private var shake = false
    @State private var failed = 0
    @State private var note: String? = nil
    /// 连错 5 次之后才把「清掉 App 密码」那个出口露出来（平时不显示）
    @State private var showEscape = false

    private var dotsFilled: Int { entered.count }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 40)

            Text("请输入密码解锁")
                .font(.headline)

            // 6 个短横：进了几位就填几位。
            // 尺寸照参考图量的：截图里约 30–35px 长、6–8px 粗 ⇒ 13–14pt × 3pt 左右的短横。
            HStack(spacing: 16) {
                ForEach(0..<Passcode.length, id: \.self) { i in
                    Capsule()
                        .fill(i < dotsFilled ? Color.primary : Color.primary.opacity(0.22))
                        .frame(width: 16, height: 4)
                        .animation(.easeOut(duration: 0.12), value: dotsFilled)
                }
            }
            .padding(.top, 22)
            .offset(x: shake ? 8 : 0)
            .animation(shake ? .default.repeatCount(3, autoreverses: true).speed(6) : .default, value: shake)

            if let note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                    .padding(.top, 14)
            }

            Spacer()

            keypad

            // 底部这块**固定高度**（2026-11-17 第三轮改）：
            // ① 他报「密码键盘太靠下了」—— 参考图里键盘底边在屏幕约 78% 处，
            //    下面留着一大片空，所以这儿给一个固定的下边距把键盘抬起来；
            // ② 高度固定还有个好处：自救那行小字冒出来时，键盘不会跟着往上跳。
            ZStack {
                if showEscape && Biometrics.available() {
                    Button {
                        forgot()
                    } label: {
                        Text("验证本人后清除 App 密码")
                            .font(.subheadline)
                    }
                }
            }
            .frame(height: 168)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .onAppear { note = nil }
    }

    // MARK: 键盘

    // 按键尺寸照参考图量的（截图约 946px 宽 → 2.43 倍 = 390pt 屏幕）：
    // 键 ≈ 160px ≈ 64pt，横向间距 ≈ 100px ≈ 40pt，纵向 ≈ 70px ≈ 26pt，
    // 整个键盘宽度约占屏幕 73%（3×64 + 2×40 = 272 / 390 ≈ 70%，对得上）。
    private let keySize: CGFloat = 64
    private let gapH: CGFloat = 40
    private let gapV: CGFloat = 26

    private var keypad: some View {
        VStack(spacing: gapV) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: gapH) {
                    ForEach(1...3, id: \.self) { col in
                        digitButton(String(row * 3 + col))
                    }
                }
            }
            HStack(spacing: gapH) {
                // 左下：面容 / 指纹（设备没设就不摆这个键，别给一个点了没用的口子）
                if Biometrics.available() {
                    Button {
                        Biometrics.authenticate(reason: String(localized: "解锁约稿账本")) { ok in
                            if ok { onUnlock() }
                        }
                    } label: {
                        Image(systemName: Biometrics.symbol)
                            .font(.system(size: 26))
                            .foregroundStyle(.primary)
                            .frame(width: keySize, height: keySize)
                    }
                    .buttonStyle(.plain)
                } else {
                    Color.clear.frame(width: keySize, height: keySize)
                }

                digitButton("0")

                Button {
                    if !entered.isEmpty { entered.removeLast() }
                } label: {
                    Image(systemName: "delete.left")
                        .font(.system(size: 24))
                        .foregroundStyle(.primary)
                        .frame(width: keySize, height: keySize)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func digitButton(_ d: String) -> some View {
        Button {
            tap(d)
        } label: {
            Text(d)
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.primary)
                .frame(width: keySize, height: keySize)
                // 参考图里是**大圆角的方块**（不是正圆）、底色接近纯白、没有描边也没有阴影。
                // 用系统语义色，深色模式下自动变成深灰 —— 别写死白色，不然深色模式里白块刺眼。
                .background(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                )
                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: 逻辑

    private func tap(_ d: String) {
        guard entered.count < Passcode.length else { return }
        note = nil
        entered += d
        guard entered.count == Passcode.length else { return }

        if Passcode.verify(entered) {
            entered = ""
            onUnlock()
        } else {
            failed += 1
            entered = ""
            shake.toggle()
            // 连错 5 次 → 把自救出口露出来（平时不显示，跟参考图一样干净）
            if failed >= 5 {
                showEscape = true
                note = nil
            } else {
                note = String(localized: "密码不对，再试一次")
            }
        }
    }

    /// 唯一的自救出口：用系统验身把 App 密码清掉
    private func forgot() {
        guard Biometrics.available() else {
            note = String(localized: "这台设备没设面容 / 指纹，也没有密码 —— 只能卸载重装，再用备份恢复账本")
            return
        }
        Biometrics.authenticate(reason: String(localized: "验证本人后清除 App 密码")) { ok in
            if ok {
                Passcode.clear()
                onUnlock()
            }
        }
    }
}
