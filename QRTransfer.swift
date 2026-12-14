//
//  QRTransfer.swift
//  二维码传输 —— 换手机时把整份账本从旧机搬到新机（**密码加密传输 v2**）
//
//  ======================================================================
//  ⚠️ 这一段是**双端协议说明**，改任何一处都必须同步改安卓的 `QrTransfer.kt`，
//     否则两台手机（一台 iOS 一台安卓）互相扫不了。协议由逸风 2026-12-09 定。
//     安卓侧实现见 CommissionBook(Android) 3.9.54。
//  ======================================================================
//
//  ① 出码端（旧手机）：
//     先让用户设一个**至少 6 位**的传输密码（输两次要一致）→ 生成 16 字节随机盐 →
//     key = PBKDF2-HmacSHA256(密码, salt, 200000 次, 256 位)，所有加解密都复用它；
//     verifier = HMAC-SHA256(key, "CB-QR-V1") 的前 8 字节，base64url。
//     二维码内容是一段 JSON（不是 URL）：
//        {"v":2,"ip":"192.168.1.23","port":41234,
//         "salt":"<base64url(16 字节)>","verifier":"<base64url(8 字节)>"}
//     ⚠️ 密码本身**不进二维码、不上网** —— 两个人各自手动输入。
//
//  ② 扫码端（新手机）：
//     解析出 ip/port/salt/verifier → 弹框让用户输密码 → 本地用同一个 salt 派生 key、
//     本地算 verifier 和二维码里那个比：
//       · 对不上 → **根本不联网**，直接算一次错，最多试 3 次；
//       · 对上了 → 连 ip:port 拉数据。
//
//  ③ 线上协议（明文 HTTP 只当信封，内容全是密文）：
//        GET /cb/ HTTP/1.1
//        X-CB-Auth: <verifier base64url>     ← 证明「我知道密码」（不是密码本身）
//        X-CB-Enc: aesgcm
//     响应：
//        200 + X-CB-Enc: aesgcm + body = [12 字节 IV][AES-256-GCM 密文 + 16 字节 tag]
//        400 = 没说要密文（**没有明文回退**）
//        403 = 密码 / verifier 不对（服务端也记次数，3 次后整场作废）
//        410 = 这张码已经用过了（只能传一次）
//        429 = 试错太多次，这场已经关掉
//
//  ③' 确认包（2026-12-09 加，逸风的要求）：
//     扫码端**解密成功之后**回一句：GET /cb/ack + X-CB-Auth + X-CB-Ack
//     （X-CB-Ack = base64url(HMAC-SHA256(key, "CB-ACK-V2") 前 16 字节)）。
//     出码端收到这一句才显示「传输完成」；等 20 秒没收到就提示「让对方重试」。
//
//  ④ 密钥生命周期：密码、派生 key 全程不落盘；key 在 `TransferKey` 里，传输结束 / 超时 /
//     出错都会清零。重启 App 什么都不剩。
//
//  ⑤ 旧格式（`http://ip:port/cb/<token>`，2026-12-09 之前的版本出的）：
//     **仍然让他传**（一台老手机 + 一台新手机谁都有个先更新的），但必须先弹一句
//     「对方版本较旧，传输未加密」—— 不能让他以为这也是加密的。
//
//  Info.plist 里必须有 NSCameraUsageDescription + NSLocalNetworkUsageDescription，
//  否则扫码和同网段连接会被系统直接掐掉，而且**不报错**，看起来就像「卡住」。
//

import SwiftUI
import Network
import CoreImage.CIFilterBuiltins
import AVFoundation

// MARK: - 协议常量（⚠️ 跟安卓 `QrTransfer.kt` 一一对应）

enum QrProtocol {
    /// 传输密码最短几位（逸风 2026-12-09 定：至少 6 位）
    static let minPasswordLen = 6
    /// 扫码端最多试错几次（出码端服务也记一份）
    static let maxAttempts = 3
    /// verifier 的固定消息，双端必须一字不差
    static let verifierMsg = "CB-QR-V1"
    /// 确认包的固定消息（HMAC(key, ACK_MSG) 前 16 字节）
    static let ackMsg = "CB-ACK-V2"
    /// 数据发出去之后，等对面确认包的最长时间
    static let ackTimeout: TimeInterval = 20
    /// 二维码协议版本：本版 = 2
    static let protocolVersion = 2
    /// 盐长度
    static let saltLen = 16
    /// 别人递过来的码里的盐，最长也不认（跟备份解密同一个上限）
    static let maxSaltLen = 64
    /// 一场传输活多久（跟安卓 `SESSION_TTL_MS` 同一个值：5 分钟）
    static let sessionTTL: TimeInterval = 300
}

/// 不区分大小写地比两串 ASCII（verifier / 确认包）——
/// 常量时间比较：verifier 本来就在二维码里（不算秘密），但没理由留时序差异。
private func secureEquals(_ a: String, _ b: String) -> Bool {
    let x = Array(a.utf8), y = Array(b.utf8)
    guard x.count == y.count, !x.isEmpty else { return false }
    var diff: UInt8 = 0
    for i in 0..<x.count { diff |= x[i] ^ y[i] }
    return diff == 0
}

// MARK: - 二维码里的目标（v2，**不含密码**）

struct TransferTarget: Equatable {
    var host: String
    var port: Int
    /// base64url(16 字节)
    var salt: String
    /// base64url(8 字节)
    var verifier: String

    var id: String { verifier }

    /// 二维码里要编的那段 JSON（键顺序跟安卓 `JSONObject().put(...)` 一致，纯粹为了好对照）
    var payload: String {
        "{\"v\":\(QrProtocol.protocolVersion),\"ip\":\"\(host)\",\"port\":\(port),"
            + "\"salt\":\"\(salt)\",\"verifier\":\"\(verifier)\"}"
    }

    /// 扫到的文本 → 目标。认不出就 nil。
    ///
    /// ⚠️ 版本号不认识就**别猜**：`v:1` 是 12-09 那版中间的过渡格式，一样当看不懂处理。
    static func parse(_ scanned: String) -> TransferTarget? {
        let s = scanned.trimmingCharacters(in: .whitespacesAndNewlines)
        // 二维码可能是纯 JSON，也可能被相机 App 包成一段文本 —— 只认里面那段 JSON
        guard let start = s.firstIndex(of: "{"),
              let end = s.lastIndex(of: "}"), start < end,
              let data = String(s[start...end]).data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }
        guard let v = (o["v"] as? NSNumber)?.intValue, v == QrProtocol.protocolVersion,
              let host = o["ip"] as? String, !host.isEmpty,
              let port = (o["port"] as? NSNumber)?.intValue, port > 0, port <= 65535,
              let salt = o["salt"] as? String, !salt.isEmpty,
              let verifier = o["verifier"] as? String, !verifier.isEmpty else {
            return nil
        }
        return TransferTarget(host: host, port: port, salt: salt, verifier: verifier)
    }
}

