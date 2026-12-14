package com.yifeng.commissionbook

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// MARK: - 颜色
//
// 主题还是「冰蓝」那一套（跟 iOS 版同源），但 2026-09-29 逸风说要「iOS 那种感觉、更现代」，
// 所以底色从死白改成带一点点蓝的浅灰（像 iOS 的分组背景），
// 卡片纯白浮在上面 + 很淡的投影 —— 靠「白卡浮在淡底上」拉开层次，而不是靠边框。

val IceBlue = Color(0xFF2E74CA)
val IceBlueLight = Color(0xFF8AB6F0)

// MARK: - 主题颜色（2026-12-14 加）
//
// 逸风：「要不要给 iOS 版的软件加一个换主题颜色的功能」→ 拍板**双端一起做、
// 4 套固定色**。iOS 那边同一批色在 `Theme.swift`，键名两边一样（`themeColor`）。
//
// ⚠️ 为什么是固定 4 套、不让用户随便取色：主色不只染按钮，还染「白底上的字」。
//    自选一个浅黄 → 白字看不见。固定几套 = 每套的对比度都是挑过的。
//
// ⚠️ 「跟随图标」这一档**安卓没有**：安卓系统不让 App 换图标（iOS 那个
//    `setAlternateIconName` 是苹果给的 API）。所以这边只有 4 颗色点，没有那个开关。
//
// ⚠️ 冰蓝这一套的值 = 改动前写死的那些，一个字节没动 —— 老用户升级上来观感不变。
enum class ThemePalette(val key: String, val labelRes: Int) {
    ICE("ice", R.string.theme_ice),
    MINT("mint", R.string.theme_mint),
    SAKURA("sakura", R.string.theme_sakura),
    VIOLET("violet", R.string.theme_violet),
    CUSTOM("custom", R.string.theme_custom);   // 自定义（2026-12-14 第二轮加）

    // ⚠️ 显示名必须是计算属性 —— 枚举构造参数里不能调 AppCtx.s()（那时 AppCtx 还没好）
    val label: String get() = AppCtx.s(labelRes)

    /** 浅色主色 */
    val accent: Color get() = when (this) {
        ICE, CUSTOM -> Color(0xFF2E74CA)
        MINT -> Color(0xFF14806A)
        SAKURA -> Color(0xFFC4487E)
        VIOLET -> Color(0xFF5B3FCB)
    }

    /** 深色主色（深底上要提亮，不然看不清） */
    val accentDark: Color get() = when (this) {
        ICE, CUSTOM -> Color(0xFF8AB6F0)
        MINT -> Color(0xFF6FD8BC)
        SAKURA -> Color(0xFFF09BBE)
        VIOLET -> Color(0xFFB3A2F5)
    }

    val containerLight: Color get() = when (this) {
        ICE, CUSTOM -> Color(0xFFDCEAFB)
        MINT -> Color(0xFFD7F2EA)
        SAKURA -> Color(0xFFFBE0EA)
        VIOLET -> Color(0xFFE6E0FB)
    }

    val onContainerLight: Color get() = when (this) {
        ICE, CUSTOM -> Color(0xFF0E3255)
        MINT -> Color(0xFF06342A)
        SAKURA -> Color(0xFF4A0D24)
        VIOLET -> Color(0xFF22124F)
    }

    val containerDark: Color get() = when (this) {
        ICE, CUSTOM -> Color(0xFF1D3A5C)
        MINT -> Color(0xFF143F36)
        SAKURA -> Color(0xFF4F1B30)
        VIOLET -> Color(0xFF2E2158)
    }

    val onContainerDark: Color get() = when (this) {
        ICE, CUSTOM -> Color(0xFFCFE2FA)
        MINT -> Color(0xFFC9F0E4)
        SAKURA -> Color(0xFFFBD0E0)
        VIOLET -> Color(0xFFE0D8FB)
    }

    /** 分享卡 / 年度报告卡那条竖渐变（上浅 → 中 → 下深） */
    val cardGradient: List<Color> get() = when (this) {
        ICE, CUSTOM -> listOf(Color(0xFF8AB6F0), Color(0xFF2E74CA), Color(0xFF14406F))
        MINT -> listOf(Color(0xFF9EE0CD), Color(0xFF14806A), Color(0xFF0A3D32))
        SAKURA -> listOf(Color(0xFFF9C6DA), Color(0xFFC4487E), Color(0xFF6B1F3D))
        VIOLET -> listOf(Color(0xFFC9BCFF), Color(0xFF5B3FCB), Color(0xFF2B1C63))
    }

