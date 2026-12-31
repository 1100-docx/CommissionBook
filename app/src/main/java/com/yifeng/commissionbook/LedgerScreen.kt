package com.yifeng.commissionbook

import androidx.compose.animation.AnimatedVisibility
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.roundToInt
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.outlined.ArrowForward
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.Star
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.ChevronRight
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.StickyNote2
import androidx.compose.material.icons.outlined.SwapVert
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import android.content.Intent
import androidx.compose.runtime.LaunchedEffect
import java.util.Calendar
import kotlinx.coroutines.launch

/**
 * 查联系方式：先精确，再忽略大小写 / 首尾空格。
 *
 * ⚠️ 2026-12-31 加（跟 iOS 的 `Storage.contact(for:)` 同语义）：以前处处是
 *    `contacts[name].orEmpty()` —— **只认一模一样的写法**，"Sora" 和 "sora"
 *    就是两个人；查不到就显示不出来，看着就是「联系方式不见了」。
 */
private fun contactLookup(contacts: Map<String, String>, name: String): String {
    val key = name.trim()
    if (key.isEmpty()) return ""
    contacts[key]?.takeIf { it.isNotBlank() }?.let { return it }
    return contacts.entries
        .firstOrNull { it.key.equals(key, ignoreCase = true) && it.value.isNotBlank() }
        ?.value.orEmpty()
}

private enum class SortMode(val labelRes: Int) {
    ByDate(R.string.ledger_sort_by_order_date),
    ByMoney(R.string.ledger_sort_by_amount),
    ByDeadline(R.string.ledger_sort_by_deadline);

    // ⚠️ 不能写成构造参数 `ByDate(AppCtx.s(...))`：
    //    enum 常量在**类初始化时**就求值一次，那会儿 AppCtx 还没 init，取到的是空串；
    //    而且求值一次之后再也不更新，切了语言也不变。必须做成计算属性。
    val label: String get() = AppCtx.s(labelRes)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LedgerScreen(modifier: Modifier, state: AppState) {

    var showArchived by remember { mutableStateOf(false) }
    var filter by remember { mutableStateOf<CommissionStatus?>(null) }
    var sort by remember { mutableStateOf(SortMode.ByDate) }
    var searching by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }
    var editing by remember { mutableStateOf<Commission?>(null) }
    var creating by remember { mutableStateOf(false) }
    // 2026-09-30 第三批：⑤ 话术 Sheet / ② 交付小庆祝
    var nudgeItem by remember { mutableStateOf<Commission?>(null) }
    var celebrate by remember { mutableStateOf(false) }
    // 2026-10-01：② 分享这一单 / ④ 多选批量 / ① 示例提示
    var shareItem by remember { mutableStateOf<Commission?>(null) }
    var selecting by remember { mutableStateOf(false) }
    val picked = remember { mutableStateListOf<String>() }
    var confirmDelete by remember { mutableStateOf(false) }
    // 2026-10-03：把「所有删除都先问一句」补全 ——
    //   单条删除（卡片「⋮」里那颗）以前是**直接删**的，只有批量那条路会问。
    //   逸风：「每个删除操作都要弹这个弹窗确认一遍」。
    /** 有值 = 正在问「这条要不要删掉」 */
    var pendingDelete by remember { mutableStateOf<Commission?>(null) }
    /** true = 正在问「那两条示例要不要清掉」 */
    var confirmClearSamples by remember { mutableStateOf(false) }
    // 首次打开那两条示例还在不在（列表顶上那条「清掉」用）
    val demos = remember(state.items) {
        val ids = state.demoIds
        state.items.filter { it.id in ids }
    }
    val ctx = LocalContext.current
    // 列表滚动位置 → 喂给大标题做「滚上去就缩小」
    val listState = rememberLazyListState()

    // 先按「归档 / 进行中」分家，再套筛选和搜索
    // ⚠️ 只看**当前模式**那一摞（买家 / 画师账本各记各的）
    var pool = state.modeItems.filter { it.archived == showArchived }
    filter?.let { f -> pool = pool.filter { it.status == f } }
    if (query.isNotBlank()) {
        val q = query.trim()
        pool = pool.filter { it.artist.contains(q, true) || it.title.contains(q, true) || it.note.contains(q, true) }
    }
    val shown = when (sort) {
        SortMode.ByDate -> pool.sortedByDescending { it.dateMillis }
        SortMode.ByMoney -> pool.sortedByDescending { it.total }
        SortMode.ByDeadline -> pool.sortedBy { it.deadlineMillis ?: Long.MAX_VALUE }
    }

