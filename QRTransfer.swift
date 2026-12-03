//
//  QRTransfer.swift
//  二维码传输 —— 换手机时把整份账本从旧机搬到新机
//
//  ⚠️ 2026-12-03 重写：这个文件一直是**占位**（只有一张 qrcode 图标 + 「用文件 App 发过去」），
//     所以「设置 → 备份与恢复 → 二维码传输」点进去是死的。逸风报「扫码传输又用不了了」就是它。
//     真正的实现在旧工程 `~/Developer/SwiftLearning/CommissionBook/CBTransfer.swift`，
//     那一份是照安卓 `QrTransfer.kt` 逐字段对齐的，这里整段搬回来并接到新工程的数据层。
//
//  做法（跟安卓 3.9.x 完全同一套协议，改动必须两端同时改）：
//     · 旧机开一个 TCP 端口出码，新机扫码后裸 TCP 连过来
//     · 码内容：`http://<局域网IP>:<端口>/cb/<token>`
//     · token = `UUID 去横线取前 16 位`，**5 分钟一换**（2026-12-03 改：到点自动换新码，
//       端口和监听都不动，只换口令；旧口令从此对不上 → 403）
//     · 新机手拼 `GET /cb/<token> HTTP/1.1` + `Connection: close`
//     · 旧机按状态码回：200 = 给你（发完作废）· 403 = 口令不对 · 410 = 这场用过了
//     · 不走 HTTP 库走裸 socket：安卓 9+ 默认禁明文 http，走 socket 才稳
//
//  Info.plist 里必须有 NSCameraUsageDescription + NSLocalNetworkUsageDescription，
//  否则扫码和同网段连接会被系统直接掐掉，而且**不报错**，看起来就像「卡住」。
//

import SwiftUI
import Network
import CoreImage.CIFilterBuiltins
import AVFoundation

// MARK: - 连接信息

struct TransferTicket: Equatable {
    var host: String
    var port: Int
    var token: String

    var id: String { token }

    /// 二维码里放的就是这一条（安卓 `Session.url` 同样的拼法）
    var url: String { "http://\(host):\(port)/cb/\(token)" }

    /// GET 请求里的路径部分
    var path: String { "/cb/\(token)" }

    /// token 生成规则跟安卓一模一样：UUID 去横线取前 16 位
    static func newToken() -> String {
        UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(16).lowercased()
    }

    static func make(host: String, port: Int) -> TransferTicket {
        TransferTicket(host: host, port: port, token: newToken())
    }

    /// 扫到的文本 → 票据。认不出就 nil（不是我们家的码，继续扫）
    /// 安卓只判前缀 `http://` / `https://`，再把最后一段当口令 —— 这里同样宽松。
    static func from(_ s: String) -> TransferTicket? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") else { return nil }
        guard let comps = URLComponents(string: trimmed),
              let host = comps.host, !host.isEmpty else { return nil }

        let last = comps.path.split(separator: "/").last.map(String.init) ?? ""
        let token = last.split(separator: "?").first.map(String.init) ?? last
        guard !token.isEmpty else { return nil }

        return TransferTicket(host: host, port: comps.port ?? 80, token: token)
    }
}

// MARK: - 要传的东西 / 收到之后怎么落库
//
// ⚠️ 传输用的是**明文**（跟安卓一致）：两台手机在同一个局域网里点对点，
//    数据不出网、不经服务器，所以不套那层备份密码。而且套了会撞上一个坑 ——
//    `Backup.makeFile` 在设过密码时只写 `encrypted: true` 而没有 `ciphertext`，
//    对面 `Backup.restore` 会因为找不到密文直接判成「读不出来」。
//    这里干脆自己拼一份干净的 payload，把那三个加密标记摘掉。

enum TransferPayload {
    static func make() -> Data? {
        var payload = Backup.makePayload(Storage.load())
        payload.removeValue(forKey: "isSealed")
        payload.removeValue(forKey: "encrypted")
        payload.removeValue(forKey: "ciphertext")
        guard JSONSerialization.isValidJSONObject(payload) else { return nil }
        return try? JSONSerialization.data(withJSONObject: payload)
    }

    /// 收到之后：写到临时文件，交给 `Backup.restore` —— 分类 / 头像 / 加密备份 /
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
        // 纠错级别跟安卓一致用 L（最低）—— 码里就一条短地址，L 级够用，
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

// MARK: - 发送端（旧机）：开监听 + 出码

final class TransferServer: ObservableObject {
    /// 出码这块有四种状态（2026-12-03 改）：
    ///   preparing 正在开端口 / 导备份
    ///   waiting   码挂在屏幕上，等他扫
    ///   used      这张码被扫走了 —— **码从屏幕上撤掉**，位置换成「已经扫过了」
    ///   failed    开不了端口 / 导不出备份
    enum Phase { case preparing, waiting, used, failed }