    /** 统计页 / 账本页顶上那张英雄卡（深色下另给一套，不铺亮色） */
    val heroGradient: List<Color> get() = when (this) {
        ICE, CUSTOM -> listOf(Color(0xFF2968BB), Color(0xFF4E93DE), Color(0xFF6FB4F2))
        MINT -> listOf(Color(0xFF11785F), Color(0xFF1FA184), Color(0xFF4FC7AC))
        SAKURA -> listOf(Color(0xFFB03A6C), Color(0xFFD65C93), Color(0xFFF292B8))
        VIOLET -> listOf(Color(0xFF4B33AE), Color(0xFF6E52D6), Color(0xFF9F8AF0))
    }

    val heroGradientDark: List<Color> get() = when (this) {
        ICE, CUSTOM -> listOf(Color(0xFF1E3C61), Color(0xFF14243B))
        MINT -> listOf(Color(0xFF12463A), Color(0xFF0C2B24))
        SAKURA -> listOf(Color(0xFF4C1B30), Color(0xFF2E1020))
        VIOLET -> listOf(Color(0xFF2C2159), Color(0xFF1A1436))
    }

    companion object {
        /** 从存下来的 key 还原；读不出来（老用户没这个键）落回冰蓝 */
        fun from(key: String?): ThemePalette =
            entries.firstOrNull { it.key == key } ?: ICE
    }
}

// MARK: - 自定义色 + 解析好的颜色（2026-12-14 第二轮加）
//
// ⚠️⚠️ **iOS 那边 `Theme.swift` 的 `ThemeMath` 是同一套常数，改一边必须改另一边** ——
//        不然同一个自定义色，两端导出的分享卡颜色不一样。
//
// 用户自己挑的颜色**不能直接用**：主色还染着白底上的字（胶囊字 / 链接 / 统计页数字），
// 挑个浅黄 → 白底上的浅黄字看不见；挑个纯黑 → 深色模式下糊成一团。
// 所以色相、饱和度听用户的，**亮度由我们定**（夹进一个能看清的区间）。

// ── 目标感知亮度（两端共用）──
//
// ⚠️⚠️ **2026-12-14 第一版护栏是错的**：第一版夹的是「HSL 亮度 L」，
//      可纯黄 #FFFF00 的 HSL 亮度只有 0.50（HSL 的 L 对任何饱和色都在 0.5 上下）
//      → 没被夹住 → 白底上对比度只有 1.07:1，等于看不见。
//      HSL 的 L 不是「看起来有多亮」。真正该夹的是**感知亮度**
//      （WCAG 相对亮度：红 0.2126 / 绿 0.7152 / 蓝 0.0722，且要先线性化）。
//      ⇒ 现在是：**二分求解 HSL 的 L，让感知亮度落到目标值**。
//
// 下面这些数值是照现有的四套固定色**量出来**的（不是拍的）：
//   安卓冰蓝 #2E74CA → 0.17 · iOS #007AFF → 0.21
//   分享卡渐变 #8AB6F0→0.45 · #2E74CA→0.17 · #14406F→0.05
//   英雄卡 #2968BB→0.14 · #4E93DE→0.28 · #6FB4F2→0.42
//   英雄卡（深色）#1E3C61→0.044 · #14243B→0.017

/** 主色的感知亮度区间 —— 白底上看得清（对比度 3.6–4.7:1），深底上也不糊 */
private const val ACCENT_Y_MIN = 0.13
private const val ACCENT_Y_MAX = 0.22

/** 解析好的一套颜色：4 套固定色和「自定义」最后都变成这个 */
data class ThemeColors(
    val accent: Color,
    val accentDark: Color,
    val containerLight: Color,
    val onContainerLight: Color,
    val containerDark: Color,
    val onContainerDark: Color,
    val cardGradient: List<Color>,
    val heroGradient: List<Color>,
    val heroGradientDark: List<Color>,
)

