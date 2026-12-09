package com.yifeng.commissionbook

import android.graphics.Bitmap
import android.graphics.Color
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel
import kotlinx.coroutines.delay
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.ServerSocket
import java.net.Socket
import java.security.MessageDigest
import org.json.JSONObject

/*
 * 二维码传输（2026-10-08 加，安卓侧；2026-12-09 改成**密码加密传输**）。
 *
 * ======================================================================
 * ⚠️ 这一段是**双端协议说明**，改任何一处都必须同步改 iOS 的 QrTransfer.swift，
 *    否则两台手机（一台 iOS 一台安卓）互相扫不了。协议由逸风 2026-12-09 定。
 * ======================================================================
 *
 * ① 出码端（旧手机）：
 *    先让用户设一个**至少 6 位**的传输密码 → 生成 16 字节随机盐 salt →
 *    key = PBKDF2-HmacSHA256(密码, salt, 200000 次, 256 位)，所有加密都复用它；
 *    verifier = 前 8 字节 of HMAC-SHA256(key, "CB-QR-V1")。
 *    二维码内容是一段 JSON（不是 URL）：
 *        {"v":1,"ip":"192.168.1.23","port":41234,
 *         "salt":"<base64url(16 字节)>","verifier":"<base64url(8 字节)>"}
 *    ⚠️ 密码本身**不进二维码、不上网** —— 两个人各自手动输入。
 *
 * ② 扫码端（新手机）：
 *    解析出 ip/port/salt/verifier → 弹框让用户输密码 → 本地用同一个 salt 派生 key、
 *    本地算 verifier 和二维码里那个比：
 *      · 对不上 → **根本不联网**，直接算一次错，最多试 3 次；
 *      · 对上了 → 连 ip:port 拉数据。
 *
 * ③ 线上协议（明文 HTTP 只当信封，内容全是密文）：
 *        GET /cb/ HTTP/1.1
 *        X-CB-Auth: <verifier base64url>     ← 证明「我知道密码」（不是密码本身）
 *        X-CB-Enc: aesgcm
 *    响应：
 *        200 + X-CB-Enc: aesgcm + body = [12 字节 IV][AES-256-GCM 密文 + tag]
 *        403 = 密码/verifier 不对（服务端也记次数，3 次后整场作废）
 *        410 = 这张码已经用过了（只能传一次）
 *        429 = 试错太多次，这场已经关掉
 *    ⚠️ **没有明文回退**：不带 X-CB-Enc 的请求一律 400。旧的「明文 HTTP 传整份备份」
 *       那条路已经删掉了 —— 同一个 Wi-Fi 下抓包就能拿到整本账，那正是这次要修的问题。
 *
 * ④ 密钥生命周期：密码、派生 key 全程不落盘；key 是 ByteArray，传输结束 / 超时 /
 *    出错都会 `fill(0)` 清零。重启 App 什么都不剩。
 *
 * 其余旧规矩不变（逸风 2026-10-08 定的）：
 *   「只走局域网」「5 分钟时效，不能分享使用」「截屏也不行」「不在同一 Wi-Fi 要弹窗说清楚」。
 */

object QrTransfer {

    /** 传输密码最短几位（逸风 2026-12-09 定：至少 6 位） */
    const val MIN_PASSWORD_LEN = 6

    /** 密码最多试几次（扫码端本地；服务端也记一份） */
    const val MAX_ATTEMPTS = 3

    /** verifier 的固定消息，双端必须一字不差 */
    private const val VERIFIER_MSG = "CB-QR-V1"

    /** 确认包的固定消息（HMAC(key, ACK_MSG) 前 16 字节） */
    private const val ACK_MSG = "CB-ACK-V2"

    /** 数据发出去之后，等对面确认包的最长时间 */
    private const val ACK_TIMEOUT_MS = 20_000L

    /** 二维码协议版本：本版 = 2（v:2 表示「密码加密，带确认包」） */
    const val PROTOCOL_VERSION = 2

    /** 一场传输活多久 */
    private const val SESSION_TTL_MS = 5L * 60 * 1000

    /**
     * 上一次「连不上 / 传不动」的具体原因 —— 一句原话（2026-10-08 晚加）。
     *
     * ⚠️ 为什么要把这种技术原话抛到界面上：这一轮的 bug（安卓明文 HTTP 被系统拦掉）
     *    症状就是「不在同一个 Wi-Fi」，**跟真的不在同一个网长得一模一样** ——
     *    来回猜了两轮。有了这句，下一次一眼就能看出是谁的问题。
     */
    @Volatile
    var lastFailureReason: String? = null
        private set

    /** 当前这场传输（一次只有一场）。没在传就是 null。 */
    @Volatile
    private var session: Session? = null

    /** 扫码端：当前这张码已经试错几次了（换一张新码就归零） */
    @Volatile
    private var attemptsUsed = 0

    @Volatile
    private var attemptsForVerifier: String? = null

    // ---------- 出码端 ----------

    /**
     * 旧手机点「出码」时调一次 —— 起小服务 + 生成这场传输的盐和 verifier。
     *
     * @param password 用户刚设的传输密码（≥ [MIN_PASSWORD_LEN] 位）。**不落盘。**
     * @return 起不来（没连 Wi-Fi / 密码太短）返回 null
     *
     * ⚠️ **有副作用**（开端口 + 起两个线程），只能调一次，别放进重组里。
     */
    fun start(
        backupText: String,
        password: String,
        onUsed: () -> Unit,
        onExpired: () -> Unit,
    ): Session? {
        stop()
        if (password.length < MIN_PASSWORD_LEN) return null
        val s = LanServer.start(backupText, password, SESSION_TTL_MS, onUsed, onExpired) ?: return null
        session = s
        return s
    }

    /** 收工（用户把 Sheet 关了 / 界面销毁了）—— 立刻收掉服务并清零密钥 */
    fun stop() {
        runCatching { session?.stop() }
        session = null
    }