    ScreenSurface(modifier) {
        Column(Modifier.fillMaxSize()) {

            // ① 大标题 + 搜索（往上滚会缩下去，iOS 那种）
            CollapsibleLargeTitle(
                title = AppCtx.s(R.string.ledger_title),
                collapse = rememberCollapseFraction(listState),
                caption = AppCtx.s(R.string.ledger_summary_count, state.modeItems.size, state.active.size),
            ) {
                // 新增按钮（2026-09-30 从右下角搬上来）：
                // 原来是右下角那颗悬浮球，逸风说「有点遮挡了」→ 挪到右上角。
                // 顺带跟 iOS 版对齐（那边一直是右上角的 +）。
                CircleIconButton(Icons.Outlined.Search, AppCtx.s(R.string.common_search)) {
                    searching = !searching
                    if (!searching) query = ""
                }
                Spacer(Modifier.width(8.dp))
                // 2026-10-11：「+」改实心主色 —— 大标题右边两颗圆钮原来一模一样，
                // 一眼分不出哪个是主操作。现在新增跳出来、搜索保持安静（见 CircleIconButton）。
                CircleIconButton(Icons.Outlined.Add, AppCtx.s(R.string.common_add), filled = true) { creating = true }
            }

            // ⚠️ 2026-10-02 改：**整页并进同一个 LazyColumn**。
            //
            // 逸风：「在账本页面全局滑动而不是只有下半部分可以滑动，不然有条分界线太难看了」。
            // 以前是「上面一堆钉死的内容 + 底下单独一个 LazyColumn」——
            // 卡片往上滚时会在筛选那排底下被硬切出一道边。
            // 现在把搜索框 / 提示条 / 合计卡 / 排期卡 / 分段行 / 胶囊行
            // 全塞进同一个 LazyColumn 当普通 item：一滑整页一起动，没有分界。
            // 只有大标题还钉在上面（它是「导航栏」性质，本来就该固定）。
            //
            // ⚠️ contentPadding 只给上下 —— 横向留白由每个 item 自己带（各 16dp），
            //    两边都给会叠成 32dp，跟大标题那层对不齐。
            LazyColumn(
                state = listState,
                modifier = Modifier.weight(1f),
                contentPadding = PaddingValues(
                    top = 8.dp,
                    // ⚠️ 多选时底下浮着那条「已选 N 条 / 归档 / 删除」——
                    //    不多留一截的话，列表最后一条会被它整个压住
                    //    （逸风 2026-10-02 报的：「会挡住条目」）。
                    bottom = if (selecting) 100.dp else 28.dp,
                ),
                verticalArrangement = Arrangement.spacedBy(11.dp),
            ) {

            // 搜索框：淡入 + 向下撑开，不要「刷的一下」蹦出来（逸风 2026-09-29 的审美要求）
            item(key = "search") {
                AnimatedVisibility(
                    visible = searching,
                    enter = fadeIn(tween(180)) + expandVertically(tween(220)),
                    exit = fadeOut(tween(120)) + shrinkVertically(tween(180)),
                ) {
                    TextField(
                        value = query,
                        onValueChange = { query = it },
                        placeholder = { Text(Terms.searchHint(state.appMode), fontSize = 14.sp) },
                        singleLine = true,
                        shape = RoundedCornerShape(16.dp),
                        colors = TextFieldDefaults.colors(
                            focusedContainerColor = MaterialTheme.colorScheme.surface,
                            unfocusedContainerColor = MaterialTheme.colorScheme.surface,
                            focusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                            unfocusedIndicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                        ),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                    )
                }
            }

            // ① 首次打开那两条示例：顶上浮一条「点这里清掉」（2026-10-01 加）。
            //    不想要就一键删干净，不用自己一条条进菜单去删。
            if (demos.isNotEmpty()) {
                item(key = "demo") {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(MaterialTheme.colorScheme.primary.copy(alpha = 0.10f))
                        .clickable {
                            // 2026-10-03：清示例也是删数据，先问一句再动手
                            confirmClearSamples = true
                        }
                        .padding(horizontal = 12.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(
                        Icons.Outlined.AutoAwesome,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(15.dp),
                    )
                    Spacer(Modifier.width(7.dp))
                    Text(
                        AppCtx.s(R.string.ledger_samples_hint, demos.size),
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Medium,
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
                }
            }

            // ② 合计（只算「进行中」的 —— 归档的不算，跟 iOS 版一致）
            // 切「已归档」时它是收走 / 放回，不是硬切
            item(key = "hero") {
            AnimatedVisibility(
                visible = !showArchived,
                enter = fadeIn(tween(180)) + expandVertically(tween(240)),
                exit = fadeOut(tween(120)) + shrinkVertically(tween(200)),
            ) {
                HeroCard(Modifier.padding(horizontal = 16.dp)) {
                    Text(AppCtx.s(R.string.ledger_in_progress_total), fontSize = 12.sp, color = androidx.compose.ui.graphics.Color.White.copy(alpha = 0.85f))
                    Spacer(Modifier.height(4.dp))
                    // ④ 会滚的数字（2026-09-30 第三批）：进来从 0 滚上去，数据一变从旧值滚到新值
                    RollingMoney(
                        state.activeTotal,
                        fontSize = 30.sp,
                        color = androidx.compose.ui.graphics.Color.White,
                    )
                    Spacer(Modifier.height(12.dp))
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        HeroCell(Terms.paid(state.appMode), money(state.activePaid), Modifier.weight(1f))
                        HeroDivider()
                        HeroCell(Terms.unpaid(state.appMode), money((state.activeTotal - state.activePaid).coerceAtLeast(0.0)), Modifier.weight(1f))
                        HeroDivider()
                        HeroCell(AppCtx.s(R.string.ledger_order_count_2), AppCtx.s(R.string.ledger_order_count, state.active.size), Modifier.weight(1f))
                    }
                }
            }
            }

            // ②.5 排期（2026-09-30 第二刀）
            // 手上还有几单、谁先交 —— 只看填了截止日的，按日期从近到远排，最多列 3 条。
            // 「记不全、排期乱」是接稿的人最头疼的两件事之一。
            val queue = state.active
                .filter { it.deadlineMillis != null }
                .sortedBy { it.deadlineMillis }
            // ⑦ 挤堆提示（2026-09-30 第三批）：这一周（含今天）要到期的有几单
            val crowded7 = queue.count { (it.daysLeft() ?: 99) in 0..7 }
            if (!showArchived && queue.isNotEmpty()) {
                item(key = "queue") {
                SoftCard(Modifier.padding(horizontal = 16.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            Terms.scheduleTitle(state.appMode),
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 14.sp,
                        )
                        Spacer(Modifier.width(8.dp))
                        Text(
                            AppCtx.s(R.string.ledger_order_count_value, Terms.handWord(state.appMode), queue.size),
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Spacer(Modifier.height(10.dp))
                    val head = queue.take(3)
                    head.forEachIndexed { i, c ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                "${i + 1}",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.width(18.dp),
                            )
                            Text(
                                c.artist.ifBlank { Terms.otherBlank(state.appMode) },
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(
                                c.title.ifBlank { AppCtx.s(R.string.common_no_content) },
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            Spacer(Modifier.width(8.dp))
                            val d = c.daysLeft()
                            Text(
                                when {
                                    c.status == CommissionStatus.DELIVERED -> AppCtx.s(R.string.ledger_delivered)
                                    d == null -> ""
                                    d < 0 -> AppCtx.s(R.string.ledger_overdue_days, -d)
                                    d == 0 -> AppCtx.s(R.string.notify_due_today)
                                    else -> AppCtx.s(R.string.notify_days_left, d)
                                },
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                                color = if (c.status != CommissionStatus.DELIVERED && d != null && d < 0)
                                            MaterialTheme.colorScheme.error
                                        else MaterialTheme.colorScheme.primary,
                            )
                        }
                        if (i < head.size - 1) Spacer(Modifier.height(8.dp))
                    }
                    if (queue.size > head.size) {
                        Spacer(Modifier.height(8.dp))
                        Text(
                            AppCtx.s(R.string.ledger_unlisted_orders, queue.size - head.size),
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    // ⑦ 挤堆提示：7 天内 ≥3 单就说一句（不新加字段，从现成截止日算）
                    if (crowded7 >= 3) {
                        Spacer(Modifier.height(10.dp))
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(Color(0xFFFF9F0A).copy(alpha = 0.12f))
                                .padding(horizontal = 10.dp, vertical = 7.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(
                                Icons.Outlined.Warning,
                                contentDescription = null,
                                tint = Color(0xFFFF9F0A),
                                modifier = Modifier.size(14.dp),
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(
                                AppCtx.s(R.string.ledger_week_crowded, crowded7),
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                                color = Color(0xFFB26A00),
                            )
                        }
                    }
                }
                }
            }

            // ③ 进行中 / 已归档（iOS 分段控件）+ 排序 + 多选
            item(key = "toolbar") {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (selecting) {
                    // ④ 多选中：这一排让位给「已选 N 条 / 全选 / 完成」
                    Text(
                        AppCtx.s(R.string.common_selected_count, picked.size),
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.weight(1f),
                    )
                    TextButton(onClick = {
                        if (picked.size == shown.size && shown.isNotEmpty()) {
                            picked.clear()
                        } else {
                            picked.clear()
                            picked.addAll(shown.map { it.id })
                        }
                    }) {
                        Text(
                            if (picked.size == shown.size && shown.isNotEmpty()) AppCtx.s(R.string.common_deselect_all) else AppCtx.s(R.string.common_select_all),
                            fontSize = 13.sp,
                        )
                    }
                    TextButton(onClick = {
                        selecting = false
                        picked.clear()
                    }) {
                        Text(AppCtx.s(R.string.common_done), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                    }
                } else {
                    SegmentedControl(
                        options = listOf(AppCtx.s(R.string.common_in_progress), AppCtx.s(R.string.common_archived)),
                        index = if (showArchived) 1 else 0,
                        modifier = Modifier.weight(1f),
                    ) { i -> showArchived = i == 1 }
                    SortButton(sort) { sort = it }
                    // ④ 多选入口（2026-10-01 加）
                    CircleIconButton(Icons.Outlined.Checklist, AppCtx.s(R.string.common_multi_select)) { selecting = true }
                }
            }
            }

            // ④ 进度筛选
            // ⚠️ 必须是**一排**（逸风 2026-09-29：「还是一排比较好看」）。
            // 外面那层 horizontalScroll 是兜底：真遇上比 320dp 还窄的怪屏能滑，而不是被硬切。
            item(key = "chips") {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 16.dp)
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                SlimChip(AppCtx.s(R.string.common_all), filter == null) { filter = null }
                CommissionStatus.entries.forEach { s ->
                    SlimChip(Terms.status(s, state.appMode), filter == s) { filter = if (filter == s) null else s }
                }
            }
            }

            // ⑤ 卡片们（不再自己开 LazyColumn —— 整页就是这一个）
            if (shown.isEmpty()) {
                item(key = "empty") {
                    EmptyHint(
                        when {
                            query.isNotBlank() -> AppCtx.s(R.string.common_no_results)
                            showArchived -> AppCtx.s(R.string.ledger_archive_empty)
                            else -> Terms.empty(state.appMode)
                        }
                    )
                }
            } else {
                    items(shown, key = { it.id }) { item ->
                        if (selecting) {
                            // ④ 多选时换成「带勾的卡片」：点一下 = 打勾，不进编辑
                            PickCard(
                                item = item,
                                mode = state.appMode,
                                checked = item.id in picked,
                                modifier = Modifier.padding(horizontal = 16.dp).animateItem(),
                                onClick = {
                                    if (item.id in picked) picked.remove(item.id) else picked.add(item.id)
                                },
                            )
                        } else {
                            CommissionCard(
                                item = item,
                                mode = state.appMode,
                                // 新增 / 删除 / 归档时，卡片是「滑进去 / 淡出来」而不是瞬间闪现
                                modifier = Modifier.padding(horizontal = 16.dp).animateItem(),
                                onEdit = { editing = item },
                                onArchive = { state.toggleArchive(item.id) },
                                onDelete = { pendingDelete = item },
                                // ② 分享这一单（2026-10-01 加）：生成一张卡，存相册或发出去
                                onShare = { shareItem = item },
                                // ③ 左滑推进一档；推到「已交付」→ ② 来一下小庆祝
                                onAdvance = {
                                    val next = CommissionStatus.entries.getOrNull(item.status.ordinal + 1)
                                    if (next != null) {
                                        state.upsert(item.copy(status = next))
                                        if (next == CommissionStatus.DELIVERED) celebrate = true
                                    }
                                },
                                onNudge = { nudgeItem = item },
                                // 退回一档（2026-10-01 加）：点错推进了能原路退回来。
                                // 退到「待报价」就没得退了 —— 但**不弹提示、不弹确认框**，
                                // 箭头自己灰掉就够了，别为这点小事打断人。
                                onRetreat = {
                                    val prev = CommissionStatus.entries.getOrNull(item.status.ordinal - 1)
                                    if (prev != null) state.upsert(item.copy(status = prev))
                                },
                            )
                        }
                    }
            }
            }
        }

        // ② 交付那一下的小庆祝（2026-09-30 第三批）
        //
        // ⚠️ 必须写在**这个 Box 里面**（ScreenSurface 本身就是个 Box）。
        //    一开始写在 ScreenSurface 外面 → 它被排到屏幕外，压根看不见：
        //    账本页装在 HorizontalPager 里，一页里多出第二个子元素，
        //    会被当成「横向的第二项」摆到第一项右边去（跑出屏幕）。
        CelebrateOverlay(
            show = celebrate,
            label = AppCtx.s(R.string.ledger_delivered),
            onDone = { celebrate = false },
        )

        // ④ 多选时底下浮出操作栏（2026-10-01 加）
        // ⚠️ 跟 CelebrateOverlay 一个道理，必须写在 ScreenSurface **里面** ——
        //    写在外面会被 HorizontalPager 当成「横向的第二项」摆到屏幕外去。
        AnimatedVisibility(
            visible = selecting,
            modifier = Modifier.align(Alignment.BottomCenter),
            enter = fadeIn(tween(180)) + slideInVertically(tween(240)) { it / 2 },
            exit = fadeOut(tween(120)) + slideOutVertically(tween(180)) { it / 2 },
        ) {
            BatchBar(
                count = picked.size,
                archivedView = showArchived,
                onArchive = {
                    val n = picked.size
                    state.archiveMany(picked.toList(), !showArchived)
                    toastNow(ctx, if (showArchived) AppCtx.s(R.string.ledger_restored_count, n) else AppCtx.s(R.string.ledger_archived_count, n))
                    selecting = false
                    picked.clear()
                },
                onDelete = { confirmDelete = true },
            )
        }
    }

    // ④ 批量删除：删了不可逆，先问一句
    if (confirmDelete) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text(AppCtx.s(R.string.ledger_delete_confirm, picked.size)) },
            text = { Text(AppCtx.s(R.string.ledger_delete_warning)) },
            confirmButton = {
                TextButton(onClick = {
                    state.deleteMany(picked.toList())
                    // 2026-10-03：事后那条「已删掉 N 条」的 Toast **撤了** ——
                    // 刚弹的确认框本身就是回话，再飘一条是重复；
                    // 而列表少了几条、多选栏收回去，眼睛看得见。
                    confirmDelete = false
                    selecting = false
                    picked.clear()
                }) {
                    Text(AppCtx.s(R.string.common_delete_2), color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmDelete = false }) { Text(AppCtx.s(R.string.common_never_mind)) }
            },
        )
    }

