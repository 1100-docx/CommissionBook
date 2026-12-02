//
//  CBTransfer.swift   ·   二维码传输（换手机时把账本从旧机搬到新机）
//
//  对标安卓 3.9.x 的做法：**旧机出码 → 新机扫码 → 同一 Wi-Fi 内直传**。
//   · 码 5 分钟有效、只能扫一次、整场不变
//   · 不走 HTTP，走**裸 TCP**（安卓那边踩过坑：安卓 9+ 默认禁明文 http，走 socket 才稳）
//
//  帧格式（⚠️ 以后要跟安卓逐字段对齐，改动必须两端同时改）：
//      4 字节 big-endian 长度 + UTF-8 JSON（就是 ledger.json 那一坨）
//  二维码里放的就是连接信息：
//      {"v":1,"host":"192.168.1.7","port":52341,"token":"…","exp":1690000000,"sum":<字节数>}
//
//  ⚠️ 需要在 Info.plist 里给 NSCameraUsageDescription + NSLocalNetworkUsageDescription，
//     否则扫码和同网段连接都会被系统直接掐掉（且不报错，看起来像「卡住」）。
//

import SwiftUI
import Network
import CoreImage.CIFilterBuiltins
import AVFoundation
import CryptoKit

// MARK: - 连接信息
//
// ⚠️ 2026-11-28：这一层是**照着安卓 `QrTransfer.kt` 逐行对齐的**，别再自己发明协议。
//   第一版我写过「4 字节大端长度 + JSON 帧」的私有格式 —— 跟安卓**根本不通**（对不上就是坏数据）。
//   安卓的真实做法（`QrTransfer.kt` 94–472 行）：
//     · 二维码里就是一条裸地址：`http://<局域网IP>:<随机端口>/cb/<token>`
//     · token = `UUID 去掉横线取前 16 位`，**整场 5 分钟就这一个，不轮换**
//     · 新机：裸 TCP 连上去，手拼一条 `GET /cb/<token> HTTP/1.1` + `Connection: close`
//     · 旧机：读到请求行就够，按状态码回 200 / 403 / 410
//       - 200 = 给你（**发完就作废**）
//       - 403 = 口令不对（截屏出来的旧码）
//       - 410 = 这场已经用过了
//   两台机器谁当服务端都一样，所以这里不是「iOS 协议 / 安卓协议」，是**两端共用一套**。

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

    /// 扫到的文本 → 票据。认不出就 nil（不是我们家的码）
    /// 安卓那边只判前缀 `http://` 或 `https://`，再把最后一段当口令 —— 这里也一样宽松。
    static func from(_ s: String) -> TransferTicket? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") else { return nil }
        guard let comps = URLComponents(string: trimmed),
              let host = comps.host, !host.isEmpty else { return nil }

        let last = comps.path.split(separator: "/").last.map(String.init) ?? ""
        let token = last.split(separator: "?").first.map(String.init) ?? last
        guard !token.isEmpty else { return nil }

        return TransferTicket(host: host,
                              port: comps.port ?? 80,
                              token: token)
    }
}

// MARK: - 二维码图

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
            Text(String(localized: "二维码生成失败")).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