    // ---------- 扫码端 ----------

    /** 二维码里解出来的连接信息（**不含密码**） */
    data class Target(
        val ip: String,
        val port: Int,
        /** base64url，16 字节 */
        val salt: String,
        /** base64url，8 字节 */
        val verifier: String,
    )

    sealed interface Result {
        data class Ok(val text: String) : Result

        /**
         * 扫到了、也看懂了，但**要密码**（2026-12-09 起的正常路径）。
         * 界面这时候弹输入框，然后把密码交给 [fetchWithPassword]。
         */
        data class NeedsPassword(val target: Target, val attemptsLeft: Int) : Result

        /** 密码错了（本地 verifier 比对没过），[attemptsLeft] 还能试几次 */
        data class WrongPassword(val attemptsLeft: Int) : Result

        /** 三次都错了 —— 这场作废，让对面重新出一张码 */
        object TooManyAttempts : Result

        /** 连不上 —— 十有八九不在同一个局域网。这条要**弹窗**，不是小提示。 */
        object NotReachable : Result

        /** 对面的码已经被人用过了（只能一次） */
        object Used : Result

        /** 码是旧的 / 被改过 / 对面把这场关了 */
        object Stale : Result

        /** 连上了、也读到了，但内容坏了 */
        object BadData : Result

        /** 扫的压根不是我们家的码 */
        object NotOurs : Result

        /**
         * 扫到的是**旧格式**（`http://ip:port/cb/<token>`，2026-12-09 之前的版本出的）。
         *
         * 逸风的要求：这种情况**仍然让他传**（两台手机一老一新，谁都有个先更新的），
         * 但必须先弹一句「对方版本较旧，传输未加密」—— 不能让他以为这也是加密的。
         * 界面拿到这个之后调 [fetchLegacy]。
         */
        data class Legacy(val url: String) : Result

        /** 旧格式传回来的数据（**未加密**，界面已经在传之前提示过了） */
        data class LegacyOk(val text: String) : Result
    }

    /**
     * 扫到的内容 → 这一步**不联网**，只解析二维码。
     *
     * 返回 [Result.NeedsPassword] 就是正常路径；[Result.NotOurs] = 不是我们家的码。
     */
    fun unpack(scanned: String): Result {
        lastFailureReason = null
        val s = scanned.trim()

        // ① 旧格式（v:1 之前的那套 URL 码）：照样能传，但那是**明文**的，
        //    交给界面先弹一句「对方版本较旧，传输未加密」。
        if (s.startsWith("http://") || s.startsWith("https://")) {
            return Result.Legacy(s)
        }

        val t = parseTarget(s)
        if (t == null) {
            lastFailureReason = "这张码看不懂（既不是 v2 的 JSON，也不是旧格式的网址）"
            return Result.NotOurs
        }
        // 换了一张新码 → 试错次数归零
        if (attemptsForVerifier != t.verifier) {
            attemptsForVerifier = t.verifier
            attemptsUsed = 0
        }
        return if (attemptsUsed >= MAX_ATTEMPTS) {
            Result.TooManyAttempts
        } else {
            Result.NeedsPassword(t, MAX_ATTEMPTS - attemptsUsed)
        }
    }

    /** 二维码里的 JSON 必须长这样：`{"v":2,"ip":…,"port":…,"salt":…,"verifier":…}` */
    private fun parseTarget(s: String): Target? = runCatching {
        // 二维码可能是纯 JSON，也可能被相机 App 包成一段文本 —— 只认里面那段 JSON
        val start = s.indexOf('{')
        val end = s.lastIndexOf('}')
        if (start < 0 || end <= start) return@runCatching null
        val o = JSONObject(s.substring(start, end + 1))
        // 版本号不认识就**别猜**：v:1 是 12-09 那版中间的过渡格式，一样当看不懂处理
        if (o.optInt("v", 0) != PROTOCOL_VERSION) return@runCatching null
        val ip = o.optString("ip", "")
        val port = o.optInt("port", 0)
        val salt = o.optString("salt", "")
        val verifier = o.optString("verifier", "")
        if (ip.isEmpty() || port <= 0 || salt.isEmpty() || verifier.isEmpty()) return@runCatching null
        Target(ip, port, salt, verifier)
    }.getOrNull()

    /**
     * 收到密码之后：**先在本地验 verifier**，对上了才联网。
     *
     * ⚠️ 顺序很重要：密码不对就压根不发请求 —— 既不给对面机会记次数，
     *    也不会在网络上留下任何可被离线爆破的材料（盐和 verifier 都在二维码里，
     *    本来就能被试，所以密码强度 + 3 次上限才是这条链上的两道锁）。
     *
     * ⚠️ **阻塞调用**（PBKDF2 20 万次 ≈ 100~300ms，加上网络），必须在后台线程跑。
     */
    fun fetchWithPassword(target: Target, password: String): Result {
        lastFailureReason = null
        if (attemptsForVerifier != target.verifier) {
            attemptsForVerifier = target.verifier
            attemptsUsed = 0
        }
        if (attemptsUsed >= MAX_ATTEMPTS) return Result.TooManyAttempts

        val salt = runCatching { BackupCrypto.unb64url(target.salt) }.getOrNull()
            ?: return Result.BadData
        if (salt.isEmpty() || salt.size > 64) return Result.BadData

        var key: ByteArray? = null
        try {
            key = BackupCrypto.deriveRaw(password, salt)
            val mine = BackupCrypto.b64url(
                BackupCrypto.hmac(key, VERIFIER_MSG).copyOf(8)
            )
            // 常量时间比较：verifier 本来就在二维码里（不算秘密），但没理由留时序差异
            if (!MessageDigest.isEqual(
                    mine.toByteArray(Charsets.UTF_8),
                    target.verifier.toByteArray(Charsets.UTF_8),
                )
            ) {
                attemptsUsed += 1
                return if (attemptsUsed >= MAX_ATTEMPTS) Result.TooManyAttempts
                else Result.WrongPassword(MAX_ATTEMPTS - attemptsUsed)
            }
            // 对上了 —— 后面全程用这把 key
            return fetchEncrypted(target, target.verifier, key)
        } finally {
            // 不管成没成，把派生出来的 key 抹掉（密码本身由调用方拿着，用完自己清）
            runCatching { key?.fill(0) }
        }
    }

