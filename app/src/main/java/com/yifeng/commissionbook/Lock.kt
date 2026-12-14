package com.yifeng.commissionbook

import android.content.Context
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity

/**
 * 指纹锁。
 *
 * 跟 iOS 版的面容锁对比：
 * - iOS：`canEvaluatePolicy` → `evaluatePolicy` → 回主线程
 * - 安卓：**系统自己弹窗**，我们只提供回调 —— 三行就够
 *
 * 系统弹的那个窗长什么样，由**手机厂商决定**：有指纹弹指纹、
 * 有面容弹面容、都没有会退成图案/密码。**通用版的意义就在这** ——
 * 我们不做界面，交给系统，所以谁装都能用。
 */
object BioLock {

    /**
     * 允许的验证方式 —— **所有 API 级别都是「生物识别 + 设备密码」这一组**。
     *
     * ❗ 2026-11-28（3.9.40）修一个**必然崩**的 bug，起因就是这里按版本分支：
     *    老代码在**安卓 11（API 30）以下**只给 `BIOMETRIC_WEAK`，本意是
     *    「API 30 才支持这个组合」。**这是错的**，而且崩得很硬：
     *
     *    `androidx.biometric`（1.1.0）`PromptInfo.Builder.build()` 里是这样判的：
     *      · `mAllowedAuthenticators != 0`（我们传了 BIOMETRIC_WEAK，非 0）→
     *        **只认这个位域**，`setDeviceCredentialAllowed()` 那个老 API **被完全忽略**；
     *      · 于是 `isDeviceCredentialAllowed == false`；
     *      · 接着 `if (负按钮文案为空 && !isDeviceCredentialAllowed) throw
     *        IllegalArgumentException("Negative text must be set and non-empty.")`
     *        —— 我们**从来没设过** `setNegativeButtonText()` ⇒ **必抛**。
     *
     *    ⇒ 结果是：**API < 30 的机器，一点「解锁」就 `IllegalArgumentException` 闪退**；
     *      而 API ≥ 30（开发机、我跟逸风的手机都是安卓 14/15）走的是另一条分支，**永远复现不出来**。
     *      **报障机型：华为 / 鸿蒙 3**，用户一开「保护」就闪退 —— 鸿蒙 3 有相当一批机器
     *      SDK_INT 报的是 29（安卓 10 底），正好撞在这条线上。跟 3.7.3 那次
     *      `SortedSet.reversed()`（Java 21 API 泄漏）是同一类死法：**编译期看得见、老系统没有**。
     *
     * ✅ 正确写法：`BIOMETRIC_WEAK or DEVICE_CREDENTIAL` 这组
     *    `AuthenticatorUtils.isSupportedCombination()` **对所有 API 都返回 true**（源码第 107 行
     *    是无条件 `return true`，不判版本），androidx 自己会按版本降级：
     *      · API ≥ 30 → 原生 `setAllowedAuthenticators()`
     *      · API 29   → 用老的 `setDeviceCredentialAllowed(true)` 模拟
     *      · API < 29 → 自己接管那个负按钮（`isManagingDeviceCredentialButton()`，
     *                   文案换成「使用密码」，点了走 Keyguard 确认身份）
     *    ⇒ **不分支反而全版本都对**，而且没指纹的人照样能用锁屏密码进来。
     */
    private fun allowed(): Int =
        BiometricManager.Authenticators.BIOMETRIC_WEAK or
            BiometricManager.Authenticators.DEVICE_CREDENTIAL

    /** 这台手机能不能用（能不能弹得出来） */
    fun available(context: Context): Boolean {
        val manager = BiometricManager.from(context)
        return try {
            manager.canAuthenticate(allowed()) == BiometricManager.BIOMETRIC_SUCCESS
        } catch (e: Exception) {
            // 老机器上个别 ROM 会抽风，当成「用不了」处理，别让 App 挂掉
            false
        }
    }

