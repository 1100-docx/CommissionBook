package com.yifeng.commissionbook

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.ChevronRight
import androidx.compose.material.icons.outlined.Palette
import androidx.compose.material.icons.outlined.ShoppingBag
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties

/**
 * 首启那一问：**你是买家还是画师**（2026-09-30 加）。
 *
 * 时机：隐私政策读完、该要的权限要完、人也没被锁屏拦着 —— 才浮上来这一层。
 * 只问一次（选完 / 点「稍后再说」都算问过），以后在「设置 → 使用模式」里改。
 *
 * 长得像个系统弹窗，但是自己画的 —— 两行字的选项、按下去会轻微缩一下，
 * 底色淡入 + 卡片轻微放大，不硬切（同一个工程里的老规矩）。
 */
@Composable
fun ModePickerDialog(
    onPick: (AppMode) -> Unit,
    onLater: () -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    val dark = isDarkUi()
    val haptic = LocalHapticFeedback.current
    val shape = RoundedCornerShape(28.dp)

    // 出场：① 底色淡入 ② 卡片从 0.93 倍放大到 1（带一点点回弹）
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { shown = true }
    val fade by animateFloatAsState(
        targetValue = if (shown) 1f else 0f,
        animationSpec = tween(200),
        label = "fade",
    )
    val pop by animateFloatAsState(
        targetValue = if (shown) 1f else 0.93f,
        animationSpec = spring(dampingRatio = 0.78f, stiffness = 520f),
        label = "pop",
    )

    Dialog(
        // 点旁边空白 / 按返回 = 「稍后再说」—— 不硬拦人
        onDismissRequest = onLater,
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.34f * fade)),
            contentAlignment = Alignment.Center,
        ) {
            Column(
                Modifier
                    .padding(horizontal = 28.dp)
                    .fillMaxWidth()
                    .graphicsLayer {
                        scaleX = pop
                        scaleY = pop
                        alpha = fade
                    }
                    .shadow(
                        elevation = 26.dp,
                        shape = shape,
                        clip = false,
                        ambientColor = Color(0x1F1B3A5E),
                        spotColor = Color(0x33213C5E),
                    )
                    .clip(shape)
                    .background(cs.surface)
                    // 顶边一道极淡高光：跟底栏那枚胶囊一个手法，不再像一块塑料贴片
                    .border(
                        width = 1.dp,
                        brush = Brush.verticalGradient(
                            listOf(
                                Color.White.copy(alpha = if (dark) 0.10f else 0.90f),
                                Color.Transparent,
                            )
                        ),
                        shape = shape,
                    )
                    .padding(horizontal = 22.dp, vertical = 22.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                // 顶上那枚小圆：冰蓝渐变 + 一点星光
                Box(
                    Modifier
                        .size(46.dp)
                        .clip(CircleShape)
                        .background(Brush.verticalGradient(LocalPalette.current.cardGradient.take(2))),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        Icons.Outlined.AutoAwesome,
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(22.dp),
                    )
                }

                Spacer(Modifier.height(15.dp))
                Text(
                    AppCtx.s(R.string.settings_choose_mode),
                    fontSize = 19.sp,
                    fontWeight = FontWeight.Bold,
                    color = cs.onSurface,
                )
                Spacer(Modifier.height(7.dp))
                Text(
                    AppCtx.s(R.string.settings_mode_subtitle),
                    fontSize = 12.5.sp,
                    color = cs.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )

                Spacer(Modifier.height(20.dp))
                ModeOption(
                    icon = Icons.Outlined.ShoppingBag,
                    title = AppCtx.s(R.string.settings_im_buyer),
                    sub = AppCtx.s(R.string.settings_buyer_desc),
                    onClick = { lightTick(haptic); onPick(AppMode.BUYER) },
                )
                Spacer(Modifier.height(12.dp))
                ModeOption(
                    icon = Icons.Outlined.Palette,
                    title = AppCtx.s(R.string.settings_im_artist),
                    sub = AppCtx.s(R.string.settings_artist_desc),
                    onClick = { lightTick(haptic); onPick(AppMode.ARTIST) },
                )

                Spacer(Modifier.height(6.dp))
                TextButton(onClick = onLater) {
                    Text(AppCtx.s(R.string.common_later), fontSize = 13.sp, color = cs.onSurfaceVariant)
                }
            }
        }
    }
}

/** 弹窗里的一张选项卡：图标 + 一行标题 + 一行小字 + 右边一个箭头 */
@Composable
private fun ModeOption(
    icon: ImageVector,
    title: String,
    sub: String,
    onClick: () -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.97f else 1f,
        animationSpec = spring(dampingRatio = 0.62f, stiffness = 900f),
        label = "optScale",
    )
    val shape = RoundedCornerShape(16.dp)

    Row(
        Modifier
            .fillMaxWidth()
            .graphicsLayer {
                scaleX = scale
                scaleY = scale
            }
            .clip(shape)
            .background(cs.primary.copy(alpha = 0.09f))
            .border(1.dp, cs.primary.copy(alpha = 0.20f), shape)
            .clickable(
                interactionSource = interaction,
                indication = null,
                onClick = onClick,
            )
            .padding(horizontal = 13.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier
                .size(40.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(cs.primary.copy(alpha = 0.14f)),
            contentAlignment = Alignment.Center,
        ) {
            Icon(icon, contentDescription = null, tint = cs.primary, modifier = Modifier.size(21.dp))
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold, color = cs.onSurface)
            Spacer(Modifier.height(2.dp))
            Text(sub, fontSize = 11.5.sp, color = cs.onSurfaceVariant)
        }
        Icon(
            Icons.Outlined.ChevronRight,
            contentDescription = null,
            tint = cs.onSurfaceVariant.copy(alpha = 0.50f),
            modifier = Modifier.size(20.dp),
        )
    }
}