    @Published var phase: Phase = .preparing
    @Published var ticket: TransferTicket?
    @Published var status = ""
    @Published var secondsLeft = 0
    /// 刚刚自动换过一张新码（界面上闪一句提示，两秒半后自己收回去）
    @Published var justRotated = false

    private var listener: NWListener?
    private var payload = Data()
    private var expiry = Date()
    /// 当前这张码被扫走过了没有。⚠️ 它跟着 **token** 走：换码即归零。
    private var used = false
    private var reaper: Timer?

    /// 跟安卓 `SESSION_TTL_MS` 同一个值：5 分钟
    static let ttl: TimeInterval = 300

    var running: Bool { phase == .waiting || phase == .used }

    func start() {
        stop()
        guard let data = TransferPayload.make() else {
            phase = .failed
            status = String(localized: "导不出备份")
            return
        }
        payload = data
        used = false
        ticket = nil
        justRotated = false
        phase = .preparing
        status = String(localized: "正在准备…")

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
                        self.ticket = TransferTicket.make(host: host, port: Int(port))
                        self.expiry = Date().addingTimeInterval(Self.ttl)
                        self.secondsLeft = Int(Self.ttl)
                        self.phase = .waiting
                        self.status = String(localized: "等他扫码…")
                        self.startReaper()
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

    func stop() {
        reaper?.invalidate()
        reaper = nil
        listener?.cancel()
        listener = nil
    }

    /// 每 0.5 秒看一眼 —— 到点就**换一张新码**（端口和监听都不动，只换口令）。
    ///
    /// ⚠️ 2026-12-03 改（逸风：出码 5 分钟一到要自动刷新）。
    ///    原来到点就把整场关掉、屏幕上的码变成「已失效」，得手动点「重新出码」。
    ///    现在不用人管了：口令一换，屏幕上的码自己变成新的，倒计时重新从 5:00 走。
    private func startReaper() {
        reaper?.invalidate()
        reaper = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            guard self.phase == .waiting else { return }   // 被扫走了就别再倒计时了

            let left = Int(max(0, self.expiry.timeIntervalSinceNow))
            if self.secondsLeft != left {
                DispatchQueue.main.async { self.secondsLeft = left }
            }
            if left <= 0 {
                DispatchQueue.main.async { self.rotate() }
            }
        }
    }

    /// 换一张新码：同一个端口、同一个监听，只把口令换掉。
    /// 旧口令从此对不上 → 别人拿截屏的旧码来扫会被 403 挡掉。
    private func rotate() {
        guard phase == .waiting, let old = ticket else { return }
        used = false
        ticket = TransferTicket.make(host: old.host, port: old.port)
        expiry = Date().addingTimeInterval(Self.ttl)
        secondsLeft = Int(Self.ttl)
        status = String(localized: "等他扫码…")
        justRotated = true
        Haptics.fire(.light)

        // 提示挂两秒半，然后自己收回去（不是常驻状态）
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if self.phase == .waiting { self.justRotated = false }
        }
    }

    /// 一个连接 = 一次请求。只读请求行，按口令回状态码（跟安卓 `LanServer.respond` 对齐）
    private func serve(_ conn: NWConnection) {
        conn.stateUpdateHandler = { state in
            if case .failed = state { conn.cancel() }
        }
        conn.start(queue: .global(qos: .userInitiated))
        readRequest(conn, buffer: Data())
    }