    /** 二维码位图。纠错级别 **L**：码里就一小段 JSON，L 级格子更大更好扫。 */
    fun qrBitmap(text: String, size: Int = 760): Bitmap? = runCatching {
        val hints = mapOf(
            EncodeHintType.CHARACTER_SET to "UTF-8",
            EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.L,
            EncodeHintType.MARGIN to 1,
        )
        val matrix = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, size, size, hints)
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        for (x in 0 until size) {
            for (y in 0 until size) {
                bmp.setPixel(x, y, if (matrix[x, y]) Color.BLACK else Color.WHITE)
            }
        }
        bmp
    }.getOrNull()

    // ---------- 网络（阻塞） ----------

    private const val PROBE_TIMEOUT_MS = 4000

    /**
     * 连上对面、把密文拉回来、解密。
     *
     * ⚠️ 为什么不走 `HttpURLConnection`（2026-10-08 晚的真凶，别改回去）：
     *    安卓 9 起 targetSdk ≥ 28 的 App 默认禁一切明文 HTTP，`http://192.168.x.x` 会在
     *    发出第一个字节之前被系统拦掉，报的却是「连不上」—— 跟真不在同一个网一模一样。
     *    裸 TCP socket 不在明文策略的管辖里，所以这里一直手拼 HTTP/1.1。
     */
    private fun fetchEncrypted(target: Target, verifier: String, key: ByteArray): Result {
        val sock = Socket()
        try {
            sock.soTimeout = 20000
            sock.connect(InetSocketAddress(target.ip, target.port), PROBE_TIMEOUT_MS)

            val req = buildString {
                append("GET /cb/ HTTP/1.1\r\n")
                append("Host: ${target.ip}:${target.port}\r\n")
                append("User-Agent: CommissionBook\r\n")
                append("Accept: */*\r\n")
                append("X-CB-Auth: $verifier\r\n")   // 证明「我知道密码」，不是密码本身
                append("X-CB-Enc: aesgcm\r\n")       // 我要密文，不要明文
                append("Connection: close\r\n")      // 对面发完就关，我们靠它知道读完了
                append("\r\n")
            }
            val out = sock.getOutputStream()
            out.write(req.toByteArray(Charsets.ISO_8859_1))
            out.flush()

            // 响应体是二进制密文，**不能**当 UTF-8 字符串切
            val raw = sock.getInputStream().readBytes()
            val sep = indexOfHeaderEnd(raw)
            val head = if (sep >= 0) String(raw, 0, sep, Charsets.ISO_8859_1)
                       else String(raw, Charsets.ISO_8859_1)
            val bodyBytes = if (sep >= 0) raw.copyOfRange(sep + 4, raw.size) else ByteArray(0)

            val code = head.lineSequence().firstOrNull()
                ?.split(' ')?.getOrNull(1)?.toIntOrNull() ?: 0

            when (code) {
                200 -> Unit
                410 -> return Result.Used
                429 -> return Result.TooManyAttempts
                403 -> {
                    // 服务端说 verifier 不对 —— 正常不该发生（本地已经验过了），
                    // 除非这张码已经被对面换掉/关了
                    lastFailureReason = "对面说密码对不上（这张码可能已经被重新生成过）"
                    return Result.Stale
                }
                else -> {
                    lastFailureReason = "对面回的是 HTTP $code"
                    return Result.Stale
                }
            }
            if (bodyBytes.isEmpty()) {
                lastFailureReason = "读回来是空的"
                return Result.BadData
            }

            val plain = BackupCrypto.openRaw(bodyBytes, key)
            if (plain == null) {
                lastFailureReason = "解密失败：钥匙对不上，或者数据在路上被改过"
                return Result.BadData
            }
            val text = String(plain, Charsets.UTF_8)
            runCatching { plain.fill(0) }
            if (!looksLikeBackup(text)) {
                lastFailureReason = "解开之后发现不是备份文件"
                return Result.BadData
            }
            // ④ 回传确认包（2026-12-09 加，逸风的要求）：
            //    出码那端**收到这个才显示「传输完成」** —— 否则它只知道「发出去了」，
            //    根本不知道对面解密成没成功。发不出去也别判失败：数据已经到手了，
            //    最多让出码那端显示「没等到确认」。
            sendAck(target, verifier, key)
            return Result.Ok(text)
        } catch (e: Exception) {
            lastFailureReason = "${e.javaClass.simpleName}：${e.message.orEmpty()}（连 ${target.ip}:${target.port}）"
            return Result.NotReachable
        } finally {
            runCatching { sock.close() }
        }
    }

    /**
     * 回传确认包（2026-12-09 加）。
     *
     * 内容 = base64url(HMAC-SHA256(key, "CB-ACK-V2") 前 16 字节)。对面拿同一把 key 算一遍比对，
     * 对上了才算「传输完成」—— 这一步证明的是**扫码端确认数据真解开了**，
     * 而不只是「我知道密码」。
     *
     * ⚠️ **尽力而为**：连不上就算了，绝不能让「确认包没发出去」把已经成功的传输判成失败
     *    （数据已经在扫码端手上了，那才是重要的；出码端最多显示「没等到确认」）。
     */
    private fun sendAck(target: Target, verifier: String, key: ByteArray) {
        val mac = BackupCrypto.b64url(BackupCrypto.hmac(key, ACK_MSG).copyOf(16))
        val sock = Socket()
        try {
            sock.soTimeout = 5000
            sock.connect(InetSocketAddress(target.ip, target.port), PROBE_TIMEOUT_MS)
            val req = buildString {
                append("GET /cb/ack HTTP/1.1\r\n")
                append("Host: ${target.ip}:${target.port}\r\n")
                append("User-Agent: CommissionBook\r\n")
                append("X-CB-Auth: $verifier\r\n")
                append("X-CB-Ack: $mac\r\n")
                append("Connection: close\r\n")
                append("\r\n")
            }
            val out = sock.getOutputStream()
            out.write(req.toByteArray(Charsets.ISO_8859_1))
            out.flush()
            runCatching { sock.getInputStream().read(ByteArray(64)) }
        } catch (t: Throwable) {
            // 静默失败，理由见上面那段
        } finally {
            runCatching { sock.close() }
        }
    }

    /**
     * 旧格式（URL 码）的**明文**拉取 —— 只为了不让「一台老手机 + 一台新手机」卡住。
     *
     * ⚠️ 逸风 2026-12-09 的要求：遇到 `http://` 开头的旧码**仍然能传**，
     *    但界面必须先弹「对方版本较旧，传输未加密」。
     * ⚠️ 旧码（≤3.9.52）本来就是纯明文，所以这里不需要任何解密逻辑。
     *
     * 阻塞调用，必须在后台线程跑。
     */
    fun fetchLegacy(url: String): Result {
        lastFailureReason = null
        val uri = runCatching { java.net.URI(url) }.getOrNull()
            ?: return unreachable("地址不合法：$url")
        val host = uri.host ?: return unreachable("地址里取不到 IP / 主机名：$url")
        val port = if (uri.port > 0) uri.port else 80
        val path = uri.rawPath?.takeIf { it.isNotEmpty() } ?: "/"

        val sock = Socket()
        try {
            sock.soTimeout = 20000
            sock.connect(InetSocketAddress(host, port), PROBE_TIMEOUT_MS)
            val req = buildString {
                append("GET $path HTTP/1.1\r\n")
                append("Host: $host:$port\r\n")
                append("User-Agent: CommissionBook\r\n")
                append("Accept: */*\r\n")
                append("Connection: close\r\n")
                append("\r\n")
            }
            val out = sock.getOutputStream()
            out.write(req.toByteArray(Charsets.ISO_8859_1))
            out.flush()

            val raw = sock.getInputStream().readBytes()
            val sep = indexOfHeaderEnd(raw)
            val head = if (sep >= 0) String(raw, 0, sep, Charsets.ISO_8859_1)
                       else String(raw, Charsets.ISO_8859_1)
            val body = if (sep >= 0) raw.copyOfRange(sep + 4, raw.size) else ByteArray(0)
            val code = head.lineSequence().firstOrNull()
                ?.split(' ')?.getOrNull(1)?.toIntOrNull() ?: 0
            when (code) {
                200 -> Unit
                410 -> return Result.Used
                403 -> return Result.Stale
                else -> {
                    lastFailureReason = "对面回的是 HTTP $code"
                    return Result.Stale
                }
            }
            if (body.isEmpty()) {
                lastFailureReason = "读回来是空的"
                return Result.BadData
            }
            val text = String(body, Charsets.UTF_8)
            // 对面给的也可能是「用户自己设了密码的加密备份」，那就交给后面那步去问密码
            return if (BackupCrypto.isSealed(text) || looksLikeBackup(text)) {
                Result.LegacyOk(text)
            } else {
                lastFailureReason = "读回来的东西不像备份文件"
                Result.BadData
            }
        } catch (e: Exception) {
            lastFailureReason = "${e.javaClass.simpleName}：${e.message.orEmpty()}（连 $host:$port）"
            return Result.NotReachable
        } finally {
            runCatching { sock.close() }
        }
    }

    private fun unreachable(reason: String): Result {
        lastFailureReason = reason
        return Result.NotReachable
    }

    /** 粗看一眼像不像我们的备份 —— 别把随便一段内容当成备份灌进去 */
    private fun looksLikeBackup(text: String): Boolean =
        text.trimStart().startsWith("{") && text.contains("commissions")

    /** 找 HTTP 头结束的那个 `\r\n\r\n`，返回它的起始下标；没有就 -1。正文从 idx+4 开始。 */
    private fun indexOfHeaderEnd(b: ByteArray): Int {
        var i = 0
        while (i + 3 < b.size) {
            if (b[i] == 13.toByte() && b[i + 1] == 10.toByte() &&
                b[i + 2] == 13.toByte() && b[i + 3] == 10.toByte()
            ) return i
            i++
        }
        return -1
    }

    /**
     * 一次传输会话（旧手机那一端）。到点自毁、只能一次、试错 3 次即废。
     */
    class Session internal constructor(
        private val host: String,
        private val port: Int,
        val expiresAt: Long,
        /** base64url(16 字节) —— 进二维码，可以公开 */
        private val salt: String,
        /** base64url(8 字节) —— 进二维码，可以公开（它是 key 的 HMAC 截断，反推不出 key） */
        private val verifier: String,
        /** 32 字节 AES 密钥 —— **绝不落盘，用完清零** */
        private val keyBytes: ByteArray,
        private val onUsed: () -> Unit,
        private val onExpired: () -> Unit,
    ) {
        @Volatile
        var used: Boolean = false
            private set

        /** 已经错了几次（服务端那份计数） */
        @Volatile
        private var authFailures: Int = 0

        @Volatile
        var lockedOut: Boolean = false
            private set

        @Volatile
        private var stopped = false

        private var reaper: Thread? = null

        /** 二维码里要编的那段 JSON（见文件头的协议说明） */
        val payload: String
            get() = JSONObject()
                .put("v", 2)
                .put("ip", host)
                .put("port", port)
                .put("salt", salt)
                .put("verifier", verifier)
                .toString()

        val expired: Boolean get() = System.currentTimeMillis() >= expiresAt

        /** 数据已经发给对面了（2026-12-09 加：这**不等于**传输完成，见 [acked]） */
        @Volatile
        var dataSent: Boolean = false
            private set

        /**
         * 对面回传的 HMAC 确认包收到了（2026-12-09 加，逸风的要求）。
         *
         * 为什么要有这一步：以前「发出去就算成功」，可实际上对面可能解密失败、或者半路断了 ——
         * 出码这端根本不知道。现在必须收到对面用 key 算出的确认包才算传输完成，
         * 界面上的「已完成」才有意义。
         */
        @Volatile
        var acked: Boolean = false
            private set

        /** 等了多久还没等到确认（超过这个数就提示「让对面重试」） */
        @Volatile
        var ackTimeoutAt: Long = 0L
            private set

        /** 收到确认包的期限：数据发出去之后 20 秒 */
        internal fun noteAckDeadline() {
            ackTimeoutAt = System.currentTimeMillis() + ACK_TIMEOUT_MS
        }

        internal fun ackTimedOut(): Boolean =
            dataSent && !acked && ackTimeoutAt > 0 && System.currentTimeMillis() > ackTimeoutAt

        /** 对面报的确认包对不对（HMAC(key, "CB-ACK")，常量时间比较） */
        internal fun ackMatches(mac: String): Boolean {
            val mine = BackupCrypto.b64url(
                BackupCrypto.hmac(keyBytes, ACK_MSG).copyOf(16)
            )
            val ok = MessageDigest.isEqual(
                mine.toByteArray(Charsets.UTF_8),
                mac.toByteArray(Charsets.UTF_8),
            )
            if (ok) markAcked()
            return ok
        }

        /** 还能用多久（毫秒，不小于 0） */
        val remainingMs: Long get() = (expiresAt - System.currentTimeMillis()).coerceAtLeast(0L)

        /** 对面报上来的 verifier 对不对（常量时间比较） */
        internal fun authMatches(auth: String): Boolean =
            MessageDigest.isEqual(
                auth.toByteArray(Charsets.UTF_8),
                verifier.toByteArray(Charsets.UTF_8),
            )

        /**
         * 记一次「密码不对」。
         * @return true = 已经错满 3 次，这场该关掉了
         */
        internal fun noteAuthFailure(): Boolean {
            authFailures += 1
            if (authFailures >= MAX_ATTEMPTS) {
                lockedOut = true
                return true
            }
            return false
        }

        /** 用这场传输的密钥加密一份数据（每次调用都是新 IV） */
        internal fun seal(plain: ByteArray): ByteArray? = BackupCrypto.sealRaw(plain, keyBytes)

        internal fun markUsed() {
            if (used || stopped) return
            used = true
            dataSent = true
            // 从这一刻开始计时：等对面回传确认包（见 [acked]）
            noteAckDeadline()
        }

        /** 确认包收到了 —— 这一刻才算「传输完成」，界面那声「好了」在这时候才响 */
        internal fun markAcked() {
            if (acked) return
            acked = true
            runCatching { onUsed() }
        }

        internal fun beginTimers() {
            reaper = Thread {
                while (!stopped && !expired) sleepQuietly(500)
                if (!stopped) {
                    stop()
                    runCatching { onExpired() }
                }
            }.also { it.isDaemon = true; it.start() }
        }

        /** 收工：关端口 + **把密钥清零**（2026-12-09 加） */
        fun stop() {
            stopped = true
            runCatching { reaper?.interrupt() }
            runCatching { keyBytes.fill(0) }
            runCatching { LanServer.close() }
        }
    }
}