    /**
     * 验一次；成功了叫 onOk，没成功/取消叫 onNo。
     *
     * [reason] 是弹窗上那句说明。不传 = 用默认的「解锁账本」（进 App / 切回前台那两次）。
     * 2026-10-08 加：设置页「关保护之前先验身」也要走这个函数，但那时候说「解锁账本」
     * 就不对了 —— 得说清楚是**为了关掉某个开关**才验的（iOS 那边也是这么做的：
     * `verifyIdentity(reason: "验证后才能关闭「用 Face ID 保护」")`）。
     */
    fun authenticate(
        activity: FragmentActivity,
        reason: String? = null,
        onOk: () -> Unit,
        onNo: (String) -> Unit,
    ) {
        val executor = ContextCompat.getMainExecutor(activity)
        val prompt = BiometricPrompt(
            activity, executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    onOk()
                }

                override fun onAuthenticationError(code: Int, msg: CharSequence) {
                    onNo(msg.toString())
                }

                override fun onAuthenticationFailed() {
                    // 单次没认出来（比如手指没放正）—— 系统会自己让你再试，
                    // 这里**什么都不做**才对；一报错就把弹窗关了才是 bug
                }
            })

        val builder = BiometricPrompt.PromptInfo.Builder()
            .setTitle(reason ?: AppCtx.s(R.string.ledger_unlock_ledger))
            .setSubtitle(
                if (reason == null) AppCtx.s(R.string.ledger_unlock_biometric)
                else AppCtx.s(R.string.ledger_unlock_biometric_short)
            )
            .setAllowedAuthenticators(allowed())

        // ⚠️ 2026-11-28（3.9.40）：这里原来还有一段
        //    `if (SDK_INT < R) builder.setDeviceCredentialAllowed(true)` —— **删了**。
        //    因为上面 `setAllowedAuthenticators()` 一调（非 0），
        //    `PromptInfo.build()` 就**只认位域里的 DEVICE_CREDENTIAL**，这个老 API 完全被忽略，
        //    留着只会让人以为「密码兜底是靠它生效的」（而且它自己就是 <30 那次崩的烟雾弹）。
        //    「药」现在只有一味：`allowed()` 里那个组合。

        // 3.9.40：兜住一切异常。
        //  biometric 在魔改 ROM（鸿蒙 / MIUI / 各家）上抛什么都有可能，
        //  而这条路径**在启动链上**：一崩 → 下次启动又锁着 → 又崩 → 人彻底进不去 App，
        //  连「崩溃记录」都发不出来。所以宁可少验一次，也不能把人锁在门外
        //  （跟 `available()` 那个 catch 同口径）。
        try {
            prompt.authenticate(builder.build())
        } catch (e: Exception) {
            onOk()
        }
    }
}

/** 设置项的存盘（开关这类小东西，用系统自带的偏好存就够了） */
class Prefs(context: Context) {
    private val sp = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    var lockEnabled: Boolean
        get() = sp.getBoolean("lockEnabled", false)
        set(v) = sp.edit().putBoolean("lockEnabled", v).apply()

    /**
     * 切到后台时模糊（2026-10-08 加，逸风报「背景模糊不能单独关闭」）。
     *
     * 安卓这边的「模糊」就是 [applyPrivacyShield] 那条 `FLAG_SECURE` ——
     * 系统给 App 拍后台快照时会拍成空白（有的 ROM 是糊的），顺手也挡截图。
     *
     * ⚠️ 以前它是**绑死在保护开关上**的：开了保护就必糊，关不了。
     *    现在拆成独立一个键，默认 **true** —— 老用户升级上来没这个键，
     *    读出来还是 true，行为跟升级前一模一样。
     *    （「一个概念只留一个存储位」：模糊只有这一个来源，别再冒出第二个。）
     */
    var blurInBackground: Boolean
        get() = sp.getBoolean("blurInBackground", true)
        set(v) = sp.edit().putBoolean("blurInBackground", v).apply()