    // ④.1 单条删除：**一样先问一句**（2026-10-03 加）
    //     逸风「每个删除操作都要弹这个弹窗确认一遍」—— 以前卡片「⋮」里点删除是直接删的，
    //     只有批量那条路会问。现在三条路（单条 / 批量 / 清示例）统一。
    // ⚠️ 归档 / 放回**不弹**（逸风定：可逆的东西别多拦一步），那两处保留 Toast 当回话。
    pendingDelete?.let { target ->
        AlertDialog(
            onDismissRequest = { pendingDelete = null },
            title = { Text(AppCtx.s(R.string.ledger_delete_confirm, 1)) },
            text = { Text(AppCtx.s(R.string.ledger_delete_warning)) },
            confirmButton = {
                TextButton(onClick = {
                    state.delete(target.id)
                    pendingDelete = null
                }) {
                    Text(AppCtx.s(R.string.common_delete_2), color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingDelete = null }) { Text(AppCtx.s(R.string.common_never_mind)) }
            },
        )
    }

    // ①.1 清掉那两条示例：**也是删数据**，一样先问一句（2026-10-03 加）
    if (confirmClearSamples) {
        AlertDialog(
            onDismissRequest = { confirmClearSamples = false },
            title = { Text(AppCtx.s(R.string.ledger_clear_samples_confirm, demos.size)) },
            text = { Text(AppCtx.s(R.string.ledger_delete_warning)) },
            confirmButton = {
                TextButton(onClick = {
                    state.clearDemo()
                    confirmClearSamples = false
                }) {
                    Text(AppCtx.s(R.string.common_delete_2), color = MaterialTheme.colorScheme.error)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmClearSamples = false }) { Text(AppCtx.s(R.string.common_never_mind)) }
            },
        )
    }

    // ② 分享这一单（2026-10-01 加）：生成一张卡 → 系统分享面板
    shareItem?.let { item ->
        SingleShareDialog(
            item = item,
            mode = state.appMode,
            onDismiss = { shareItem = null },
            onShare = { bmp ->
                val intent = sharePng(ctx, bmp, "约稿账本-${item.artist.ifBlank { "这一单" }}.png")
                if (intent == null) {
                    toastNow(ctx, AppCtx.s(R.string.common_share_failed))
                } else {
                    ctx.startActivity(Intent.createChooser(intent, AppCtx.s(R.string.ledger_share_order)))
                }
                shareItem = null
            },
        )
    }

    if (creating) {
        EditSheet(
            original = null,
            mode = state.appMode,
            onDismiss = { creating = false },
            onSave = { state.upsert(it); creating = false },
            onAddPhoto = { state.addPhoto(it) },
            photoPath = { state.photoFile(it).absolutePath },
            // 新单子的水印起手值 = **最近一条填过水印的单子**（水印是每条一套，但不必每单重填一遍）
            watermarkSeed = state.modeItems.lastOrNull { it.wmText.isNotBlank() },
            // 常用语（2026-10-09 加，#7）：全局那一份，表单里点「插入常用语」时用
            phrases = state.phrases,
            // 名字候选 + 联系方式（2026-12-08 加）：当前模式、按时间新→旧
            knownNames = state.modeItems.sortedByDescending { it.dateMillis }.map { it.artist },
            contacts = state.contacts,
            onSaveContact = { name, text -> state.setContact(name, text) },
        )
    }

    editing?.let { item ->
        EditSheet(
            original = item,
            mode = state.appMode,
            onDismiss = { editing = null },
            onAddPhoto = { state.addPhoto(it) },
            photoPath = { state.photoFile(it).absolutePath },
            phrases = state.phrases,
            knownNames = state.modeItems.sortedByDescending { it.dateMillis }.map { it.artist },
            contacts = state.contacts,
            onSaveContact = { name, text -> state.setContact(name, text) },
            onSave = { new ->
                // ② 在表单里刚改成「已交付」→ 来一下小庆祝
                if (new.status == CommissionStatus.DELIVERED && item.status != CommissionStatus.DELIVERED) {
                    celebrate = true
                }
                state.upsert(new)
                editing = null
            },
        )
    }

    // ⑤ 催尾款 / 催交稿话术
    nudgeItem?.let { item ->
        NudgeSheet(
            c = item,
            mode = state.appMode,
            onDismiss = { nudgeItem = null },
            onCopied = { msg -> nudgeItem = null; toastNow(ctx, msg) },
        )
    }
}

@Composable
private fun HeroCell(label: String, value: String, modifier: Modifier) {
    val w = androidx.compose.ui.graphics.Color.White
    Column(modifier) {
        Text(label, fontSize = 11.sp, color = w.copy(alpha = 0.8f))
        Text(value, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = w, style = tnum)
    }
}

/** 排序：一个圆形按钮 + 下拉，当前选中的打勾 */
@Composable
private fun SortButton(sort: SortMode, onPick: (SortMode) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        CircleIconButton(Icons.Outlined.SwapVert, sort.label) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            SortMode.entries.forEach { s ->
                DropdownMenuItem(
                    text = { Text(s.label, fontSize = 14.sp) },
                    leadingIcon = {
                        if (s == sort) Icon(Icons.Outlined.Check, null, modifier = Modifier.size(18.dp))
                        else Spacer(Modifier.width(18.dp))
                    },
                    onClick = { onPick(s); open = false },
                )
            }
        }
    }
}

/**
 * 进度条左边/右边那颗小圆箭头（2026-10-01 加）。
 *
 * `enabled = false` 时不响应点击、颜色压淡 —— **但位置照样占着**，
 * 这样同一张卡片的箭头永远在同一个地方，闭着眼也不会点错。
 *
 * ⚠️ 2026-10-11 视觉减重：原来是「实心淡底 + 圈」的两枚圆片，跟进度条并排时
 *    两团圆斑比进度条还抢眼，整张卡显得吵。改成**无底的轻箭头**（按下才浮出一层
 *    很淡的底），进度条回到主角位。可点区域仍是 34dp、两侧位置不变，
 *    所以「不会点错」这条不受影响。
 */
@Composable
private fun StageArrow(
    forward: Boolean,
    enabled: Boolean,
    tint: Color,
    desc: String,
    onClick: () -> Unit,
) {
    val dim = MaterialTheme.colorScheme.onSurfaceVariant
    val fg = when {
        !enabled -> dim.copy(alpha = 0.35f)
        // 退回箭头压一档：推进才是主操作，两颗一样重会让卡片没有重心
        !forward -> tint.copy(alpha = 0.75f)
        else -> tint
    }
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val pressBg by androidx.compose.animation.animateColorAsState(
        targetValue = if (pressed && enabled) tint.copy(alpha = 0.10f) else Color.Transparent,
        animationSpec = androidx.compose.animation.core.tween(120),
        label = "arrowBg",
    )
    Box(
        Modifier
            .size(34.dp)
            .clip(CircleShape)
            .background(pressBg)
            .then(
                if (enabled) {
                    Modifier.clickable(
                        interactionSource = interaction,
                        indication = null,
                        onClick = onClick,
                    )
                } else {
                    Modifier
                },
            ),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            if (forward) Icons.Outlined.ArrowForward else Icons.AutoMirrored.Filled.ArrowBack,
            contentDescription = desc,
            tint = fg,
            modifier = Modifier.size(19.dp),
        )
    }
}