enum QRCode {
    static func make(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        // 纠错级别跟安卓一致用 L（最低）—— 码里就一条短地址，L 级够用，
        // 而且**码面格子更大更好扫**（安卓 `QrTransfer.qrBitmap` 同款设置）
        filter.correctionLevel = "L"
        guard let out = filter.outputImage else { return nil }
        let scaled = out.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let ctx = CIContext()
        guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

// MARK: - 发送端（旧机）：开监听 + 出码

final class TransferServer: ObservableObject {
    @Published var ticket: TransferTicket? = nil
    @Published var status: String = ""
    @Published var sent = false
    @Published var secondsLeft: Int = 0

    private var listener: NWListener?
    private var payload = Data()
    private var expiry = Date()
    private var used = false
    private var reaper: Timer?

    /// 跟安卓 `SESSION_TTL_MS` 同一个值：5 分钟
    static let ttl: TimeInterval = 300

    func start(payload: Data) {
        stop()
        self.payload = payload
        used = false
        sent = false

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
                    let host = Self.localIPv4() ?? "127.0.0.1"
                    DispatchQueue.main.async {
                        self.ticket = TransferTicket.make(host: host, port: Int(port))
                        self.expiry = Date().addingTimeInterval(Self.ttl)
                        self.secondsLeft = Int(Self.ttl)
                        self.status = String(localized: "等他扫码…")
                        self.startReaper()
                    }
                case .failed(let e):
                    DispatchQueue.main.async { self.status = String(localized: "开不了端口：\(e.localizedDescription)") }
                default: break
                }
            }

            l.newConnectionHandler = { [weak self] conn in
                self?.serve(conn)
            }
            l.start(queue: .global(qos: .userInitiated))
            status = String(localized: "正在准备…")
        } catch {
            status = String(localized: "开不了端口：\(error.localizedDescription)")
        }
    }

    func stop() {
        reaper?.invalidate()
        reaper = nil
        listener?.cancel()
        listener = nil
    }

    /// 到点自毁 —— 安卓那边是 reaper 线程每 500ms 看一眼，这里同理
    private func startReaper() {
        reaper?.invalidate()
        reaper = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let left = Int(max(0, self.expiry.timeIntervalSinceNow))
            if self.secondsLeft != left {
                DispatchQueue.main.async { self.secondsLeft = left }
            }
            if left <= 0 {
                t.invalidate()
                self.stop()
                DispatchQueue.main.async { self.status = String(localized: "这张码已经失效了") }
            }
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
            code = 410                      // 这场已经用过了
        } else if token != (ticket?.token ?? "") {
            code = 403                      // 口令不对（截屏出来的旧码 / 别的场次）
        } else {
            code = 200
            body = payload
            used = true                     // ⚠️ 只有真发出（200）才作废，被 403/410 挡掉的不算
            DispatchQueue.main.async {
                self.status = String(localized: "已经发出去了（\(body.count / 1024) KB）")
                self.sent = true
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

    /// 拿本机 Wi-Fi 地址（跟安卓同一个套路，扫出来的码里得是能在同一网段访问的地址）
    static func localIPv4() -> String? {
        var addr: String?
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let iface = ptr.pointee
            guard iface.ifa_addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: iface.ifa_name)
            guard name == "en0" || name == "en1" else { continue }   // Wi-Fi 优先
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(iface.ifa_addr, socklen_t(iface.ifa_addr.pointee.sa_len),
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
    @Published var status: String = String(localized: "对准旧机上的二维码")
    @Published var received: Data? = nil
    @Published var running = false

    let session = AVCaptureSession()
    private var conn: NWConnection?
    private var buffer = Data()

    // MARK: 相机

    func startScan() {
        guard !running else { return }
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                DispatchQueue.main.async { self.status = String(localized: "没有相机权限，去设置里开一下") }
                return
            }
            DispatchQueue.main.async { self.setupSession() }
        }
    }

    private func setupSession() {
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
        session.startRunning()
        running = true
    }

    func stopScan() {
        if session.isRunning { session.stopRunning() }
        running = false
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput,
                        didOutput metadataObjects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard let obj = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let s = obj.stringValue else { return }

        // 不是我们家的码（前缀不是 http://）→ 当没看见，继续扫
        guard let ticket = TransferTicket.from(s) else { return }

        stopScan()
        status = String(localized: "连上了，正在接收…")
        connect(ticket)
    }

    // MARK: 传输

    /// 裸 TCP，手拼一条 HTTP/1.1 GET（跟安卓 `QrTransfer.fetch` 完全一致）
    ///
    /// ⚠️ 为什么不直接用 URLSession：安卓那边当年是被「系统禁明文 HTTP」逼着走裸 socket 的；
    ///    iOS 用 URLSession 也能通，但**响应头/状态码的容错细节会跟安卓不一致**。
    ///    既然两端共用一套协议，就两边都按同一套字节来 —— 少一个「在 iOS 上好好的、安卓上不行」的机会。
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
                            self.status = String(localized: "发不出请求：\(err.localizedDescription)")
                        }
                        c.cancel()
                        return
                    }
                    self.readMore()
                })
            case .failed(let e):
                DispatchQueue.main.async {
                    // 安卓把「连不上」单独当成「不在同一个 Wi-Fi」，这里同口径
                    self.status = String(localized: "连不上：\(e.localizedDescription)。两台手机先连同一个 Wi-Fi")
                }
            case .waiting(let e):
                // 局域网里没这个地址时系统会先报 waiting，别当成成功
                DispatchQueue.main.async {
                    self.status = String(localized: "连不上：\(e.localizedDescription)。两台手机先连同一个 Wi-Fi")
                }
            default: break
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
                self.status = String(localized: "这个码过期了，让旧机重新出一次")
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