    var autoBackup: Boolean
        get() = sp.getBoolean("autoBackup", false)
        set(v) = sp.edit().putBoolean("autoBackup", v).apply()

    /**
     * 不显示功能描述（2026-11-05 加，逸风要的总开关）
     *
     * 他原话：「给功能描述加一个总开关，显示为不显示功能描述，默认开启」，
     * 补一句「我指的是每项功能下方的小字描述」。
     *
     * ⚠️ 语义是**反的**：默认 `true` = 默认把每项功能下面那行灰色小字收起来，
     *    界面只留功能名 / 开关 / 数值；关掉它才把说明放出来。
     * ⚠️ 跟 iOS 同一个键名（hideSettingDescriptions），两端口径一致。
     */
    var hideDescriptions: Boolean
        get() = sp.getBoolean("hideSettingDescriptions", true)
        set(v) = sp.edit().putBoolean("hideSettingDescriptions", v).apply()

    /**
     * 已交付自动归档（2026-12-08 加，逸风提的）。
     *
     * 默认 **true**：一个单子推到「已交付」就自动收进归档，账本页少一条；
     * 关掉就还是老样子 —— 什么时候归档他自己说了算。
     * ⚠️ 跟 iOS 同一个键名（autoArchiveDelivered），两端口径一致。
     */
    var autoArchiveDelivered: Boolean
        get() = sp.getBoolean("autoArchiveDelivered", true)
        set(v) = sp.edit().putBoolean("autoArchiveDelivered", v).apply()

    var reminderEnabled: Boolean
        get() = sp.getBoolean("reminderEnabled", false)   // 2026-10-05（3.5.33）：改成**默认关** ——
        // 逸风的要求：想用提醒的人自己去打开，打开时会先看到「去开自启动 / 后台运行」的说明。
        // 老用户不受影响（存过这个键就还是他原来那个值）。
        set(v) = sp.edit().putBoolean("reminderEnabled", v).apply()

    /**
     * 提醒时间（几点几分）—— 2026-10-05（3.5.36）逸风要求：
     * 「显示通知的时间让用户自己决定比较好点，加一个时间选择器」。
     *
     * 之前是写死的 19:00（[Reminders] 里的常量）。现在存这儿，默认仍是 19:00，
     * 老用户没存过这两个键 → 取的还是 19:00，行为一点不变。
     */
    var reminderHour: Int
        get() = sp.getInt("reminderHour", 19)
        set(v) = sp.edit().putInt("reminderHour", v).apply()

    var reminderMinute: Int
        get() = sp.getInt("reminderMinute", 0)
        set(v) = sp.edit().putInt("reminderMinute", v).apply()

    // —— 参考图水印（2026-10-07 加）——
    //
    // ⚠️ **一个概念只留一个存储位**：开关 / 内容 / 颜色 / 不透明度 各占一个键，
    //    别再冒出第二个「要不要加水印」的东西 —— 触感那次就栽过
    //    （老开关 + 新档位两个来源互相打架，「关」了还震）。设置页读写的永远只有这几个键。

    /** 水印开关 */
    var wmEnabled: Boolean
        get() = sp.getBoolean("wmEnabled", false)
        set(v) = sp.edit().putBoolean("wmEnabled", v).apply()

    /**
     * 水印内容。
     * ⚠️ 默认**空字符串**（2026-10-07 逸风要求：「默认提示文字为请输入内容」）——
     *    界面上那个「请输入内容」是输入框的**提示语**，不是预填值。内容空着 = 不加印。
     */
    var wmText: String
        get() = sp.getString("wmText", "") ?: ""
        set(v) = sp.edit().putString("wmText", v).apply()

    /** 水印颜色（ARGB）。默认白 */
    var wmColor: Int
        get() = sp.getInt("wmColor", Watermark.DEFAULT_COLOR)
        set(v) = sp.edit().putInt("wmColor", v).apply()