private fun sleepQuietly(ms: Long) {
    runCatching { Thread.sleep(ms) }
}

/**
 * 旧手机那边临时起的小服务。
 *
 * 自己拿 [ServerSocket] 拼 HTTP，不引框架 —— 我们要发的就一个 GET、一个响应体，
 * 用不上路由、静态文件那些东西。
 *
 * 状态码约定（新手机那边按它出不同的话）：
 *   200 = 给你（密文），而且这一次之后这场就作废了
 *   400 = 你没说要密文 —— 我们**只发密文**，没有明文回退
 *   403 = verifier 不对（密码错 / 不是这一场）
 *   410 = 这场已经用过了
 *   429 = 试错太多次，这场已经关掉
 */
private object LanServer {

    private var server: ServerSocket? = null

    fun start(
        text: String,
        password: String,
        ttlMs: Long,
        onUsed: () -> Unit,
        onExpired: () -> Unit,
    ): QrTransfer.Session? {
        close()
        val ip = localIp() ?: return null
        val ss = runCatching { ServerSocket(0) }.getOrNull() ?: return null

        // 盐和 key 都在这里生成；key 只交给 Session 保管，谁都不许再往外传
        val salt = BackupCrypto.newSalt()
        val keyBytes = runCatching { BackupCrypto.deriveRaw(password, salt) }.getOrNull()
            ?: run { runCatching { ss.close() }; return null }
        val verifier = BackupCrypto.b64url(BackupCrypto.hmac(keyBytes, "CB-QR-V1").copyOf(8))

        val session = QrTransfer.Session(
            host = ip,
            port = ss.localPort,
            expiresAt = System.currentTimeMillis() + ttlMs,
            salt = BackupCrypto.b64url(salt),
            verifier = verifier,
            keyBytes = keyBytes,
            onUsed = onUsed,
            onExpired = onExpired,
        )
        runCatching { salt.fill(0) }
        server = ss
        session.beginTimers()

        Thread {
            val body = text.toByteArray(Charsets.UTF_8)
            val deadline = session.expiresAt
            while (!ss.isClosed && System.currentTimeMillis() < deadline) {
                runCatching { ss.soTimeout = 1000 }
                val sock = runCatching { ss.accept() }.getOrNull() ?: continue
                runCatching { respond(sock, body, session) }
                if (session.lockedOut) break
            }
            runCatching { ss.close() }
            if (session.lockedOut) session.stop()
        }.also { it.isDaemon = true }.start()

        return session
    }