// MARK: - 旧格式的码（`http://ip:port/cb/<token>`，**明文**）

struct LegacyTicket: Equatable {
    var host: String
    var port: Int
    var path: String
    var url: String

    /// 扫到的文本 → 旧票据。认不出就 nil。
    /// 安卓只判前缀 `http://` / `https://`，再把最后一段当口令 —— 这里同样宽松。
    static func parse(_ s: String) -> LegacyTicket? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://"),
              let comps = URLComponents(string: trimmed),
              let host = comps.host, !host.isEmpty else { return nil }

        let last = comps.path.split(separator: "/").last.map(String.init) ?? ""
        let token = last.split(separator: "?").first.map(String.init) ?? last
        guard !token.isEmpty else { return nil }

        return LegacyTicket(host: host,
                            port: comps.port ?? 80,
                            path: comps.path.isEmpty ? "/" : comps.path,
                            url: trimmed)
    }
}

// MARK: - 要传的东西 / 收到之后怎么落库
//
// ⚠️ payload 本身永远是明文 —— 加密发生在**发出那一刻**（`BackupCrypto.sealRaw`），
//    用的是一次一密的密钥（见本文件头的协议说明）。落盘那一层的加密是另一回事，
//    见 `Backup.makeSealedFile`。

enum TransferPayload {
    static func make() -> Data? {
        let payload = Backup.makePayload(Storage.load())
        guard JSONSerialization.isValidJSONObject(payload) else { return nil }
        return try? JSONSerialization.data(withJSONObject: payload)
    }

    /// 收到之后：写到临时文件，交给 `Backup.restore` —— 分类 / 头像 / 照片 /
    /// 日期解码那些坑它都已经处理过了，这里不重复一遍。
    static func apply(_ data: Data) -> Int? {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("qr-incoming-\(UUID().uuidString).json")
        guard (try? data.write(to: tmp, options: .atomic)) != nil else { return nil }
        defer { try? FileManager.default.removeItem(at: tmp) }
        return Backup.restore(from: tmp)
    }
}

// MARK: - 二维码图

enum QRCode {
    static func make(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        // 纠错级别跟安卓一致用 L（最低）—— 码里就一小段 JSON，L 级够用，
        // 而且**码面格子更大更好扫**（安卓 `QrTransfer.qrBitmap` 同款设置）
        filter.correctionLevel = "L"
        guard let out = filter.outputImage else { return nil }
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct QRCodeView: View {
    let text: String

    var body: some View {
        if let img = QRCode.make(text) {
            Image(uiImage: img)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(10)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            Text(String(localized: "二维码画不出来，改用「分享备份」吧。"))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 裸 TCP + 手拼 HTTP/1.1
//
// ⚠️ 为什么不走 URLSession（跟安卓那边「不用 HttpURLConnection」是同一个理由）：
//    这条路只走局域网明文 HTTP，客户端和服务端都是手拼字节 —— 我们要读的是**二进制密文**，
//    而且状态码 / 自定义头（X-CB-Auth / X-CB-Enc / X-CB-Ack）全得自己看。
//    走裸 socket 也完全绕开 ATS 对 `http://192.168.x.x` 那一堆脾气。

enum QrNet {
    struct Response {
        var status = 0
        var headers: [String: String] = [:]
        var body = Data()
    }

    enum Failure: LocalizedError {
        case badPort
        case connect(String)
        case timeout
        case broken
        case badAddress

        var errorDescription: String? {
            switch self {
            case .badPort: return String(localized: "地址里的端口不对")
            case .connect(let s): return s
            case .timeout: return String(localized: "等了太久没回应")
            case .broken: return String(localized: "连接断了，重来一次")
            case .badAddress: return String(localized: "地址不合法")
            }
        }
    }

    /// 连上对面最多等多久
    static let connectTimeout: TimeInterval = 4
    /// 读回来最多等多久
    static let readTimeout: TimeInterval = 20

    /// 发一条 GET，读到对面把连接关掉（我们一律带 `Connection: close`）。
    /// ⚠️ 异步；completion 只会被调 **一次**。
    static func get(host: String,
                    port: Int,
                    path: String,
                    headers extra: [(String, String)] = [],
                    timeout: TimeInterval = readTimeout,
                    completion: @escaping (Result<Response, Error>) -> Void) {
        guard let p = UInt16(exactly: port), p > 0 else {
            completion(.failure(Failure.badPort))
            return
        }
        var req = "GET \(path) HTTP/1.1\r\n"
        req += "Host: \(host):\(port)\r\n"
        req += "User-Agent: CommissionBook\r\n"
        req += "Accept: */*\r\n"
        for (k, v) in extra { req += "\(k): \(v)\r\n" }
        req += "Connection: close\r\n\r\n"

        TCPCall(host: host, port: p, request: Data(req.utf8),
                timeout: timeout, completion: completion).start()
    }
}

/// 一次「发一条请求、读完整条响应」的对话。
/// 整个类只在自己那条串行队列上碰状态，所以不用再加锁。
private final class TCPCall {
    private let conn: NWConnection
    private let request: Data
    private let timeout: TimeInterval
    private let completion: (Result<QrNet.Response, Error>) -> Void
    private let queue = DispatchQueue(label: "com.yifeng.commissionbook.qrnet")

    private var buffer = Data()
    private var finished = false
    /// 网络是异步的 —— 自己拎着自己，活到有结果为止（有结果后置 nil 自动释放）
    private var keepAlive: TCPCall?

    init(host: String, port: UInt16, request: Data, timeout: TimeInterval,
         completion: @escaping (Result<QrNet.Response, Error>) -> Void) {
        self.conn = NWConnection(host: NWEndpoint.Host(host),
                                 port: NWEndpoint.Port(rawValue: port) ?? .any,
                                 using: .tcp)
        self.request = request
        self.timeout = timeout
        self.completion = completion
    }

    func start() {
        keepAlive = self
        conn.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.conn.send(content: self.request, completion: .contentProcessed { [weak self] err in
                    guard let self else { return }
                    if let err {
                        self.fail(QrNet.Failure.connect(err.localizedDescription))
                    } else {
                        self.receiveMore()
                    }
                })
            case .failed(let e), .waiting(let e):
                // 局域网里没这个地址时系统会先报 waiting，别当成成功
                self.fail(QrNet.Failure.connect(e.localizedDescription))
            default:
                break
            }
        }
        queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
            self?.fail(QrNet.Failure.timeout)
        }
        conn.start(queue: queue)
    }

    private func receiveMore() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 128 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty { self.buffer.append(data) }
            if error != nil || isComplete {
                self.finish()
                return
            }
            if self.bodyIsComplete() {
                self.finish()
                return
            }
            self.receiveMore()
        }
    }