    private func readRequest(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, done, err in
            guard let self else { conn.cancel(); return }

            var buf = buffer
            if let data, !data.isEmpty { buf.append(data) }

            if let r = buf.range(of: Data("\r\n\r\n".utf8)) {
                let head = String(decoding: buf[..<r.lowerBound], as: UTF8.self)
                let requestLine = head.components(separatedBy: "\r\n").first ?? ""
                let parts = requestLine.split(separator: " ")
                let path = parts.count > 1 ? String(parts[1]) : ""
                // 请求行形如：GET /cb/<口令> HTTP/1.1 —— 安卓只认最后一段
                let seg = path.split(separator: "/").last.map(String.init) ?? ""
                let token = seg.split(separator: "?").first.map(String.init) ?? seg
                self.respond(conn, token: token)
                return
            }

            if done || err != nil || buf.count > 16384 {
                conn.cancel()
                return
            }
            self.readRequest(conn, buffer: buf)
        }
    }

    private func respond(_ conn: NWConnection, token: String) {
        var code = 200
        var body = Data()

        if used {
            code = 410                      // 这张码已经被人扫走了
        } else if token != (ticket?.token ?? "") {
            code = 403                      // 口令不对（截屏出来的旧码 / 上一轮换掉的码）
        } else {
            code = 200
            body = payload
            used = true                     // ⚠️ 只有真发出（200）才作废，被 403/410 挡掉的不算
            DispatchQueue.main.async {
                self.status = String(localized: "已经发出去了（\(body.count / 1024) KB）")
                // 码从屏幕上撤掉，位置留给「这张已经扫过了」
                self.ticket = nil
                self.secondsLeft = 0
                self.phase = .used
                Haptics.fire(.medium)
            }
        }

        let reason = code == 200 ? "OK" : (code == 403 ? "Forbidden" : "Gone")
        var head = "HTTP/1.1 \(code) \(reason)\r\n"
        head += "Content-Type: application/json; charset=utf-8\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Connection: close\r\n\r\n"

        var out = Data(head.utf8)
        out.append(body)

        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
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

// MARK: - 接收端（新机）：扫码 + 连接 + 收

final class TransferClient: NSObject, ObservableObject, AVCaptureMetadataOutputObjectsDelegate {
    @Published var status = String(localized: "对准旧机上的二维码")
    @Published var received: Data?
    @Published var scanning = false

    let session = AVCaptureSession()
    private var conn: NWConnection?
    private var buffer = Data()
    private let queue = DispatchQueue(label: "com.yifeng.commissionbook.qrscan")
    private var configured = false

    // MARK: 相机

    func startScan() {
        stopScan()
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

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard received == nil,
              let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let s = obj.stringValue else { return }

        // 不是我们家的码（前缀不是 http://）→ 当没看见，继续扫
        guard let ticket = TransferTicket.from(s) else { return }

        stopScan()
        status = String(localized: "连上了，正在接收…")
        connect(ticket)
    }

    // MARK: 传输

    /// 裸 TCP，手拼一条 HTTP/1.1 GET（跟安卓 `QrTransfer.fetch` 完全一致）
    private func connect(_ t: TransferTicket) {
        guard let port = NWEndpoint.Port(rawValue: UInt16(t.port)) else {
            status = String(localized: "地址里的端口不对")
            return
        }
        let c = NWConnection(host: NWEndpoint.Host(t.host), port: port, using: .tcp)
        conn = c
        buffer = Data()

        let request = "GET \(t.path) HTTP/1.1\r\n"
            + "Host: \(t.host):\(t.port)\r\n"
            + "User-Agent: CommissionBook\r\n"
            + "Accept: */*\r\n"
            + "Connection: close\r\n\r\n"

        c.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                c.send(content: Data(request.utf8), completion: .contentProcessed { err in
                    if let err {
                        DispatchQueue.main.async {
                            self.status = String(localized: "连不上：\(err.localizedDescription)。两台手机先连同一个 Wi-Fi")
                        }
                        c.cancel()
                        return
                    }
                    self.readMore()
                })
            case .failed(let e), .waiting(let e):
                // 局域网里没这个地址时系统会先报 waiting，别当成成功
                DispatchQueue.main.async {
                    self.status = String(localized: "连不上：\(e.localizedDescription)。两台手机先连同一个 Wi-Fi")
                }
            default:
                break
            }
        }
        c.start(queue: .global(qos: .userInitiated))
    }

    /// 对面 `Connection: close`，所以一直读到连接关闭就是完整响应
    private func readMore() {
        conn?.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, done, err in
            guard let self else { return }
            if let data, !data.isEmpty { self.buffer.append(data) }

            if done || err != nil {
                self.finish()
                return
            }
            self.readMore()
        }
    }

    private func finish() {
        let raw = buffer
        conn?.cancel()
        conn = nil

        // 状态行：HTTP/1.1 200 OK
        guard let sep = raw.range(of: Data("\r\n\r\n".utf8)) else {
            DispatchQueue.main.async { self.status = String(localized: "连接断了，重来一次") }
            return
        }
        let head = String(decoding: raw[..<sep.lowerBound], as: UTF8.self)
        let body = Data(raw[sep.upperBound...])

        let firstLine = head.components(separatedBy: "\r\n").first ?? ""
        let code = firstLine.split(separator: " ").dropFirst().first.flatMap { Int($0) } ?? 0

        DispatchQueue.main.async {
            switch code {
            case 200:
                guard !body.isEmpty else {
                    self.status = String(localized: "读回来是空的")
                    return
                }
                // 粗看一眼像不像我们的备份 —— 别把随便一个网页当成账本灌进去（安卓同款判断）
                let text = String(decoding: body, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                guard text.hasPrefix("{"), text.contains("commissions") else {
                    self.status = String(localized: "收到的内容不像备份")
                    return
                }
                self.received = body
                self.status = String(localized: "收到了 \(body.count / 1024) KB")
            case 410:
                self.status = String(localized: "这张码已经被人用过了，让旧机重新出一次")
            case 403:
                self.status = String(localized: "这张码已经换掉了 —— 扫旧机上现在显示的那张")
            default:
                self.status = String(localized: "对面回的是 HTTP \(code)")
            }
        }
    }

    func stopAll() {
        stopScan()
        conn?.cancel()
        conn = nil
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

// MARK: - 旧机：出码（原生 Sheet 弹出，见 Settings.swift 的 .qrShow）

struct QrShowView: View {
    let onClose: () -> Void

    @StateObject private var server = TransferServer()

    private var timeText: String {
        let s = server.secondsLeft
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    var body: some View {
        NavigationStack {
            Form {
                switch server.phase {

                // ① 码挂在屏幕上，等他扫
                case .waiting:
                    if let t = server.ticket {
                        Section {
                            QRCodeView(text: t.url)
                                .frame(maxWidth: 280)
                                .frame(maxWidth: .infinity)
                                // 换码时整块重画（换了 id 才有动画，否则就是无声无息变一下）
                                .id(t.token)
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
                            Text(String(localized: "两台手机要连同一个 Wi-Fi。这张码 5 分钟一换，到点自动生成新的；扫过一次之后这张就作废。"))
                        }
                    }

                // ② 被扫走了 —— 码撤掉，位置换成这句话
                case .used:
                    Section {
                        VStack(spacing: 12) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 56))
                                .foregroundStyle(.green)
                            Text(String(localized: "这张码已经扫过了"))
                                .font(.headline)
                            Text(String(localized: "不能再用了 —— 要再传一次，点下面的「重新出码」。"))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .listRowBackground(Color.clear)
                    } footer: {
                        Text(server.status)
                    }

                // ③ 正在准备 / 出错了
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

                // 传完了 / 出错了 → 给一条「再来一次」，别让人只能退出重进
                if server.phase == .used || server.phase == .failed {
                    Section {
                        Button(String(localized: "重新出码")) { server.start() }
                    }
                }
            }
            .animation(.easeInOut(duration: 0.25), value: server.phase)
            .navigationTitle(String(localized: "二维码传输"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成"), action: onClose)
                }
            }
            .onAppear { server.start() }
            .onDisappear { server.stop() }
        }
    }
}

// MARK: - 新机：扫码（全屏黑底相机，见 Settings.swift 的 .qrScan）

struct QrScanView: View {
    let onScanned: (Int) -> Void
    let onClose: () -> Void

    @StateObject private var client = TransferClient()
    @State private var errorText = ""
    @State private var importing = false
    @Environment(\.scenePhase) private var scenePhase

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
                    if !errorText.isEmpty {
                        Text(errorText)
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

                    Text(client.status)
                        .font(.callout)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    if importing {
                        ProgressView().tint(.white)
                    }

                    // 传失败了 → 给重试；相机没起来 → 给打开相机
                    if !errorText.isEmpty || (!client.scanning && client.received == nil && !importing) {
                        HStack(spacing: 12) {
                            Button {
                                errorText = ""
                                client.received = nil
                                client.startScan()
                            } label: {
                                Text(String(localized: "重来"))
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 26)
                                    .padding(.vertical, 11)
                                    .background(Color.accentColor, in: Capsule())
                            }
                            if !client.scanning, client.received == nil, !importing, errorText.isEmpty {
                                Button {
                                    client.startScan()
                                } label: {
                                    Text(String(localized: "打开相机扫码"))
                                        .font(.body.weight(.medium))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 26)
                                        .padding(.vertical, 11)
                                        .background(Color.accentColor, in: Capsule())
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
        .onChange(of: scenePhase) { _, phase in
            // 切到后台要停相机，不然一回来看黑屏；回到前台再自己起来，
            // 别让人盯着一个冻住的取景框、不知道该点哪儿。
            if phase == .active {
                if client.received == nil, !importing, errorText.isEmpty, !client.scanning {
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