/** 把「色板 + 自定义色」解析成一套能直接用的颜色 */
fun themeColorsOf(p: ThemePalette, customHex: String): ThemeColors =
    if (p == ThemePalette.CUSTOM) customColors(customHex)
    else ThemeColors(
        accent = p.accent,
        accentDark = p.accentDark,
        containerLight = p.containerLight,
        onContainerLight = p.onContainerLight,
        containerDark = p.containerDark,
        onContainerDark = p.onContainerDark,
        cardGradient = p.cardGradient,
        heroGradient = p.heroGradient,
        heroGradientDark = p.heroGradientDark,
        )

/** 自定义色 → 整套颜色（色相 / 饱和度用用户的，亮度按护栏算） */
fun customColors(hex: String): ThemeColors {
    val argb = parseHex(hex) ?: 0xFF2E74CA.toInt()
    val hsl = toHsl(argb)
    val h = hsl[0]
    val s = hsl[1]
    // 主色：把感知亮度夹进「白底 / 深底都能看」的区间
    val y0 = relLuminance(h, s, hsl[2])
    val accentY = y0.coerceIn(ACCENT_Y_MIN, ACCENT_Y_MAX)
    return ThemeColors(
        accent = shadeTo(h, s, accentY),
        accentDark = shadeTo(h, s, 0.42),
        containerLight = shadeTo(h, s, 0.81),
        onContainerLight = shadeTo(h, s, 0.030),
        containerDark = shadeTo(h, s, 0.041),
        onContainerDark = shadeTo(h, s, 0.746),
        cardGradient = listOf(shadeTo(h, s, 0.45), shadeTo(h, s, 0.17), shadeTo(h, s, 0.05)),
        heroGradient = listOf(shadeTo(h, s, 0.14), shadeTo(h, s, 0.28), shadeTo(h, s, 0.42)),
        heroGradientDark = listOf(shadeTo(h, s, 0.044), shadeTo(h, s, 0.017)),
    )
}

/**
 * 二分 HSL 的 L，让这个颜色的感知亮度等于 targetY。
 * 固定色相 / 饱和度时，L 越大所有通道都越大 → 感知亮度单调递增，可以二分。
 * ⚠️ 跟 iOS `ThemeMath.shade(_:targetY:)` 同一个算法（24 次二分、同一套权重）。
 */
fun shadeTo(h: Float, s: Float, targetY: Double): Color {
    var lo = 0f
    var hi = 1f
    repeat(24) {
        val mid = (lo + hi) / 2f
        if (relLuminance(h, s, mid) < targetY) lo = mid else hi = mid
    }
    return fromHsl(h, s, (lo + hi) / 2f)
}

/** WCAG 相对亮度（0 = 黑，1 = 白）。先 sRGB 线性化，再按 0.2126 / 0.7152 / 0.0722 加权 */
fun relLuminance(h: Float, s: Float, l: Float): Double {
    val c = hslToRgb(h, s, l)
    fun lin(v: Double): Double =
        if (v <= 0.03928) v / 12.92 else Math.pow((v + 0.055) / 1.055, 2.4)
    return 0.2126 * lin(c[0].toDouble()) + 0.7152 * lin(c[1].toDouble()) + 0.0722 * lin(c[2].toDouble())
}

/** "#RRGGBB" / "RRGGBB" → ARGB Int；读不出来给 null */
fun parseHex(hex: String?): Int? {
    val s = (hex ?: "").trim().removePrefix("#")
    if (s.length != 6) return null
    val v = s.toIntOrNull(16) ?: return null
    return (0xFF000000L or v.toLong()).toInt()
}

/**
 * ARGB → [色相 0–360, 饱和度 0–1, 亮度 0–1]。
 * ⚠️ 跟 iOS `ThemeMath.hsl` 同一套公式（HSL，不是 HSV —— 安卓那个取色器用的是 HSV）。
 */
fun toHsl(argb: Int): FloatArray {
    val r = ((argb shr 16) and 0xFF) / 255f
    val g = ((argb shr 8) and 0xFF) / 255f
    val b = (argb and 0xFF) / 255f
    val mx = maxOf(r, g, b)
    val mn = minOf(r, g, b)
    val l = (mx + mn) / 2f
    val d = mx - mn
    if (d == 0f) return floatArrayOf(0f, 0f, l)
    val s = if (l > 0.5f) d / (2f - mx - mn) else d / (mx + mn)
    val h = when (mx) {
        r -> ((g - b) / d + (if (g < b) 6f else 0f))
        g -> ((b - r) / d + 2f)
        else -> ((r - g) / d + 4f)
    } * 60f
    return floatArrayOf(h, s, l)
}