    /// 头里写了 `Content-Length` 且已经收够 —— 不用等对面关连接
    private func bodyIsComplete() -> Bool {
        guard let sep = buffer.range(of: Data("\r\n\r\n".utf8)) else { return false }
        let head = String(decoding: buffer[..<sep.lowerBound], as: UTF8.self)
        for line in head.components(separatedBy: "\r\n").dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let k = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            guard k == "content-length" else { continue }
            let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard let len = Int(v) else { return false }
            return buffer.count - sep.upperBound >= len
        }
        return false
    }

    private func finish() {
        guard !finished else { return }
        let raw = buffer
        buffer = Data()
        guard let sep = raw.range(of: Data("\r\n\r\n".utf8)) else {
            complete(.failure(QrNet.Failure.broken))
            return
        }
        let head = String(decoding: raw[..<sep.lowerBound], as: UTF8.self)
        var r = QrNet.Response()
        r.body = Data(raw[sep.upperBound...])

        let lines = head.components(separatedBy: "\r\n")
        r.status = lines.first?
            .split(separator: " ").dropFirst().first
            .flatMap { Int($0) } ?? 0
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let k = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !k.isEmpty, r.headers[k] == nil { r.headers[k] = v }
        }
        // 连接没关干净时按 Content-Length 截一下，别把尾巴上的垃圾算进密文
        if let len = r.headers["content-length"].flatMap(Int.init),
           len >= 0, r.body.count > len {
            r.body = Data(r.body.prefix(len))
        }
        complete(.success(r))
    }

    private func fail(_ e: Error) {
        guard !finished else { return }
        complete(.failure(e))
    }

    private func complete(_ result: Result<QrNet.Response, Error>) {
        finished = true
        conn.cancel()
        completion(result)
        keepAlive = nil
    }
}

// MARK: - 出码端（旧机）：设密码 + 开监听 + 出码
//
// 状态依次：设密码 → 二维码 → 「已发出，等对方确认…」 → 「传输完成」/「没收到确认，重试」

final class TransferServer: ObservableObject {
    enum Phase {
        case preparing      // 开端口 / 派生密钥
        case waiting        // 二维码挂在屏幕上，等他扫
        case sent           // 密文发出去了，等对面的确认包
        case acked          // 收到确认包 = **真的**传完了
        case ackTimeout     // 20 秒没等到确认
        case expired        // 这张码到点失效了（只有在密码错满 3 次锁场时才会走到）
        case failed
    }

    @Published private(set) var phase: Phase = .preparing
    @Published private(set) var target: TransferTarget?
    @Published private(set) var status = ""
    @Published private(set) var secondsLeft = 0
    /// 刚刚自动换过一张新码（界面上闪一句提示，两秒半后自己收回去）
    @Published private(set) var justRotated = false

    private var listener: NWListener?
    private var payload = Data()
    /// 32 字节 AES 密钥 —— **绝不落盘，用完清零**
    private var keyBox: TransferKey?
    /// 传输密码 —— 只在内存里活着（5 分钟到要换新码，得拿它重新派生密钥），关 Sheet 就清掉
    private var password = ""

    private var verifier = ""
    private var saltText = ""
    private var expiry = Date()
    private var used = false
    private var acked = false
    private var ackDeadline: Date?
    private var authFailures = 0
    private var lockedOut = false
    private var ticker: Timer?
    /// 每次 start/stop 都 +1 —— 迟到的 PBKDF2 结果看到号对不上就直接扔掉
    private var generation = 0
    private let lock = NSLock()

    var running: Bool {
        switch phase {
        case .waiting, .sent, .acked, .ackTimeout: return true
        default: return false
        }
    }

    // MARK: 起 / 停