    fun close() {
        runCatching { server?.close() }
        server = null
    }

    /**
     * 就一回：读掉请求头（挑出 verifier 和能力标记），校验通过才发**密文**。
     */
    private fun respond(sock: Socket, body: ByteArray, session: QrTransfer.Session) = sock.use { s ->
        s.soTimeout = 10000
        val input = s.getInputStream()

        val head = StringBuilder()
        val buf = ByteArray(512)
        var guard = 0
        while (guard++ < 64 && head.length < 4096) {
            val n = runCatching { input.read(buf) }.getOrDefault(-1)
            if (n <= 0) break
            head.append(String(buf, 0, n, Charsets.ISO_8859_1))
            if (head.contains("\r\n\r\n")) break
        }
        val headText = head.toString()
        val auth = headerValue(headText, "X-CB-Auth")
        val ackMac = headerValue(headText, "X-CB-Ack")
        val wantsCrypto = headText.contains("x-cb-enc: aesgcm", ignoreCase = true)
        val path = headText.substringBefore("\r\n").split(' ').getOrNull(1).orEmpty()

        var status: Int
        var payload: ByteArray

        // ③ 确认包（2026-12-09 加，逸风的要求）：对面解密成功之后回来报一声，
        //    收到这一刻才算「传输完成」（见 QrTransfer.Session.acked）。
        if (path.startsWith("/cb/ack")) {
            status = when {
                auth.isNullOrEmpty() || !session.authMatches(auth) -> 403
                ackMac.isNullOrEmpty() || !session.ackMatches(ackMac) -> 403
                else -> 200
            }
            payload = ByteArray(0)
            writeResponse(s, status, payload, encrypted = false)
            return
        }

        when {
            session.lockedOut -> {
                status = 429
                payload = ByteArray(0)
            }
            session.used -> {
                status = 410
                payload = ByteArray(0)
            }
            !wantsCrypto -> {
                // 只要明文的一律拒绝 —— 这个 App 的二维码传输已经不发明文了
                status = 400
                payload = ByteArray(0)
            }
            auth.isNullOrEmpty() || !session.authMatches(auth) -> {
                // 密码不对：记账，错满 3 次整场关掉
                session.noteAuthFailure()
                status = 403
                payload = ByteArray(0)
            }
            else -> {
                status = 200
                // 每次都用新 IV（见 BackupCrypto.sealRaw）
                payload = session.seal(body) ?: ByteArray(0)
                if (payload.isEmpty()) status = 500
                else session.markUsed()
            }
        }

        writeResponse(s, status, payload, encrypted = status == 200)
    }