/** [色相, 饱和度, 亮度] → RGB 三个分量，0–1 */
fun hslToRgb(h: Float, s: Float, l: Float): FloatArray {
    val c = (1f - kotlin.math.abs(2f * l - 1f)) * s
    val hp = (h % 360f) / 60f
    val x = c * (1f - kotlin.math.abs(hp % 2f - 1f))
    var r = 0f
    var g = 0f
    var b = 0f
    when {
        hp < 1f -> { r = c; g = x }
        hp < 2f -> { r = x; g = c }
        hp < 3f -> { g = c; b = x }
        hp < 4f -> { g = x; b = c }
        hp < 5f -> { r = x; b = c }
        else -> { r = c; b = x }
    }
    val m = l - c / 2f
    return floatArrayOf(r + m, g + m, b + m)
}

/** [色相, 饱和度, 亮度] → Color（iOS `ThemeMath.color` 同一套公式） */
fun fromHsl(h: Float, s: Float, l: Float): Color {
    val c = hslToRgb(h, s, l)
    return Color(c[0], c[1], c[2])
}

private val Light = lightColorScheme(
    primary = IceBlue,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFDCEAFB),
    onPrimaryContainer = Color(0xFF0E3255),
    secondary = Color(0xFF5B6B7C),
    secondaryContainer = Color(0xFFDCEAFB),
    onSecondaryContainer = Color(0xFF10375F),
    tertiary = Color(0xFF3FBFA8),
    background = Color(0xFFF1F5FA),
    onBackground = Color(0xFF0F151C),
    surface = Color.White,
    onSurface = Color(0xFF0F151C),
    surfaceVariant = Color(0xFFDDE5EF),
    onSurfaceVariant = Color(0xFF5C6875),
    outline = Color(0xFFC3CFDC),
    outlineVariant = Color(0xFFE3EAF2),
    error = Color(0xFFE0464B),
    onError = Color.White,
)

private val Dark = darkColorScheme(
    primary = IceBlueLight,
    onPrimary = Color(0xFF06213F),
    primaryContainer = Color(0xFF1D3A5C),
    onPrimaryContainer = Color(0xFFCFE2FA),
    secondary = Color(0xFF9FB0C0),
    secondaryContainer = Color(0xFF1D3A5C),
    onSecondaryContainer = Color(0xFFCFE2FA),
    tertiary = Color(0xFF5BD3BC),
    background = Color(0xFF0B0F15),
    onBackground = Color(0xFFE8EDF3),
    surface = Color(0xFF151B24),
    onSurface = Color(0xFFE8EDF3),
    surfaceVariant = Color(0xFF242D38),
    onSurfaceVariant = Color(0xFF9BA8B6),
    outline = Color(0xFF3A4552),
    outlineVariant = Color(0xFF232C36),
    error = Color(0xFFFF6B6E),
    onError = Color(0xFF3A0A0C),
)

/**
 * 把上面那两套「中性色」按主色重新染一遍。
 *
 * ⚠️ 只换跟主色有关的几个槽（primary / container / 主色上的字），
 *    底色、卡片、正文那些灰蓝**一律不动** —— 整套重染会连「白卡浮在淡底上」
 *    这个基本观感一起改掉。
 * ⚠️ 冰蓝这一档调完跟改动前的 Light / Dark **一模一样**（值就是照抄的）：
 *    `Light` / `Dark` 现在只剩「万一 palette 取不到」时的兜底作用。
 */
private fun lightFor(c: ThemeColors) = Light.copy(
    primary = c.accent,
    onPrimary = Color.White,
    primaryContainer = c.containerLight,
    onPrimaryContainer = c.onContainerLight,
    secondaryContainer = c.containerLight,
    onSecondaryContainer = c.onContainerLight,
)

private fun darkFor(c: ThemeColors) = Dark.copy(
    primary = c.accentDark,
    onPrimary = Color(0xFF06213F),
    primaryContainer = c.containerDark,
    onPrimaryContainer = c.onContainerDark,
    secondaryContainer = c.containerDark,
    onSecondaryContainer = c.onContainerDark,
)

