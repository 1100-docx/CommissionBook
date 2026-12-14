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
    VIOLET("violet", R.string.theme_violet);

    // ⚠️ 显示名必须是计算属性 —— 枚举构造参数里不能调 AppCtx.s()（那时 AppCtx 还没好）
    val label: String get() = AppCtx.s(labelRes)

    /** 浅色主色 */
    val accent: Color get() = when (this) {
        ICE -> Color(0xFF2E74CA)
        MINT -> Color(0xFF14806A)
        SAKURA -> Color(0xFFC4487E)
        VIOLET -> Color(0xFF5B3FCB)
    }

    /** 深色主色（深底上要提亮，不然看不清） */
    val accentDark: Color get() = when (this) {
        ICE -> Color(0xFF8AB6F0)
        MINT -> Color(0xFF6FD8BC)
        SAKURA -> Color(0xFFF09BBE)
        VIOLET -> Color(0xFFB3A2F5)
    }

    val containerLight: Color get() = when (this) {
        ICE -> Color(0xFFDCEAFB)
        MINT -> Color(0xFFD7F2EA)
        SAKURA -> Color(0xFFFBE0EA)
        VIOLET -> Color(0xFFE6E0FB)
    }

    val onContainerLight: Color get() = when (this) {
        ICE -> Color(0xFF0E3255)
        MINT -> Color(0xFF06342A)
        SAKURA -> Color(0xFF4A0D24)
        VIOLET -> Color(0xFF22124F)
    }

    val containerDark: Color get() = when (this) {
        ICE -> Color(0xFF1D3A5C)
        MINT -> Color(0xFF143F36)
        SAKURA -> Color(0xFF4F1B30)
        VIOLET -> Color(0xFF2E2158)
    }

    val onContainerDark: Color get() = when (this) {
        ICE -> Color(0xFFCFE2FA)
        MINT -> Color(0xFFC9F0E4)
        SAKURA -> Color(0xFFFBD0E0)
        VIOLET -> Color(0xFFE0D8FB)
    }

    /** 分享卡 / 年度报告卡那条竖渐变（上浅 → 中 → 下深） */
    val cardGradient: List<Color> get() = when (this) {
        ICE -> listOf(Color(0xFF8AB6F0), Color(0xFF2E74CA), Color(0xFF14406F))
        MINT -> listOf(Color(0xFF9EE0CD), Color(0xFF14806A), Color(0xFF0A3D32))
        SAKURA -> listOf(Color(0xFFF9C6DA), Color(0xFFC4487E), Color(0xFF6B1F3D))
        VIOLET -> listOf(Color(0xFFC9BCFF), Color(0xFF5B3FCB), Color(0xFF2B1C63))
    }

    /** 统计页 / 账本页顶上那张英雄卡（深色下另给一套，不铺亮色） */
    val heroGradient: List<Color> get() = when (this) {
        ICE -> listOf(Color(0xFF2968BB), Color(0xFF4E93DE), Color(0xFF6FB4F2))
        MINT -> listOf(Color(0xFF11785F), Color(0xFF1FA184), Color(0xFF4FC7AC))
        SAKURA -> listOf(Color(0xFFB03A6C), Color(0xFFD65C93), Color(0xFFF292B8))
        VIOLET -> listOf(Color(0xFF4B33AE), Color(0xFF6E52D6), Color(0xFF9F8AF0))
    }

    val heroGradientDark: List<Color> get() = when (this) {
        ICE -> listOf(Color(0xFF1E3C61), Color(0xFF14243B))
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
private fun lightFor(p: ThemePalette) = Light.copy(
    primary = p.accent,
    onPrimary = Color.White,
    primaryContainer = p.containerLight,
    onPrimaryContainer = p.onContainerLight,
    secondaryContainer = p.containerLight,
    onSecondaryContainer = p.onContainerLight,
)

private fun darkFor(p: ThemePalette) = Dark.copy(
    primary = p.accentDark,
    onPrimary = Color(0xFF06213F),
    primaryContainer = p.containerDark,
    onPrimaryContainer = p.onContainerDark,
    secondaryContainer = p.containerDark,
    onSecondaryContainer = p.onContainerDark,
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
    content: @Composable () -> Unit,
) {
    MaterialTheme(
        colorScheme = if (dark) darkFor(palette) else lightFor(palette),
        shapes = AppShapes,
        typography = AppType,
    ) {
        // 主色也往下一层递一份 —— 分享卡 / 年度报告卡 / 英雄卡那些**渐变**
        // 不是「主色槽」，拿不到 colorScheme，得从这儿读。
        CompositionLocalProvider(LocalPalette provides palette, content = content)
    }
}

/**
 * 当前主题色（2026-12-14 加）。
 *
 * ⚠️ 界面控件的颜色走 `MaterialTheme.colorScheme`（自动的），
 *    但**渐变**（分享卡 / 年度报告卡 / 英雄卡）得自己拿一遍色板 ——
 *    用 `LocalPalette.current.cardGradient` / `heroGradient`。
 */
val LocalPalette = staticCompositionLocalOf { ThemePalette.ICE }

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