    /** 写回一条 HTTP 响应（数据和确认包都走这儿） */
    private fun writeResponse(
        s: Socket,
        status: Int,
        payload: ByteArray,
        encrypted: Boolean,
    ) {
        val reason = when (status) {
            200 -> "OK"
            400 -> "Bad Request"
            403 -> "Forbidden"
            410 -> "Gone"
            429 -> "Too Many Requests"
            else -> "Error"
        }
        val out = runCatching { s.getOutputStream() }.getOrNull() ?: return
        val header = buildString {
            append("HTTP/1.1 $status $reason\r\n")
            append("Content-Type: application/octet-stream\r\n")
            append("Content-Length: ${payload.size}\r\n")
            if (encrypted) append("X-CB-Enc: aesgcm\r\n")
            append("Connection: close\r\n")
            append("\r\n")
        }
        runCatching {
            out.write(header.toByteArray(Charsets.ISO_8859_1))
            if (payload.isNotEmpty()) out.write(payload)
            out.flush()
        }
    }

    /** 从请求头里取某个头的值（大小写不敏感），没有就 null */
    private fun headerValue(head: String, name: String): String? =
        head.lineSequence()
            .drop(1)
            .firstOrNull { it.substringBefore(':').trim().equals(name, ignoreCase = true) }
            ?.substringAfter(':')
            ?.trim()

    /**
     * 本机在局域网里的地址（192.168 / 10. / 172.16-31 那几段）。
     * 拿不到就是「没连 Wi-Fi」，调用方回去走「连同一个 Wi-Fi」的提示。
     *
     * ⚠️ 不用 `WifiManager` 那套（Android 10 起拿它读地址一大堆限制），
     *    直接翻网卡最省事，也不挑系统版本。
     */
    private fun localIp(): String? = runCatching {
        NetworkInterface.getNetworkInterfaces()?.toList()?.forEach { nif ->
            if (!nif.isUp || nif.isLoopback) return@forEach
            nif.inetAddresses.toList().forEach { addr ->
                if (!addr.isLoopbackAddress && addr is Inet4Address) {
                    val host = addr.hostAddress ?: return@forEach
                    if (host.startsWith("192.168.") ||
                        host.startsWith("10.") ||
                        host.startsWith("172.")
                    ) return host
                }
            }
        }
        null
    }.getOrNull()
}

// ---------- 界面那两块（弹窗 + 出码 Sheet） ----------

/** 点「二维码传输」先问这一句：这台是新手机还是旧手机 */
@Composable
fun QrRoleDialog(
    onNew: () -> Unit,
    onOld: () -> Unit,
    onDismiss: () -> Unit,
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(AppCtx.s(R.string.qr_role_title)) },
        text = { Text(AppCtx.s(R.string.qr_role_desc)) },
        confirmButton = {
            TextButton(onClick = onNew) { Text(AppCtx.s(R.string.qr_role_new)) }
        },
        dismissButton = {
            TextButton(onClick = onOld) { Text(AppCtx.s(R.string.qr_role_old)) }
        },
    )
}

/**
 * 出码端：设传输密码（2026-12-09 加）。
 *
 * ⚠️ 文案里那句「密码需双方手动输入，不会通过网络发送」是逸风点名要的 ——
 *    用户得知道这个密码是**两个人用嘴/用眼睛对**的，不是从网上下来的，
 *    否则他会以为「设了也没用」或者「对面怎么知道我的密码」。
 */
