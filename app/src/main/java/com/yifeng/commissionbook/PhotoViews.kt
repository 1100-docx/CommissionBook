package com.yifeng.commissionbook

import android.content.Intent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Collections
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.AddPhotoAlternate
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.ImageNotSupported
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.ui.platform.LocalConfiguration
import java.io.File

/**
 * 参考图那几块界面（2026-10-03 加）。
 *
 * 三样东西：
 *  - [PhotoThumb]  一张缩略小方块（解码是**按需缩**的，不直接把几 MB 的原图塞进内存）
 *  - [PhotoStrip]  表单里那一排「缩略图 + 加图钮」
 *  - [PhotoViewer] 点缩略图弹 Sheet 看大图（左右翻，顶栏 ✕ 在左 / ✓ 在右）
 *
 * ⚠️ 缩略图**每次重组都重解一遍**是有意为之：一条单最多 6 张、每张解一次几毫秒，
 *    比在这儿维护一个位图缓存简单得多，也不会因为缓存没清干净把内存吃满。
 */

@Composable
fun PhotoThumb(path: String?, size: Dp, modifier: Modifier = Modifier) {
    val bmp = remember(path) { path?.let { Photos.thumbnail(it, 320) } }
    Box(modifier.size(size), contentAlignment = Alignment.Center) {
        if (bmp != null) {
            Image(
                bitmap = bmp.asImageBitmap(),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        } else {
            // 图没了（换手机恢复了一份「只带名字」的备份，或者文件被清掉了）——
            // 画个占位，别显示成一块白，让人以为是自己点错了
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(
                    Icons.Outlined.ImageNotSupported,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.6f),
                    modifier = Modifier.size(18.dp),
                )
                Text(
                    AppCtx.s(R.string.photos_missing),
                    fontSize = 9.sp,
                    textAlign = TextAlign.Center,
                    color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f),
                    modifier = Modifier.padding(top = 3.dp, start = 4.dp, end = 4.dp),
                )
            }
        }
    }
}

/**
 * 表单里那一排：已有的缩略图（右上角 ✕ 能删、点开看大图）+ 一颗「加图」。
 * 到 [Photos.MAX_COUNT] 张就不显示「加图」了（比点了再弹「满了」客气）。
 */
@Composable
fun PhotoStrip(
    items: List<Photo>,
    pathFor: (String) -> String,
    onAdd: () -> Unit,
    onRemove: (String) -> Unit,
    onOpen: (Int) -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    Row(
        Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        // 有说明的那张会高一点，所以顶部对齐（不然缩略图会互相错位）
        verticalAlignment = Alignment.Top,
    ) {
        items.forEachIndexed { i, item ->
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.size(78.dp)) {
                    PhotoThumb(
                        path = pathFor(item.name),
                        size = 78.dp,
                        modifier = Modifier
                            .clip(RoundedCornerShape(12.dp))
                            .background(cs.surfaceVariant.copy(alpha = 0.5f))
                            .border(1.dp, cs.outlineVariant, RoundedCornerShape(12.dp))
                            .clickable { onOpen(i) },
                    )
                    // ✕：半透明黑底小白叉，压在右上角
                    Box(
                        Modifier
                            .align(Alignment.TopEnd)
                            .padding(3.dp)
                            .size(20.dp)
                            .clip(CircleShape)
                            .background(Color.Black.copy(alpha = 0.45f))
                            .clickable { onRemove(item.name) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Outlined.Close,
                            contentDescription = AppCtx.s(R.string.photos_remove),
                            tint = Color.White,
                            modifier = Modifier.size(13.dp),
                        )
                    }
                }

            }
        }
        if (items.size < Photos.MAX_COUNT) {
            Column(
                Modifier
                    .size(78.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(cs.primary.copy(alpha = 0.07f))
                    .border(1.dp, cs.primary.copy(alpha = 0.35f), RoundedCornerShape(12.dp))
                    .clickable { onAdd() },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Icon(
                    Icons.Outlined.AddPhotoAlternate,
                    contentDescription = AppCtx.s(R.string.photos_add),
                    tint = cs.primary,
                    modifier = Modifier.size(20.dp),
                )
                Text(
                    AppCtx.s(R.string.photos_add),
                    fontSize = 10.sp,
                    color = cs.primary,
                    modifier = Modifier.padding(top = 3.dp),
                )
            }
        }
    }
}

