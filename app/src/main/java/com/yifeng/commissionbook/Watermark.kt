package com.yifeng.commissionbook

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Typeface
import kotlin.math.hypot

/*
 * 参考图水印（2026-10-07 加）。
 *
 * 逸风：「给参考图加水印功能怎么样，就像图片里的水印，用户可以自定义是否加水印以及水印内容及其颜色」
 *      —— 他发来的是一张兽设设定图，图上正是**斜排平铺**的「筱晞」两个字。
 *
 * 这个文件只管一件事：**把水印铺上去**（怎么排、字多大、颜色和透明度怎么用）。
 * 有两处要用它，所以预览和分享出去的那张**必须长得一模一样**：
 *   ① 看图页的实时预览 —— 走 [overlay]，做一张透明「水印层」盖在照片上
 *   ② 分享出去那一下 —— 走 [stamp]，同一套画法直接烧进照片
 *
 * ⚠️ 出图一定要走同一个函数：预览一套、导出另一套的话，差一点点都会被人一眼看出来。
 * ⚠️ 原图**永不改动**：不管开关怎么拨、颜色怎么调，磁盘上那张一直是干净的 ——
 *    改完参数所有图立刻跟着变，也不用「再存一遍」。
 * ⚠️ 这个文件**不许碰 Android 的界面/存储**（Bitmap/Canvas 除外）——
 *    它得能被单独读、单独想清楚；设置从外面传进来（见 [WatermarkStyle]）。
 */

/**
 * 水印的混合模式（2026-12-07 加，群里 星辉Xinghui 提的：「可以选择两种模式，
 * 一种正常，一种正片叠底」，筱樾回「行」，并明确「两端都改」）。
 *
 * · [NORMAL]   —— 原来那套：半透明字直接盖在图上
 * · [MULTIPLY] —— 正片叠底：只有比底色**深**的部分才显现，浅色会被吃掉。
 *   白字 + 正片叠底 = 看不见（白色乘任何颜色都不变），所以这档要**配深色**用，
 *   编辑器里会当场提醒（见 [Watermark.needsDarkerColorForMultiply]）。
 *
 * 存盘用 [key]（英文小写），跟 `usage` / `slot` 一个规矩：界面文案怎么改都不动数据。
 * ⚠️ 跟 iOS 的 `wmBlend` 逐字对齐（那边是 `WatermarkBlend: String`，值同样是
 *    `normal` / `multiply`）—— 一份备份过一遍另一端的 App 不能把模式改掉。
 */
enum class WatermarkBlend(val key: String) {
    NORMAL("normal"),
    MULTIPLY("multiply");

    companion object {
        /** 认不出来（老备份 / 别人手改的）一律当正常，绝不崩 */
        fun of(key: String?): WatermarkBlend = entries.firstOrNull { it.key == key } ?: NORMAL
    }
}

/** 水印那一套参数（谁传进来谁负责存：设置页一份默认值，单条约稿要单独改就自己带一份） */
data class WatermarkStyle(
    val text: String,
    val colorArgb: Int,
    val percent: Int,
    val blend: WatermarkBlend = WatermarkBlend.NORMAL,
    /** 字号刻度（12…72，默认 24）：实际字号 = 短边 × size / 240 —— 2026-12-14 高级选项 */
    val size: Int = Watermark.DEFAULT_SIZE,
    /** 倾斜角（0…360，默认 45） */
    val angle: Float = Watermark.DEFAULT_ANGLE,
)

object Watermark {

    /** 倾斜角（度）。斜着铺像水印，正着铺像贴标签 */
    ///
    /// ⚠️ 2026-12-14：原来是写死的 -28°，现在改成**参数**（高级选项里的「倾斜角度」），
    ///    默认 45°，画的时候取负值（左低右高）—— 跟 iOS 的 `.degrees(-style.angle)` 一致。
    const val DEFAULT_ANGLE = 45f
    const val MIN_ANGLE = 0f
    const val MAX_ANGLE = 360f
    /** 快捷倾角（筱樾：「最好能提供一个 0°、45°、90° 的快捷选择」） */
    val QUICK_ANGLES = floatArrayOf(0f, 45f, 90f)

    /// 字号刻度（2026-12-14 加的高级选项）。**不是绝对 px**，是「相对短边的刻度」：
    /// 实际字号 = 短边 × size / 240。默认 24 = 短边的 1/10，跟原来那档写死的 `min/10` 一致，
    /// 所以老数据升级上来长相不变。
    const val MIN_SIZE = 12
    const val MAX_SIZE = 72
    const val DEFAULT_SIZE = 24