@Composable
fun QrPasswordSetDialog(
    onConfirm: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    var pwd by remember { mutableStateOf("") }
    var confirm by remember { mutableStateOf("") }
    var show by remember { mutableStateOf(false) }
    val tooShort = pwd.isNotEmpty() && pwd.length < QrTransfer.MIN_PASSWORD_LEN
    // 只在他已经输了第二遍、且两边不一样的时候才提示，别一边打字一边跳红字
    val mismatch = confirm.isNotEmpty() && pwd != confirm
    val ok = pwd.length >= QrTransfer.MIN_PASSWORD_LEN && pwd == confirm

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(AppCtx.s(R.string.qr_pwd_set_title)) },
        text = {
            androidx.compose.foundation.layout.Column {
                Text(
                    AppCtx.s(R.string.qr_pwd_note),
                    fontSize = 13.sp,
                    lineHeight = 20.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(12.dp))
                OutlinedTextField(
                    value = pwd,
                    onValueChange = { pwd = it },
                    singleLine = true,
                    label = { Text(AppCtx.s(R.string.qr_pwd_label)) },
                    placeholder = { Text(AppCtx.s(R.string.qr_pwd_ph)) },
                    isError = tooShort,
                    visualTransformation = if (show) androidx.compose.ui.text.input.VisualTransformation.None
                                           else PasswordVisualTransformation(),
                    trailingIcon = { ShowPasswordToggle(show) { show = it } },
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(8.dp))
                // 第二遍（2026-12-09 加，逸风要求：输两次一致才出码）
                OutlinedTextField(
                    value = confirm,
                    onValueChange = { confirm = it },
                    singleLine = true,
                    label = { Text(AppCtx.s(R.string.qr_pwd_confirm_label)) },
                    isError = mismatch,
                    visualTransformation = if (show) androidx.compose.ui.text.input.VisualTransformation.None
                                           else PasswordVisualTransformation(),
                    modifier = Modifier.fillMaxWidth(),
                )
                if (tooShort) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        AppCtx.s(R.string.qr_pwd_too_short),
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.error,
                    )
                } else if (mismatch) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        AppCtx.s(R.string.qr_pwd_mismatch),
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.error,
                    )
                }
            }
        },
        confirmButton = {
            TextButton(onClick = { onConfirm(pwd) }, enabled = ok) {
                Text(AppCtx.s(R.string.qr_pwd_ok))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(AppCtx.s(R.string.common_cancel)) }
        },
    )
}

/** 「显示密码」小按钮（2026-12-09 加，逸风要求：两个密码框都要能切） */
@Composable
private fun ShowPasswordToggle(show: Boolean, onChange: (Boolean) -> Unit) {
    TextButton(onClick = { onChange(!show) }) {
        Text(
            AppCtx.s(if (show) R.string.qr_pwd_hide else R.string.qr_pwd_show),
            fontSize = 12.sp,
        )
    }
}

/**
 * 扫到**旧格式码**时的提醒（2026-12-09 加，逸风要求）。
 *
 * 「对方版本较旧，传输未加密」这句必须让他看见 —— 他很可能以为所有传输都是加密的。
 * 看见了还愿意传，那是他的选择；没看见就传了，那是我们没说实话。
 */
@Composable
fun QrLegacyWarningDialog(
    visible: Boolean,
    onCancel: () -> Unit,
    onContinue: () -> Unit,
) {
    if (!visible) return
    AlertDialog(
        onDismissRequest = onCancel,
        title = { Text(AppCtx.s(R.string.qr_legacy_title)) },
        text = {
            Text(
                AppCtx.s(R.string.qr_legacy_desc),
                fontSize = 13.sp,
                lineHeight = 20.sp,
            )
        },
        confirmButton = {
            TextButton(onClick = onContinue) { Text(AppCtx.s(R.string.qr_legacy_go)) }
        },
        dismissButton = {
            TextButton(onClick = onCancel) { Text(AppCtx.s(R.string.common_cancel)) }
        },
    )
}

/**
 * 扫码端：输入对方设的传输密码（2026-12-09 加）。
 *
 * 输错**不关框**（关了就得重新扫一次码，蠢）—— 只把错误写在下面，还剩几次也写清楚。
 */
@Composable
fun QrPasswordAskDialog(
    visible: Boolean,
    attemptsLeft: Int,
    busy: Boolean,
    errorText: String?,
    onCancel: () -> Unit,
    onSubmit: (String) -> Unit,
) {
    if (!visible) return
    var pwd by remember { mutableStateOf("") }
    var show by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = { if (!busy) onCancel() },
        title = { Text(AppCtx.s(R.string.qr_pwd_ask_title)) },
        text = {
            Column {
                Text(
                    AppCtx.s(R.string.qr_pwd_note),
                    fontSize = 13.sp,
                    lineHeight = 20.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(12.dp))
                OutlinedTextField(
                    value = pwd,
                    onValueChange = { pwd = it },
                    singleLine = true,
                    enabled = !busy,
                    label = { Text(AppCtx.s(R.string.qr_pwd_label)) },
                    visualTransformation = if (show) androidx.compose.ui.text.input.VisualTransformation.None
                                           else PasswordVisualTransformation(),
                    trailingIcon = { ShowPasswordToggle(show) { show = it } },
                    modifier = Modifier.fillMaxWidth(),
                )
                if (errorText != null) {
                    Spacer(Modifier.height(6.dp))
                    Text(errorText, fontSize = 12.sp, color = MaterialTheme.colorScheme.error)
                } else if (attemptsLeft < QrTransfer.MAX_ATTEMPTS) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        AppCtx.s(R.string.qr_pwd_attempts_left, attemptsLeft),
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        },
        confirmButton = {
            TextButton(
                onClick = { onSubmit(pwd) },
                enabled = !busy && pwd.isNotEmpty(),
            ) { Text(if (busy) AppCtx.s(R.string.qr_pwd_verifying) else AppCtx.s(R.string.qr_pwd_ok)) }
        },
        dismissButton = {
            TextButton(onClick = onCancel, enabled = !busy) {
                Text(AppCtx.s(R.string.common_cancel))
            }
        },
    )
}