    /** 水印不透明度（百分数，[Watermark.MIN_PERCENT]–[Watermark.MAX_PERCENT]） */
    var wmPercent: Int
        get() = sp.getInt("wmPercent", Watermark.DEFAULT_PERCENT)
        set(v) = sp.edit()
            .putInt("wmPercent", v.coerceIn(Watermark.MIN_PERCENT, Watermark.MAX_PERCENT))
            .apply()

    /**
     * 隐私政策同意 —— 存的是**同意时那一版政策**的版本号（见 [POLICY_VERSION]）。
     *
     * 空字符串 = 还没同意过 → 启动时先弹同意页，读完划到底才进得来。
     * 以后政策改了就把 [POLICY_VERSION] 改掉，这里存的旧值对不上，会再弹一次。
     */
    var privacyAgreedVersion: String
        get() = sp.getString("privacyAgreedVersion", "") ?: ""
        set(v) = sp.edit().putString("privacyAgreedVersion", v).apply()

    // —— 常用语模板（2026-10-09 加，#7）——
    //
    // 把常写的要求 / 备注存成短语，写新单时一键插进备注框。
    // 存成一整串 JSON 数组（`["要透明背景","先给草稿再上色"]`）：条数少、
    // 一次全读全写最省事，也不用为它单开一个文件。
    //
    // ⚠️ 读坏了（文件被改花、手工编辑过）**不能崩** —— 一律当空表返回，
    //    宁可短语没了，也不能让 App 打不开。
    /** 常用语（按用户排的顺序） */
    var phrases: List<String>
        get() = runCatching {
            val t = sp.getString("phrases", "") ?: ""
            if (t.isBlank()) {
                emptyList()
            } else {
                val arr = org.json.JSONArray(t)
                (0 until arr.length()).mapNotNull { i ->
                    arr.optString(i).trim().takeIf { it.isNotEmpty() }
                }
            }
        }.getOrElse { emptyList() }
        set(v) = sp.edit().putString("phrases", org.json.JSONArray(v).toString()).apply()

    /**
     * 使用模式：买家 / 画师（见 [AppMode]）。
     * 存的是 key（"buyer" / "artist"），不是显示名 —— 以后改叫法不会把存值读坏。
     */
    var appMode: String
        get() = sp.getString("appMode", AppMode.BUYER.key) ?: AppMode.BUYER.key
        set(v) = sp.edit().putString("appMode", v).apply()

    /**
     * 深浅色：跟随系统 / 浅色 / 暗色（2026-10-03 加，见 [AppAppearance]）。
     * 同样存 key（"system" / "light" / "dark"），不是显示名 —— 以后改叫法不会把存值读坏。
     *
     * 老用户升级上来没这个键 → 读出默认值 SYSTEM，行为跟升级前一模一样（跟随系统）。
     */
    var appearance: String
        get() = sp.getString("appearance", AppAppearance.SYSTEM.key) ?: AppAppearance.SYSTEM.key
        set(v) = sp.edit().putString("appearance", v).apply()

    /**
     * 主题颜色（2026-12-14 加，见 [ThemePalette]）。
     *
     * 存的 key 跟 iOS 版**同名**（`themeColor`）：`"ice"` / `"mint"` / `"sakura"` / `"violet"`。
     * 老用户升级上来没这个键 → 读出默认 ICE（冰蓝），跟升级前一模一样。
     */
    var themeColor: String
        get() = sp.getString("themeColor", ThemePalette.ICE.key) ?: ThemePalette.ICE.key
        set(v) = sp.edit().putString("themeColor", v).apply()

    /**
     * 自定义主题色（2026-12-14 第二轮加），存 "#RRGGBB"。
     * ⚠️ 跟 iOS 版**同一个键名**（`themeCustomColor`）。
     * 没设过 → 空串，解析时落回 #2E74CA（冰蓝那支）。
     */
    var themeCustomColor: String
        get() = sp.getString("themeCustomColor", "") ?: ""
        set(v) = sp.edit().putString("themeCustomColor", v).apply()