    /// 起一场传输。`password` 是用户刚设的传输密码（≥ 6 位），**不落盘**。
    func start(password pwd: String) {
        stop()
        guard pwd.count >= QrProtocol.minPasswordLen else {
            phase = .failed
            status = String(localized: "传输密码至少要 6 位")
            return
        }
        guard let data = TransferPayload.make() else {
            phase = .failed
            status = String(localized: "导不出备份")
            return
        }
        payload = data
        password = pwd
        phase = .preparing
        status = String(localized: "正在准备…")

        generation &+= 1
        let gen = generation
        let salt = BackupCrypto.randomBytes(QrProtocol.saltLen)
        guard salt.count == QrProtocol.saltLen else {
            phase = .failed
            status = String(localized: "生成不了随机盐")
            return
        }

        // PBKDF2 20 万次大概一两百毫秒 —— 挪到后台，别让码出来之前界面冻住
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let raw = BackupCrypto.deriveRaw(password: pwd, salt: salt)
            DispatchQueue.main.async {
                guard let self, self.generation == gen else {
                    var junk = raw
                    BackupCrypto.zeroize(&junk)
                    return
                }
                self.beginSession(salt: salt, key: raw)
            }
        }
    }

    /// 收工（用户把 Sheet 关了 / 界面销毁了）—— 立刻收掉服务并**清零密钥**
    func stop() {
        generation &+= 1
        ticker?.invalidate()
        ticker = nil
        listener?.cancel()
        listener = nil
        keyBox?.wipe()
        keyBox = nil
        password = ""
        target = nil
        lock.lock()
        used = false
        acked = false
        ackDeadline = nil
        authFailures = 0
        lockedOut = false
        lock.unlock()
    }

    private func beginSession(salt: Data, key: [UInt8]) {
        keyBox = TransferKey(key)
        saltText = BackupCrypto.b64url([UInt8](salt))
        verifier = BackupCrypto.b64url(Array(BackupCrypto.hmac(key, QrProtocol.verifierMsg).prefix(8)))
        lock.lock()
        used = false
        acked = false
        ackDeadline = nil
        authFailures = 0
        lockedOut = false
        lock.unlock()
        expiry = Date().addingTimeInterval(QrProtocol.sessionTTL)

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let l = try NWListener(using: params, on: .any)
            listener = l

            l.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    guard let port = l.port?.rawValue else { return }
                    guard let host = Self.localIPv4() else {
                        DispatchQueue.main.async {
                            self.phase = .failed
                            self.status = String(localized: "这台手机没连 Wi-Fi —— 两台手机先连同一个 Wi-Fi")
                            self.stop()
                        }
                        return
                    }
                    DispatchQueue.main.async {
                        guard self.listener != nil else { return }
                        self.target = TransferTarget(host: host, port: Int(port),
                                                     salt: self.saltText, verifier: self.verifier)
                        self.expiry = Date().addingTimeInterval(QrProtocol.sessionTTL)
                        self.secondsLeft = Int(QrProtocol.sessionTTL)
                        self.phase = .waiting
                        self.status = String(localized: "等他扫码…")
                        self.startTicker()
                    }
                case .failed(let e):
                    DispatchQueue.main.async {
                        self.phase = .failed
                        self.status = String(localized: "开不了端口：\(e.localizedDescription)")
                    }
                default:
                    break
                }
            }

            l.newConnectionHandler = { [weak self] conn in
                self?.serve(conn)
            }
            l.start(queue: .global(qos: .userInitiated))
        } catch {
            phase = .failed
            status = String(localized: "开不了端口：\(error.localizedDescription)")
        }
    }

    // MARK: 倒计时 / 换码

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            switch self.phase {
            case .waiting:
                let left = Int(max(0, self.expiry.timeIntervalSinceNow))
                if self.secondsLeft != left { self.secondsLeft = left }
                // 5 分钟到 → 换一张新码（端口和监听都不动，只换盐 / verifier / 密钥）
                if left <= 0 { self.rotate() }
            case .sent:
                if let d = self.ackDeadline, Date() > d {
                    self.phase = .ackTimeout
                    self.status = String(localized: "没收到对方的确认…")
                }
            default:
                break
            }
        }
    }

    /// 换一张新码：同一个端口、同一个监听，只把盐 / 密钥 / verifier 换掉。
    /// 旧码从此对不上 → 别人拿截屏的旧码来扫会被 403 挡掉。
    private func rotate() {
        guard phase == .waiting, let old = target?.port, let host = target?.host else { return }
        let salt = BackupCrypto.randomBytes(QrProtocol.saltLen)
        guard salt.count == QrProtocol.saltLen else { return }

        generation &+= 1
        let gen = generation
        let pwd = password

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let raw = BackupCrypto.deriveRaw(password: pwd, salt: salt)
            DispatchQueue.main.async {
                guard let self, self.generation == gen, self.phase == .waiting else {
                    var junk = raw
                    BackupCrypto.zeroize(&junk)
                    return
                }
                self.keyBox?.wipe()
                self.keyBox = TransferKey(raw)
                self.saltText = BackupCrypto.b64url([UInt8](salt))
                self.verifier = BackupCrypto.b64url(Array(BackupCrypto.hmac(raw, QrProtocol.verifierMsg).prefix(8)))
                self.lock.lock()
                self.used = false
                self.acked = false
                self.ackDeadline = nil
                self.authFailures = 0
                self.lockedOut = false
                self.lock.unlock()
                self.target = TransferTarget(host: host, port: old,
                                             salt: self.saltText, verifier: self.verifier)
                self.expiry = Date().addingTimeInterval(QrProtocol.sessionTTL)
                self.secondsLeft = Int(QrProtocol.sessionTTL)
                self.status = String(localized: "等他扫码…")
                self.justRotated = true
                Haptics.fire(.light)

                // 提示挂两秒半，然后自己收回去（不是常驻状态）
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
                    guard let self, self.phase == .waiting else { return }
                    self.justRotated = false
                }
            }
        }
    }

    // MARK: 服务

    private func serve(_ conn: NWConnection) {
        conn.stateUpdateHandler = { state in
            if case .failed = state { conn.cancel() }
        }
        conn.start(queue: .global(qos: .userInitiated))
        readHead(conn, buffer: Data())
    }

    private func readHead(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, done, err in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data, !data.isEmpty { buf.append(data) }

            if let r = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf[..<r.lowerBound], as: UTF8.self)
                self.answer(head: head, conn: conn)
                return
            }
            if done || err != nil || buf.count > 16384 {
                conn.cancel()
                return
            }
            self.readHead(conn, buffer: buf)
        }
    }

    /// 一条请求 → 一条响应。状态码约定见文件头的协议说明。
    private func answer(head: String, conn: NWConnection) {
        let lines = head.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ")
        let path = parts.count > 1 ? String(parts[1]) : ""
        let auth = Self.headerValue(lines, "X-CB-Auth") ?? ""
        let ackMac = Self.headerValue(lines, "X-CB-Ack") ?? ""
        // 「我要密文」这个标记必须有 —— 没有明文回退
        let wantsCrypto = head.lowercased().contains("x-cb-enc: aesgcm")

        // ③ 确认包：对面解密成功之后回来报一声，收到这一刻才算「传输完成」
        if path.hasPrefix("/cb/ack") {
            let okAuth = !auth.isEmpty && secureEquals(auth, verifier)
            let okAck = !ackMac.isEmpty && ackMatches(ackMac)
            if okAuth && okAck {
                noteAck()
                reply(conn, status: 200, body: Data(), encrypted: false)
            } else {
                reply(conn, status: 403, body: Data(), encrypted: false)
            }
            return
        }

        lock.lock()
        let isLocked = lockedOut
        let isUsed = used
        lock.unlock()

        if isLocked {
            reply(conn, status: 429, body: Data(), encrypted: false)
            return
        }
        if isUsed {
            reply(conn, status: 410, body: Data(), encrypted: false)
            return
        }
        if !wantsCrypto {
            // 只要明文的一律拒绝 —— 这个 App 的二维码传输已经不发明文了
            reply(conn, status: 400, body: Data(), encrypted: false)
            return
        }
        if auth.isEmpty || !secureEquals(auth, verifier) {
            // 密码不对：记账，错满 3 次整场关掉
            noteAuthFailure()
            reply(conn, status: 403, body: Data(), encrypted: false)
            return
        }
        guard let key = keyBox?.bytes, let sealed = BackupCrypto.sealRaw(payload, key: key) else {
            reply(conn, status: 500, body: Data(), encrypted: false)
            return
        }
        markUsed()
        reply(conn, status: 200, body: sealed, encrypted: true)
    }

    /// 对面报的确认包对不对（HMAC(key, "CB-ACK-V2") 前 16 字节，常量时间比较）
    private func ackMatches(_ mac: String) -> Bool {
        guard let key = keyBox?.bytes, !key.isEmpty else { return false }
        let mine = BackupCrypto.b64url(Array(BackupCrypto.hmac(key, QrProtocol.ackMsg).prefix(16)))
        return secureEquals(mac, mine)
    }

    private func noteAuthFailure() {
        lock.lock()
        authFailures += 1
        if authFailures >= QrProtocol.maxAttempts { lockedOut = true }
        lock.unlock()
    }

    /// 数据发出去了 —— 这**不等于**传输完成（见 `noteAck`）
    private func markUsed() {
        lock.lock()
        if used || acked { lock.unlock(); return }
        used = true
        ackDeadline = Date().addingTimeInterval(QrProtocol.ackTimeout)
        lock.unlock()

        DispatchQueue.main.async {
            guard self.phase == .waiting else { return }
            self.phase = .sent
            self.status = String(localized: "已发出，等对方确认…")
            Haptics.fire(.medium)
        }
    }

    /// 确认包收到了 —— 这一刻才算「传输完成」，界面那声「好了」在这时候才响
    private func noteAck() {
        lock.lock()
        let already = acked
        acked = true
        lock.unlock()
        guard !already else { return }

        DispatchQueue.main.async {
            self.phase = .acked
            self.status = String(localized: "传输完成")
            Haptics.fire(.heavy)
        }
    }

    private func reply(_ conn: NWConnection, status: Int, body: Data, encrypted: Bool) {
        let reason: String
        switch status {
        case 200: reason = "OK"
        case 400: reason = "Bad Request"
        case 403: reason = "Forbidden"
        case 410: reason = "Gone"
        case 429: reason = "Too Many Requests"
        default: reason = "Error"
        }
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        head += "Content-Type: application/octet-stream\r\n"
        head += "Content-Length: \(body.count)\r\n"
        if encrypted { head += "X-CB-Enc: aesgcm\r\n" }
        head += "Connection: close\r\n\r\n"

        var out = Data(head.utf8)
        out.append(body)

        conn.send(content: out, completion: .contentProcessed { _ in
            // 正常收尾：先发 FIN（isComplete），再关连接 —— 对面那句「读到结束」才拿得全
            conn.send(content: nil, contentContext: .defaultMessage, isComplete: true,
                      completion: .contentProcessed { _ in
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { conn.cancel() }
            })
        })
    }

    /// 从请求头里取某个头的值（大小写不敏感），没有就 nil
    private static func headerValue(_ lines: [String], _ name: String) -> String? {
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            if line[..<colon].trimmingCharacters(in: .whitespaces).lowercased() == name.lowercased() {
                return line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    /// 拿本机 Wi-Fi 地址（跟安卓同一个套路，码里得是能在同一网段访问到的地址）
    static func localIPv4() -> String? {
        var addr: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let iface = ptr.pointee
            guard let sa = iface.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: iface.ifa_name)
            guard name == "en0" || name == "en1" else { continue }   // Wi-Fi 优先
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len),
                           &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                addr = String(cString: host)
                break
            }
        }
        return addr
    }
}

