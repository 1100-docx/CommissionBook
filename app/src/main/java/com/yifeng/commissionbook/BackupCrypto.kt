package com.yifeng.commissionbook

import android.util.Base64
import org.json.JSONObject
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * 备份加密（2026-11-17 加，逸风选的 A 方案：只加密**手动导出 / 分享**出去的那一份）。
 *
 * 格式跟 iOS 端 **一个字节都不能差**，两边要能互读：
 *
 * ```
 * {"format":"commissionbook-backup","v":1,"enc":"AES-256-GCM",
 *  "kdf":"PBKDF2-SHA256","iter":200000,
 *  "salt":"<16 字节 base64>","nonce":"<12 字节 base64>",
 *  "data":"<密文 + 16 字节 tag 的 base64>"}
 * ```
 *
 * - 密钥 = PBKDF2-HmacSHA256(密码, salt, 200000 次) → 256 位
 * - 加密 = AES/GCM/NoPadding，IV 12 字节，tag 128 位，**tag 跟在密文末尾**（Conscrypt 默认就是这么给的）
 * - base64 用标准的、带 padding（`android.util.Base64.NO_WRAP` 正好是这个口径，
 *   跟 iOS 的 `Data.base64EncodedString()` 一样）
 *
 * ⚠️ 密码丢了 = 这份文件永久打不开。**没有找回**，界面上必须说清楚。
 * ⚠️ 别拿它去加密「自动备份」—— 自动备份留在本机，逸风选了不动它。
 */
object BackupCrypto {

    /** 迭代次数 —— iOS 那边写死同一个数，改这里就等于把老备份全废掉 */
    private const val ITERATIONS = 200_000
    private const val SALT_LEN = 16
    private const val KEY_BITS = 256
    private const val TAG_BITS = 128

    /**
     * 解密时允许的上限（2026-12-09 加）。
     *
     * ⚠️ 这三个数是**从别人递过来的文件里读出来的** —— 正常备份是 20 万次 / 16 字节盐，
     *    但一份坏掉或故意做的文件可以写 20 亿次，让 App 在 PBKDF2 里算到天荒地老。
     *    上限只用来挡这种「拿参数当棍子」的情况，正常备份远低于它。
     */
    private const val MAX_ITER = 1_000_000
    private const val MAX_SALT = 64

    /** 这段文本是不是加密信封（不是的话 = 老明文备份，照常导） */
    fun isSealed(text: String): Boolean = runCatching {
        val o = JSONObject(text)
        o.optString("enc").isNotEmpty() && o.optString("salt").isNotEmpty()
    }.getOrDefault(false)

    /**
     * 加密：明文 JSON 文本 → 信封 JSON 文本。
     * @return 失败（密码空 / 环境异常）返回 null
     */
    fun seal(plain: String, password: String): String? = runCatching {
        if (password.isEmpty()) return@runCatching null

        val salt = ByteArray(SALT_LEN).also { SecureRandom().nextBytes(it) }
        val key = deriveKey(password, salt, ITERATIONS)

        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        // 不给 IV → 由系统生成一个随机 IV（实测 12 字节）。自己造 IV 再塞进去也没问题，
        // 但**千万别复用**：GCM 下同一个 (key, IV) 用两次，密钥就废了。
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val ct = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        val iv = cipher.iv
        require(iv.size == 12) { "IV 长度应为 12，实际 ${iv.size}" }

        JSONObject()
            .put("format", "commissionbook-backup")
            .put("v", 1)
            .put("enc", "AES-256-GCM")
            .put("kdf", "PBKDF2-SHA256")
            .put("iter", ITERATIONS)
            .put("salt", b64(salt))
            .put("nonce", b64(iv))
            .put("data", b64(ct))   // ct 末尾自带 tag
            .toString(2)
    }.getOrNull()

