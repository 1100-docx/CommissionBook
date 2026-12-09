package com.yifeng.commissionbook

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

// MARK: - 检查更新（2026-10-03 加，**只有安卓版有**）
//
// 逸风要的「自动更新功能仅限于 Android」—— iOS 那边不做（沙盒里本来也不让自装，
// 只能走 App Store；而安卓可以自己下 APK 让系统装）。
//
// ⚠️ 这个功能给整个 App 带来的最大变化不是代码，是**隐私政策**：
//    这是这个 App 第一次申请 INTERNET 权限。以前整份政策立的旗子是
//    「系统层面就没有联网能力」，现在那句不能再写了 —— 见 PrivacyScreen.kt。
//
// 设计上刻意做得很小，就是为了政策还能写得硬：
//   ① 唯一的请求 = 去读一个几行字的版本号文件（version.json），**不带任何数据**；
//   ② 下载新版本走系统安装界面，**装不装由用户点确认**（安卓不允许静默安装，
//      「真·自动装」物理上做不到，所以这里从来不说「自动安装」）；
//   ③ 设置里能一键关掉「启动时自动检查」—— 关掉之后 App 一次请求都不发。
//
// 数据源：逸风自己的 GitHub 仓库 + 三个公共镜像回退。
// ⚠️ 国内 GitHub 直链基本不通，所以镜像放在前面，直连放最后兜底。

object Updater {

    /** 版本清单（几行字的小文件，放在仓库根目录，每次发版改里面的号） */
    private const val MANIFEST = "https://raw.githubusercontent.com/1100-docx/CommissionBook/main/version.json"

    /**
     * 加速前缀。空串 = 直连 GitHub（国内多半超时，所以排最后）。
     *
     * 清单和 APK 用的是**同一组**前缀 —— 能读到清单的那个镜像，下载也走它，
     * 省得出现「检查得到、下不动」这种半截状态。
     *
     * ⚠️ **顺序是 2026-10-03 实测出来的，别凭感觉改**（下 1.89MB 的包）：
     *      gh-proxy.com   ✅ 完整 · 4.5 秒   ← 所以排第一
     *      ghproxy.net    ✅ 完整 · 17.6 秒
     *      ghfast.top     ❌ 只下到 1.08MB 就断（超时 120 秒）—— 慢到会截断
     *      直连           ❌ 小文件（version.json）行，1.89MB 的包超时
     *    好在 [download] 里有 sha256 校验：截断的包会被识别出来丢掉、自动换下一个源。
     */
    private val MIRRORS = listOf(
        "https://gh-proxy.com/",
        "https://ghproxy.net/",
        "https://ghfast.top/",
        "",
    )

    /** version.json 里长这样：{"versionCode":32,"versionName":"3.5.8","url":"...","notes":"...","sha256":"...","mandatory":false}
     *
     * ⚠️ `mandatory`（2026-12-09 加）：**这一版是不是「必须更新」**。
     *    逸风定的规则（对着千问小讲堂那张「版本比对逻辑」的图讲的）：
     *      · 只是加了新功能      → `false` / 不写 → **可选更新**，弹窗里有「跳过这个版本」；
     *      · 里面含 Bug 修复      → `true`        → **强制更新**，弹窗里**不给跳**，也点不掉。
     *    缺省为 `false`：老清单里没这个键 = 可选更新，行为和以前一模一样，不会把谁锁在门外。
     */
    data class Release(
        val versionCode: Int,
        val versionName: String,
        val url: String,
        val notes: String,
        val sha256: String,
        /** 含 Bug 修复 → true。强制更新的弹窗没有「跳过这个版本」，也不许点旁边关掉。 */
        val mandatory: Boolean = false,
    )

    enum class InstallResult { OK, NEED_PERMISSION, FAILED }

    // ---------- 本机版本 ----------

    fun currentCode(context: Context): Int = runCatching {
        val pm = context.packageManager
        if (Build.VERSION.SDK_INT >= 33) {
            pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
                .longVersionCode.toInt()
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(context.packageName, 0).versionCode
        }
    }.getOrDefault(0)