// MARK: - 扫码端（新机）：扫码 → 输密码 → 本地验 → 拉密文 → 解密 → 回执 → 导入

final class TransferClient: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    @Published private(set) var status = String(localized: "对准旧机上的二维码")
    @Published private(set) var received: Data?
    @Published private(set) var scanning = false

    /// 要弹「输入传输密码」的框
    @Published var askPassword = false
    /// 还能试几次
    @Published private(set) var attemptsLeft = QrProtocol.maxAttempts
    /// 密码框下面的红字（密码不对 / 还剩几次）
    @Published private(set) var passwordError: String?
    /// 正在验密码 / 拉数据 —— 这时候别让人再点
    @Published private(set) var busy = false
    /// 扫到旧格式的码：非 nil 就弹「对方版本较旧，传输未加密」
    @Published var legacyURL: String?
    /// 这次没成（连不上 / 码过期 / 解密失败…）—— 界面据此给「重来」
    @Published private(set) var failed = false

    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.yifeng.commissionbook.qrscan")
    private var configured = false

    /// 当前这张码（**不含密码**）
    private var pending: TransferTarget?
    /// 这张码已经试错几次了（换一张新码就归零，跟安卓一个规矩）
    private var attemptsUsed = 0
    private var attemptsForVerifier: String?

    // MARK: 相机

    func startScan() {
        stopScan()
        failed = false
        // ⚠️ 别在这儿把试错次数清零 —— 那等于「点一下取消就白送 3 次」，
        //    跟安卓一个规矩：次数跟着**这张码**（verifier）走，换一张新码才归零。
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async {
                    self.status = String(localized: "没有相机权限，去「设置 → 隐私与安全性 → 相机」开一下")
                }
                return
            }
            DispatchQueue.main.async { self.setupSession() }
        }
    }

    private func setupSession() {
        if !configured {
            guard let dev = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: dev),
                  session.canAddInput(input) else {
                status = String(localized: "相机用不了")
                return
            }
            session.beginConfiguration()
            session.addInput(input)

            let out = AVCaptureMetadataOutput()
            if session.canAddOutput(out) {
                session.addOutput(out)
                out.setMetadataObjectsDelegate(self, queue: .main)
                out.metadataObjectTypes = [.qr]
            }
            session.commitConfiguration()
            configured = true
        }
        status = String(localized: "对准旧机上的二维码")
        scanning = true
        // 起流会阻塞一会儿，别放在主线程上
        queue.async {
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stopScan() {
        if session.isRunning { session.stopRunning() }
        scanning = false
    }

    func stopAll() {
        stopScan()
        pending = nil
        askPassword = false
        busy = false
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard received == nil, !busy, !askPassword, legacyURL == nil, pending == nil,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let s = obj.stringValue else { return }
        handleScanned(s)
    }

    // MARK: 解析

    private func handleScanned(_ s: String) {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)

        // ① 旧格式（URL 码）：照样能传，但那是**明文**的 —— 交给界面先弹
        //    「对方版本较旧，传输未加密」，用户确认了再调 `continueLegacy()`。
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            stopScan()
            status = String(localized: "对方版本较旧，传输未加密")
            legacyURL = trimmed
            return
        }

        // ② v2 的 JSON 码
        guard let t = TransferTarget.parse(trimmed) else {
            // 不是我们家的码 → 当没看见，继续扫
            status = String(localized: "这张码看不懂（既不是加密码，也不是旧格式的网址）")
            return
        }

        // 换了一张新码 → 试错次数归零
        if attemptsForVerifier != t.verifier {
            attemptsForVerifier = t.verifier
            attemptsUsed = 0
        }
        guard attemptsUsed < QrProtocol.maxAttempts else {
            stopScan()
            status = String(localized: "试错次数用完了 —— 让对方重新出一张码")
            return
        }

        pending = t
        attemptsLeft = QrProtocol.maxAttempts - attemptsUsed
        passwordError = nil
        stopScan()
        askPassword = true
    }

    /// 密码框被取消（关掉 / 下拉）—— 回去接着扫
    func cancelPasswordPrompt() {
        guard !busy else { return }
        askPassword = false
        pending = nil
        passwordError = nil
        status = String(localized: "对准旧机上的二维码")
        if !scanning { startScan() }
    }

    // MARK: 收到密码 → 本地验 verifier → 联网

    /// ⚠️ 顺序很重要：密码不对就**压根不发请求** —— 既不给对面机会记次数，
    ///    也不会在网络上留下任何可被离线爆破的材料。
    func submit(password: String) {
        guard let t = pending, !busy, !password.isEmpty else { return }
        guard let salt = BackupCrypto.unb64url(t.salt),
              salt.count >= 1, salt.count <= QrProtocol.maxSaltLen else {
            passwordError = String(localized: "这张码里的盐不对劲，让对面重新出一张")
            return
        }

        busy = true
        passwordError = nil
        status = String(localized: "正在验证密码…")

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            // PBKDF2 20 万次 ≈ 一两百毫秒，别放在主线程上
            let box = TransferKey(BackupCrypto.deriveRaw(password: password, salt: salt))
            let mine = BackupCrypto.b64url(Array(BackupCrypto.hmac(box.bytes, QrProtocol.verifierMsg).prefix(8)))
            guard secureEquals(mine, t.verifier) else {
                box.wipe()
                DispatchQueue.main.async { self.noteWrongPassword() }
                return
            }
            DispatchQueue.main.async { self.status = String(localized: "正在拉取加密数据…") }
            self.fetchEncrypted(t, key: box)
        }
    }

    private func noteWrongPassword() {
        attemptsUsed += 1
        attemptsLeft = max(0, QrProtocol.maxAttempts - attemptsUsed)
        busy = false
        if attemptsUsed >= QrProtocol.maxAttempts {
            askPassword = false
            pending = nil
            passwordError = nil
            status = String(localized: "试错次数用完了 —— 让对方重新出一张码")
            Haptics.fire(.medium)
        } else {
            passwordError = String(localized: "密码不对，还能试 \(attemptsLeft) 次")
            Haptics.fire(.medium)
        }
    }

    private func fetchEncrypted(_ t: TransferTarget, key box: TransferKey) {
        QrNet.get(host: t.host, port: t.port, path: "/cb/",
                  headers: [("X-CB-Auth", t.verifier), ("X-CB-Enc", "aesgcm")]) { [weak self] result in
            guard let self else { box.wipe(); return }

            switch result {
            case .failure(let e):
                box.wipe()
                DispatchQueue.main.async { self.failNetwork(e) }

            case .success(let r):
                switch r.status {
                case 200:
                    guard !r.body.isEmpty else {
                        box.wipe()
                        DispatchQueue.main.async { self.failWith(String(localized: "读回来是空的")) }
                        return
                    }
                    guard let plain = BackupCrypto.openRaw(r.body, key: box.bytes),
                          let text = String(data: plain, encoding: .utf8) else {
                        box.wipe()
                        DispatchQueue.main.async {
                            self.failWith(String(localized: "解密失败：钥匙对不上，或者数据在路上被改过"))
                        }
                        return
                    }
                    guard Self.looksLikeBackup(text), let data = text.data(using: .utf8) else {
                        box.wipe()
                        DispatchQueue.main.async { self.failWith(String(localized: "收到的内容不像备份")) }
                        return
                    }
                    // ④ 解密成功了 —— 回一句确认包（收到它出码端才显示「传输完成」）。
                    //    发不出去也不判失败：数据已经在手上了，最多让对面显示「没等到确认」。
                    DispatchQueue.main.async {
                        self.status = String(localized: "已经解开，正在确认…")
                    }
                    self.sendAck(t, key: box) {
                        box.wipe()
                        DispatchQueue.main.async {
                            self.busy = false
                            self.askPassword = false
                            self.pending = nil
                            self.status = String(localized: "收到了 \(data.count / 1024) KB")
                            self.received = data
                        }
                    }

                case 410:
                    box.wipe()
                    DispatchQueue.main.async {
                        self.failWith(String(localized: "这张码已经被人用过了，让旧机重新出一次"))
                    }
                case 429:
                    box.wipe()
                    DispatchQueue.main.async {
                        self.failWith(String(localized: "对面说试错太多次，这场已经关了 —— 让旧机重新出码"))
                    }
                case 403:
                    box.wipe()
                    DispatchQueue.main.async {
                        self.failWith(String(localized: "对面说密码对不上（这张码可能已经重新生成过）"))
                    }
                case 400:
                    box.wipe()
                    DispatchQueue.main.async {
                        self.failWith(String(localized: "对面只收加密请求 —— 两边版本可能对不上，让对面更新到最新版"))
                    }
                default:
                    box.wipe()
                    DispatchQueue.main.async {
                        self.failWith(String(localized: "对面回的是 HTTP \(r.status)"))
                    }
                }
            }
        }
    }

    /// 回传确认包（尽力而为：连不上就算了，绝不把已经成功的传输判成失败）
    private func sendAck(_ t: TransferTarget, key box: TransferKey,
                         done: @escaping () -> Void) {
        guard !box.isEmpty else { done(); return }
        let mac = BackupCrypto.b64url(Array(BackupCrypto.hmac(box.bytes, QrProtocol.ackMsg).prefix(16)))
        QrNet.get(host: t.host, port: t.port, path: "/cb/ack",
                  headers: [("X-CB-Auth", t.verifier), ("X-CB-Ack", mac)],
                  timeout: 5) { _ in
            done()
        }
    }

    // MARK: 旧格式（明文）兼容

    /// 用户在「传输未加密」的弹窗里点了「仍然继续」
    func continueLegacy() {
        guard let raw = legacyURL else { return }
        legacyURL = nil
        guard let t = LegacyTicket.parse(raw) else {
            failWith(String(localized: "这张码看不懂（既不是加密码，也不是旧格式的网址）"))
            return
        }
        busy = true
        status = String(localized: "连上了，正在接收…")
        QrNet.get(host: t.host, port: t.port, path: t.path) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                self.busy = false
                switch result {
                case .failure(let e):
                    self.failNetwork(e)
                case .success(let r):
                    switch r.status {
                    case 200:
                        guard !r.body.isEmpty else {
                            self.failWith(String(localized: "读回来是空的"))
                            return
                        }
                        let text = String(decoding: r.body, as: UTF8.self)
                        guard Self.looksLikeBackup(text) else {
                            self.failWith(String(localized: "收到的内容不像备份"))
                            return
                        }
                        self.status = String(localized: "收到了 \(r.body.count / 1024) KB")
                        self.received = r.body
                    case 410:
                        self.failWith(String(localized: "这张码已经被人用过了，让旧机重新出一次"))
                    case 403:
                        self.failWith(String(localized: "这张码已经换掉了 —— 扫旧机上现在显示的那张"))
                    default:
                        self.failWith(String(localized: "对面回的是 HTTP \(r.status)"))
                    }
                }
            }
        }
    }

    /// 用户在「传输未加密」的弹窗里点了「取消」
    func cancelLegacy() {
        legacyURL = nil
        status = String(localized: "对准旧机上的二维码")
        if !scanning { startScan() }
    }

    // MARK: 失败

    private func failNetwork(_ e: Error) {
        busy = false
        askPassword = false
        pending = nil
        failed = true
        status = String(localized: "连不上：\(e.localizedDescription)。两台手机先连同一个 Wi-Fi")
    }

    private func failWith(_ text: String) {
        busy = false
        askPassword = false
        pending = nil
        failed = true
        status = text
    }

    /// 界面点「重来」时用（`received` 是 private(set)，外面改不了）
    func resetReceived() {
        received = nil
        failed = false
    }

    /// 粗看一眼像不像我们的备份 —— 别把随便一段内容当成备份灌进去（安卓同款判断）
    static func looksLikeBackup(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.hasPrefix("{") && t.contains("commissions")
    }
}