// MARK: - 传输页

struct TransferView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var server = TransferServer()
    @StateObject private var client = TransferClient()

    @State private var role: Role = .send
    @State private var importMode: ImportMode = .replace
    @State private var done = ""
    @State private var err = ""

    enum Role: String, CaseIterable { case send, receive }
    enum ImportMode: String, CaseIterable {
        case replace, merge
        var label: String {
            self == .replace ? String(localized: "整份替换") : String(localized: "并进来（保留现有）")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("", selection: $role) {
                        Text(String(localized: "我是旧机（出码）")).tag(Role.send)
                        Text(String(localized: "我是新机（扫码）")).tag(Role.receive)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                if role == .send {
                    sendSection
                } else {
                    receiveSection
                }

                if !err.isEmpty {
                    Section { Text(err).font(.footnote).foregroundStyle(.red) }
                }
            }
            .navigationTitle(String(localized: "二维码传输"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) {
                        server.stop(); client.stopAll(); dismiss()
                    }
                }
            }
            .onChange(of: role) { _, _ in
                server.stop(); client.stopAll()
                done = ""; err = ""
            }
            .onChange(of: client.received) { _, data in
                if let data { apply(data) }
            }
        }
    }

    // MARK: 发送

    private var sendSection: some View {
        Section {
            Button(String(localized: "开始出码")) {
                guard let url = LedgerStore.exportBackup(),
                      let data = try? Data(contentsOf: url) else {
                    err = String(localized: "导不出备份")
                    return
                }
                server.start(payload: data)
            }

            if let t = server.ticket {
                VStack(spacing: 12) {
                    QRCodeView(text: t.url)
                        .frame(maxWidth: 260)
                    Text(String(localized: "\(t.host):\(t.port)"))
                        .font(.caption).monospaced().foregroundStyle(.secondary)
                    Text(String(localized: "还有 \(server.secondsLeft / 60) 分 \(server.secondsLeft % 60) 秒有效"))
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
            }

            if !server.status.isEmpty {
                Text(server.status).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text(String(localized: "旧机：让新机扫这个码"))
        } footer: {
            Text(String(localized: "两台机器要连同一个 Wi-Fi。码 5 分钟内有效，扫一次就作废。"))
        }
    }

    // MARK: 接收

    private var receiveSection: some View {
        Section {
            if client.running {
                CameraPreview(session: client.session)
                    .frame(height: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .center) {
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.white.opacity(0.85), lineWidth: 2)
                            .frame(width: 190, height: 190)
                    }
            } else {
                Button(String(localized: "打开相机扫码")) { client.startScan() }
            }

            Text(client.status).font(.footnote).foregroundStyle(.secondary)

            Picker(String(localized: "收到之后"), selection: $importMode) {
                ForEach(ImportMode.allCases, id: \.self) { m in
                    Text(m.label).tag(m)
                }
            }

            if !done.isEmpty {
                Text(done).font(.footnote).foregroundStyle(.green)
            }
        } header: {
            Text(String(localized: "新机：扫旧机上的码"))
        }
    }

    // MARK: 落库

    private func apply(_ data: Data) {
        guard let incoming = try? JSONDecoder().decode(LedgerFile.self, from: data) else {
            err = String(localized: "这份数据读不出来（格式不对）")
            return
        }
        var cur = LedgerStore.load()
        switch importMode {
        case .replace:
            cur = incoming
        case .merge:
            let ids = Set(cur.commissions.map { $0.id })
            cur.commissions.append(contentsOf: incoming.commissions.filter { !ids.contains($0.id) })
            for (k, v) in incoming.artistNotes where cur.artistNotes[k] == nil { cur.artistNotes[k] = v }
            for p in incoming.phrases where !cur.phrases.contains(p) { cur.phrases.append(p) }
        }
        _ = LedgerStore.save(cur)
        done = String(localized: "已导入 \(incoming.commissions.count) 条")
        client.stopAll()
    }
}