    /// 水印内容字数上限（筱樾：「水印输入内容上限为20字」）
    const val MAX_TEXT = 20

    /** 不透明度范围（%）：太低看不见、太高把图糊死，两头都不给 */
    const val MIN_PERCENT = 5
    const val MAX_PERCENT = 80
    const val DEFAULT_PERCENT = 30

    /** 默认颜色（2026-12-08 改）：浅蓝 #CFE6FF —— 筱樾指定的预设，浅底深底都比纯白稳 */
    const val DEFAULT_COLOR = 0xFFCFE6FF.toInt()

    /** 常用颜色预设（2026-12-08 加）：取色器里一排色块，点一下就换 */
    val PRESET_COLORS = intArrayOf(
        0xFFCFE6FF.toInt(),   // 浅蓝（默认）
        0xFFFFFFFF.toInt(),   // 白
        0xFF1B1B1F.toInt(),   // 深墨
    )

    /** 换模式时把不透明度拉回推荐区间；已经在区间内就不动（不跟用户抢滑块） */
    fun snapToRecommended(percent: Int, blend: WatermarkBlend): Int {
        val r = recommendedRange(blend)
        if (percent in r) return percent
        return if (blend == WatermarkBlend.MULTIPLY) 60 else 30
    }

    /** 开关开着、而且内容不是空白 —— 内容空着等于没开（界面里会提示一句） */
    fun active(enabled: Boolean, text: String): Boolean = enabled && text.isNotBlank()

    /** 内容空着的默认那一套（给预览用，省得到处判 null） */
    fun styleOf(text: String, colorArgb: Int, percent: Int,
                blend: WatermarkBlend = WatermarkBlend.NORMAL,
                size: Int = DEFAULT_SIZE,
                angle: Float = DEFAULT_ANGLE) = WatermarkStyle(
        text = text,
        colorArgb = colorArgb,
        percent = percent.coerceIn(MIN_PERCENT, MAX_PERCENT),
        blend = blend,
        size = size.coerceIn(MIN_SIZE, MAX_SIZE),
        angle = angle.coerceIn(MIN_ANGLE, MAX_ANGLE),
    )

    /**
     * 这个颜色有多亮（0…1）。
     *
     * ⚠️ 白色 / 接近白 + 正片叠底 = **完全看不见**（白乘任何颜色都不变）。
     *    安卓和 iOS 都实测过：那张三格对照图里白字叠底直接消失。
     *    所以编辑器要拿这个当场提醒用户换深色，而不是等他自己发现「水印坏了」。
     */
    fun brightness(argb: Int): Float {
        val r = (argb shr 16) and 0xFF
        val g = (argb shr 8) and 0xFF
        val b = argb and 0xFF
        return (0.299f * r + 0.587f * g + 0.114f * b) / 255f
    }

    fun needsDarkerColorForMultiply(argb: Int): Boolean = brightness(argb) > 0.72f

    /**
     * 推荐不透明度区间（2026-12-08 加，筱樾：「标注推荐透明度区间，正常模式跟正片叠底模式都这样」）。
     *
     * 两档为什么不一样：正片叠底是 `底 × 上层 / 255`（星辉Xinghui 给的公式），**只会压暗**，
     * 同一条字比正常模式弱得多，所以要用更高的不透明度才看得出防盗效果。
     * 数字是拿真图六档各渲一遍挑出来的：
     *   · 正常：20% 起才看得见，40% 以后开始糊脸
     *   · 正片叠底：50% 之前浅色区才勉强，70% 之后发闷
     * ⚠️ 只是「推荐」，不锁死 —— 滑块照样 5…80 随便拖。
     */
    fun recommendedRange(blend: WatermarkBlend): IntRange =
        if (blend == WatermarkBlend.MULTIPLY) 50..70 else 20..40

    /** 字号：按**短边**的 1/10 算 —— 大图上不至于小得像蚂蚁，小图上不至于糊满整张 */
    private fun textSize(w: Float, h: Float, size: Int): Float =
        (minOf(w, h) * size / 240f).coerceAtLeast(6f)