    /**
     * 解密：信封 JSON 文本 → 明文 JSON 文本。
     * **密码不对 / 文件坏了都返回 null**（不区分 —— 别给猜密码的人递线索）。
     */
    fun open(envelope: String, password: String): String? = runCatching {
        val o = JSONObject(envelope)
        val iter = o.optInt("iter", 0)
        val salt = unb64(o.getString("salt"))
        val iv = unb64(o.getString("nonce"))
        val blob = unb64(o.getString("data"))
        // ⚠️ 2026-12-09 加：这几个数都来自**别人递过来的文件**（可能是损坏的、也可能是故意做的），
        //    不能照单全收。以前只检查 `iter > 0` —— 一份写着 `iter = 2000000000` 的备份
        //    会让 PBKDF2 在手机上算好几分钟，界面看着就是「卡死」，用户只会一直点、一直重试。
        //    上限给 100 万次：正常备份是 20 万，留足余量，又不会被拿来当棍子敲。
        if (iter <= 0 || iter > MAX_ITER) return@runCatching null
        if (salt.isEmpty() || salt.size > MAX_SALT) return@runCatching null
        if (iv.size != 12 || blob.size <= 16) return@runCatching null

        val key = deriveKey(password, salt, iter)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, iv))
        String(cipher.doFinal(blob), Charsets.UTF_8)
    }.getOrNull()

    /** PBKDF2-HmacSHA256 → AES-256 密钥 */
    private fun deriveKey(password: String, salt: ByteArray, iterations: Int): SecretKeySpec {
        val spec = PBEKeySpec(password.toCharArray(), salt, iterations, KEY_BITS)
        val encoded = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
            .generateSecret(spec).encoded
        return SecretKeySpec(encoded, "AES")
    }

    private fun b64(bytes: ByteArray): String = Base64.encodeToString(bytes, Base64.NO_WRAP)
    private fun unb64(s: String): ByteArray = Base64.decode(s, Base64.NO_WRAP)

    // ---------- 给「二维码传输」复用的原语（2026-12-09 加）----------
    //
    // 逸风 2026-12-09 的要求：二维码传输别自己造一套加密，**直接复用**备份这套
    // AES-256-GCM + PBKDF2-SHA256 20 万次。所以这里把底层抠出来公开，
    // 两处用同一份参数 —— 改 ITERATIONS 就是两边一起变，不会出现「备份 20 万、传输 1 万」这种错配。
    //
    // ⚠️ 这里给的密钥是**可清零的 ByteArray**（不是 SecretKeySpec）：
    //    传输结束/超时要 `fill(0)` 把它抹掉，SecretKeySpec 抹不了。
    //    （JVM 上没法保证真的把内存还回去，但至少不会一直挂在那儿等 GC。）

    /** 二维码传输用的迭代次数（跟备份文件同一套） */
    fun transferIterations(): Int = ITERATIONS

    /** 16 字节随机盐 */
    fun newSalt(len: Int = SALT_LEN): ByteArray =
        ByteArray(len).also { SecureRandom().nextBytes(it) }

    /** 密码 + 盐 → 32 字节密钥。iterations 会被夹到 [1, MAX_ITER]，挡住外部塞进来的怪值。 */
    fun deriveRaw(password: String, salt: ByteArray, iterations: Int = ITERATIONS): ByteArray =
        SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(
            PBEKeySpec(
                password.toCharArray(),
                salt,
                iterations.coerceIn(1, MAX_ITER),
                KEY_BITS,
            )
        ).encoded

    /** AES-256-GCM 加密字节 → `[12 字节 IV][密文 + tag]`，每次都是新 IV。失败 null。 */
    fun sealRaw(plain: ByteArray, key: ByteArray): ByteArray? = runCatching {
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"))
        c.iv + c.doFinal(plain)
    }.getOrNull()

    /** 解密 `[12 字节 IV][密文 + tag]`。密码/数据不对返回 null。 */
    fun openRaw(blob: ByteArray, key: ByteArray): ByteArray? = runCatching {
        if (blob.size <= 12 + 16) return@runCatching null
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(
            Cipher.DECRYPT_MODE,
            SecretKeySpec(key, "AES"),
            GCMParameterSpec(TAG_BITS, blob.copyOfRange(0, 12)),
        )
        c.doFinal(blob, 12, blob.size - 12)
    }.getOrNull()

    /** HMAC-SHA256(key, msg) —— 二维码里的 verifier 就是拿它算的 */
    fun hmac(key: ByteArray, msg: String): ByteArray = runCatching {
        val mac = javax.crypto.Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        mac.doFinal(msg.toByteArray(Charsets.UTF_8))
    }.getOrDefault(ByteArray(0))

    /** base64url、不带 `=` 填充：二维码里的盐和 verifier 用它（JSON + 二维码都安全，不会被转义坑到） */
    fun b64url(bytes: ByteArray): String =
        Base64.encodeToString(bytes, Base64.NO_WRAP or Base64.URL_SAFE or Base64.NO_PADDING)

    fun unb64url(s: String): ByteArray =
        Base64.decode(s, Base64.NO_WRAP or Base64.URL_SAFE or Base64.NO_PADDING)
}