/**
 * 看大图（2026-10-07 改成 Sheet）。
 *
 * 点缩略图 → 底下弹起这张 Sheet：里头是大图、能左右翻，顶栏 ✕ 在左、页码居中、✓ 在右。
 * 跟 iOS 那边同一套（iOS 走系统 sheet + 原生 toolbar 两颗按钮）。
 *
 * ⚠️ 以前是个**全屏 Dialog**，顶上那颗 ✕、底下页码、还有那颗分享都得自己搭，
 *    结果按钮一次次顶到系统导航栏上（逸风连报两次）。换成 ModalBottomSheet 之后
 *    底部让位、圆角、动画全归系统管，自己不再碰 inset。
 *
 * ⚠️ 2026-10-12：这个组件**两边共用**（约稿「参考图」+ 画师「图片备注」）。新加的
 *    [onDelete] / [shareOriginal] 两个参数**都有默认值**，默认 = 老行为，
 *    所以约稿那边的调用点一行没动、画面一模一样。差别只在画师那侧：
 *      · [onDelete] 传了就顶栏**左上角**多一颗垃圾桶 —— 点了只回调、不自己删，
 *        真删交给调用方（画师页那边走的是原有的二次确认框）。
 *      · [shareOriginal] = true 时顶栏那颗分享改成**直接发磁盘上的原图文件**
 *        （FileProvider，不重编码、不烧水印）；文件不在就**不显示这颗按钮**，
 *        免得分享一个空壳出去。
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PhotoViewer(
    items: List<Photo>,
    startIndex: Int,
    pathFor: (String) -> String,
    onDismiss: () -> Unit,
    /**
     * 这一单的水印（2026-10-07 加）。
     * null = 不加印。**看图时盖一层、分享时烧进去，两处用同一套画法**（见 [Watermark]）。
     */
    watermark: WatermarkStyle? = null,
    /**
     * 画师图片（2026-10-12 加）：非 null 时顶栏**左上角**出现垃圾桶「删除」，
     * 点了把当前这张回调出去（**不在这里真删** —— 二次确认由调用方接手）。
     * 默认 null = 不显示，约稿「参考图」那边不受影响。
     */
    onDelete: ((Photo) -> Unit)? = null,
    /**
     * 画师图片（2026-10-12 加）：true = 顶栏那颗分享发**磁盘上的原图文件**（FileProvider）；
     * 文件不存在时**这颗按钮根本不画**。默认 false = 老行为（把大图重编成 PNG 再发，烧水印用）。
     */
    shareOriginal: Boolean = false,
) {
    if (items.isEmpty()) return
    val pager = rememberPagerState(
        initialPage = startIndex.coerceIn(0, items.size - 1),
        pageCount = { items.size },
    )
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    // ⚠️ 2026-10-07 大改：原来是「全屏 Dialog + 自己搭顶栏」，逸风真机报
    //    「分享按钮又跟三大金刚键重合了」。他的提法：**点缩略图弹 Sheet，里面是大图**。
    //    改成 ModalBottomSheet 白捡三样：
    //      ① 底部让位（`contentWindowInsets`）由 sheet 自己算，三大金刚键那档事不用管了；
    //      ② 顶上是系统那套圆角 + 托柄，天然原生；
    //      ③ 不用再折腾 `decorFitsSystemWindows` / Dialog 窗口读不到 insets 那些坑。
    //    ⚠️ 关掉的方式就是「往下拖托柄 / 点旁边黑边」，所以**顶上不摆 ✕**（见下面注释）。
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        containerColor = Color.Black,
        contentColor = Color.White,
    ) {
        // ⚠️ 高度写死：不写的话 sheet 会「图片多高它就多高」，左右翻页时上下乱跳。
        val screenH = LocalConfiguration.current.screenHeightDp.dp
        Column(Modifier.fillMaxWidth().height(screenH * 0.86f)) {

            // 顶上：页码居中、分享在最右。
            // ⚠️ 2026-10-07 定稿：本来左上角还有颗 ✕，逸风最后一句「把 Android 版的叉号去掉吧，
            //    毕竟有小托柄了」—— 对着呢，系统托柄（往下拖）+ 点旁边黑边就是标准出口。
            //    右边这颗分享**必须留**：「水印一开，发出去的就是带水印那张」，
            //    这是水印唯一的出口，删了水印就白做了。
            val ctx = LocalContext.current
            // 当前这一张：删除 / 分享都按它来。
            // ⚠️ 用 coerceIn 兜一道：画师页删掉一张之后 items 会变短，
            //    currentPage 可能一时还停在旧值上（差一帧），不兜会越界崩。
            val current = items[pager.currentPage.coerceIn(0, items.lastIndex)]
            Box(Modifier.fillMaxWidth()) {
                if (items.size > 1) {
                    Text(
                        "${pager.currentPage + 1} / ${items.size}",
                        color = Color.White.copy(alpha = 0.85f),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier.align(Alignment.Center).padding(vertical = 12.dp),
                    )
                }

                // 左上角：删除（2026-10-12 加，**只有画师图片那页传了 onDelete 才有**）。
                // ⚠️ 这一页**没有 ✕**：逸风 2026-10-07 定过「有系统小托柄了，把叉号去掉」——
                //    所以这里不抢关闭的活：关的方式仍是**往下拖托柄 / 点旁边黑边 / 系统返回**，
                //    删除独占左上角，两者井水不犯河水，谁都在。
                if (onDelete != null) {
                    IconButton(
                        onClick = { onDelete(current) },
                        modifier = Modifier.align(Alignment.CenterStart),
                    ) {
                        Icon(
                            Icons.Outlined.Delete,
                            contentDescription = AppCtx.s(R.string.common_delete_2),
                            tint = Color.White,
                        )
                    }
                }

                // 右上角：分享。两种走法（见参数说明）：
                //  · shareOriginal = true（画师图片）→ 发**磁盘上的原图文件**，文件不在就**不画这颗按钮**；
                //  · 否则（约稿参考图）→ 老行为：取大图重编 PNG + 烧水印。
                if (shareOriginal) {
                    val file = remember(current.name, pathFor(current.name)) { File(pathFor(current.name)) }
                    if (file.exists()) {
                        IconButton(
                            onClick = {
                                val intent = shareImageFile(ctx, file)
                                if (intent == null) {
                                    toastNow(ctx, AppCtx.s(R.string.common_share_failed_2))
                                } else {
                                    ctx.startActivity(
                                        Intent.createChooser(intent, AppCtx.s(R.string.common_share))
                                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    )
                                }
                            },
                            modifier = Modifier.align(Alignment.CenterEnd).padding(end = 2.dp),
                        ) {
                            Icon(
                                Icons.Outlined.Share,
                                contentDescription = AppCtx.s(R.string.common_share),
                                tint = Color.White,
                            )
                        }
                    }
                } else {
                    IconButton(
                        onClick = {
                            val photo = current
                            // ⚠️ 分享要用**大图**：屏幕上那张是 2200 的缩略图，
                            //    发出去得重新取一张（上限 4096），再往上烧水印。
                            val full = Photos.thumbnail(pathFor(photo.name), 4096)
                            if (full == null) {
                                toastNow(ctx, AppCtx.s(R.string.photos_missing))
                            } else {
                                val out = watermark?.let { Watermark.stamp(full, it) } ?: full
                                val name = photo.name.substringBeforeLast('.') + ".png"
                                val intent = sharePng(ctx, out, name)
                                if (intent == null) {
                                    toastNow(ctx, AppCtx.s(R.string.common_share_failed_2))
                                } else {
                                    ctx.startActivity(
                                        Intent.createChooser(intent, AppCtx.s(R.string.wm_share_photo))
                                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    )
                                }
                            }
                        },
                        modifier = Modifier.align(Alignment.CenterEnd).padding(end = 2.dp),
                    ) {
                        Icon(
                            Icons.Outlined.Share,
                            contentDescription = AppCtx.s(R.string.wm_share_photo),
                            tint = Color.White,
                        )
                    }
                }
            }

            HorizontalPager(state = pager, modifier = Modifier.fillMaxSize()) { page ->
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    val bmp = remember(items[page].name) { Photos.thumbnail(pathFor(items[page].name), 2200) }
                    if (bmp != null) {
                        // ⚠️ 水印得**正好盖在照片上**，所以不能直接铺满这一整块黑底 ——
                        //    先按 Fit 算出照片真实的显示尺寸，再在这个尺寸上盖一层。
                        //    （铺满整块的话，竖图和横图上水印的疏密会跟导出那张对不上。）
                        BoxWithConstraints(
                            Modifier.fillMaxSize().padding(8.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            val density = LocalDensity.current
                            val availW = with(density) { maxWidth.toPx() }
                            val availH = with(density) { maxHeight.toPx() }
                            val scale = minOf(availW / bmp.width, availH / bmp.height)
                            val dw = (bmp.width * scale).toInt().coerceAtLeast(1)
                            val dh = (bmp.height * scale).toInt().coerceAtLeast(1)

                            Box(
                                Modifier.size(
                                    with(density) { dw.toDp() },
                                    with(density) { dh.toDp() },
                                )
                            ) {
                                Image(
                                    bitmap = bmp.asImageBitmap(),
                                    contentDescription = null,
                                    contentScale = ContentScale.Fit,
                                    modifier = Modifier.fillMaxSize(),
                                )
                                if (watermark != null) {
                                    // 水印层**固定按 1000 宽**渲一张（省内存），再拉伸铺满这块 ——
                                    // 排布是按「短边的比例」算的，缩放之后跟原图那张一模一样，
                                    // 所以这块小屏预览跟分享出去那张是同一个密度。
                                    val layers = remember(items[page].name, watermark, dw, dh) {
                                        Watermark.overlayLayers(
                                            w = 1000,
                                            h = (1000f * dh / dw).toInt().coerceAtLeast(1),
                                            style = watermark,
                                        )
                                    }
                                    if (layers.isNotEmpty()) {
                                        // 混合模式（2026-12-08 重做）：水印层是一张**透明**的图，
                                        // 混合模式必须发生在「盖到照片上」这一步 ——
                                        // 也就是 drawImage 的 blendMode，而不是画水印时。
                                        // （透明底上直接画 MULTIPLY 会得到 alpha=0，等于什么都没画，
                                        //   见 Watermark.overlayLayers 那段注释）
                                        // 正片叠底那档是**两层**：先 Multiply（压暗色）、再 Screen（补光淡印）。
                                        Canvas(Modifier.fillMaxSize()) {
                                            layers.forEach { l ->
                                                drawImage(
                                                    image = l.bitmap.asImageBitmap(),
                                                    dstSize = IntSize(size.width.toInt(), size.height.toInt()),
                                                    blendMode = when (l.blend) {
                                                        Watermark.LayerBlend.MULTIPLY -> BlendMode.Multiply
                                                        Watermark.LayerBlend.SCREEN -> BlendMode.Screen
                                                        else -> BlendMode.SrcOver
                                                    },
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        Text(
                            AppCtx.s(R.string.photos_missing),
                            color = Color.White.copy(alpha = 0.8f),
                            fontSize = 14.sp,
                        )
                    }
                }
            }
        }
    }
}

/** 卡片上那枚小角标：一张图 + 张数。没图就什么都不画（布局一点不动） */
@Composable
fun PhotoBadge(count: Int) {
    if (count <= 0) return
    val cs = MaterialTheme.colorScheme
    Row(verticalAlignment = Alignment.CenterVertically) {
        Icon(
            Icons.Outlined.Collections,
            contentDescription = AppCtx.s(R.string.photos_count_badge, count),
            tint = cs.onSurfaceVariant.copy(alpha = 0.75f),
            modifier = Modifier.size(12.dp),
        )
        Spacer(Modifier.width(3.dp))
        Text("$count", fontSize = 12.sp, color = cs.onSurfaceVariant)
    }
}

/** 表单里那段小灰字说明（「选图走系统选择器，不用相册权限」那句） */
@Composable
fun PhotoHint(text: String) {
    Text(
        text,
        fontSize = 11.sp,
        lineHeight = 16.sp,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/**
 * 水印小样（2026-10-07 加）：一块灰底当"照片"，上面盖一层真水印。
 *
 * ⚠️ 用的是 **[Watermark.overlayLayers]** —— 跟看图页、分享出去那张**同一个函数**。
 *    所以这块小样长什么样，发出去的就长什么样（别为了"好看"在这儿另画一套）。
 * 底色调成中性灰是有意的：白色水印、黑色水印在这块底上都看得出来。
 */
@Composable
fun WmPreviewCard(text: String, colorArgb: Int, percent: Int,
                  blend: WatermarkBlend = WatermarkBlend.NORMAL,
                  size: Int = Watermark.DEFAULT_SIZE,
                  angle: Float = Watermark.DEFAULT_ANGLE) {
    val style = Watermark.styleOf(text, colorArgb, percent, blend, size, angle)
    val density = LocalDensity.current
    val wPx = with(density) { 320.dp.toPx() }.toInt().coerceAtLeast(1)
    val hPx = with(density) { 130.dp.toPx() }.toInt().coerceAtLeast(1)
    val layers = remember(wPx, hPx, style) { Watermark.overlayLayers(wPx, hPx, style) }
    // 混合模式要跟**灰底**合成，所以灰底和这些水印层必须画在**同一个画布**里 ——
    // 分两层（Box 背景 + 上面一个 Canvas）的话，Canvas 会自己成一个图层，
    // multiply 就只剩透明底可乘了，等于白配。
    Box(
        Modifier
            .fillMaxWidth()
            .height(130.dp)
            .clip(RoundedCornerShape(12.dp))
    ) {
        Canvas(Modifier.fillMaxSize()) {
            drawRect(Color(0xFF8A93A0))
            layers.forEach { l ->
                drawImage(
                    image = l.bitmap.asImageBitmap(),
                    // ⚠️ 必须写 this.size —— 外面那个 `size: Int`（字号刻度）参数会把它遮住
                    dstSize = IntSize(this.size.width.toInt(), this.size.height.toInt()),
                    blendMode = when (l.blend) {
                        Watermark.LayerBlend.MULTIPLY -> BlendMode.Multiply
                        Watermark.LayerBlend.SCREEN -> BlendMode.Screen
                        else -> BlendMode.SrcOver
                    },
                )
            }
        }
    }
}