    /**
     * 触感档位：轻 / 中 / 重（2026-10-07 加，见 [HapticLevel]）。
     *
     * 老用户升级上来没这个键 → 读出默认值 MEDIUM，跟以前那一下「轻点」手感最接近。
     * 注意：旧的 `lightTick` 受系统触感开关摆布，所以对某些人来说这一版
     * 体感是「从没有变成有」—— 不是他记错了。
     */
    var hapticLevel: String
        get() = sp.getString("hapticLevel", HapticLevel.MEDIUM.key) ?: HapticLevel.MEDIUM.key
        set(v) = sp.edit().putString("hapticLevel", v).apply()

    /**
     * 启动时自动检查更新（2026-10-03 加，**只有安卓版有**这个功能）。
     *
     * 默认**开** —— 这个 App 是发给朋友用的，没法上应用商店，
     * 不主动提醒的话他们永远停在旧版本。不想要就在设置里关掉，
     * 关掉之后 App 一次网络请求都不发（隐私政策里就是这么写的，得对得上）。
     */
    var updateAutoCheck: Boolean
        get() = sp.getBoolean("updateAutoCheck", true)
        set(v) = sp.edit().putBoolean("updateAutoCheck", v).apply()

    /**
     * 上次检查更新的时刻（毫秒）。
     *
     * 用来限流 —— 别每次冷启动都去敲一次网络（见 MainActivity 里那 12 小时）。
     * ⚠️ 检查**失败**也要记：不记的话网络不通时每次开 App 都要白等一轮超时。
     */
    var lastUpdateCheckAt: Long
        get() = sp.getLong("lastUpdateCheckAt", 0L)
        set(v) = sp.edit().putLong("lastUpdateCheckAt", v).apply()

    /**
     * 「跳过这个版本」记下的 versionCode。0 = 没跳过任何版本。
     *
     * 生效范围就是这个号：出了更新的版本，号比它大，自然又会提示。
     */
    var skippedUpdateCode: Int
        get() = sp.getInt("skippedUpdateCode", 0)
        set(v) = sp.edit().putInt("skippedUpdateCode", v).apply()

    /**
     * 「有一条**强制更新**还没装完」—— 存的是那条清单的 JSON（2026-12-09 加）。
     *
     * 为什么要有它：强制更新不许跳过，但安卓不许静默安装 —— 用户在系统安装界面点「取消」
     * 是拦不住的。拦不住就退一步：**下次打开 App 接着说**。可冷启动那次检查有 12 小时限流，
     * 靠它会空一大段时间；每次都重查又要发请求，跟「关掉自动检查就一次请求都不发」打架。
     * 所以把清单存下来，下次启动**直接拿它弹窗，一个字节都不上网**。
     *
     * 空串 = 没有待办的强制更新。装到该版本或更高之后由 [doCheck] 清掉。
     */
    var mandatoryPending: String
        get() = sp.getString("mandatoryPending", "") ?: ""
        set(v) = sp.edit().putString("mandatoryPending", v).apply()

    /**
     * 首启那一问「你是买家还是画师」问过没有（2026-09-30 加）。
     *
     * false = 还没问过 → 启动时（政策同意完、权限要完）弹一次。
     * 选完 / 点「稍后再说」都置 true —— 只问一次，以后在设置里改。
     */
    var modeChosen: Boolean
        get() = sp.getBoolean("modeChosen", false)
        set(v) = sp.edit().putBoolean("modeChosen", v).apply()

    /**
     * 首启「用法都在设置里」那一层引导弹窗，弹过没有（2026-10-01 加）。
     *
     * false = 还没弹过 → 政策同意完 + 模式问完，补弹一次。
     * ⚠️ 这个键是**新加的**，所以老用户升级上来也会被补弹一次
     *    （[modeChosen] 早就是 true 了，但没人给他们讲过帮助页在哪儿）。
     */
    var guideShown: Boolean
        get() = sp.getBoolean("guideShown", false)
        set(v) = sp.edit().putBoolean("guideShown", v).apply()