/**
 * 旧手机那张出码 Sheet（**弹出来，不占满屏**）。
 *
 * 2026-12-09 起是**两步**：先设传输密码（[QrPasswordSetDialog]），设完才生成二维码。
 * 没设密码就不出码 —— 逸风定的规矩：传输必须加密，密码双方手动输入。
 *
 * ⚠️ [QrTransfer.start] 有副作用（开端口 + 算 PBKDF2），只能放 `LaunchedEffect` 里跑一次。
 *    放进 `remember` 都会在重组里重跑，端口一遍遍开了又关，对面永远连不上。
 *
 * ⚠️ 那条 1 秒的 ticker **留着** —— 不是为了换码（整场就一个码），
 *    是为了让**倒计时那行字**每秒重画一次。
 */
@Composable
@OptIn(ExperimentalMaterial3Api::class)
fun QrShowSheet(
    backupText: String,
    onClose: () -> Unit,
) {
    var password by remember { mutableStateOf<String?>(null) }
    var session by remember { mutableStateOf<QrTransfer.Session?>(null) }
    var failed by remember { mutableStateOf(false) }
    var now by remember { mutableStateOf(System.currentTimeMillis()) }

    val pwd = password
    if (pwd == null) {
        // 第一步：设密码。没设完不生成码。
        QrPasswordSetDialog(
            onConfirm = { password = it },
            onDismiss = onClose,
        )
        return
    }

    LaunchedEffect(pwd) {
        val s = QrTransfer.start(
            backupText = backupText,
            password = pwd,
            onUsed = { },
            onExpired = { },
        )
        if (s == null) failed = true else session = s
    }

    // 1 秒一跳：走倒计时
    LaunchedEffect(session) {
        while (true) {
            delay(1000)
            now = System.currentTimeMillis()
        }
    }

    val s = session
    val expired = s != null && now >= s.expiresAt
    // ⚠️ 2026-12-09：这里的两个状态要分清楚 ——
    //    dataSent = 数据已经发出去了（对面可能解密失败、可能半路断）
    //    acked    = 收到对面的确认包了（这时候才能说「传输完成」）
    val dataSent = s != null && s.dataSent
    val acked = s != null && s.acked
    val ackTimedOut = s != null && s.ackTimedOut()

    // 到点就把服务收掉；关 Sheet 时也收
    LaunchedEffect(expired) { if (expired) s?.stop() }

    // 数据没发出去之前才显示码；发出去了就换成状态文字
    val qrText = if (s != null && !expired && !dataSent) s.payload else null
    val bmp = remember(qrText) { qrText?.let { QrTransfer.qrBitmap(it) } }

    androidx.compose.material3.ModalBottomSheet(
        onDismissRequest = {
            QrTransfer.stop()
            onClose()
        },
        // ⚠️ 逸风 2026-10-08：这张 Sheet 要**弹全屏**。
        //    理由很实在 —— 码越大越好扫；小半屏再加底下那行字，扫的人得凑很近，
        //    反而更容易手抖扫不上。
        sheetState = androidx.compose.material3.rememberModalBottomSheetState(
            skipPartiallyExpanded = true,
        ),
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 24.dp)
                .padding(bottom = 32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            // 铺满全屏之后内容**竖着居中**，别都堆在顶上
            verticalArrangement = Arrangement.Center,
        ) {
            Text(
                text = AppCtx.s(R.string.qr_show_title),
                style = MaterialTheme.typography.titleMedium,
            )
            Spacer(Modifier.height(6.dp))
            Text(
                text = AppCtx.s(R.string.qr_show_desc),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
            )

            Spacer(Modifier.height(20.dp))

            when {
                failed -> Text(
                    text = AppCtx.s(R.string.qr_show_failed),
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                )

                // 收到确认包 = 真的传完了（2026-12-09 起只有这一种情况算成功）
                acked -> Text(
                    text = AppCtx.s(R.string.qr_ack_done),
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                )

                // 发出去了、还在等对面确认
                dataSent && !ackTimedOut -> Text(
                    text = AppCtx.s(R.string.qr_ack_waiting),
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                )

                // 等超时了：数据可能已经过去了，但对面没回话 —— 让他重试
                dataSent && ackTimedOut -> Text(
                    text = AppCtx.s(R.string.qr_ack_timeout),
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                )

                expired -> Text(
                    text = AppCtx.s(R.string.qr_show_expired),
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                )

                bmp == null -> Text(
                    text = AppCtx.s(R.string.qr_show_cant_draw),
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                )

                else -> {
                    // 二维码底下垫一层白：暗色模式下黑码白底才扫得出来
                    Image(
                        bitmap = bmp.asImageBitmap(),
                        contentDescription = null,
                        modifier = Modifier
                            .size(300.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(androidx.compose.ui.graphics.Color.White)
                            .padding(6.dp),
                    )
                    Spacer(Modifier.height(18.dp))
                    Text(
                        text = AppCtx.s(
                            R.string.qr_show_lan_hint,
                            clockOf(s?.remainingMs ?: 0L),
                        ),
                        style = MaterialTheme.typography.bodySmall,
                        // ⚠️ 逸风 2026-10-08：这行**不要红字**（原话「下面的文字可以不用红色吗」）。
                        //    它其实不是报错，是一句使用说明（要同一个 Wi-Fi + 还剩多久），
                        //    用报错的红色反而吓人。改成跟正文一致的次要色。
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                    )
                }
            }
        }
    }
}

/** 还剩多久，写成 `4:32` —— 秒数补两位，别让那行字一会儿宽一会儿窄 */
private fun clockOf(ms: Long): String {
    val total = (ms / 1000).coerceAtLeast(0)
    val m = total / 60
    val s = total % 60
    return "$m:${s.toString().padStart(2, '0')}"
}