// MARK: - 扫码预览（把 AVCaptureSession 塞进 SwiftUI）

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.videoPreviewLayer.session = session
        v.videoPreviewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var videoPreviewLayer: AVCaptureVideoPreviewLayer {
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}

// MARK: - 出码端：设传输密码（**没有「记住密码」**）
//
// ⚠️ 文案里那句「密码不会出现在二维码里，也不走网络」是逸风点名要的 ——
//    用户得知道这个密码是**两个人用嘴 / 用眼睛对**的，不是从网上下来的，
//    否则他会以为「设了也没用」或者「对面怎么知道我的密码」。

struct QrPasswordSetView: View {
    let onConfirm: (String) -> Void

    @State private var password = ""
    @State private var confirm = ""
    @State private var show = false

    private var tooShort: Bool { !password.isEmpty && password.count < QrProtocol.minPasswordLen }
    /// 只在他已经输了第二遍、且两边不一样的时候才提示，别一边打字一边跳红字
    private var mismatch: Bool { !confirm.isEmpty && password != confirm }
    private var canGo: Bool { password.count >= QrProtocol.minPasswordLen && password == confirm }

    var body: some View {
        Form {
            Section {
                Text(String(localized: "密码不会出现在二维码里，也不走网络 —— 两台手机各自手动输入，请当面告诉对方。至少 6 位。"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Group {
                    if show {
                        TextField(String(localized: "传输密码"), text: $password)
                    } else {
                        SecureField(String(localized: "传输密码"), text: $password)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.newPassword)

                Group {
                    if show {
                        TextField(String(localized: "再输一遍确认"), text: $confirm)
                    } else {
                        SecureField(String(localized: "再输一遍确认"), text: $confirm)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.newPassword)

                Button {
                    show.toggle()
                } label: {
                    Label(show ? String(localized: "隐藏密码") : String(localized: "显示密码"),
                          systemImage: show ? "eye.slash" : "eye")
                }
                .font(.footnote)
            } footer: {
                if tooShort {
                    Text(String(localized: "密码太短，至少要 6 位"))
                        .foregroundStyle(.red)
                } else if mismatch {
                    Text(String(localized: "两次输的不一样"))
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    onConfirm(password)
                } label: {
                    Text(String(localized: "生成二维码"))
                        .frame(maxWidth: .infinity)
                        .font(.body.weight(.semibold))
                }
                .disabled(!canGo)
            }
        }
        .navigationTitle(String(localized: "设一个传输密码"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 出码端：二维码 + 状态（原生 Sheet 弹出，见 Settings.swift 的 .qrShow）

struct QrShowView: View {
    let onClose: () -> Void

    @StateObject private var server = TransferServer()
    /// nil = 还没设密码（第一步）；设完了才有码
    @State private var password: String?

    private var timeText: String {
        let s = server.secondsLeft
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let pwd = password {
                    content(pwd: pwd)
                } else {
                    QrPasswordSetView(
                        onConfirm: { p in
                            password = p
                            server.start(password: p)
                        })
                }
            }
            .navigationTitle(String(localized: "二维码传输"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { close() }
                }
            }
            .onDisappear { server.stop() }
        }
    }

    private func close() {
        server.stop()
        onClose()
    }

    @ViewBuilder
    private func content(pwd: String) -> some View {
        Form {
            switch server.phase {

            // ① 码挂在屏幕上，等他扫
            case .waiting:
                if let t = server.target {
                    Section {
                        QRCodeView(text: t.payload)
                            .frame(maxWidth: 280)
                            .frame(maxWidth: .infinity)
                            // 换码时整块重画（换了 id 才有动画，否则就是无声无息变一下）
                            .id(t.verifier)
                            .transition(.opacity)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))

                        Text(String(localized: "本机地址：\(t.host):\(t.port)"))
                            .font(.caption)
                            .monospaced()
                            .foregroundStyle(.secondary)

                        HStack(spacing: 6) {
                            Image(systemName: "clock")
                                .font(.caption)
                            Text(String(localized: "还有 \(timeText) 有效"))
                                .font(.footnote)
                            Spacer()
                            if server.justRotated {
                                Text(String(localized: "5 分钟到，已经换成新码了"))
                                    .font(.caption2)
                                    .foregroundStyle(.tint)
                            }
                        }
                        .foregroundStyle(.secondary)
                    } header: {
                        Text(String(localized: "旧机：让新机扫这个码"))
                    } footer: {
                        Text(String(localized: "两台手机要连同一个 Wi-Fi。码里没有密码 —— 对方那台要手动输你刚设的这个密码才解得开。这张码 5 分钟一换，到点自动生成新的；传过一次（或试错 3 次）之后这张就作废。"))
                    }
                }

            // ② 密文发出去了，等对面回确认包
            case .sent:
                Section {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(String(localized: "已发出，等对方确认…"))
                            .font(.headline)
                        Text(String(localized: "数据已经发过去了，等对面回一句「收到了」才算完成。"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .listRowBackground(Color.clear)
                }

            // ③ 收到确认包 = 真的传完了
            case .acked:
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 56))
                            .foregroundStyle(.green)
                        Text(String(localized: "传输完成"))
                            .font(.headline)
                        Text(String(localized: "对方已经收到并解开了，可以让对方核对一下条数。"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .listRowBackground(Color.clear)
                }

            // ④ 发出去了，但 20 秒没等到确认
            case .ackTimeout:
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(.orange)
                        Text(String(localized: "没收到对方的确认…"))
                            .font(.headline)
                        Text(String(localized: "数据可能已经过去了，但对面没回话 —— 让对方重试一次，或者点下面「重新出码」再来一张。"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .listRowBackground(Color.clear)
                }

            // ⑤ 到点失效 / 出错了
            case .expired:
                Section {
                    Text(String(localized: "这张码过期了 —— 点「重新出码」再来一张。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

            case .preparing, .failed:
                Section {
                    HStack(spacing: 12) {
                        if server.phase == .preparing {
                            ProgressView()
                        } else {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                        }
                        Text(server.status.isEmpty ? String(localized: "正在准备…") : server.status)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // 传完了 / 等超时 / 出错 → 给一条「重新出码」，别让人只能退出重进
            if server.phase == .acked || server.phase == .ackTimeout
                || server.phase == .expired || server.phase == .failed {
                Section {
                    Button(String(localized: "重新出码")) { server.start(password: pwd) }
                } footer: {
                    if server.phase == .acked {
                        Text(String(localized: "同一个密码可以继续用 —— 只是换一张新码。"))
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.25), value: server.phase)
    }
}

// MARK: - 扫码端：输密码（有「显示 / 隐藏密码」切换，错误和剩余次数写在下面）

struct QrPasswordPrompt: View {
    let attemptsLeft: Int
    let errorText: String?
    let busy: Bool
    let onCancel: () -> Void
    let onSubmit: (String) -> Void

    @State private var password = ""
    @State private var show = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(String(localized: "对方那台手机设了传输密码 —— 问一下他，手输进来。密码不在二维码里，也不走网络。"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Group {
                        if show {
                            TextField(String(localized: "传输密码"), text: $password)
                        } else {
                            SecureField(String(localized: "传输密码"), text: $password)
                        }
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(busy)
                    .submitLabel(.go)
                    .onSubmit { if !busy && !password.isEmpty { onSubmit(password) } }

                    Button {
                        show.toggle()
                    } label: {
                        Label(show ? String(localized: "隐藏密码") : String(localized: "显示密码"),
                              systemImage: show ? "eye.slash" : "eye")
                    }
                    .font(.footnote)
                    .disabled(busy)
                } footer: {
                    if let errorText {
                        Text(errorText).foregroundStyle(.red)
                    } else if attemptsLeft < QrProtocol.maxAttempts {
                        Text(String(localized: "还能试 \(attemptsLeft) 次"))
                    }
                }

                Section {
                    Button {
                        onSubmit(password)
                    } label: {
                        HStack {
                            Spacer()
                            if busy {
                                ProgressView().padding(.trailing, 6)
                                Text(String(localized: "正在验证密码…"))
                            } else {
                                Text(String(localized: "解开并接收"))
                            }
                            Spacer()
                        }
                        .font(.body.weight(.semibold))
                    }
                    .disabled(busy || password.isEmpty)
                }
            }
            .navigationTitle(String(localized: "输入传输密码"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "取消")) { onCancel() }
                        .disabled(busy)
                }
            }
            .interactiveDismissDisabled(busy)
        }
    }
}

// MARK: - 新机：扫码（全屏黑底相机，见 Settings.swift 的 .qrScan）

struct QrScanView: View {
    @Environment(\.cbAccent) private var cbAccent
    let onScanned: (Int) -> Void
    let onClose: () -> Void

    @StateObject private var client = TransferClient()
    @State private var errorText = ""
    @State private var importing = false
    @Environment(\.scenePhase) private var scenePhase

    private var legacyShown: Binding<Bool> {
        Binding(get: { client.legacyURL != nil },
                set: { if !$0 { client.cancelLegacy() } })
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if client.scanning || client.received == nil {
                CameraPreview(session: client.session)
                    .ignoresSafeArea()
            }

            // 取景框
            RoundedRectangle(cornerRadius: 18)
                .stroke(Color.white.opacity(0.9), lineWidth: 2.5)
                .frame(width: 250, height: 250)
                .overlay(alignment: .top) {
                    if client.scanning {
                        Text(String(localized: "把旧机上的码对准框里"))
                            .font(.footnote)
                            .foregroundStyle(.white)
                            .padding(.top, 20)
                    }
                }

            VStack {
                HStack {
                    Button {
                        client.stopAll()
                        onClose()
                    } label: {
                        Text(String(localized: "取消"))
                            .font(.body.weight(.medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(.black.opacity(0.35), in: Capsule())
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 14) {
                    if client.failed || !errorText.isEmpty {
                        Text(client.failed ? client.status : errorText)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.center)
                        // iOS 的坑：本地网络权限关掉时，连局域网**不报错**，只表现为
                        // 一直连不上。所以失败时把这条路也摆出来，别让人干试。
                        Text(String(localized: "都在同一个 Wi-Fi 却一直连不上？去「设置 → 隐私与安全性 → 本地网络」，把约稿账本打开。"))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.75))
                            .multilineTextAlignment(.center)
                    }

                    if !client.failed {
                        Text(client.status)
                            .font(.callout)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                    }

                    if importing || client.busy {
                        ProgressView().tint(.white)
                    }

                    // 传失败了 → 给重试；相机没起来 → 给打开相机
                    if client.failed || (!client.scanning && client.received == nil && !importing && !client.busy) {
                        HStack(spacing: 12) {
                            Button {
                                errorText = ""
                                client.resetReceived()
                                client.startScan()
                            } label: {
                                Text(String(localized: "重来"))
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 26)
                                    .padding(.vertical, 11)
                                    .background(cbAccent, in: Capsule())
                            }
                            if !client.scanning, client.received == nil, !importing, !client.failed {
                                Button {
                                    client.startScan()
                                } label: {
                                    Text(String(localized: "打开相机扫码"))
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 26)
                                        .padding(.vertical, 11)
                                        .background(cbAccent, in: Capsule())
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 48)
            }
        }
        .statusBarHidden(false)
        .onAppear { client.startScan() }
        .onDisappear { client.stopAll() }
        // ① 输密码（加密码的正常路径）
        .sheet(isPresented: $client.askPassword, onDismiss: {
            // 密码框被系统手势关掉（不是点「取消」）—— 也当成取消，回去接着扫
            client.cancelPasswordPrompt()
        }) {
            QrPasswordPrompt(attemptsLeft: client.attemptsLeft,
                             errorText: client.passwordError,
                             busy: client.busy,
                             onCancel: { client.cancelPasswordPrompt() },
                             onSubmit: { client.submit(password: $0) })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        // ② 扫到旧格式的码：先说清楚「没加密」
        .alert(String(localized: "对方版本较旧，传输未加密"),
               isPresented: legacyShown) {
            Button(String(localized: "取消"), role: .cancel) { client.cancelLegacy() }
            Button(String(localized: "仍然继续")) { client.continueLegacy() }
        } message: {
            Text(String(localized: "这张码是旧版 App 出的，数据走的是明文 HTTP —— 同一个 Wi-Fi 下，别人能抓到整份账本。确定还要继续吗？"))
        }
        .onChange(of: scenePhase) { _, phase in
            // 切到后台要停相机，不然一回来看黑屏；回到前台再自己起来，
            // 别让人盯着一个冻住的取景框、不知道该点哪儿。
            if phase == .active {
                if client.received == nil, !importing, errorText.isEmpty,
                   !client.scanning, !client.askPassword, client.legacyURL == nil {
                    client.startScan()
                }
            } else {
                client.stopScan()
            }
        }
        .onChange(of: client.received) { _, data in
            guard let data else { return }
            importing = true
            // 落库会读写文件，挪到后台队列，别卡住那颗转圈
            DispatchQueue.global(qos: .userInitiated).async {
                let n = TransferPayload.apply(data)
                DispatchQueue.main.async {
                    importing = false
                    if let n {
                        client.stopAll()
                        onScanned(n)
                    } else {
                        errorText = String(localized: "这份备份读不出来（格式不对）")
                    }
                }
            }
        }
    }
}