@Composable
private fun CommissionCard(
    item: Commission,
    mode: AppMode,
    modifier: Modifier = Modifier,
    onEdit: () -> Unit,
    onArchive: () -> Unit,
    onDelete: () -> Unit,
    onAdvance: () -> Unit,
    onRetreat: () -> Unit,
    onNudge: () -> Unit,
    onShare: () -> Unit,
) {
    var menu by remember { mutableStateOf(false) }
    // 推进的目标（最后一档没有下一档）
    val nextStatus = CommissionStatus.entries.getOrNull(item.status.ordinal + 1)
    SoftCard(modifier.fillMaxWidth(), onClick = onEdit) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AvatarBubble(item.artist.ifBlank { "？" }, size = 42.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(item.artist.ifBlank { Terms.otherBlank(mode) }, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
                Text(
                    item.title.ifBlank { AppCtx.s(R.string.common_no_content) },
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(top = 1.dp),
                )
            }
            StatusChip(item.status, mode = mode)
            Box {
                IconButton(onClick = { menu = true }, modifier = Modifier.size(32.dp)) {
                    Icon(
                        Icons.Outlined.MoreHoriz,
                        contentDescription = AppCtx.s(R.string.common_more),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(20.dp),
                    )
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    // ⑤ 催尾款 / 催交稿话术（2026-09-30 第三批）
                    DropdownMenuItem(
                        text = { Text(nudgeTitle(mode), fontSize = 14.sp) },
                        onClick = { menu = false; onNudge() },
                    )
                    // ② 分享这一单（2026-10-01 加）
                    // ⚠️ **不给图标** —— 这一列菜单里别的项都没有 leadingIcon，
                    //    只有它挂一个，看着不齐（逸风 2026-10-02：「太不和谐了」）。
                    DropdownMenuItem(
                        text = { Text(AppCtx.s(R.string.ledger_share_order), fontSize = 14.sp) },
                        onClick = { menu = false; onShare() },
                    )
                    DropdownMenuItem(
                        text = { Text(if (item.archived) AppCtx.s(R.string.ledger_unarchive) else AppCtx.s(R.string.common_archive), fontSize = 14.sp) },
                        onClick = { menu = false; onArchive() },
                    )
                    DropdownMenuItem(
                        text = { Text(AppCtx.s(R.string.common_delete_2), color = MaterialTheme.colorScheme.error, fontSize = 14.sp) },
                        onClick = { menu = false; onDelete() },
                    )
                }
            }
        }

        Spacer(Modifier.height(10.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            // ③ 推进进度 / **退回一档**（2026-10-01 加）
            //
            // ⚠️ 原计划做成「左滑推进」，实测**被这一页的左右切页抢掉了横向手势**
            //    （账本页是 HorizontalPager，横向拖动先到它那儿）。
            //    所以改成一对小箭头：左边退回、右边推进，不跟切页打架。
            //
            //    逸风 10/1：「建议出个推进进度返回的箭头，不然太容易误触了」
            //    —— 关键是**两颗一直都在**（没有上一档/下一档时灰着、点不动），
            //    位置固定才不会点错；只有一颗、还忽隐忽现的时候最容易按岔。
            StageArrow(
                forward = false,
                enabled = item.status.ordinal > 0,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                desc = AppCtx.s(R.string.ledger_revert_one),
                onClick = onRetreat,
            )
            // 箭头改成无底样式之后，图标跟进度条之间不用再留一个大缝（图标本身居中就带出内边距）
            Spacer(Modifier.width(4.dp))
            Box(Modifier.weight(1f)) { StageBar(item.status) }
            Spacer(Modifier.width(4.dp))
            StageArrow(
                forward = true,
                enabled = nextStatus != null,
                tint = statusColor(item.status),
                desc = if (nextStatus != null) AppCtx.s(R.string.ledger_advance_to, Terms.status(nextStatus, mode)) else AppCtx.s(R.string.ledger_last_stage),
                onClick = onAdvance,
            )
        }

        Spacer(Modifier.height(9.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            // 金额当主角（加粗放大），已付降成小字 —— 卡片第一眼先看到「多少钱」
            Text(
                money(item.total),
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.3).sp,
                style = tnum,
            )
            Spacer(Modifier.width(7.dp))
            Text(
                "${Terms.paid(mode)} ${money(item.deposit)}",
                fontSize = 12.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                style = tnum,
            )
            // 有参考图就在这一行尾巴上挂个小角标（没图什么都不画，布局一点不动）
            if (item.photos.isNotEmpty()) {
                Spacer(Modifier.width(9.dp))
                PhotoBadge(item.photos.size)
            }
            Spacer(Modifier.weight(1f))
            val dl = deadlineText(item)
            if (dl != null) {
                Text(
                    dl.first,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = if (dl.second) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant,
                    // 日期/天数也走等宽数字：列表里上下两张卡的「还剩 N 天」「2026-10-03」
                    // 口径一致，滚动时不会左右飘（钱早就用上了，日期一直是漏网的）
                    style = tnum,
                )
            } else {
                Text(dayText(item.dateMillis), fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, style = tnum)
            }
        }

        if (item.note.isNotBlank()) {
            Spacer(Modifier.height(8.dp))
            // 用图标代替 emoji：emoji 是彩色位图，跟整体线性圆角风格不搭
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Outlined.StickyNote2,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.75f),
                    modifier = Modifier.size(13.dp),
                )
                Spacer(Modifier.width(5.dp))
                Text(item.note, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

// MARK: - ④ 多选（2026-10-01 加）
//
// 单子攒多了，一条条进菜单去归档 / 删除太烦。
// 路径：分段控件那排点「清单」图标进多选 → 点卡片打勾 → 底下浮出操作栏。
// 多选时**不显示进度箭头、也不弹编辑表单** —— 免得打勾的手势跟它们打架。

@Composable
private fun PickCard(
    item: Commission,
    mode: AppMode,
    checked: Boolean,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    SoftCard(modifier.fillMaxWidth(), onClick = onClick) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            // 自己画那颗勾：Material 自带的 Checkbox 颜色跟这套设计不太搭
            Box(
                Modifier
                    .size(24.dp)
                    .clip(CircleShape)
                    .background(
                        if (checked) MaterialTheme.colorScheme.primary
                        else MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.12f)
                    ),
                contentAlignment = Alignment.Center,
            ) {
                if (checked) {
                    Icon(
                        Icons.Outlined.Check,
                        contentDescription = AppCtx.s(R.string.common_selected),
                        tint = MaterialTheme.colorScheme.onPrimary,
                        modifier = Modifier.size(15.dp),
                    )
                }
            }
            Spacer(Modifier.width(12.dp))
            AvatarBubble(item.artist.ifBlank { "？" }, size = 38.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    item.artist.ifBlank { Terms.otherBlank(mode) },
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 15.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    item.title.ifBlank { AppCtx.s(R.string.common_no_content) },
                    fontSize = 12.5.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(Modifier.width(8.dp))
            Text(money(item.total), fontSize = 15.sp, fontWeight = FontWeight.Bold, style = tnum)
        }
    }
}

/** 多选时底下浮出来的那条操作栏 */
@Composable
private fun BatchBar(
    count: Int,
    archivedView: Boolean,
    onArchive: () -> Unit,
    onDelete: () -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    Surface(
        color = cs.surface,
        shadowElevation = 12.dp,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(AppCtx.s(R.string.common_selected_count, count), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = onArchive, enabled = count > 0) {
                Icon(
                    if (archivedView) Icons.AutoMirrored.Filled.ArrowBack else Icons.Outlined.Archive,
                    contentDescription = null,
                    modifier = Modifier.size(17.dp),
                )
                Spacer(Modifier.width(5.dp))
                Text(if (archivedView) AppCtx.s(R.string.ledger_put_back) else AppCtx.s(R.string.common_archive), fontSize = 13.sp)
            }
            TextButton(onClick = onDelete, enabled = count > 0) {
                Icon(
                    Icons.Outlined.DeleteOutline,
                    contentDescription = null,
                    tint = cs.error,
                    modifier = Modifier.size(17.dp),
                )
                Spacer(Modifier.width(5.dp))
                Text(AppCtx.s(R.string.common_delete_2), fontSize = 13.sp, color = cs.error)
            }
        }
    }
}

// MARK: - ② 分享这一单（2026-10-01 加）
//
// 跟「年度报告」那张图一个路子：图片在手机上现画现出，不走网络、不要存储权限。

/**
 * 「分享这一单」：先把这张卡摆出来看一眼，点一下才生成图片去分享。
 */