    private fun paintFor(w: Float, h: Float, colorArgb: Int, percent: Int, size: Int) =
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = colorArgb
        // ⚠️ 透明度要单独设 alpha（0-255），别把 alpha 乘进颜色值里 —— 那样跟其它地方的颜色对不上
        alpha = (255 * percent.coerceIn(0, 100) / 100f).toInt()
        textSize = textSize(w, h, size)
        // 中文别用默认字体：有的机型默认字体没有中文字形，会出豆腐块
        typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL)
    }

    /** 一层水印：一张图 + 盖上去时该用的混合模式 */
    enum class LayerBlend { NORMAL, MULTIPLY, SCREEN }
    data class WatermarkLayer(val bitmap: Bitmap, val blend: LayerBlend)

    /**
     * 看图页 / 预览用：把水印做成透明图层（1 层）。
     *
     * ⚠️ 混合模式**不能**在透明图层里画：`PorterDuff.Mode.MULTIPLY` 的公式是 `[Sa * Da, Sc * Dc]`，
     *    底透明时 `Da = 0`，画出来整块 alpha 也是 0，等于什么都没画。
     *    所以正片叠底留到「盖到照片上」那一步（Compose 的 `drawImage(blendMode = …)`）。
     */
    fun overlayLayers(w: Int, h: Int, style: WatermarkStyle): List<WatermarkLayer> {
        if (w <= 0 || h <= 0 || style.text.isBlank()) return emptyList()
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        drawTiled(Canvas(bmp), w.toFloat(), h.toFloat(), style.text,
            paintFor(w.toFloat(), h.toFloat(), style.colorArgb, style.percent, style.size),
            style.angle)
        val blend = if (style.blend == WatermarkBlend.MULTIPLY) LayerBlend.MULTIPLY else LayerBlend.NORMAL
        return listOf(WatermarkLayer(bmp, blend))
    }

    /** 一张透明的「水印层」（老接口）。 */
    fun overlay(w: Int, h: Int, style: WatermarkStyle): Bitmap? =
        overlayLayers(w, h, style).firstOrNull()?.bitmap

    /**
     * 把水印烧进一张**新图**（分享用）。传进来那张一个像素都不动。
     *
     * 算法就一条：`结果 = 底 × 上层 / 255`，再跟不透明度做 alpha 混合
     * （`最终 = 底 × (1-α) + 结果 × α`）。⚠️ 这里底是**实心照片**，才能安全用 MULTIPLY。
     */
    fun stamp(src: Bitmap, style: WatermarkStyle): Bitmap {
        if (style.text.isBlank()) return src
        val out = src.copy(Bitmap.Config.ARGB_8888, true) ?: return src
        val canvas = Canvas(out)
        val w = out.width.toFloat()
        val h = out.height.toFloat()
        val paint = paintFor(w, h, style.colorArgb, style.percent, style.size)
        if (style.blend == WatermarkBlend.MULTIPLY) {
            paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.MULTIPLY)
        }
        drawTiled(canvas, w, h, style.text, paint, style.angle)
        return out
    }

    /**
     * 平铺那一段 —— 预览、分享、两道水印**全走这一个函数**，不然差一点点就被人一眼看出来。
     */
    private fun drawTiled(canvas: Canvas, w: Float, h: Float, text: String, paint: Paint,
                          angle: Float) {
        val tw = paint.measureText(text)
        val fm = paint.fontMetrics
        val th = fm.descent - fm.ascent
        // 间距：横着一格多留 1/8 图宽、竖着多留 1/6 图高 —— 太密看不清图，太稀挡不住
        val stepX = tw + w / 8f
        val stepY = th + h / 6f

        canvas.save()
        // 整块一起转（不是一个字一个字转）—— 旋转中心放在画布正中，四个角才铺得匀
        canvas.rotate(-angle, w / 2f, h / 2f)
        // ⚠️ 旋转之后要盖满整张图，铺的范围得按**对角线**算，否则转出来四个角会空一块
        val span = hypot(w, h)
        var y = h / 2f - span / 2f
        while (y <= h / 2f + span / 2f) {
            var x = w / 2f - span / 2f - stepX    // 往左多铺一格
            while (x <= w / 2f + span / 2f) {
                canvas.drawText(text, x, y, paint)
                x += stepX
            }
            y += stepY
        }
        canvas.restore()
    }

    /** 颜色 → `#RRGGBB`（界面上显示用） */
    fun toHex(argb: Int): String = String.format("#%06X", 0xFFFFFF and argb)
}