    /**
     * 帮助页看过没有（2026-10-01 加）。
     *
     * false = 底栏「设置」那一格挂一枚小角标「新」（见 BottomBar）；
     * 进过一次帮助页就置 true，角标消失 —— 提示过就不再烦人。
     */
    var helpSeen: Boolean
        get() = sp.getBoolean("helpSeen", false)
        set(v) = sp.edit().putBoolean("helpSeen", v).apply()

    /**
     * 语言（2026-10-03 加，多语言）。
     *
     * 空串 = 跟随系统；否则存 tag（"zh-CN" / "zh-HK" / "zh-TW" / "en-GB" / "en-US"）。
     *
     * ⚠️ **为什么自己存一份，不用 `AppCompatDelegate.setApplicationLocales`**：
     *    那套东西的存储是挂在「AppCompatActivity 的语言委托」上的，而本工程的
     *    MainActivity 继承的是 `FragmentActivity`（AppCompatActivity 的父类，
     *    **没有那套委托**）。真机实测：调了 setApplicationLocales、也 recreate 了，
     *    界面纹丝不动 —— 因为 `getApplicationLocales()` 拿回来还是空的。
     *    所以老老实实存自己的 SharedPreferences，读取时机完全可控。
     */
    var appLanguage: String
        get() = sp.getString("appLanguage", "") ?: ""
        set(v) = sp.edit().putString("appLanguage", v).apply()

    /**
     * 「通知权限问过了没有」——2026-10-05 加。
     *
     * 只用来做一件事：**自动问一次，问过就不再自动问**（用户拒了也别反复弹，
     * 之后就归他自己在设置里拨开关）。
     */
    var notifAsked: Boolean
        get() = sp.getBoolean("notifAsked", false)
        set(v) = sp.edit().putBoolean("notifAsked", v).apply()

    companion object {
        /**
         * 在 `Activity.attachBaseContext` 里读语言用。
         *
         * 那个时机太早，来不及 `new Prefs(...)` 走一遍包装，所以直接开偏好文件读 ——
         * 名字和上面那个 `sp` **必须一模一样**（"settings"）。
         */
        fun languageOf(context: Context): String =
            context.getSharedPreferences("settings", Context.MODE_PRIVATE)
                .getString("appLanguage", "") ?: ""
    }

    /**
     * 画师自己定的加价项清单（2026-10-01 加）。
     *
     * 存成一段 JSON 字符串（见 [encodeQuoteExtras] / [loadQuoteExtras]）。
     * 空串 = 没改过 → 用默认那三项。
     *
     * ⚠️ 跟「模式 / 震动 / 备份开关」一样是**本机设置**，不进备份文件 ——
     *    这样备份格式一个字节没动，跟 iOS 版照样互通。
     */
    var quoteExtras: String
        get() = sp.getString("quoteExtras", "") ?: ""
        set(v) = sp.edit().putString("quoteExtras", v).apply()
}

/** 开着保护时，切后台就糊 —— 安卓这边用系统开关一步搞定，还顺手挡截图 */
fun FragmentActivity.applyPrivacyShield(on: Boolean) {
    if (on) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    } else {
        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
}

/**
 * 两道防线合起来算一次（2026-10-08 加）。
 *
 * 「保护」管的是**进来要验身**，「切到后台时模糊」管的是**后台卡片别露馅** ——
 * 以前这两个是一根绳，只能一起开一起关；现在分开存，所以每次改完都得
 * 用这个函数把 `FLAG_SECURE` 重算一遍。
 *
 * 注意：保护关着的时候，模糊也就没意义了（设置页那一行会跟着藏起来），
 * 但这里仍按两个键相与来算 —— 万一有人先关保护再关模糊，
 * 顺序换一下结果也不会变。
 */
fun FragmentActivity.syncPrivacyShield(prefs: Prefs) {
    applyPrivacyShield(prefs.lockEnabled && prefs.blurInBackground)
}