@Composable
fun SingleShareDialog(
    item: Commission,
    mode: AppMode,
    onDismiss: () -> Unit,
    onShare: (android.graphics.Bitmap) -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    val scope = rememberCoroutineScope()
    val gl = rememberGraphicsLayer()
    val context = LocalContext.current

    Dialog(
        onDismissRequest = onDismiss,
        // 默认宽度太窄，装不下那张 300dp 的卡 —— 自己控宽
        properties = DialogProperties(usePlatformDefaultWidth = false),
    ) {
        Column(
            Modifier
                .widthIn(max = 340.dp)
                .clip(RoundedCornerShape(24.dp))
                .background(cs.surface)
                .padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            // 这块就是要拍下来的内容
            Box(Modifier.captureTo(gl)) {
                CommissionShareCard(item, mode)
            }
            Spacer(Modifier.height(14.dp))
            Button(
                onClick = {
                    scope.launch {
                        runCatching { gl.toImageBitmap().asAndroidBitmap().fillTransparentEdges() }
                            .onSuccess { onShare(it) }
                            .onFailure { e ->
                                android.util.Log.e("CommissionBook", "分享卡图片生成失败", e)
                                toastNow(context, AppCtx.s(R.string.stats_image_failed))
                            }
                    }
                },
                shape = RoundedCornerShape(16.dp),
                colors = ButtonDefaults.buttonColors(containerColor = cs.primary),
                modifier = Modifier.fillMaxWidth().height(48.dp),
            ) {
                Text(AppCtx.s(R.string.common_share_2), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            }
            Spacer(Modifier.height(4.dp))
            TextButton(onClick = onDismiss) { Text(AppCtx.s(R.string.common_done), fontSize = 13.sp) }
            Text(
                AppCtx.s(R.string.common_image_local_note),
                fontSize = 11.sp,
                color = cs.onSurfaceVariant,
            )
        }
    }
}

/** 那一张要发出去的卡：跟 iOS 版长得一模一样（冰蓝渐变 + 白字） */
@Composable
fun CommissionShareCard(item: Commission, mode: AppMode) {
    val w = Color.White
    Column(
        Modifier
            .width(300.dp)
            .clip(RoundedCornerShape(22.dp))
            // 主题颜色（2026-12-14）：分享卡那条渐变跟着色板走
            .background(Brush.verticalGradient(LocalPalette.current.cardGradient))
            .padding(20.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(AppCtx.s(R.string.ledger_title), fontSize = 13.sp, color = w.copy(alpha = 0.85f))
            Spacer(Modifier.weight(1f))
            Text(dayText(item.dateMillis), fontSize = 12.sp, color = w.copy(alpha = 0.85f))
        }

        Spacer(Modifier.height(20.dp))
        Text(
            item.artist.ifBlank { Terms.otherBlank(mode) },
            fontSize = 26.sp,
            fontWeight = FontWeight.Bold,
            color = w,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.height(4.dp))
        Text(
            item.title.ifBlank { AppCtx.s(R.string.common_no_content) },
            fontSize = 13.sp,
            color = w.copy(alpha = 0.88f),
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
        )

        Spacer(Modifier.height(18.dp))
        Row(verticalAlignment = Alignment.Bottom) {
            Text(money(item.total), fontSize = 34.sp, fontWeight = FontWeight.Bold, color = w, style = tnum)
            Spacer(Modifier.width(6.dp))
            Text(
                AppCtx.s(R.string.ledger_total_price),
                fontSize = 11.sp,
                color = w.copy(alpha = 0.7f),
                modifier = Modifier.padding(bottom = 6.dp),
            )
        }
        Text(
            "${Terms.paid(mode)} ${money(item.deposit)}  ·  ${Terms.unpaid(mode)} ${money(item.unpaid)}",
            fontSize = 12.sp,
            color = w.copy(alpha = 0.88f),
        )

        Spacer(Modifier.height(16.dp))
        // 进度条：四小格，走到哪亮到哪（跟页面上那条一模一样）
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            repeat(CommissionStatus.STAGE_COUNT) { i ->
                Box(
                    Modifier
                        .weight(1f)
                        .height(6.dp)
                        .clip(RoundedCornerShape(3.dp))
                        .background(if (i <= item.status.stageIndex) w else w.copy(alpha = 0.25f))
                )
            }
        }
        Spacer(Modifier.height(7.dp))
        Text(
            Terms.status(item.status, mode),
            fontSize = 12.5.sp,
            fontWeight = FontWeight.SemiBold,
            color = w,
        )

        item.deadlineMillis?.let {
            Spacer(Modifier.height(8.dp))
            Text(
                // 交付时段（2026-10-16 加）：有时段就缀在日期后面（「截止 2026-10-20 · 晚上」）
                if (item.slotKind == DeliverySlot.NONE) AppCtx.s(R.string.ledger_deadline, dayText(it))
                else AppCtx.s(R.string.ledger_deadline_slot, dayText(it), item.slotKind.label),
                fontSize = 11.5.sp,
                color = w.copy(alpha = 0.75f),
            )
        }
        if (item.note.isNotBlank()) {
            Spacer(Modifier.height(8.dp))
            Text(
                item.note,
                fontSize = 11.5.sp,
                color = w.copy(alpha = 0.78f),
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }

        Spacer(Modifier.height(16.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(AppCtx.s(R.string.ledger_slogan), fontSize = 11.sp, color = w.copy(alpha = 0.68f))
            Spacer(Modifier.weight(1f))
            Text(AppCtx.s(R.string.common_author), fontSize = 11.sp, fontWeight = FontWeight.SemiBold, color = w.copy(alpha = 0.68f))
        }
    }
}

// MARK: - 新增 / 编辑

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun EditSheet(
    original: Commission?,
    mode: AppMode,
    onDismiss: () -> Unit,
    onSave: (Commission) -> Unit,
    /**
     * 收下一张图（从系统图片选择器给的那个 uri）→ 返回落盘后的文件名。
     * 默认实现返回 null（= 收不了），这样别处想单独用这个表单也不会崩。
     */
    onAddPhoto: (android.net.Uri) -> String? = { null },
    /** 文件名 → 磁盘绝对路径（给缩略图解码用） */
    photoPath: (String) -> String = { "" },
    /**
     * 新单子的水印「起手值」（2026-10-07 加，方案 A）。
     *
     * 水印是**每条自己一套**，但让用户每建一单都重填一遍「筱晞 + 颜色」太累，
     * 所以新建时用**最近一条填过水印的单子**当模板（由调用方传进来）。
     * 传 null = 全默认（关、内容空、白、30%）。老单子（没有这几个字段）一律当「关」。

     */
    watermarkSeed: Commission? = null,
    /**
     * 常用语模板（2026-10-09 加，#7）。
     *
     * 传进来的是**全局那一份**（在设置 →「常用语」里增删），表单这边只读：
     * 写单时点一下「插入常用语」，把选中的那句接到备注末尾。
     * 默认空表 = 没存过常用语，那一行按钮就不显示（别给没这习惯的人多塞一颗按钮）。
     */
    phrases: List<String> = emptyList(),
    /**
     * 之前用过的名字（2026-12-08 加，逸风：「字段做成可输入可选择的组合框」）。
     *
     * 调用方给的是**当前模式**下、按时间新→旧排好的一串名字（买家模式给画师、
     * 画师模式给客户 —— 两拨人分开，混在一起只会选错）；这里只负责去重和按输入过滤。
     * 默认空表 = 没得挑（第一条单子），点箭头只会在列表里说一句「还没有用过的人」。
     */
    knownNames: List<String> = emptyList(),
    /** 名字 → 联系方式（2026-12-08 加）。跟 artistNotes 一个路数，按名字挂一本小册子。 */
    contacts: Map<String, String> = emptyMap(),
    /** 把联系方式写回去（名字, 内容）。空字符串 = 这个人没留联系方式，调用方负责删键。 */
    onSaveContact: (String, String) -> Unit = { _, _ -> },
) {

    var artist by remember { mutableStateOf(original?.artist ?: "") }
    var title by remember { mutableStateOf(original?.title ?: "") }
    var total by remember { mutableStateOf(original?.total?.let { trimNum(it) } ?: "") }
    var deposit by remember { mutableStateOf(original?.deposit?.let { trimNum(it) } ?: "") }
    var status by remember { mutableStateOf(original?.status ?: CommissionStatus.QUOTING) }
    var dateText by remember { mutableStateOf(dayText(original?.dateMillis ?: System.currentTimeMillis())) }
    var hasDeadline by remember { mutableStateOf(original?.deadlineMillis != null) }
    var deadlineStr by remember { mutableStateOf(original?.deadlineMillis?.let { dayText(it) } ?: "") }
    var note by remember { mutableStateOf(original?.note ?: "") }

    // 使用权等级（2026-10-09 加，#6）。老单子没有这个字段 → 未指定。
    var usage by remember { mutableStateOf(original?.usageRight ?: UsageRight.NONE) }
    // 交付时段（2026-10-16 加）：早 / 中 / 晚 —— 只跟截止日一起用。
    var slot by remember { mutableStateOf(original?.slotKind ?: DeliverySlot.NONE) }

    // 常用语选择弹窗（2026-10-09 加，#7）
    var showPhrasePicker by remember { mutableStateOf(false) }

    // ─── 名字组合框（2026-12-08 加，逸风：「可输入可选择的组合框」）─────────────
    //
    //  · 点右边箭头 → 弹出「最近用过的 5 个人」（按最后一次下单时间排）
    //  · 直接在框里打字 → 列表**实时筛选**（全表筛，不只 5 个）
    //  · 打的名字列表里没有 → 底部出现「+ 新建联系人「xxx」」，点一下就是「就用这个新名字」
    //  · 名字定了以后展开「补充联系方式」——顺手把这人的 QQ / 微信 记下来
    var nameMenuOpen by remember { mutableStateOf(false) }
    var contactOpen by remember { mutableStateOf(false) }
    val typedName = artist.trim()

    // 候选：去重不分大小写（Sora / sora 当同一个人，留新的那种写法）
    val allNames: List<String> = remember(knownNames) {
        val seen = HashSet<String>()
        val out = ArrayList<String>()
        knownNames.forEach { raw ->
            val n = raw.trim()
            if (n.isNotEmpty() && seen.add(n.lowercase())) out.add(n)
        }
        out
    }
    // 打字时：包含这段字的所有人（打= 自己就不重复列了）
    val nameMatches: List<String> = remember(typedName, allNames) {
        if (typedName.isEmpty()) allNames
        else allNames.filter { it.contains(typedName, ignoreCase = true) && !it.equals(typedName, ignoreCase = true) }
    }
    // 空框 → 最近 5 个；打字 → 最多 8 个匹配
    val menuNames: List<String> = if (typedName.isEmpty()) nameMatches.take(5) else nameMatches.take(8)
    // 打的名字正好就是名单里那个人 → 别再说「没有这个人」（那样自相矛盾）
    val exactNameMatch = allNames.any { it.equals(typedName, ignoreCase = true) }
    val isNewName = typedName.isNotEmpty() && !exactNameMatch
    // 「没有这个人 / 还没用过」这句提示：列表空着且不是「已经打成名单里那个人」
    val showEmptyHint = menuNames.isEmpty() && !exactNameMatch
    // 整个模式下一单都没有 → 菜单里说「还没有用过的人」，而不是「没找到」（两种情况话不一样）
    val otherNamesEmpty = allNames.isEmpty()

    // 联系方式：跟着名字走 —— 但**不能一刀切重来**。
    //
    // ⚠️⚠️ 2026-12-31 修（跟 iOS 版同一个 bug，逸风报的「存了联系方式过一段时间会消失」）：
    //    原来是 `remember(typedName)` —— typedName 一变这个 state 就重建成「新名字那一份」，
    //    用户刚填的那串当场被清空（补个空格、删一个字再打回、点候选里同名那一项都会触发），
    //    而下面那个 DisposableEffect 又因为「两边都是空」直接跳过 → 压根没写进 store。
    //    ⇒ 现在自己管「名字换人」这件事：先写回上一个人，再决定新名字该显示什么。
    var contactText by remember { mutableStateOf(contactLookup(contacts, typedName)) }
    var lastContactName by remember { mutableStateOf(typedName) }
    LaunchedEffect(typedName) {
        val oldName = lastContactName
        if (oldName == typedName) return@LaunchedEffect
        lastContactName = typedName
        // 只有「认得的人」才写回 —— 打字打一半的「阿」「阿蓝」不能被当成一个人存进去
        val oldKnown = allNames.any { it.equals(oldName, ignoreCase = true) } ||
            contactLookup(contacts, oldName).isNotBlank()
        if (oldName.isNotEmpty() && oldKnown) onSaveContact(oldName, contactText.trim())
        val fresh = contactLookup(contacts, typedName)
        when {
            // 新名字有记录 → 换成他那份
            fresh.isNotBlank() -> contactText = fresh
            // 刚才显示的是别人的 → 清掉（不能留在新名字上）
            contactLookup(contacts, oldName).isNotBlank() -> contactText = ""
            // 否则：原本也没记录（= 用户正在给新名字填）→ **保留他刚打的字**
        }
    }
    // 名字有留过联系方式、或者刚打了个新名字 → 默认展开，省一次点击
    val hasContact = contactLookup(contacts, typedName).isNotBlank()

    // 退出时兜底写一次（点保存会写、用户点取消/下划关掉也写）——
    // 联系方式是**按人记**的，不该因为「这单没建成」就丢掉
    DisposableEffect(typedName, contactText) {
        onDispose {
            if (typedName.isNotEmpty() && contactText.trim() != contactLookup(contacts, typedName).trim()) {
                onSaveContact(typedName, contactText.trim())
            }
        }
    }

    // 日期选择器（2026-10-05 逸风要求：下单日期、截止日期都点选，不手打）
    var showDatePicker by remember { mutableStateOf(false) }
    var showDeadlinePicker by remember { mutableStateOf(false) }

    // 参考图（2026-10-03 加）
    //
    // ⚠️ 这里存的是**文件名**，图在本体收下的那一刻就已经落盘了（见 [Store.savePhotoFrom]）。
    //    「先收图、再点保存」这个顺序是故意的：表单里能立刻看到缩略图（不然点了加图
    //    什么都没发生，像坏了）；代价是中途取消会留下一张没人引用的图 ——
    //    那些孤儿图会在下一次存盘时被 [AppState.persist] 顺手清掉。
    var photos by remember { mutableStateOf(original?.photos ?: emptyList()) }
    var viewerAt by remember { mutableStateOf<Int?>(null) }

    // 参考图水印（2026-10-07 加，方案 A：**每条自己一套**）。
    // 新单子取「最近填过水印的那一条」当起手值（见 watermarkSeed 的注释），
    // 老单子没有这几个字段 → 全默认 = 关，升级上来不会突然冒水印。
    val wmSeed = original ?: watermarkSeed
    var wmOn by remember { mutableStateOf(wmSeed?.wmOn ?: false) }
    var wmText by remember { mutableStateOf(wmSeed?.wmText ?: "") }
    var wmColor by remember { mutableStateOf(wmSeed?.wmColorArgb ?: Watermark.DEFAULT_COLOR) }
    // ⚠️ 2026-12-09 修（逸风：新建单子一打开水印，不透明度总是 80%）：
    //    `wmSeed` 是「最近一条填过水印的单子」，以前这里**原样照抄**它的不透明度。
    //    他那几条老单子存的是 80%，而现在的推荐区间是 正常 20–40 / 正片叠底 50–70 ——
    //    于是每新建一单都从 80% 起，只有手动切一次混合模式才会被 snapToRecommended 拉回来。
    //    改法：**起手值先落进推荐区间**再给（区间按那一条自己的混合模式算）。
    //    ⚠️ 编辑老单子（original != null）保持原样不动 —— 那是那一单真实存着的值，
    //       静默改成 30% 等于悄悄改了人家已经交付出去的图。
    var wmPercent by remember {
        val seeded = wmSeed?.wmPercent ?: Watermark.DEFAULT_PERCENT
        val seededBlend = wmSeed?.wmBlend ?: WatermarkBlend.NORMAL
        mutableStateOf(
            if (original == null) Watermark.snapToRecommended(seeded, seededBlend) else seeded
        )
    }
    // 混合模式（2026-12-07 加）：老单子没这个字段 → 默认「正常」，观感一个字不变
    var wmBlend by remember { mutableStateOf(wmSeed?.wmBlend ?: WatermarkBlend.NORMAL) }
    // 字号刻度 / 倾斜角（2026-12-14 加的高级选项）：老单子没这两个字段 → 默认 24 / 45°
    var wmSize by remember { mutableStateOf(wmSeed?.wmSize ?: Watermark.DEFAULT_SIZE) }
    var wmAngle by remember { mutableStateOf(wmSeed?.wmAngle ?: Watermark.DEFAULT_ANGLE) }
    // 高级选项默认收起 —— 字号/角度是「调一次就定下来」的东西，全摊开会把这一节拉得很长
    var wmAdvancedOpen by remember { mutableStateOf(false) }
    val ctx = LocalContext.current
    var showColorPicker by remember { mutableStateOf(false) }
    var picking by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    // 系统自带的图片选择器：**不要相册权限**，用户挑哪张才把哪张给我（见 Photos 顶部注释）。
    // 一次能挑好几张（上限就是 6 张那个数），不用一张一张加。
    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.PickMultipleVisualMedia(Photos.MAX_COUNT)
    ) { uris ->
        if (uris.isEmpty()) return@rememberLauncherForActivityResult
        picking = true
        scope.launch {
            // 压缩是 CPU 活，挪到 IO 线程去 —— 6 张图在主线程解会把表单卡住
            val added = withContext(Dispatchers.IO) {
                uris.take(Photos.MAX_COUNT - photos.size).mapNotNull { onAddPhoto(it) }
            }
            photos = photos + added.map { Photo(it) }
            picking = false
        }
    }

    val fieldShape = RoundedCornerShape(14.dp)

    // 🔧 2026-09-30 修：逸风报「设置截止日期的时候 Sheet 会自动下滑，看不见截止日期」。
    //
    // 两个原因叠在一起：
    //   ① `ModalBottomSheet` 默认**允许停在半截**（partially expanded）。这张单子有十来行，
    //      半截状态下底部那几行（截止日期、备注、按钮）正好在屏幕外面；
    //      一交互它还会自己回落到半截位置 —— 看着就像「Sheet 自己往下滑」。
    //      → `skipPartiallyExpanded = true`：一弹出来就占满，不再有半截那个位置。
    //   ② 整列**没有滚动**，被挡住的字段是真够不着。
    //      → `verticalScroll`：够不着就滑。
    //      → `imePadding`：键盘顶上来时把内容抬起来，别让键盘盖住正填的那一格。
    val sheetState = androidx.compose.material3.rememberModalBottomSheetState(skipPartiallyExpanded = true)

    androidx.compose.material3.ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .imePadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                if (original == null) {
                    if (mode == AppMode.BUYER) AppCtx.s(R.string.ledger_new_commission) else AppCtx.s(R.string.ledger_new_gig)
                } else {
                    if (mode == AppMode.BUYER) AppCtx.s(R.string.ledger_edit_commission) else AppCtx.s(R.string.artist_edit_commission)
                },
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
            )

            // ─── 名字：可输入 + 可选择（2026-12-08 加）──────────────────────────
            //
            // ⚠️ 2026-12-08 修（逸风报「每输入一个字就顶掉输入法」）：
            //    原来这里是 `DropdownMenu` —— 它是个 **会抢焦点的 Popup**。
            //    框里每敲一个字它就重新弹一次、把焦点从输入框抢走 → 输入法自动收起，
            //    下一个字又得点一次框，根本没法打字。
            //    改成**贴在输入框下面的内联卡片**：不抢焦点、输入法一直开着，
            //    跟 iOS 那版（Form 里的 Section 列表）行为也一致。
            OutlinedTextField(
                artist,
                { artist = it },
                label = { Text(Terms.other(mode)) },
                singleLine = true,
                shape = fieldShape,
                trailingIcon = {
                    TextButton(onClick = { nameMenuOpen = !nameMenuOpen }) {
                        Text(if (nameMenuOpen) "▲" else "▼", fontSize = 13.sp)
                    }
                },
                modifier = Modifier.fillMaxWidth(),
            )

            // 候选列表：点箭头露出来，或者一开始打字就自己出来（框里一有字就显示）
            if (nameMenuOpen || typedName.isNotEmpty()) {
                Column(
                    Modifier
                        .fillMaxWidth()
                        .clip(fieldShape)
                        .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
                        .padding(vertical = 6.dp),
                ) {
                    Text(
                        AppCtx.s(R.string.form_recent_people),
                        fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 4.dp),
                    )
                    if (showEmptyHint) {
                        Text(
                            AppCtx.s(if (otherNamesEmpty) R.string.form_no_people_yet else R.string.form_no_match),
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp),
                        )
                    }
                    // 最多 8 行：再多人就往上滑，别把整个表单顶出去
                    Column(
                        Modifier
                            .heightIn(max = 260.dp)
                            .verticalScroll(rememberScrollState()),
                    ) {
                        menuNames.forEach { n ->
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        artist = n
                                        contactText = contactLookup(contacts, n)
                                        nameMenuOpen = false
                                        contactOpen = true
                                    }
                                    .padding(horizontal = 14.dp, vertical = 9.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Icon(
                                    Icons.Outlined.Person,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(18.dp),
                                )
                                Column(Modifier.padding(start = 10.dp)) {
                                    Text(n, fontSize = 15.sp)
                                    if (contactLookup(contacts, n).isNotBlank()) {
                                        Text(
                                            contactLookup(contacts, n),
                                            fontSize = 11.sp,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 1,
                                        )
                                    }
                                }
                            }
                        }
                        // 名单里没有这个名字 → 就用这个新名字（不用专门跑去建档）
                        if (isNewName) {
                            HorizontalDivider()
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        nameMenuOpen = false
                                        contactOpen = true
                                    }
                                    .padding(horizontal = 14.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Icon(
                                    Icons.Outlined.Add,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.size(18.dp),
                                )
                                Text(
                                    AppCtx.s(
                                        if (mode == AppMode.BUYER) R.string.form_new_artist
                                        else R.string.form_new_client,
                                        typedName
                                    ),
                                    fontSize = 15.sp,
                                    color = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.padding(start = 10.dp),
                                )
                            }
                        }
                    }
                }
            }

            // 联系方式（2026-12-08 加）：名字定了才出现 —— 没名字不知道挂给谁。
            // 默认收起，选完人／打了新名字自动展开，省一次点击。
            if (typedName.isNotEmpty()) {
                TextButton(
                    onClick = { contactOpen = !contactOpen },
                    contentPadding = PaddingValues(horizontal = 2.dp, vertical = 0.dp),
                ) {
                    Text(
                        (if (hasContact) "✓ " else "+ ") + AppCtx.s(R.string.form_add_contact),
                        fontSize = 13.sp,
                    )
                }
                if (contactOpen) {
                    OutlinedTextField(
                        contactText,
                        { contactText = it },
                        label = { Text(AppCtx.s(R.string.form_contact_hint)) },
                        singleLine = false,
                        maxLines = 3,
                        shape = fieldShape,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }
            OutlinedTextField(title, { title = it }, label = { Text(AppCtx.s(R.string.ledger_content_hint)) }, singleLine = true, shape = fieldShape, modifier = Modifier.fillMaxWidth())

            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedTextField(
                    total, { total = cleanMoneyInput(it) }, label = { Text(AppCtx.s(R.string.ledger_total_price)) }, singleLine = true,
                    // 2026-10-16：原来是 KeyboardType.Number —— **数字键盘上没有小数点键**，
                    // 所以「¥8.75」根本敲不进去（逸风报的同一批 bug，iOS 3.9.28 已修，
                    // 这边同一套字段同一个毛病）。改 Decimal，输入再走 cleanMoneyInput 清洗。
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    shape = fieldShape,
                    modifier = Modifier.weight(1f),
                )
                OutlinedTextField(
                    deposit, { deposit = cleanMoneyInput(it) }, label = { Text(Terms.paid(mode)) }, singleLine = true,
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                    shape = fieldShape,
                    modifier = Modifier.weight(1f),
                )
            }

            Text(AppCtx.s(R.string.ledger_status), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            // 同账本页：一排。这里只有 4 个按钮，更宽裕
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                CommissionStatus.entries.forEach { s ->
                    SlimChip(Terms.status(s, mode), status == s) { status = s }
                }
            }

            // 使用权等级（2026-10-09 加，#6）。
            //
            // 摆这儿而不是塞进备注：这是**一条能搜、能筛的硬信息** ——
            // 「这张图到底能不能商用」在圈里最容易吵，写成一句话躺在备注里就等于没有。
            // 样式跟上面「进度」一样：一排胶囊，横向够不着就滑。
            Text(AppCtx.s(R.string.usage_label), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(
                Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                UsageRight.entries.forEach { u ->
                    SlimChip(u.label, usage == u) { usage = u }
                }
            }
            Text(
                AppCtx.s(R.string.usage_hint),
                fontSize = 11.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.75f),
            )

            // 2026-10-05（3.5.36）逸风要求：日期不再手打，点一下弹日期选择器。
            // ⚠️ 存的还是 "yyyy-MM-dd" 这根字符串（数据格式一点没动），
            //    只是**填它的方式**从键盘换成选择器 —— 见 Ui.kt 的 PickerField。
            PickerField(
                label = AppCtx.s(R.string.ledger_order_date),
                value = dateText,
                icon = Icons.Outlined.CalendarMonth,
                onClick = { showDatePicker = true },
            )

            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Switch(checked = hasDeadline, onCheckedChange = {
                    hasDeadline = it
                    if (it && deadlineStr.isBlank()) {
                        deadlineStr = dayText(System.currentTimeMillis() + 7L * 86_400_000L)
                        // 刚打开就给默认「一周后」，顺手把选择器弹出来 ——
                        // 打开截止日开关的人，下一步十有八九就是挑个日子，省一次点击。
                        showDeadlinePicker = true
                    }
                })
                Text(AppCtx.s(R.string.ledger_set_deadline), fontSize = 14.sp)
            }
            if (hasDeadline) {
                PickerField(
                    label = AppCtx.s(R.string.ledger_deadline_2),
                    value = deadlineStr,
                    icon = Icons.Outlined.CalendarMonth,
                    onClick = { showDeadlinePicker = true },
                )
                // 交付时段（2026-10-16 加，逸风要的「早 / 中 / 晚交付时间段」）。
                // 摆在「有截止日期」里面：**没截止日就不该问时段**（问了也没意义）。
                // 样式跟上面的「使用权」一样：一排胶囊，横向够不着就滑。
                Text(AppCtx.s(R.string.slot_label), fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(
                    Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    DeliverySlot.entries.forEach { s ->
                        SlimChip(s.label, slot == s) { slot = s }
                    }
                }
            }

            // 常用语（2026-10-09 加，#7）：有存过才显示这一行按钮。
            // 按钮摆在备注框**上面**、靠右 —— 先看见「可以插一句」，再写。
            if (phrases.isNotEmpty()) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    TextButton(onClick = { showPhrasePicker = true }) {
                        Icon(
                            Icons.Outlined.Checklist,
                            contentDescription = null,
                            modifier = Modifier.width(18.dp).height(18.dp),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(AppCtx.s(R.string.phrase_insert), fontSize = 13.sp)
                    }
                }
            }

            OutlinedTextField(
                note, { note = it }, label = { Text(AppCtx.s(R.string.ledger_note_hint)) },
                shape = fieldShape,
                modifier = Modifier.fillMaxWidth(),
            )

            // 参考图（2026-10-03 加，逸风要的「买家约稿的时候可以添加图片」）
            Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        AppCtx.s(R.string.photos_section),
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.width(6.dp))
                    if (photos.isNotEmpty()) {
                        Text(
                            AppCtx.s(R.string.photos_count, photos.size, Photos.MAX_COUNT),
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f),
                        )
                    }
                }
                PhotoStrip(
                    items = photos,
                    pathFor = photoPath,
                    onAdd = {
                        picker.launch(
                            PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                        )
                    },
                    onRemove = { name -> photos = photos.filterNot { it.name == name } },
                    onOpen = { i -> viewerAt = i },
                )
                PhotoHint(
                    if (picking) AppCtx.s(R.string.photos_working)
                    else if (photos.size >= Photos.MAX_COUNT) AppCtx.s(R.string.photos_max_reached, Photos.MAX_COUNT)
                    else AppCtx.s(R.string.photos_hint)
                )
            }

            // 参考图水印（2026-10-07 加，方案 A：每条自己一套）。
            //
            // 样式照着「截止日期」那一行来：**一行开关，开了才展开下面的设置**。
            // ⚠️ 摆在「参考图」正下方而不是设置页：水印是**跟图走**的，
            //    加图那一下顺手决定加不加，最顺；设置页那个位置留给"全局长相"的话
            //    会跟「每条一套」打架（他 2026-10-07 拍板要的就是每条一套）。
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Switch(checked = wmOn, onCheckedChange = { wmOn = it })
                Text(AppCtx.s(R.string.wm_toggle), fontSize = 14.sp)
            }
            if (wmOn) {
                OutlinedTextField(
                    wmText,
                    { v ->
                        // 字数上限 20（2026-12-14 筱樾：「水印输入内容上限为20字，超出时给出 Toast 提示」）
                        if (v.length > Watermark.MAX_TEXT) {
                            wmText = v.take(Watermark.MAX_TEXT)
                            toastNow(ctx, AppCtx.s(R.string.wm_text_too_long))
                        } else {
                            wmText = v
                        }
                    },
                    // ⚠️ 空着就是空着 —— 这只是**提示语**（他明确要求「默认提示文字为请输入内容」），
                    //    不是预填内容。内容空着 = 不加印（下面会提示一句）。
                    placeholder = { Text(AppCtx.s(R.string.wm_text_hint)) },
                    label = { Text(AppCtx.s(R.string.wm_text_label)) },
                    singleLine = true,
                    shape = fieldShape,
                    modifier = Modifier.fillMaxWidth(),
                )

                // 颜色：点一行弹取色器（安卓没有系统取色器 → 自绘的那个，见 ColorPickerDialog）
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(fieldShape)
                        .clickable { showColorPicker = true }
                        .padding(horizontal = 12.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(AppCtx.s(R.string.wm_color_label), fontSize = 14.sp)
                    Spacer(Modifier.weight(1f))
                    Text(
                        Watermark.toHex(wmColor),
                        fontSize = 13.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.width(8.dp))
                    Box(
                        Modifier
                            .size(22.dp)
                            .clip(CircleShape)
                            .background(Color(wmColor))
                            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, CircleShape)
                    )
                }

                // 混合模式（2026-12-07 加，群里 星辉Xinghui 提的「正常 / 正片叠底」）。
                // 两颗 FilterChip 就够了 —— 只有两档，不值得再拉一个对话框。
                Text(AppCtx.s(R.string.wm_blend_label), fontSize = 14.sp)
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(
                        WatermarkBlend.NORMAL to R.string.wm_blend_normal,
                        WatermarkBlend.MULTIPLY to R.string.wm_blend_multiply,
                    ).forEach { (b, labelRes) ->
                        FilterChip(
                            selected = wmBlend == b,
                            onClick = { wmBlend = b; wmPercent = Watermark.snapToRecommended(wmPercent, b) },
                            label = { Text(AppCtx.s(labelRes), fontSize = 13.sp) },
                        )
                    }
                }
                // 说明 + 推荐区间（2026-12-08 定版）：
                //  · 正片叠底是 `底 × 上层 / 255`，白色乘上去等于没画 → 颜色太浅要提醒换深色
                //  · 两档各标一个推荐不透明度区间（筱樾：「标注推荐透明度区间」）
                if (wmBlend == WatermarkBlend.MULTIPLY && Watermark.needsDarkerColorForMultiply(wmColor)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(
                            Icons.Outlined.Warning,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.tertiary,
                            modifier = Modifier.size(16.dp),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            AppCtx.s(R.string.wm_blend_light_warn),
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.tertiary,
                        )
                    }
                }

                // 推荐不透明度区间（2026-12-08 加，筱樾：「标注推荐透明度区间」）
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(
                        Icons.Outlined.Star,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.outline,
                        modifier = Modifier.size(16.dp),
                    )
                    Spacer(Modifier.width(6.dp))
                    Text(
                        AppCtx.s(
                            if (wmBlend == WatermarkBlend.MULTIPLY) R.string.wm_rec_multiply
                            else R.string.wm_rec_normal
                        ),
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.outline,
                    )
                }

                // 判断那句话（2026-12-08 加，筱樾：「把判断那句话也写进 App」）
                PhotoHint(AppCtx.s(R.string.wm_guide))

                // 不透明度：滑块 + 右边把数值写出来（逸风：「滑块或者数值」→ 两个都给，
                // 拖着看效果、也能一眼读到具体是百分之几）
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(AppCtx.s(R.string.wm_alpha_label), fontSize = 14.sp)
                    Spacer(Modifier.width(10.dp))
                    Slider(
                        value = wmPercent.toFloat(),
                        onValueChange = { wmPercent = it.roundToInt() },
                        valueRange = Watermark.MIN_PERCENT.toFloat()..Watermark.MAX_PERCENT.toFloat(),
                        modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(6.dp))
                    Text(
                        "$wmPercent%",
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier.width(42.dp),
                    )
                }

                // 小样：灰底上盖一层真水印（跟看图页、分享出去那套是同一个函数）
                WmPreviewCard(
                    text = wmText.trim(), colorArgb = wmColor, percent = wmPercent,
                    blend = wmBlend, size = wmSize, angle = wmAngle
                )
                // 高级选项（2026-12-14 加，筱樾：「新增高级选项，里面是字号调节与倾斜角度控制」）
                // 默认收起；展开后小样就在上面，拖滑块时所见即所得。
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(fieldShape)
                        .clickable { wmAdvancedOpen = !wmAdvancedOpen }
                        .padding(horizontal = 4.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Icon(
                        Icons.Outlined.ChevronRight,
                        contentDescription = null,
                        // 收着箭头朝右、展开朝下 —— ExpandLess/ExpandMore 在图标库里不一定有，
                        // 直接用已有的 ChevronRight 转 90° 最省事
                        modifier = Modifier
                            .size(18.dp)
                            .rotate(if (wmAdvancedOpen) 90f else 0f),
                    )
                    Spacer(Modifier.width(6.dp))
                    Text(AppCtx.s(R.string.wm_advanced), fontSize = 14.sp)
                }
                if (wmAdvancedOpen) {
                    // 字号 12…72，默认 24
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(AppCtx.s(R.string.wm_size_label), fontSize = 14.sp)
                        Spacer(Modifier.width(10.dp))
                        Slider(
                            value = wmSize.toFloat(),
                            onValueChange = { wmSize = it.roundToInt() },
                            valueRange = Watermark.MIN_SIZE.toFloat()..Watermark.MAX_SIZE.toFloat(),
                            modifier = Modifier.weight(1f),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "$wmSize",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.width(34.dp),
                        )
                    }
                    // 倾斜角 0…360，默认 45
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(AppCtx.s(R.string.wm_angle_label), fontSize = 14.sp)
                        Spacer(Modifier.width(10.dp))
                        Slider(
                            value = wmAngle,
                            onValueChange = { wmAngle = it },
                            valueRange = Watermark.MIN_ANGLE..Watermark.MAX_ANGLE,
                            modifier = Modifier.weight(1f),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "${wmAngle.roundToInt()}°",
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.width(44.dp),
                        )
                    }
                    // 快捷角度：0° / 45° / 90°（筱樾：「最好能提供一个快捷选择」）
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            AppCtx.s(R.string.wm_quick_angle),
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Spacer(Modifier.width(8.dp))
                        Watermark.QUICK_ANGLES.forEach { a ->
                            FilterChip(
                                selected = wmAngle.roundToInt() == a.roundToInt(),
                                onClick = { wmAngle = a },
                                label = { Text("${a.roundToInt()}°", fontSize = 13.sp) },
                            )
                            Spacer(Modifier.width(6.dp))
                        }
                    }
                    PhotoHint(AppCtx.s(R.string.wm_advanced_hint))
                }
                PhotoHint(
                    if (wmText.isBlank()) AppCtx.s(R.string.wm_empty_hint)
                    else AppCtx.s(R.string.wm_hint)
                )
            }

            Spacer(Modifier.height(2.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                TextButton(onClick = onDismiss, modifier = Modifier.weight(1f)) { Text(AppCtx.s(R.string.common_cancel), fontSize = 15.sp) }
                Button(
                    onClick = {
                        val c = (original ?: Commission()).copy(
                            artist = artist.trim(),
                            title = title.trim(),
                            total = total.toDoubleOrNull() ?: 0.0,
                            deposit = deposit.toDoubleOrNull() ?: 0.0,
                            status = status,
                            dateMillis = parseDay(dateText) ?: (original?.dateMillis ?: System.currentTimeMillis()),
                            deadlineMillis = if (hasDeadline) parseDay(deadlineStr) else null,
                            note = note.trim(),
                            // 新单归当前模式；编辑老单时保持它原来的归属
                            mode = original?.mode ?: mode.key,
                            photos = photos,
                            // 参考图水印（2026-10-07）：这一单自己带一套
                            wmOn = wmOn,
                            wmText = wmText.trim(),
                            wmColorArgb = wmColor,
                            wmPercent = wmPercent,
                            wmBlend = wmBlend,
                            wmSize = wmSize,
                            wmAngle = wmAngle,
                            // 使用权等级（2026-10-09 加，#6）：存的是 key（英文小写），跟语言无关
                            usage = usage.key,
                            // 交付时段（2026-10-16 加）：存 key（英文小写，跟 iOS 一致）。
                            // 没截止日 → 强制 none，不留「没日期只有时段」这种怪状态。
                            slot = if (hasDeadline) slot.key else DeliverySlot.NONE.key,
                        )
                        onSave(c)
                    },
                    shape = RoundedCornerShape(14.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.primary),
                    modifier = Modifier.weight(2f).height(48.dp),
                ) { Text(AppCtx.s(R.string.common_save), fontWeight = FontWeight.SemiBold, fontSize = 15.sp) }
            }
        }
    }

    // 看大图（点缩略图进来，整屏、能左右翻、底下能给这张写说明）
    viewerAt?.let { start ->
        PhotoViewer(
            items = photos,
            startIndex = start,
            pathFor = photoPath,
            onDismiss = { viewerAt = null },
            // 这一单的水印（开关没开 / 内容空着 → null，看图页就什么都不盖）
            watermark = if (Watermark.active(wmOn, wmText)) {
                Watermark.styleOf(wmText.trim(), wmColor, wmPercent, wmBlend, wmSize, wmAngle)
            } else {
                null
            },
        )
    }

    // 常用语选择（2026-10-09 加，#7）：点一条 → 接到备注末尾（原来是空的就直接等于那句）。
    // ⚠️ 用**追加**不是覆盖：备注里往往已经写了这条单子特有的要求，
    //    插一句常用语不该把那句话冲掉。
    if (showPhrasePicker) {
        AlertDialog(
            onDismissRequest = { showPhrasePicker = false },
            title = { Text(AppCtx.s(R.string.phrase_insert)) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    phrases.forEach { p ->
                        Text(
                            p,
                            fontSize = 14.sp,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    val base = note.trimEnd()
                                    note = if (base.isEmpty()) p else "$base\n$p"
                                    showPhrasePicker = false
                                }
                                .padding(vertical = 11.dp),
                        )
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { showPhrasePicker = false }) { Text(AppCtx.s(R.string.common_cancel)) }
            },
        )
    }

    // 取色器（2026-10-07 加）。安卓没有系统取色器，这是自绘的那个，见 ColorPickerDialog。
    if (showColorPicker) {
        ColorPickerDialog(
            initialArgb = wmColor,
            onPick = {
                wmColor = it
                showColorPicker = false
            },
            onDismiss = { showColorPicker = false },
        )
    }

    // 日期选择器（下单日期 / 截止日期共用同一个对话框，用是哪一边来决定写回哪个变量）
    //
    // ⚠️ `rememberDatePickerState` 的 initial 只在**进入组合**那一刻取一次；
    //    对话框一关就退出组合，下次再开又会拿当时最新的值当初始值 —— 正好要的效果。
    if (showDatePicker || showDeadlinePicker) {
        val isDeadline = showDeadlinePicker
        val st = rememberDatePickerState(
            initialSelectedDateMillis = toPickerMillis(if (isDeadline) deadlineStr else dateText)
                ?: System.currentTimeMillis(),
        )
        DatePickerDialog(
            onDismissRequest = {
                showDatePicker = false
                showDeadlinePicker = false
            },
            confirmButton = {
                TextButton(onClick = {
                    // selectedDateMillis 是 **UTC 零点** —— 交给 fromPickerMillis 换成日期字符串，
                    // 再由 parseDay 按本地时区解析回毫秒（两边口径见 Ui.kt 的注释）
                    st.selectedDateMillis?.let { m ->
                        val day = fromPickerMillis(m)
                        if (isDeadline) deadlineStr = day else dateText = day
                    }
                    showDatePicker = false
                    showDeadlinePicker = false
                }) { Text(AppCtx.s(R.string.common_done)) }
            },
            dismissButton = {
                TextButton(onClick = {
                    showDatePicker = false
                    showDeadlinePicker = false
                }) { Text(AppCtx.s(R.string.common_cancel)) }
            },
        ) {
            DatePicker(state = st, showModeToggle = false)
        }
    }
}

/** 300.0 → "300"，300.5 → "300.5" */
fun trimNum(v: Double): String =
    if (v % 1.0 == 0.0) v.toInt().toString() else v.toString()

/** "2026-09-29" → 毫秒；看不懂就返回 null */
fun parseDay(text: String): Long? {
    val t = text.trim().replace("/", "-").replace(".", "-")
    val m = Regex("^(\\d{4})-(\\d{1,2})-(\\d{1,2})$").find(t) ?: return null
    val (y, mo, d) = m.destructured
    val cal = Calendar.getInstance()
    cal.set(y.toInt(), mo.toInt() - 1, d.toInt(), 0, 0, 0)
    cal.set(Calendar.MILLISECOND, 0)
    return cal.timeInMillis
}