    fun currentName(context: Context): String = runCatching {
        val pm = context.packageManager
        if (Build.VERSION.SDK_INT >= 33) {
            pm.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0)).versionName
        } else {
            @Suppress("DEPRECATION")
            pm.getPackageInfo(context.packageName, 0).versionName
        }
    }.getOrNull() ?: "?"

    // ---------- 联网 ----------

    /**
     * 读版本清单。镜像挨个试，全挂了返回 null。
     *
     * ⚠️ 这是个**阻塞**调用，必须丢到 IO 线程跑（[doCheck] 里已经包好了）。
     * 超时给得短（6 秒）—— 这是启动时顺手做的一件事，不能让用户对着白屏等。
     *
     * ⚠️⚠️ **URL 尾巴上那个 `?t=时间戳` 不是凑数，是必须的**（2026-10-03 实测踩到）：
     *     raw.githubusercontent.com 自己只给 `max-age=300`，但加速镜像会**自己再缓存一层**，
     *     而且缓存时间比 5 分钟长。实测：清单刚从 33 改回 31，直连已经拿到 31，
     *     gh-proxy.com 还在给 33 —— 用户刚发新版时查更新，会被告知「已是最新」，
     *     也就是新版本永远推不出去（这个 bug 只有真机联网测才能发现，光看代码是好的）。
     *     加了时间戳 = 每次都是全新 URL → 镜像缓存失效，只能回源拿最新的。
     *     ⚠️ APK 那边**不加**：安装包缓存起来反而好（快、省流量），
     *        而且文件名带版本号（CommissionBook_3.5.7.apk），新版本是新文件名，不会串。
     *
     * ⚠️ 2026-10-08 补一笔：**时间戳只治得了 raw.githubusercontent 自己那层，治不了镜像**。
     *    gh-proxy.com 实测不把 query 当缓存键 —— 加了 `?t=` 照样给你几天前的清单。
     *    真正把这事兜住的是下面 [fetch] 里的「所有源都问一遍、取号最大」。
     */
    fun fetch(currentCode: Int = 0): Release? {
        val stamp = System.currentTimeMillis()
        // ⚠️⚠️ 2026-10-08 改：以前是「**谁先答得出来就用谁**」，读到第一个能解析的就 `return`。
        //    这天栽了：`gh-proxy.com` 把清单缓存住了（还写着 3.7.3），
        //    而它排在第一 —— 于是它先答了个**陈旧的**、解析又完全合法，
        //    函数直接返回，后面三个源根本没被问过。
        //    结果就是「明明发了新版，所有人都被告知已是最新」，而且**光看代码是好的**。
        //    （头顶那段注释原本以为 `?t=时间戳` 能治镜像缓存 —— 实测对 gh-proxy.com **无效**，
        //     它不把 query 当缓存键的一部分。）
        //
        //    现在的逻辑：**不问到最后一个源不罢休**（除非已经拿到一个比本机新的）。
        //      · 拿到比本机新的 → 后面不用问了，早退，省时间；
        //      · 全都不比本机新 → 全问一遍，取**号最大的那个**，陈旧缓存自然被压过去。
        var best: Release? = null
        for (base in MIRRORS) {
            val text = readText("$base$MANIFEST?t=$stamp") ?: continue
            val r = parse(text) ?: continue
            val cur = best
            if (cur == null || r.versionCode > cur.versionCode) best = r
            if ((best?.versionCode ?: 0) > currentCode) break
        }
        return best
    }

    private fun readText(url: String): String? = try {
        val conn = open(url, 6000, 8000)
        if (conn.responseCode in 200..299) {
            conn.inputStream.bufferedReader().use { it.readText() }
        } else {
            null
        }
    } catch (t: Throwable) {
        // 这个源不通，交给外层换下一个
        null
    }

    /**
     * 下载 APK。同样挨个镜像试，成功了才返回文件。
     *
     * 落点选 App 自己的外部私有目录（`Android/data/<包名>/files/update/`）：
     * ① 不用申请任何存储权限；② 卸载 App 会跟着删掉，不留垃圾。
     */
    fun download(
        context: Context,
        release: Release,
        onProgress: (Int) -> Unit,
        /** 包下来了、但**签名不是 release 钥匙签的**（被换包了）时叫一下 */
        onBadSignature: () -> Unit = {},
        /** 包是对的，但**本机这个装的和它签名不同**（装不上，得导出备份再重装）时叫一下 */
        onIncompatible: () -> Unit = {},
    ): File? {
        val dir = File(context.getExternalFilesDir(null) ?: context.cacheDir, "update")
        runCatching { dir.mkdirs() }
        runCatching { dir.listFiles()?.forEach { it.delete() } }
        val out = File(dir, "CommissionBook_${release.versionName}.apk")

        for (base in MIRRORS) {
            try {
                val conn = open(base + release.url, 8000, 20000)
                if (conn.responseCode !in 200..299) {
                    conn.disconnect()
                    continue
                }
                val total = conn.contentLengthLong
                conn.inputStream.use { input ->
                    FileOutputStream(out).use { fos ->
                        val buf = ByteArray(64 * 1024)
                        var done = 0L
                        var last = -1
                        while (true) {
                            val n = input.read(buf)
                            if (n <= 0) break
                            fos.write(buf, 0, n)
                            done += n
                            if (total > 0) {
                                val pct = ((done * 100) / total).toInt()
                                if (pct != last) {
                                    last = pct
                                    onProgress(pct)
                                }
                            }
                        }
                        fos.flush()
                    }
                }
                conn.disconnect()

                if (out.length() <= 0L) {
                    out.delete()
                    continue
                }
                // 清单里给了校验值就一定核一遍：国内镜像偶尔会给你一个半截文件
                if (release.sha256.isNotEmpty() &&
                    !sha256(out).equals(release.sha256, ignoreCase = true)
                ) {
                    out.delete()
                    continue
                }
                // ② 签名检查（2026-12-09 加，逸风要求的三步）：
                //    包必须是硬编码 release 指纹签的；本机装的也得是同一把 ——
                //    后者不成立的话硬装必然报 -7（INSTALL_FAILED_UPDATE_INCOMPATIBLE）。
                when (checkSignatures(context, out)) {
                    SignCheck.OK -> Unit
                    SignCheck.BAD_PACKAGE -> {
                        out.delete()
                        onBadSignature()
                        return null
                    }
                    SignCheck.INCOMPATIBLE -> {
                        out.delete()
                        onIncompatible()
                        return null
                    }
                }
                return out
            } catch (t: Throwable) {
                runCatching { out.delete() }
            }
        }
        return null
    }

    /**
     * 拉起系统的安装界面。
     *
     * ⚠️ 安卓 8 起，「装未知来源的 App」是一个**开关**（按 App 授权），不是装的时候弹一次。
     *    没开就把用户送到那个设置页，然后如实告诉他「回来再点一次」——
     *    假装什么都没发生、只说一句「安装失败」，那才叫让人抓瞎。
     */
    fun install(context: Context, file: File): InstallResult {
        val i = installIntent(context, file) ?: return InstallResult.NEED_PERMISSION
        return try {
            context.startActivity(i)
            InstallResult.OK
        } catch (t: Throwable) {
            InstallResult.FAILED
        }
    }

    /**
     * 拿到「拉起系统安装界面」那个 Intent（2026-12-09 加，为的是能收安装结果）。
     *
     * @return null = 还没允许「安装未知应用」（调用方该把用户送去那个设置页）
     *
     * ⚠️ 为什么单独抽出来：[UpdateDialog] 用 `rememberLauncherForActivityResult` 发这个
     *    Intent，才能拿到回来时的 resultCode —— 这是逸风要求的「安装失败要能兜底提示」的前提。
     * ⚠️ 但**别指望 resultCode 一定是真的安装结果**：从安卓 7 起，`ACTION_VIEW` 装 APK
     *    这条路基本总是回 RESULT_CANCELED（真正装没装成要看包版本变没变，见 UpdateDialog）。
     *    `INSTALL_FAILED_UPDATE_INCOMPATIBLE`（-7）这条错误码根本不会通过它传回来 ——
     *    所以签名不兼容这件事在**下载完就拦下来**（[checkSignatures]），而不是等系统报错。
     */
    fun installIntent(context: Context, file: File): Intent? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !context.packageManager.canRequestPackageInstalls()
        ) {
            runCatching {
                context.startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:${context.packageName}"),
                    ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            }
            return null
        }
        return runCatching {
            val uri = FileProvider.getUriForFile(
                context,
                "${context.packageName}.fileprovider",
                file,
            )
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }.getOrNull()
    }

    // ---------- 小工具 ----------

    /**
     * 发一个请求，**自己处理跳转**（最多 5 跳）。
     *
     * 为什么不用 `instanceFollowRedirects = true` 省事：
     * 加速镜像全是 302 到真实地址，而且有的会跳到一个**不同协议/不同域**的地址，
     * 默认跟随在这些情况下会静默失败，报错还是一句「无法连接」——查都没法查。
     */
    private fun open(url: String, connectMs: Int, readMs: Int): HttpURLConnection {
        var target = url
        var hops = 0
        while (true) {
            val c = URL(target).openConnection() as HttpURLConnection
            c.instanceFollowRedirects = false
            c.connectTimeout = connectMs
            c.readTimeout = readMs
            c.setRequestProperty("User-Agent", "CommissionBook-Android")
            // 配合 URL 上的 ?t= 时间戳一起用：有的代理不认时间戳参数，但认这个头
            c.setRequestProperty("Cache-Control", "no-cache")
            c.connect()
            val code = c.responseCode
            if (code in 300..399) {
                val loc = c.getHeaderField("Location")
                c.disconnect()
                if (loc.isNullOrEmpty() || hops++ >= 5) throw IllegalStateException("too many redirects")
                target = if (loc.startsWith("http")) loc else URL(URL(target), loc).toString()
                continue
            }
            return c
        }
    }

    /**
     * 解析清单。**公开**是为了让 MainActivity 能把「上次没装完的强制更新」从 Prefs 里读回来
     * （见 [encode]）—— 那条记录不发任何网络请求，隐私政策和「关掉自动检查就一次请求都不发」都还站得住。
     */
    fun parse(text: String): Release? = try {
        val o = JSONObject(text)
        val code = o.optInt("versionCode", 0)
        val name = o.optString("versionName", "")
        val url = o.optString("url", "")
        if (code <= 0 || url.isEmpty()) null
        else Release(
            code,
            name,
            url,
            o.optString("notes", ""),
            o.optString("sha256", ""),
            // 也认字符串形式的 "true"（手工改清单时容易写成字符串），别的写法一律当可选
            o.optBoolean("mandatory", false),
        )
    } catch (t: Throwable) {
        null
    }

    /** [parse] 的逆操作：把一条已知的强制更新塞进 Prefs，下次启动不用再问网络。 */
    fun encode(r: Release): String = try {
        JSONObject().apply {
            put("versionCode", r.versionCode)
            put("versionName", r.versionName)
            put("url", r.url)
            put("notes", r.notes)
            put("sha256", r.sha256)
            put("mandatory", r.mandatory)
        }.toString()
    } catch (t: Throwable) {
        ""
    }

    private fun sha256(f: File): String = try {
        val md = MessageDigest.getInstance("SHA-256")
        f.inputStream().use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        md.digest().joinToString("") { "%02x".format(it) }
    } catch (t: Throwable) {
        ""
    }

    // ---------- 签名校验（2026-12-09 加，安全修复）----------
    //
    // ⚠️ 为什么必须有这一段：
    //    清单（version.json）里的 sha256 **只能证明「包下载完整」，证明不了「这包是我发的」**。
    //    清单本身是通过 gh-proxy.com 这类第三方镜像拿的 —— 镜像运营者、或者手机里装了 CA
    //    证书的中间人，完全可以给出一份「sha256 和 url 都是他自己写的」清单，
    //    于是这个 App 会乖乖把别人的 APK 下下来、拉起系统安装界面。用户在那一刻看到的是
    //    自己天天装的 App 的安装提示，多半直接点"安装" → 整套数据+账号落到别人手里。
    //
    //    现在补的一道闸：**下载完的包必须和本机已装的那一个用同一把钥匙签的**（比证书 SHA-256）。
    //    签名对不上就删掉、一个字节都不装。安卓的签名机制在这一层是密码学硬的，伪造不了。
    //
    //    ⚠️ 拿不到本机证书（极罕见）时选择**放行** —— 宁可让更新通道还能用，
    //       也不要在这种边角情况下把所有人卡在旧版上（这里失败后果不对称）。

    /**
     * 一组签名 → SHA-256 指纹集合。
     *
     * ⚠️ `PackageManager` 两条路给的都是 `Signature`（不是 `Certificate`）：
     *    · API < 28 的 `PackageInfo.signatures`
     *    · API ≥ 28 的 `SigningInfo.apkContentsSigners`
     *    `Signature.toByteArray()` 就是那张证书的 DER 字节，跟 `keytool` / `apksigner`
     *    算指纹用的是同一串，可以直接对比。
     */
    private fun signatureDigests(sigs: Array<out android.content.pm.Signature?>?): Set<String> {
        if (sigs == null) return emptySet()
        return sigs.filterNotNull().map { sha256Hex(it.toByteArray()) }.toSet()
    }

    private fun sha256Hex(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

    /** 本机已装这一版的签名证书（拿不到就空集） */
    fun installedCertDigests(context: Context): Set<String> = try {
        val pm = context.packageManager
        if (Build.VERSION.SDK_INT >= 28) {
            val info = pm.getPackageInfo(context.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
            signatureDigests(info.signingInfo?.apkContentsSigners)
        } else {
            @Suppress("DEPRECATION")
            val info = pm.getPackageInfo(context.packageName, PackageManager.GET_SIGNATURES)
            @Suppress("DEPRECATION")
            signatureDigests(info.signatures)
        }
    } catch (t: Throwable) {
        emptySet()
    }

    /** 一个 APK 文件里的签名证书（拿不到就空集） */
    private fun apkCertDigests(context: Context, apk: File): Set<String> = try {
        val pm = context.packageManager
        val path = apk.absolutePath
        if (Build.VERSION.SDK_INT >= 28) {
            val info = pm.getPackageArchiveInfo(path, PackageManager.GET_SIGNING_CERTIFICATES)
            signatureDigests(info?.signingInfo?.apkContentsSigners)
        } else {
            @Suppress("DEPRECATION")
            val info = pm.getPackageArchiveInfo(path, PackageManager.GET_SIGNATURES)
            @Suppress("DEPRECATION")
            signatureDigests(info?.signatures)
        }
    } catch (t: Throwable) {
        emptySet()
    }

    /** 这个包是不是同一把钥匙签的。拿不到本机证书时放行（见上面那段注释）。 */
    private fun signedBySameKey(context: Context, apk: File): Boolean {
        val mine = installedCertDigests(context)
        if (mine.isEmpty()) return true
        val theirs = apkCertDigests(context, apk)
        // 对方的证书集合必须是本机集合的子集（正常单签名 = 完全相等）
        return theirs.isNotEmpty() && theirs.all { it in mine }
    }

    /**
     * **硬编码的 release 指纹**（2026-12-09 加，逸风要求）。
     *
     * 跟 keystore 里那把 release key 的证书 SHA-256 一致（`keytool -list -v` 可核对）。
     * 下载完的包必须带着这个指纹才允许装 —— 光比「跟本机一致」是不够的：
     * 万一有人把本机装的那个换掉了，比本机就等于跟攻击者对齐。
     */
    private const val RELEASE_CERT_SHA256 =
        "3d23130808c265788976d1ca80645f744620bf1d51837f55fc3d5e3a90e6b220"

    /** 签名检查的三种结果 */
    enum class SignCheck {
        /** 包是逸风的钥匙签的，本机也是同一把 → 正常，可以装 */
        OK,

        /** 包根本不该信（不是 release 钥匙签的）→ 删掉，不许装 */
        BAD_PACKAGE,

        /**
         * 包是对的，但**本机装的这个不是同一把钥匙**（老版本 debug 签名那种）。
         * 硬装会报 INSTALL_FAILED_UPDATE_INCOMPATIBLE（-7）→ 只能导出备份 → 卸载 → 重装。
         */
        INCOMPATIBLE,
    }

    /**
     * 下载完之后的三道签名检查（2026-12-09 加，逸风要求的第一步）。
     *
     * ① 包里的证书必须包含 [RELEASE_CERT_SHA256]（硬编码指纹，防换包）
     * ② 本机已装的那个也必须是同一把（否则装上去必报 -7）
     */
    fun checkSignatures(context: Context, apk: File): SignCheck {
        val theirs = apkCertDigests(context, apk)
        if (theirs.isEmpty()) return SignCheck.BAD_PACKAGE
        if (theirs.none { it.equals(RELEASE_CERT_SHA256, ignoreCase = true) }) {
            return SignCheck.BAD_PACKAGE
        }
        val mine = installedCertDigests(context)
        if (mine.isEmpty()) return SignCheck.OK   // 拿不到本机证书：放行（失败后果不对称）
        if (mine.none { it.equals(RELEASE_CERT_SHA256, ignoreCase = true) }) {
            return SignCheck.INCOMPATIBLE
        }
        return SignCheck.OK
    }

    /**
     * **本机装着的这一版，是不是 release 钥匙签的**（纯本地、零网络、零下载）。
     *
     * ⚠️ 为什么需要这个（2026-12-09 第二轮，逸风提的顺序问题）：
     *    [checkSignatures] 只有在**把包下完**之后才能回答「装得上装不上」。于是会出现这种烂路：
     *    强制更新弹窗（关不掉）→ 用户点「下载并安装」→ 白下 2.5 MB → 才发现本机是旧钥匙签的、
     *    必然报 -7 → 弹「签名不兼容」。**流量白花，人还被关不掉的框按着走一遍。**
     *    而这个判断其实**根本不需要那个包** —— 本机证书用 PackageManager 一读就有。
     *
     * 所以：查更新时先看本机钥匙，不对就直接说「签名不兼容」（可关闭），
     * 不弹强更框、不下载。真到了下载那一步，[checkSignatures] 仍然照旧再验一遍（双保险）。
     *
     * 拿不到本机证书（`emptySet`）时返回 `true` —— 跟 [checkSignatures] 里
     * 「mine 为空就放行」保持同一个口径，宁可放行也不要把人卡在旧版上。
     */
    fun installedIsReleaseSigned(context: Context): Boolean {
        val mine = installedCertDigests(context)
        if (mine.isEmpty()) return true
        return mine.any { it.equals(RELEASE_CERT_SHA256, ignoreCase = true) }
    }
}

// MARK: - 检查更新这一段的状态

sealed class UpdateStatus {
    /** 正在读版本清单 */
    object Checking : UpdateStatus()

    /** 已经是最新的（或者这一版被用户跳过了） */
    object UpToDate : UpdateStatus()

    /** 清单读不到 —— 网络不通，或者四个源全挂了 */
    object Failed : UpdateStatus()

    /** 有新版本 */
    data class Available(val release: Updater.Release) : UpdateStatus()

    /** 正在下载，pct = 0..100（拿不到总长度时一直是 0） */
    data class Downloading(val pct: Int) : UpdateStatus()

    /** 下载完了，正在拉系统安装界面 */
    object Installing : UpdateStatus()

    /** 头一次装，得先允许「安装未知应用」 */
    object NeedPermission : UpdateStatus()

    /** 下载失败 —— 所有源都没拿到完整文件 */
    object DownloadFailed : UpdateStatus()

    /**
     * 包下来了，但**签名不是同一把钥匙**（2026-12-09 加）。
     *
     * 这不是网络问题：说明清单里的 url/sha256 被人换成了另一份包。已经删掉、没装。
     * 文案不能写成「下载失败」—— 那会让人一直重试一件永远不会成功的事。
     */
    object BadSignature : UpdateStatus()

    /**
     * 包是好的（release 指纹对上了），但**本机装的这个不是同一把钥匙** ——
     * 系统硬装会回 `INSTALL_FAILED_UPDATE_INCOMPATIBLE`（-7）。
     *
     * 唯一的路：导出备份 → 卸载旧版 → 装新版 → 导回备份。
     * 这个提示**不写 mandatoryPending**（2026-12-09，逸风要求）：关了之后下次照样走检查更新，
     * 别把人卡在同一个弹窗上。
     */
    object Incompatible : UpdateStatus()

    /** 系统安装界面拉不起来（少见，可能是系统限制） */
    object InstallFailed : UpdateStatus()
}

/**
 * 跑一次「检查更新」。
 *
 * 抽成顶层函数是为了**两个地方共用**：设置里手动点，和启动时静默查一次。
 * 启动那次不要中间态（不能一开 App 就闪一个「正在检查」），传个空回调进去就行。
 */
suspend fun doCheck(
    context: Context,
    prefs: Prefs,
    /**
     * 忽略「跳过这个版本」这条记录（2026-12-09 加）。
     *
     * ⚠️ 为什么必须加这个参数：`skippedUpdateCode` 一存，同一个版本号**永远**不再提示，
     *    连设置里手动点「检查更新」也被这条规则挡掉 —— 用户一旦手滑点过「跳过」，
     *    就**再也没法**装那个版本了（真有用户这么卡住：跳过了修输入法 Bug 的那一版）。
     *    所以：**手动点检查更新 = 用户明确要，必须忽略跳过**；只有启动时那次静默检查才认跳过。
     */
    ignoreSkip: Boolean = false,
    // ⚠️ 顺序有讲究：`onStatus` 必须留在**最后**，否则满地的 `doCheck(...) { … }`
    //    尾随 lambda 会绑到 ignoreSkip 这个 Boolean 上，编译直接炸（2026-12-09 踩过）。
    onStatus: (UpdateStatus) -> Unit,
): UpdateStatus {
    onStatus(UpdateStatus.Checking)

    // 把本机版本号一起喂进去 —— fetch 里靠它决定「拿到比本机新的就早退」
    //
    // ⭐ 顺手把「本机装的是不是 release 钥匙签的」也一起读出来（2026-12-09 第二轮）。
    //    这一读是纯本地的（PackageManager），不发网络请求；放在 IO 线程里做，
    //    免得赶在主线程上碰 PackageManager。读它的意义见下面 `sigOk` 那个分支。
    val (r, sigOk) = withContext(Dispatchers.IO) {
        Updater.fetch(Updater.currentCode(context)) to Updater.installedIsReleaseSigned(context)
    }

    // 不管成没成，都记一笔时间 —— 否则网络不通时每次冷启动都要白等 6 秒超时
    prefs.lastUpdateCheckAt = System.currentTimeMillis()

    val out = when {
        r == null -> UpdateStatus.Failed
        r.versionCode <= Updater.currentCode(context) -> UpdateStatus.UpToDate
        // 用户说过「跳过这个版本」就别再拿它烦他（下一个版本的号更大，自然又会提示）。
        // ⚠️ 但**手动检查时不算数**（ignoreSkip）—— 否则手滑点过跳过就再也装不上了
        // ⚠️⚠️ **强制更新也不认这条记录**（2026-12-09）：含 Bug 修复的那一版不给跳，
        //     否则「强制」两个字就没意义了 —— 跳过一次就永远不提示，等于放行旧版。
        !r.mandatory && !ignoreSkip && r.versionCode == prefs.skippedUpdateCode -> UpdateStatus.UpToDate
        // ⭐⭐ **顺序问题的正面回答**（2026-12-09 第二轮，逸风提的）：
        //     本机这把钥匙跟 release 对不上 —— 那**不管对方那一版是不是强制更新**，
        //     包下下来也一定装不上（系统必报 INSTALL_FAILED_UPDATE_INCOMPATIBLE，-7）。
        //     所以这里就得拦住：返回可关闭的 Incompatible，**不返回 Available**。
        //     这样一来「强制更新弹窗关不掉、把人按在那条必死的路上」这个坑根本不会出现 ——
        //     强更框压根没机会弹，用户看到的是能点「稍后」的签名不兼容提示。
        !sigOk -> UpdateStatus.Incompatible
        else -> UpdateStatus.Available(r)
    }

    // 记住「有一条强制更新还没装完」（2026-12-09 加）。
    //
    // 为什么要记：安卓不许静默安装，用户在系统安装界面点「取消」是完全合法的 —— 那一刻
    // 该做的不是放弃，而是**下次打开 App 接着说**（这才是「强制」的实际含义）。
    // 但冷启动那次检查有 12 小时限流，光靠它会空一整段时间；而每分钟重查一次又要发请求，
    // 跟隐私政策里「关掉自动检查就一次请求都不发」打架。折中：把这一条**存下来**，
    // 下次启动直接拿它弹窗，**一个字节都不用再上网**。
    when {
        // 已经装到这一版或更高 → 强制更新的事结了，清掉
        r == null -> Unit
        r.versionCode <= Updater.currentCode(context) -> prefs.mandatoryPending = ""
        // ⚠️ 必须先 sigOk（2026-12-09 第二轮）：本机钥匙对不上时**不许**存这条强制记录。
        //    存下去 = 下次启动直接拿它弹那个关不掉的强更框，人又被按上必死的路。
        sigOk && r.mandatory -> prefs.mandatoryPending = Updater.encode(r)
        // 后来出的新版是可选更新 → 那条旧的强制记录也作废（新清单说了不算）；
        // 本机钥匙对不上（!sigOk）时也走这里 —— 顺手把旧的强制记录清干净。
        else -> prefs.mandatoryPending = ""
    }

    onStatus(out)
    return out
}

// MARK: - 界面

/**
 * 检查更新 / 下载 / 安装引导，全在这一个框里。
 *
 * 状态由调用方拿着（`status == null` 就什么都不画），框自己负责把状态推回去 ——
 * 这样设置页和启动时那两处都只用记住一个 `UpdateStatus?` 变量，不用各写一遍流程。
 */
@Composable
fun UpdateDialog(
    status: UpdateStatus?,
    prefs: Prefs,
    /**
     * 「去备份」—— 由 MainActivity 提供：跳到设置页（2026-12-09 加）。
     * ⚠️ 必须排在 `onStatus` **前面**：满地都是 `UpdateDialog(a, b) { … }` 的尾随 lambda，
     *    加在后面会把 lambda 绑错参数（这类错 2026-12-09 已经踩过一次）。
     */
    onGoBackup: () -> Unit = {},
    onStatus: (UpdateStatus?) -> Unit,
) {
    val s = status ?: return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // 下好还没装上时留在手里：允许「安装未知应用」回来之后要拿它再装一次
    var apk by remember { mutableStateOf<File?>(null) }
    // 这一轮要装的是哪个版本（装完/装失败了用来判断「版本号变没变」）
    var pendingRelease by remember { mutableStateOf<Updater.Release?>(null) }
    val cs = MaterialTheme.colorScheme

    /**
     * 安装结果回来了（2026-12-09 加，逸风要求的第二步）。
     *
     * ⚠️ **别信 resultCode**：从安卓 7 起 `ACTION_VIEW` 装 APK 这条路基本永远回
     *    `RESULT_CANCELED`，`RESULT_OK` 和 -7 都不会好好给你。真正的判据是
     *    **版本号变没变** —— 变了就是装上了，没变就是没装上（用户返回 / 签名不兼容）。
     */
    val installer = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.StartActivityForResult()
    ) { _ ->
        val rel = pendingRelease
        if (rel == null) {
            onStatus(null)
            return@rememberLauncherForActivityResult
        }
        if (Updater.currentCode(context) >= rel.versionCode) {
            // 真装上了
            prefs.mandatoryPending = ""
            onStatus(null)
        } else {
            // 没装上。签名不兼容的话，把包再验一次就能确定是不是这个原因
            val f = apk
            val incompatible = f != null &&
                Updater.checkSignatures(context, f) == Updater.SignCheck.INCOMPATIBLE
            // ③ 不写 pending：关掉之后下次启动照常走检查更新，不卡死在同一个弹窗
            prefs.mandatoryPending = ""
            onStatus(if (incompatible) UpdateStatus.Incompatible else UpdateStatus.InstallFailed)
        }
    }

    /** 下载 + 拉起安装，一步到底 */
    fun downloadAndInstall(release: Updater.Release) {
        onStatus(UpdateStatus.Downloading(0))
        scope.launch {
            // 签名不对时 download 会走 onBadSignature，得让界面说清楚原因而不是「下载失败」
            var blocked = false
            var incompatible = false
            val f = withContext(Dispatchers.IO) {
                Updater.download(
                    context = context,
                    release = release,
                    onProgress = { pct -> onStatus(UpdateStatus.Downloading(pct)) },
                    onBadSignature = { blocked = true },
                    onIncompatible = { incompatible = true },
                )
            }
            if (f == null) {
                onStatus(
                    when {
                        incompatible -> UpdateStatus.Incompatible
                        blocked -> UpdateStatus.BadSignature
                        else -> UpdateStatus.DownloadFailed
                    }
                )
                return@launch
            }
            apk = f
            pendingRelease = release
            // 走 launcher 发安装 Intent —— 只有这样才能在回来的时候判断「装上了没」
            val intent = Updater.installIntent(context, f)
            if (intent == null) {
                onStatus(UpdateStatus.NeedPermission)
                return@launch
            }
            onStatus(UpdateStatus.Installing)
            installer.launch(intent)
        }
    }

    when (s) {
        is UpdateStatus.Checking -> AlertDialog(
            onDismissRequest = {},
            confirmButton = {},
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.width(20.dp).height(20.dp), strokeWidth = 2.dp)
                    Spacer(Modifier.width(12.dp))
                    Text(AppCtx.s(R.string.settings_update_checking), fontSize = 14.sp)
                }
            },
        )

        is UpdateStatus.UpToDate -> AlertDialog(
            onDismissRequest = { onStatus(null) },
            confirmButton = {
                TextButton(onClick = { onStatus(null) }) { Text(AppCtx.s(R.string.update_ok)) }
            },
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = {
                Text(
                    AppCtx.s(R.string.settings_update_latest, Updater.currentName(context)),
                    fontSize = 14.sp,
                )
            },
        )

        is UpdateStatus.Failed -> AlertDialog(
            onDismissRequest = { onStatus(null) },
            confirmButton = {
                TextButton(onClick = { scope.launch { doCheck(context, prefs, ignoreSkip = true, onStatus = onStatus) } }) {
                    Text(AppCtx.s(R.string.settings_update_retry))
                }
            },
            dismissButton = {
                TextButton(onClick = { onStatus(null) }) { Text(AppCtx.s(R.string.update_close)) }
            },
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = { Text(AppCtx.s(R.string.settings_update_failed), fontSize = 14.sp) },
        )

        is UpdateStatus.DownloadFailed -> AlertDialog(
            onDismissRequest = { onStatus(null) },
            confirmButton = {
                TextButton(onClick = { onStatus(null) }) { Text(AppCtx.s(R.string.update_ok)) }
            },
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = { Text(AppCtx.s(R.string.update_download_failed), fontSize = 14.sp) },
        )

        // 签名不兼容（2026-12-09 加，逸风要求的兜底）：包是对的，但本机这个装的是别的钥匙签的，
        // 硬装必报 -7。只能导出备份 → 卸载 → 重装。
        // ⚠️ 这个弹窗**不写 mandatoryPending**：关掉之后下次启动照常走检查更新流程，
        //    而不是被同一个弹窗卡死（逸风第 3 条要求）。
        is UpdateStatus.Incompatible -> {
            LaunchedEffect(Unit) { prefs.mandatoryPending = "" }
            AlertDialog(
                onDismissRequest = { onStatus(null) },
                title = { Text(AppCtx.s(R.string.update_sig_incompatible_title)) },
                text = {
                    Text(
                        AppCtx.s(R.string.update_sig_incompatible),
                        fontSize = 13.sp,
                        lineHeight = 20.sp,
                    )
                },
                confirmButton = {
                    TextButton(onClick = {
                        onStatus(null)
                        onGoBackup()
                    }) { Text(AppCtx.s(R.string.update_go_backup)) }
                },
                dismissButton = {
                    TextButton(onClick = { onStatus(null) }) {
                        Text(AppCtx.s(R.string.update_later))
                    }
                },
            )
        }

        // 签名不对 = 有人换了包。这一条必须说清楚，而且**不能引导重试**。
        is UpdateStatus.BadSignature -> AlertDialog(
            onDismissRequest = { onStatus(null) },
            confirmButton = {
                TextButton(onClick = { onStatus(null) }) { Text(AppCtx.s(R.string.update_ok)) }
            },
            title = { Text(AppCtx.s(R.string.update_bad_signature_title)) },
            text = {
                Text(
                    AppCtx.s(R.string.update_bad_signature),
                    fontSize = 13.sp,
                    lineHeight = 20.sp,
                )
            },
        )

        is UpdateStatus.Available -> AlertDialog(
            // 可选更新：点旁边空白 = 稍后再说（不写死在按钮上，免得三个按钮挤成一排）。
            // 强制更新：点旁边、按返回键都**什么都不做** —— 只有「下载并安装」这一条路。
            onDismissRequest = { if (!s.release.mandatory) onStatus(null) },
            title = {
                Text(
                    AppCtx.s(
                        if (s.release.mandatory) R.string.update_title_forced else R.string.update_title,
                        s.release.versionName,
                    )
                )
            },
            text = {
                // 2026-10-09 修：更新说明可能很长（跨好几个版本时能到上千字），
                // 原来直接铺进去 → 内容顶出弹窗、下面的字被切掉、按钮也跟着挤没。
                // 现在给说明一块「最多占屏幕 40% 高、可以上下滑」的区域。
                val maxNotesH = LocalConfiguration.current.screenHeightDp.dp * 0.40f
                val notesText =
                    if (s.release.notes.isBlank()) AppCtx.s(R.string.update_no_notes) else s.release.notes
                Column {
                    // 强制更新先说清楚「为什么不能跳」，否则用户只会觉得被拦了
                    if (s.release.mandatory) {
                        Text(
                            AppCtx.s(R.string.update_forced_hint),
                            fontSize = 13.sp,
                            lineHeight = 19.sp,
                            color = cs.error,
                        )
                        Spacer(Modifier.height(10.dp))
                    }
                    Text(
                        AppCtx.s(R.string.update_notes_title),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = cs.onSurface,
                    )
                    Spacer(Modifier.height(4.dp))
                    Column(
                        Modifier
                            .heightIn(max = maxNotesH)
                            .verticalScroll(rememberScrollState())
                    ) {
                        Text(
                            notesText,
                            fontSize = 13.sp,
                            lineHeight = 20.sp,
                            color = cs.onSurfaceVariant,
                        )
                    }
                    // 长说明才给这行提示，短说明不占地方
                    if (notesText.length > 180) {
                        Spacer(Modifier.height(6.dp))
                        Text(
                            AppCtx.s(R.string.update_scroll_hint),
                            fontSize = 12.sp,
                            color = cs.onSurfaceVariant,
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { downloadAndInstall(s.release) }) {
                    Text(AppCtx.s(R.string.update_download))
                }
            },
            // ⚠️ 强制更新**没有**这个按钮（2026-12-09，逸风定的规矩：含 Bug 修复的不许跳）。
            //    注意这里不是「把按钮藏起来还会漏」—— onDismissRequest 也一起挡了，
            //    返回键和点空白都关不掉。
            //    而「万一装不上」还有生路：下载失败 / 打不开安装界面那两个状态是有「好」可以关的，
            //    App 不会变成一块砖；下次启动会拿 Prefs 里存的那条记录再提示一次。
            dismissButton = if (s.release.mandatory) {
                null
            } else {
                {
                    TextButton(onClick = {
                        prefs.skippedUpdateCode = s.release.versionCode
                        onStatus(null)
                    }) { Text(AppCtx.s(R.string.update_skip)) }
                }
            },
        )

        is UpdateStatus.Downloading -> AlertDialog(
            onDismissRequest = {},
            confirmButton = {},
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = {
                Column {
                    Text(
                        AppCtx.s(R.string.update_downloading, s.pct),
                        fontSize = 14.sp,
                    )
                    Spacer(Modifier.height(10.dp))
                    // 拿不到总长度时（contentLength = -1）画成一条「转圈」的进度条
                    if (s.pct > 0) {
                        LinearProgressIndicator(
                            progress = { s.pct / 100f },
                            modifier = Modifier.fillMaxWidth(),
                        )
                    } else {
                        LinearProgressIndicator(Modifier.fillMaxWidth())
                    }
                }
            },
        )

        is UpdateStatus.Installing -> AlertDialog(
            onDismissRequest = {},
            confirmButton = {},
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    CircularProgressIndicator(Modifier.width(20.dp).height(20.dp), strokeWidth = 2.dp)
                    Spacer(Modifier.width(12.dp))
                    Text(AppCtx.s(R.string.update_opening), fontSize = 14.sp)
                }
            },
        )

        is UpdateStatus.NeedPermission -> AlertDialog(
            onDismissRequest = {},
            confirmButton = {
                TextButton(onClick = {
                    val f = apk
                    if (f == null) {
                        onStatus(null)
                    } else {
                        onStatus(UpdateStatus.Installing)
                        when (Updater.install(context, f)) {
                            Updater.InstallResult.OK -> onStatus(null)
                            Updater.InstallResult.NEED_PERMISSION -> onStatus(UpdateStatus.NeedPermission)
                            Updater.InstallResult.FAILED -> onStatus(UpdateStatus.InstallFailed)
                        }
                    }
                }) { Text(AppCtx.s(R.string.update_retry_install)) }
            },
            dismissButton = {
                TextButton(onClick = { onStatus(null) }) { Text(AppCtx.s(R.string.update_close)) }
            },
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = { Text(AppCtx.s(R.string.update_need_permission), fontSize = 14.sp) },
        )

        is UpdateStatus.InstallFailed -> AlertDialog(
            onDismissRequest = { onStatus(null) },
            confirmButton = {
                TextButton(onClick = { onStatus(null) }) { Text(AppCtx.s(R.string.update_ok)) }
            },
            title = { Text(AppCtx.s(R.string.settings_update_check)) },
            text = {
                val maxH = LocalConfiguration.current.screenHeightDp.dp * 0.40f
                Column(
                    Modifier
                        .heightIn(max = maxH)
                        .verticalScroll(rememberScrollState())
                ) {
                    Text(
                        AppCtx.s(R.string.update_install_failed, apk?.absolutePath ?: "?"),
                        fontSize = 13.sp,
                        lineHeight = 20.sp,
                    )
                }
            },
        )
    }
}