// MARK: - 形状 / 字体
//
// iOS 的观感很大一半来自「圆角大 + 数字粗 + 小字灰」。
// 圆角统一放大（卡片 22dp），正文小一号并压低对比度，标题加粗。

private val AppShapes = Shapes(
    extraSmall = RoundedCornerShape(10.dp),
    small = RoundedCornerShape(14.dp),
    medium = RoundedCornerShape(18.dp),
    large = RoundedCornerShape(22.dp),
    extraLarge = RoundedCornerShape(28.dp),
)

private val BaseType = Typography()

private val AppType = BaseType.copy(
    // 页面大标题（iOS 的 Large Title 那种感觉）
    headlineSmall = BaseType.headlineSmall.copy(
        fontSize = 27.sp,
        lineHeight = 33.sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.5).sp,
    ),
    headlineMedium = BaseType.headlineMedium.copy(
        fontSize = 30.sp,
        lineHeight = 36.sp,
        fontWeight = FontWeight.Bold,
        letterSpacing = (-0.6).sp,
    ),
    titleLarge = BaseType.titleLarge.copy(fontWeight = FontWeight.SemiBold),
    titleMedium = BaseType.titleMedium.copy(fontWeight = FontWeight.SemiBold),
    bodyMedium = BaseType.bodyMedium.copy(lineHeight = 20.sp),
)

@Composable
fun AppTheme(
    dark: Boolean = isSystemInDarkTheme(),
    palette: ThemePalette = ThemePalette.ICE,
    customHex: String = "",
    content: @Composable () -> Unit,
) {
    // 「自定义」那一档在这儿才解析成具体颜色（要读用户挑的那个十六进制）
    val colors = themeColorsOf(palette, customHex)
    MaterialTheme(
        colorScheme = if (dark) darkFor(colors) else lightFor(colors),
        shapes = AppShapes,
        typography = AppType,
    ) {
        // 主色也往下一层递一份 —— 分享卡 / 年度报告卡 / 英雄卡那些**渐变**
        // 不是「主色槽」，拿不到 colorScheme，得从这儿读。
        CompositionLocalProvider(LocalPalette provides colors, content = content)
    }
}

/**
 * 当前主题色（2026-12-14 加）—— 已经解析好的那一套（4 套固定色 / 自定义都在这儿归一）。
 *
 * ⚠️ 界面控件的颜色走 `MaterialTheme.colorScheme`（自动的），
 *    但**渐变**（分享卡 / 年度报告卡 / 英雄卡）得自己拿一遍色板 ——
 *    用 `LocalPalette.current.cardGradient` / `heroGradient`。
 */
val LocalPalette = staticCompositionLocalOf { themeColorsOf(ThemePalette.ICE, "") }

// MARK: - 深浅色三选一（2026-10-03 加）
//
// 逸风要的：「跟随系统 / 浅色 / 暗色」。
//
// ⚠️ 别跟 [isSystemInDarkTheme] 搞混：
//    「跟随系统」= 真去看系统设置里那一档；
//    「浅色 / 暗色」= **无视**系统，App 自己说了算。
//    所以最终那个布尔值必须在**外面**算好再喂给 [AppTheme] ——
//    让 AppTheme 自己去读系统，等于把「用户选的」这层给绕过去了。
enum class AppAppearance(val key: String, val labelRes: Int) {
    SYSTEM("system", R.string.settings_follow_system),
    LIGHT("light", R.string.settings_light),
    DARK("dark", R.string.settings_dark_mode);

    // ⚠️ 同上：显示名必须是计算属性，不能塞进构造参数（enum 初始化时 AppCtx 还没准备好）
    val label: String get() = AppCtx.s(labelRes)

    /** 这一档下，界面到底该不该是深色 */
    fun isDark(systemDark: Boolean): Boolean = when (this) {
        SYSTEM -> systemDark
        LIGHT -> false
        DARK -> true
    }

    companion object {
        /**
         * 从存下来的 key 还原。
         *
         * 读不出来（空、或者以后删过某一档）就落回 [SYSTEM] ——
         * 老用户升级上来没这个键，走的就是这条路，界面立刻是对的。
         */
        fun from(key: String?): AppAppearance =
            entries.firstOrNull { it.key == key } ?: SYSTEM
    }
}
