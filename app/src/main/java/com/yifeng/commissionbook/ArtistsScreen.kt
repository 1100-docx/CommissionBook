package com.yifeng.commissionbook

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.ChevronRight
import androidx.compose.material.icons.outlined.ContactPhone
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.SwapVert
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * 画师档案。
 *
 * 跟 iOS 版一样：**不新增数据表**，就是「按名字把约稿归堆」，另外配一本小册子记备注。
 * 这样数据格式零改动 —— 两边的备份继续通用。
 */
private data class ArtistGroup(
    /// 界面上显示的名字（空名字 → 「（没写画师）」这种标签，跟着语言变）
    val name: String,
    /// **存储键** = 原始名字（空名字就是 ""）—— 备注 / 头像 / 图片 / 分类都按它挂。
    /// ⚠️ 2026-11-19 起**不要**再用 `name` 当键：那是显示用的、会跟着语言变，
    ///    切一次语言备注就读不出来了，跟 iOS 的备份也对不上。
    val key: String,
    val list: List<Commission>,
    val note: String,
    /**
     * 图片备注（2026-10-11 加，**仅安卓**）：这个画师挂的图文件名（按添加顺序）。
     * 卡片上最多画 3 张缩略图，多的折成「+N」。
     */
    val photos: List<String>,
    /**
     * 分类（2026-10-13 加）。卡片上**只给「不是常稿」的挂标签** ——
     * 常稿是绝大多数、也是默认那一档，每张卡都贴一个「常稿」只是噪音。
     * ⚠️ 只在买家模式有意义：画师模式下这一页列的是「客户」。
     */
    val categoryName: String,
    val showCategoryBadge: Boolean,
) {
    val totalMoney: Double get() = list.sumOf { it.total }
    val paidMoney: Double get() = list.sumOf { it.deposit }
    val activeCount: Int get() = list.count { !it.archived && it.status != CommissionStatus.DELIVERED }
}

/**
 * 画师页排序（2026-10-12 加）—— 照账本页的 [SortMode] 那一套抄的。
 *
 * ⚠️ `labelRes` 存的是**资源 ID**，标签走计算属性现取：
 *    绝不能在构造参数里写 `ByCount(AppCtx.s(...))` —— enum 常量在**类初始化时**
 *    只求值一次，那会儿 AppCtx 还没 init（拿到空串），而且切了语言也不会更新。
 */
private enum class ArtistSort(val labelRes: Int) {
    /** 按约稿次数（多的在前）—— **默认**，跟这一页原来写死的顺序一致 */
    ByCount(R.string.artist_sort_by_count),
    /** 按最近约稿（日期新的在前） */
    ByRecent(R.string.artist_sort_by_recent),
    /** 按名字 */
    ByName(R.string.artist_sort_by_name);

    val label: String get() = AppCtx.s(labelRes)
}

/**
 * 画师页的**一段**（2026-10-13 加）。
 *
 * `id` / `title` 都是 null = 「不分段」那种画（画师模式下整条平列表）。
 * ⚠️ `id` 是给「收起来」记状态用的 —— 存 **id** 不存名字，因为名字他自己能改。
 */
private data class ArtistSection(
    val id: String?,
    val title: String?,
    val items: List<ArtistGroup>,
)

// 画师分类的模型（`CategoryDef` / 预置两档 / 增删改）在 `Models.kt` + `AppState.kt` ——
// 2026-10-13 那次「能新增 / 改名 / 删除」之后，它已经不是写死的枚举了。

@Composable
fun ArtistsScreen(modifier: Modifier, state: AppState) {

    // 排序（2026-10-12 加，照账本页那一套）：只改**列表显示顺序**，不碰任何数据。
    // ⚠️ 默认必须是「按约稿次数」= 这一页原来写死的顺序（多的在前），
    //    否则老用户一打开会发现画师的先后莫名其妙变了。
    var sort by remember { mutableStateOf(ArtistSort.ByCount) }

    // 搜索（2026-11-18 加，照账本页那一套）：只筛**显示**，不碰任何数据。
    // 搜「名字 / 备注 / 联系方式」三样。
    // ⚠️ **三样是两本册子**（2026-12-14 修）：备注在 `state.notes`，联系方式在
    //    `state.contacts`（`artistContacts.json` / `contactOf()`）—— 12-08 之前
    //    联系方式确实写在备注那格里，后来拆成独立一本，这里却只查了 `g.note`，
    //    所以填在「联系方式」里的电话/微信/QQ 一个都搜不到。
    //    加新字段时记得回来看一眼这句。
    // 不区分大小写（联系方式常是字母数字混排）。
    var searching by remember { mutableStateOf(false) }
    var query by remember { mutableStateOf("") }

    // 分段（2026-10-13 加）—— 逸风：「在画师页面也加上分类，不只是详情页」→
    // 第一版做成了顶上那排筛选胶囊，他看了说「不是这样」，改成
    // **「把筛选胶囊取消，按分类分段显示」**。
    //
    // 所以现在是：列表**一档一段**（段标题 = 分类名），顺序 = 分类清单的顺序。
    // ⚠️ 分段**不动数据**，只是把同一份 `groups` 按分类切开摆。

    val groups = state.modeItems
        .groupBy { it.artist }
        .map { (name, list) ->
            ArtistGroup(
                // 显示名跟着模式走（买家「画师」/ 画师「客户」）；空名字才用那个标签
                name = name.ifBlank { Terms.otherBlank(state.appMode) },
                // ⚠️ 存储键 = **原始名字**（2026-11-19 改）：以前这里是 `it0(name)`，
                //    也就是拿「（没写画师）」这种跟着语言变的文字当键 —— 换语言就丢、跟 iOS 也对不上。
                key = name,
                // 卡内那摞（卡片上取前 3 条画出来）也交给排序管：
                // 按名字 → 单子按标题升序；按次数 / 按最近 → 仍是最近那单在前。
                list = when (sort) {
                    ArtistSort.ByName -> list.sortedBy { it.title }
                    ArtistSort.ByCount, ArtistSort.ByRecent -> list.sortedByDescending { it.dateMillis }
                },
                note = state.notes[name] ?: "",
                photos = state.artistPhotosOf(name),
                // 分类（2026-10-13 加）：跟 notes 同一个 key（都是原始名字）。
                // ⚠️ 卡片上的分类**小标签同日就撤了** —— 改成**分段显示**之后
                //    段标题已经把分类说清了，卡片再挂一个就是同一句话说两遍。
                //    （要恢复：`state.showsCategoryBadge` 还在，把它接回来就行。）
                categoryName = state.categoryNameOf(name),
                showCategoryBadge = false,
            )
        }
        // ⚠️ 这一页的先后由**两处**排序叠着决定：上面卡内那一摞（ArtistGroup.list）+
        //    这里卡片本身的先后。**两处都得过 `sort`**，别只改一边 ——
        //    留一边写死的话，就会出现「排序按钮点了但列表没动」的怪现象。
        .let { gs ->
            when (sort) {
                ArtistSort.ByCount -> gs.sortedByDescending { it.list.size }
                ArtistSort.ByRecent -> gs.sortedByDescending { g -> g.list.maxOfOrNull { it.dateMillis } ?: 0L }
                ArtistSort.ByName -> gs.sortedBy { it.name }
            }
        }

    /** 搜索之后真正画出来的那一摞（没在搜 = 跟 `groups` 一模一样） */
    val q = query.trim()
    val shown = groups.filter { g ->
        q.isEmpty() ||
            g.name.contains(q, ignoreCase = true) ||
            g.note.contains(q, ignoreCase = true) ||
            // 联系方式是独立的一本（`artistContacts.json`）—— 2026-12-14 补上，
            // 不然填在「联系方式」里的电话/微信/QQ 搜不到。
            state.contactOf(g.key).contains(q, ignoreCase = true)
    }
    /** 搜了、但一个都没找着 —— 这时候提示「没有找到」，别再显示「还没有画师呢」 */
    val noHit = groups.isNotEmpty() && shown.isEmpty()

    // 分段（2026-10-13 加，2026-10-16 扩到客户页）：**一档一段**（段标题 = 分类名），
    // 顺序 = 分类清单的顺序。`id`/`title` 都是 null = 不分段那种画。
    //
    // ⚠️ 2026-10-16：分类**跟着模式走** ——
    //    买家模式这一页列的是画师 → 用「画师分类」（regular / template）；
    //    画师模式这一页列的是客户 → 用「客户分类」（frequent / infrequent）。
    //    **两套必须一起换**：段标题用 A 套、判断归属用 B 套的话，段里会一个都不匹配、
    //    整段空掉 → 列表看着像「人都没了」。
    // ⚠️ 空档不画 —— 一个光标题下面啥也没有，比不显示更乱。
    // ⚠️ 每个人**必然**落进某一段：`categoryIdOf` / `clientCategoryIdOf` 都兜底成第一档，
    //    而第一档一定在清单里（见 AppState 里那两道保险）。
    //    最后的 `ifEmpty` 是防「万一」—— 宁可不分段，也绝不能摆出一张空列表给他。
    val sectionDefs: List<Pair<String, String>> =
        if (state.appMode == AppMode.BUYER) state.categoryDefs.map { it.id to it.name }
        else state.clientCategoryDefs.map { it.id to it.name }
    val categoryIdOfName: (String) -> String =
        if (state.appMode == AppMode.BUYER) { { state.categoryIdOf(it) } }
        else { { state.clientCategoryIdOf(it) } }

    val bySection: List<ArtistSection> =
        sectionDefs.mapNotNull { (id, title) ->
            // ⚠️ 2026-11-18：这里筛的是 `shown`（搜过之后的），不是 `groups` ——
            //    用错的话搜索只在「不分段」那条兜底路上生效，分段时列表纹丝不动。
            val list = shown.filter { categoryIdOfName(it.key) == id }
            if (list.isEmpty()) null else ArtistSection(id, title, list)
        }.ifEmpty { listOf(ArtistSection(null, null, shown)) }

    // **收起来的那几档**（2026-10-13 加）：点一下分类标题就把这一档收掉，
    // 抄的是 TestFlight「以前测试过」那种感觉。
    // ⚠️ 存的是**分类 id**（名字他自己能改，id 才稳）。
    // ⚠️ 跟排序一个规矩：`remember` **不落盘** —— 重新打开 App 一律**全展开**，
    //    老用户升级上来看到的东西跟以前一模一样，不会「我的人呢」。
    var collapsed by remember { mutableStateOf(setOf<String>()) }

    var editing by remember { mutableStateOf<ArtistGroup?>(null) }
    // 改名字（2026-10-08 加）：跟备注分开一个弹窗 —— 两个输入框塞一个框里会看不清
    var renaming by remember { mutableStateOf<ArtistGroup?>(null) }
    var renameText by remember { mutableStateOf("") }
    val context = LocalContext.current

    // 换头像（2026-10-08 加）：走系统「挑一张图」——
    // ⚠️ **不要相册权限**：ACTION_GET_CONTENT（安卓 13+ 会直接给系统的照片选择器）
    //    只把你亲手挑中的那一张交给我们，跟参考图那条路一个道理。
    val pickAvatar = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        val g = editing
        if (uri != null && g != null) {
            Avatars.setFromUri(context, g.key, uri)
        }
    }

    // 加图片备注（2026-10-11 加，**仅安卓**）：走**系统图片选择器**（Photo Picker）。
    // ⚠️ 跟参考图一条路：不要相册权限、App 看不到没选的那些图（隐私政策靠这个立着）。
    // 图是**即点即存**的：选完立刻落盘 + 记名字，不跟着弹窗那颗「保存」走 ——
    // 头像本来就是这个规矩（改完立即生效），两处一致。
    val pickPhoto = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        val g = editing
        if (uri != null && g != null) {
            if (!state.addArtistPhoto(g.key, uri)) {
                toastNow(context, AppCtx.s(R.string.common_save_failed))
            }
        }
    }

    val listState = rememberLazyListState()

    ScreenSurface(modifier) {
        Column(Modifier.fillMaxSize()) {
            CollapsibleLargeTitle(
                title = Terms.other(state.appMode),
                collapse = rememberCollapseFraction(listState),
                caption = AppCtx.s(R.string.common_contact_hint, groups.size),
            ) {
                // 搜索（2026-11-18 加）—— 跟账本页那颗一模一样：圆钮点开、淡入撑出输入框，
                // 再点一下就收起来、顺便把输入清空（收着还留着字，下次点开会莫名其妙少几个人）。
                CircleIconButton(Icons.Outlined.Search, AppCtx.s(R.string.common_search)) {
                    searching = !searching
                    if (!searching) query = ""
                }
                Spacer(Modifier.width(8.dp))
                // 排序（2026-10-12 加）：跟账本页那颗一样的圆按钮 + 下拉，
                // 放在大标题右边（这一页顶栏就它一颗钮，位置跟账本页的搜索/新增一档）。
                ArtistSortButton(sort) { sort = it }
            }

            // 搜索框：淡入 + 向下撑开（跟账本页同一个动效档）。
            // ⚠️ 特意放在列表**外面**：账本页那个是塞进 LazyColumn 当 item 的，这里不能照抄 ——
            //    搜不到时整个列表会被换成提示，输入框就跟着消失了，他就没法改关键词、只能先关掉再打开。
            AnimatedVisibility(
                visible = searching,
                enter = fadeIn(tween(180)) + expandVertically(tween(220)),
                exit = fadeOut(tween(120)) + shrinkVertically(tween(180)),
            ) {
                TextField(
                    value = query,
                    onValueChange = { query = it },
                    placeholder = { Text(AppCtx.s(R.string.artists_search_hint), fontSize = 14.sp) },
                    singleLine = true,
                    shape = RoundedCornerShape(16.dp),
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = MaterialTheme.colorScheme.surface,
                        unfocusedContainerColor = MaterialTheme.colorScheme.surface,
                        focusedIndicatorColor = Color.Transparent,
                        unfocusedIndicatorColor = Color.Transparent,
                    ),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                )
            }

            if (groups.isEmpty()) {
                EmptyHint(AppCtx.s(R.string.common_none_yet, Terms.other(state.appMode)))
            } else if (noHit) {
                // 搜过、一条也没中 —— 说「没有找到」，别让他以为人没了
                EmptyHint(AppCtx.s(R.string.common_no_results))
            } else {
                LazyColumn(
                    state = listState,
                    contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 28.dp),
                    verticalArrangement = Arrangement.spacedBy(11.dp),
                ) {
                    // 段标题插在每段前面（买家模式才有；画师模式那段 `title` 是 null）。
                    // 2026-10-13 加：**点段标题能收起来**（抄 TestFlight「以前测试过」那种）。
                    // ⚠️ key 用**序号**不带分类名：分类名是他自己打的、**可能重名** ——
                    //    重名 → 两个 item 抢同一个 key → LazyColumn 会直接崩。
                    bySection.forEachIndexed { i, sec ->
                        if (sec.id != null && sec.title != null) {
                            item(key = "sec-$i") {
                                SectionHeaderRow(
                                    title = sec.title,
                                    count = sec.items.size,
                                    // 搜索时**一律当展开**（否则他搜到人在一个收着的段里，看着像搜不到）
                                    open = q.isNotEmpty() || !collapsed.contains(sec.id),
                                    spaced = i != 0,     // 两段之间留点上间距（第一段不用）
                                ) {
                                    // 收 / 展
                                    collapsed = if (collapsed.contains(sec.id)) {
                                        collapsed - sec.id
                                    } else {
                                        collapsed + sec.id
                                    }
                                }
                            }
                        }
                        // 收着的那段：**一个人都不画**，就剩标题那一行
                        // ⚠️ 在搜索时不管收没收都照画 —— 搜到的人被一个收起的段挡住会像「没搜到」
                        if (q.isNotEmpty() || sec.id == null || !collapsed.contains(sec.id)) {
                            items(sec.items, key = { it.name }) { g ->
                                // 画师数变动时卡片滑动 / 淡入，不硬切 ——
                                // 收起 / 展开也是靠它，不然会「刷的一下」
                                ArtistCard(
                                    g = g,
                                    mode = state.appMode,
                                    pathFor = { state.artistPhotoFile(it).absolutePath },
                                    modifier = Modifier.animateItem(),
                                ) { editing = g }
                            }
                        }
                    }
                }
            }
        }
    }

    editing?.let { g ->
        var text by remember(g.key) { mutableStateOf(state.notes[g.key] ?: "") }
        val hasAvatar = Avatars.base64For(g.key) != null
        // 图片备注（2026-10-11 加）：这一份读的是 Compose 状态，加/删一张当场重画
        val photos = state.artistPhotosOf(g.key)
        // 点缩略图看大图：记下第几张（null = 没在看）
        var viewerAt by remember { mutableStateOf<Int?>(null) }
        // 删图先问一句（2026-10-11 深夜加）：记下要删哪张（null = 没在问）。
        // 逸风拍板「两边统一成弹确认」—— iOS 删图就是二次确认；删图不可逆，
        // 跟单子那边「删除先问一句」一个规矩（归档 / 放回那种可逆的才不弹）。
        var confirmRemove by remember { mutableStateOf<String?>(null) }
        // 分类（2026-10-13 加，2026-10-16 扩到客户页）：**这一位归属哪一档**（存的是分类 id）。
        // 跟上面那个备注框一个规矩 —— **跟着「保存」走**（没点保存就取消 = 不生效）。
        // iOS 那边是「一选就存」；两端这点不一样，但各自都跟**同一页里旁边那个控件**保持一致。
        //
        // ⚠️ 2026-10-16：买家模式这一页列的是画师 → 用画师分类；画师模式列的是客户 → 用客户分类。
        //    下面这几个小工具按模式挑**同一套**，别再写死画师那一套。
        val isBuyerMode = state.appMode == AppMode.BUYER
        // 当前模式下的分类清单（id + 名字）—— 读的是 Compose 状态，改了当场重画
        val catDefs: List<Pair<String, String>> =
            if (isBuyerMode) state.categoryDefs.map { it.id to it.name }
            else state.clientCategoryDefs.map { it.id to it.name }
        fun isBuiltInCat(id: String): Boolean =
            if (isBuyerMode) id == CategoryDef.REGULAR || id == CategoryDef.TEMPLATE
            else id == ClientCategoryDef.FREQUENT || id == ClientCategoryDef.INFREQUENT
        val firstCatId: String = if (isBuyerMode) CategoryDef.REGULAR else ClientCategoryDef.FREQUENT
        fun addCat(name: String): String? =
            if (isBuyerMode) state.addCategory(name) else state.addClientCategory(name)
        fun renameCat(id: String, name: String) {
            if (isBuyerMode) state.renameCategory(id, name) else state.renameClientCategory(id, name)
        }
        fun deleteCat(id: String) {
            if (isBuyerMode) state.deleteCategory(id) else state.deleteClientCategory(id)
        }
        var categoryId by remember(g.name, state.appMode) {
            mutableStateOf(
                if (state.appMode == AppMode.BUYER) state.categoryIdOf(g.key)
                else state.clientCategoryIdOf(g.key)
            )
        }
        // 分类的「新增 / 改名 / 删除 / 管理」（2026-10-13 加）：
        // ⚠️ 这几个是**全局配置**（改的是那份清单），跟当前这一位无关 ——
        //    所以**当场生效**，不跟着底下那颗「保存」走。
        // ⚠️ 记的是 (id, 名字) 这一对，不是某一个具体类型：两套清单类型不同，
        //    但对界面来说就是「id + 名字」两样东西。
        var catAdding by remember { mutableStateOf(false) }
        var catRenaming by remember { mutableStateOf<Pair<String, String>?>(null) }
        var catDeleting by remember { mutableStateOf<Pair<String, String>?>(null) }
        var catManaging by remember { mutableStateOf(false) }
        var catText by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { editing = null },
            shape = RoundedCornerShape(24.dp),
            title = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    // 头像（2026-10-08）：这里就是设头像的地方 —— 画大一点，改完当场看得清
                    AvatarBubble(g.name, size = 58.dp)
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text(g.name, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(2.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            TextButton(
                                onClick = { pickAvatar.launch("image/*") },
                                contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                                modifier = Modifier.height(32.dp),
                            ) { Text(AppCtx.s(R.string.avatar_change), fontSize = 13.sp) }

                            // 没设过就不显示「移除」—— 一个点了没反应的按钮比没有更烦
                            if (hasAvatar) {
                                TextButton(
                                    onClick = { Avatars.remove(g.key) },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                                    modifier = Modifier.height(32.dp),
                                ) {
                                    Text(
                                        AppCtx.s(R.string.avatar_remove),
                                        fontSize = 13.sp,
                                        color = MaterialTheme.colorScheme.error,
                                    )
                                }
                            }
                        }
                    }
                }
            },
            text = {
                Column {
                    // 分类（2026-10-13 加，2026-10-16 扩到客户页）。
                    // ⚠️ 2026-10-16 起**两种模式都显示** —— 买家模式给画师分（常稿 / 模版），
                    //    画师模式给客户分（常约 / 不常约），用的是各自那本清单
                    //    （见上面 `catDefs` / `isBuyerMode`）。跟 iOS 端同一条规矩。
                    // 用房子里的 [SlimChip]（胶囊），别用原生 FilterChip ——
                    // 2026-09-29 视觉重做时就是特意从 FilterChip 换过来的。
                    // 标题行：左边标签、右边「管理」——改名 / 删除都从那儿进。
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            AppCtx.s(R.string.artist_category_label),
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Spacer(Modifier.weight(1f))
                        TextButton(
                            onClick = { catManaging = true },
                            contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                            modifier = Modifier.height(30.dp),
                        ) { Text(AppCtx.s(R.string.artist_category_manage), fontSize = 12.sp) }
                    }
                    Spacer(Modifier.height(6.dp))
                    // 一档一个胶囊，末尾再跟一个「＋ 新增」。
                    // ⚠️ 分类是**他自己加的、个数不定** → 横着排不下就横滑，
                    //    别挤成一团（保住「一排胶囊」那个观感）。
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                    ) {
                        catDefs.forEach { (defId, defName) ->
                            SlimChip(
                                text = defName,
                                selected = defId == categoryId,
                                fontSize = 13.sp,
                            ) { categoryId = defId }
                        }
                        // 「＋ 新增」也做成同样的胶囊（房子里的观感统一）
                        SlimChip(
                            text = "＋ " + AppCtx.s(R.string.artist_category_add),
                            selected = false,
                            fontSize = 13.sp,
                        ) {
                            catText = ""
                            catAdding = true
                        }
                    }
                    Spacer(Modifier.height(8.dp))
                    Text(
                        // 说明文案跟着模式走：画师那套说的是「常稿 / 模版」，客户那套是「常约 / 不常约」
                        AppCtx.s(
                            if (isBuyerMode) R.string.artist_category_hint
                            else R.string.client_category_hint
                        ),
                        fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.75f),
                    )
                    Spacer(Modifier.height(16.dp))

                    Text(
                        AppCtx.s(R.string.common_note_contact),
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(10.dp))
                    OutlinedTextField(
                        value = text,
                        onValueChange = { text = it },
                        placeholder = { Text(AppCtx.s(R.string.common_write_something)) },
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )

                    // 联系方式（2026-12-09 加，逸风：编辑条目时填的联系方式，这一页看不到）
                    //
                    // ⚠️ 为什么以前看不到：联系方式是按「人」单独存的一本小册子
                    //    （`contacts` / `contactOf()`），而上面那个备注框写的是**另一份**
                    //    （`state.notes`）—— 这一页从没读过联系方式。
                    //    所以在编辑条目里填的联系方式，只进了它自己那个文件。
                    //
                    // ⚠️ 2026-12-09 定的规矩（逸风选的方案 A）：**这里只读、可点复制，不做输入框。**
                    //    编辑入口统一留在「编辑条目」那个表单里；两处都能改同一份数据，
                    //    迟早出现「哪边是新的」这种烂问题。
                    val contactText = state.contactOf(g.key).trim()
                    if (contactText.isNotEmpty()) {
                        Spacer(Modifier.height(14.dp))
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    AppCtx.s(R.string.common_note_contact),
                                    fontSize = 12.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                                Spacer(Modifier.height(4.dp))
                                Text(contactText, fontSize = 14.sp)
                            }
                            val clip = LocalClipboardManager.current
                            val ctx = LocalContext.current
                            TextButton(onClick = {
                                clip.setText(androidx.compose.ui.text.AnnotatedString(contactText))
                                toastNow(ctx, AppCtx.s(R.string.artist_contact_copied))
                            }) {
                                Text(AppCtx.s(R.string.common_copy), fontSize = 13.sp)
                            }
                        }
                    }

                    // 图片备注（2026-10-11 加，**仅安卓**）：跟参考图表单里那条一模一样的
                    // 交互（缩略图右上角 ✕ 删、点开看大图、到 6 张就不显示「加图」）。
                    // 跟文字备注的分工：联系方式、忌讳那种**一句话**写这儿；
                    // 画风参考、聊天截图那种**一张图**挂这儿。
                    Spacer(Modifier.height(14.dp))
                    Text(
                        AppCtx.s(R.string.artist_photos_label),
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Spacer(Modifier.height(8.dp))
                    PhotoStrip(
                        items = photos.map { Photo(it) },
                        pathFor = { state.artistPhotoFile(it).absolutePath },
                        onAdd = {
                            pickPhoto.launch(
                                PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)
                            )
                        },
                        // ✕ 只是「想问一句」，真删在下面那个确认框里（2026-10-11 深夜改）
                        onRemove = { confirmRemove = it },
                        onOpen = { i -> viewerAt = i },
                    )

                    Spacer(Modifier.height(4.dp))
                    // 改名字：名字是这一页的「身份证」（约稿、备注、头像全按它挂），
                    // 所以放进这个人的编辑框里，跟备注挨着
                    TextButton(
                        onClick = {
                            renameText = g.name
                            renaming = g
                            editing = null
                        },
                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                        modifier = Modifier.height(36.dp),
                    ) { Text(AppCtx.s(R.string.avatar_rename), fontSize = 13.sp) }
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    state.setNote(g.key, text)
                    // 分类归属（2026-10-13 加）：跟备注一起在「保存」这一下写回
                    // ⚠️ 写回的是**当前模式那一本**：买家 = 画师分类；画师 = 客户分类。
                    if (isBuyerMode) state.setCategory(g.key, categoryId)
                    else state.setClientCategory(g.key, categoryId)
                    editing = null
                }) { Text(AppCtx.s(R.string.common_save), fontWeight = FontWeight.SemiBold) }
            },
            dismissButton = { TextButton(onClick = { editing = null }) { Text(AppCtx.s(R.string.common_cancel)) } },
        )

        // 管理分类（2026-10-13 加）：改名 / 删除都从这儿进。
        // ⚠️ 预置的两档**不给删** —— 它们是「回落默认」的锚点，所以那一行只显示「改名」。
        if (catManaging) {
            AlertDialog(
                onDismissRequest = { catManaging = false },
                shape = RoundedCornerShape(24.dp),
                title = { Text(AppCtx.s(R.string.artist_category_manage), fontWeight = FontWeight.Bold) },
                text = {
                    Column {
                        catDefs.forEach { (defId, defName) ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(defName, fontSize = 14.sp, modifier = Modifier.weight(1f))
                                TextButton(
                                    onClick = {
                                        catText = defName
                                        catRenaming = defId to defName
                                    },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                                    modifier = Modifier.height(32.dp),
                                ) { Text(AppCtx.s(R.string.avatar_rename), fontSize = 12.sp) }

                                if (!isBuiltInCat(defId)) {
                                    TextButton(
                                        onClick = { catDeleting = defId to defName },
                                        contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp),
                                        modifier = Modifier.height(32.dp),
                                    ) {
                                        Text(
                                            AppCtx.s(R.string.common_delete_2),
                                            fontSize = 12.sp,
                                            color = MaterialTheme.colorScheme.error,
                                        )
                                    }
                                }
                            }
                        }
                    }
                },
                confirmButton = {
                    TextButton(onClick = { catManaging = false }) {
                        Text(AppCtx.s(R.string.common_done), fontWeight = FontWeight.SemiBold)
                    }
                },
            )
        }

        // 新增一个分类（2026-10-13 加）。⚠️ 当场生效（改的是全局那份清单），
        // 不是等底下那颗「保存」——跟备注 / 归属那种「这一个画师的事」不一样。
        if (catAdding) {
            AlertDialog(
                onDismissRequest = { catAdding = false },
                shape = RoundedCornerShape(24.dp),
                title = { Text(AppCtx.s(R.string.artist_category_add), fontWeight = FontWeight.Bold) },
                text = {
                    OutlinedTextField(
                        value = catText,
                        onValueChange = { catText = it },
                        placeholder = { Text(AppCtx.s(R.string.artist_category_name_hint)) },
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )
                },
                confirmButton = {
                    TextButton(
                        enabled = catText.isNotBlank(),
                        onClick = {
                            val newId = addCat(catText)
                            if (newId != null) {
                                // 顺手选中它 —— 他多半就是为了当前这位才加的。
                                // ⚠️ 归属走的是「保存」那一下（跟备注一个规矩），所以只动本地值。
                                categoryId = newId
                                catAdding = false
                            }
                        },
                    ) { Text(AppCtx.s(R.string.common_save), fontWeight = FontWeight.SemiBold) }
                },
                dismissButton = { TextButton(onClick = { catAdding = false }) { Text(AppCtx.s(R.string.common_cancel)) } },
            )
        }

        // 改分类的名字（2026-10-13 加）：只动清单里那一条，谁属于这一档完全不受影响。
        catRenaming?.let { (defId, _) ->
            AlertDialog(
                onDismissRequest = { catRenaming = null },
                shape = RoundedCornerShape(24.dp),
                title = { Text(AppCtx.s(R.string.avatar_rename), fontWeight = FontWeight.Bold) },
                text = {
                    OutlinedTextField(
                        value = catText,
                        onValueChange = { catText = it },
                        placeholder = { Text(AppCtx.s(R.string.artist_category_name_hint)) },
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )
                },
                confirmButton = {
                    TextButton(
                        enabled = catText.isNotBlank(),
                        onClick = {
                            renameCat(defId, catText)
                            catRenaming = null
                        },
                    ) { Text(AppCtx.s(R.string.common_save), fontWeight = FontWeight.SemiBold) }
                },
                dismissButton = { TextButton(onClick = { catRenaming = null }) { Text(AppCtx.s(R.string.common_cancel)) } },
            )
        }

        // 删分类：先弹确认（跟删图 / 删单一个规矩：删除不可逆，先问一句）。
        // 「删除」用红色、【取消】是退路。
        catDeleting?.let { (defId, _) ->
            AlertDialog(
                onDismissRequest = { catDeleting = null },
                shape = RoundedCornerShape(24.dp),
                title = { Text(AppCtx.s(R.string.artist_category_delete_title)) },
                // ⚠️ 说明文案跟着模式走：画师那套说「回到常稿画师」，客户那套说「回到常约客户」
                text = {
                    Text(
                        AppCtx.s(
                            if (isBuyerMode) R.string.artist_category_delete_body
                            else R.string.client_category_delete_body
                        )
                    )
                },
                confirmButton = {
                    TextButton(onClick = {
                        deleteCat(defId)
                        // 删掉的正好是这一位当前选的 → 本地值也回到第一档
                        if (categoryId == defId) categoryId = firstCatId
                        catDeleting = null
                    }) {
                        Text(AppCtx.s(R.string.common_delete_2), color = MaterialTheme.colorScheme.error)
                    }
                },
                dismissButton = { TextButton(onClick = { catDeleting = null }) { Text(AppCtx.s(R.string.common_cancel)) } },
            )
        }

        // 看大图（点缩略图进来）：跟单子那边同一个 [PhotoViewer]（Sheet、能左右翻）。
        // ⚠️ 画师图没有水印那一套，watermark 不传（默认 null = 什么都不盖）。
        // 2026-10-12 加两处（逸风拍板，**只动画师这一侧**；约稿「参考图」那个调用点一行没动）：
        //   ① 左上角垃圾桶「删除」→ 只回调，真删走上面那个二次确认（跟缩略图 ✕ 同一条路）；
        //   ② 右上角分享改成**直接发磁盘上的原图**（FileProvider，不烧水印、不重编码）。
        viewerAt?.let { start ->
            PhotoViewer(
                items = photos.map { Photo(it) },
                startIndex = start,
                pathFor = { state.artistPhotoFile(it).absolutePath },
                onDismiss = { viewerAt = null },
                onDelete = { photo -> confirmRemove = photo.name },
                shareOriginal = true,
            )
        }

        // 删图的二次确认 —— 文案跟 iOS 一字不差（「删掉这张图？」「删掉之后，这张图就不在了。」），
        // 「删除」用红色、【取消】是退路：这是逸风 2026-10-11 深夜拍板「两边统一成弹确认」，
        // ⚠️ 后面哪边再动删图交互，记得两边一起看。
        confirmRemove?.let { target ->
            AlertDialog(
                onDismissRequest = { confirmRemove = null },
                shape = RoundedCornerShape(24.dp),
                title = { Text(AppCtx.s(R.string.artist_photo_delete_title)) },
                text = { Text(AppCtx.s(R.string.artist_photo_delete_body)) },
                confirmButton = {
                    TextButton(onClick = {
                        state.removeArtistPhoto(g.key, target)
                        confirmRemove = null
                        // 2026-10-12：删掉之后把大图页也收掉 —— 这张已经不在了，
                        // 让它停在旧的位置上没意义（列表变短，页码也可能对不上）。
                        viewerAt = null
                    }) {
                        Text(AppCtx.s(R.string.common_delete_2), color = MaterialTheme.colorScheme.error)
                    }
                },
                dismissButton = {
                    TextButton(onClick = { confirmRemove = null }) { Text(AppCtx.s(R.string.common_cancel)) }
                },
            )
        }
    }

    // 改名字（2026-10-08 加）：跟 iOS 版同语义 ——
    // 这个人名下**所有**条目一起改（两个模式都算），备注和头像跟着搬。
    renaming?.let { g ->
        AlertDialog(
            onDismissRequest = { renaming = null },
            shape = RoundedCornerShape(24.dp),
            title = { Text(AppCtx.s(R.string.avatar_rename), fontWeight = FontWeight.Bold) },
            text = {
                Column {
                    OutlinedTextField(
                        value = renameText,
                        onValueChange = { renameText = it },
                        placeholder = { Text(AppCtx.s(R.string.avatar_new_name)) },
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Spacer(Modifier.height(10.dp))
                    Text(
                        AppCtx.s(R.string.avatar_rename_note),
                        fontSize = 12.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            },
            confirmButton = {
                TextButton(
                    enabled = renameText.isNotBlank(),
                    onClick = {
                        state.renameArtist(g.key, renameText)
                        renaming = null
                    },
                ) { Text(AppCtx.s(R.string.avatar_rename), fontWeight = FontWeight.SemiBold) }
            },
            dismissButton = { TextButton(onClick = { renaming = null }) { Text(AppCtx.s(R.string.common_cancel)) } },
        )
    }
}

/**
 * 分类那一行标题：**点一下收起 / 展开**（2026-10-13 加）。
 *
 * 抄的是 TestFlight「以前测试过」那种：标题右边挂**人数**和一个小箭头，
 * 收起来的时候就只剩这一行。
 *
 * 字号/颜色是 2026-10-13 逸风拍过的：第一版直接用设置页那个 `SectionLabel`（12sp 灰）——
 * 他回「Android版的分段小标题是不是太小了」。对：设置页那种小灰字是**分组说明**的尺寸；
 * 这里是**一整段的主标题**，上面压着一张张卡片，得立得住 → **14sp / 半粗 / 主文字色**。
 * ⚠️ 卡片里的名字是 16sp 半粗 —— 段标题压不过它，层次才对。
 *
 * ⚠️ 箭头**转着走**（90°=展开 / 0°=收起），不硬切 —— 他的老规矩：
 *    界面出现/消失别「刷的一下」。
 */
@Composable
private fun SectionHeaderRow(
    title: String,
    count: Int,
    open: Boolean,
    spaced: Boolean,
    onToggle: () -> Unit,
) {
    val cs = MaterialTheme.colorScheme
    val angle by animateFloatAsState(if (open) 90f else 0f, tween(200), label = "secArrow")

    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable(onClick = onToggle)          // 整行都能点，不是只有那几个字
            .padding(
                start = 4.dp,
                end = 4.dp,
                top = if (spaced) 8.dp else 0.dp,
                bottom = 8.dp,
            ),
    ) {
        Text(
            title,
            fontSize = 14.sp,
            fontWeight = FontWeight.SemiBold,
            color = cs.onSurface,
        )
        Spacer(Modifier.weight(1f))
        // ⚠️ 「这一档有几个人」**只在收着的时候出现**（2026-10-13 晚改）。
        //    逸风对着 TestFlight 截图点的最后一条原话：
        //    「展开的时候没有数字，只有收起的时候会显示一个蓝色箭头跟数字」。
        //    颜色 = 主题色（本工程主题色就是冰蓝 `IceBlue`，跟 iOS 那个系统蓝一个路数）。
        if (!open) {
            Text(
                count.toString(),
                // ⚠️ 12sp → **14sp**（2026-10-13 逸风：「iOS 版箭头跟数字可以跟小标题字号一样大」）——
                //    段标题是 14sp，数字是 12sp 就矮一截、看着像掉了个档次。
                //    ⚠️ 别写 `MaterialTheme.typography` 里那套 —— 这里的段标题是**手写的 14sp**，
                //       数字必须照着手写的这个数走，才能跟它一般大。
                fontSize = 14.sp,
                color = cs.primary,
            )
        }
        Spacer(Modifier.width(4.dp))
        // 箭头用**主题色**（不是灰的）—— 他 10/13 要求「尽量使用原生的组件，
        // 原生组件是蓝色箭头的」；安卓这边的「原生」= Material 的主题色 + 系统图标。
        Icon(
            imageVector = Icons.Outlined.ChevronRight,
            contentDescription = null,
            tint = cs.primary,
            modifier = Modifier
                .size(18.dp)
                .rotate(angle),
        )
    }
}

/** 排序：一个圆形按钮 + 下拉，当前选中的打勾（照账本页的 SortButton 抄的） */
@Composable
private fun ArtistSortButton(sort: ArtistSort, onPick: (ArtistSort) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        CircleIconButton(Icons.Outlined.SwapVert, sort.label) { open = true }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            ArtistSort.entries.forEach { s ->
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

@Composable
private fun ArtistCard(
    g: ArtistGroup,
    mode: AppMode,
    /** 图片备注的文件名 → 绝对路径（图片备注那一排缩略图用） */
    pathFor: (String) -> String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    SoftCard(modifier.fillMaxWidth(), onClick = onClick) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AvatarBubble(g.name, size = 48.dp)
            Spacer(Modifier.width(13.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(g.name, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)

                    // 分类标签（2026-10-13 加）：**只挂「不是常稿」的**。
                    //
                    // 为什么不每张都挂：常稿是绝大多数、而且是默认那一档 ——
                    // 每张卡都贴一个「常稿」只是噪音；把少数那几个分类标出来，
                    // 才真叫「一眼分得清」（没标签 = 常稿）。
                    // 名字走 g.categoryName —— 他自己加的分类、改过的名字都在里面。
                    // ⚠️ 只在买家模式显示：画师模式下这一页列的是「客户」，
                    //    分类对他没意义。（跟 iOS 端同一条规矩。）
                    if (mode == AppMode.BUYER && g.showCategoryBadge) {
                        Spacer(Modifier.width(6.dp))
                        Box(
                            Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.7f))
                                .padding(horizontal = 6.dp, vertical = 1.dp)
                        ) {
                            Text(
                                g.categoryName,
                                fontSize = 10.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }
                Spacer(Modifier.height(3.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(AppCtx.s(R.string.ledger_order_count, g.list.size), fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    if (g.activeCount > 0) {
                        Box(Modifier.size(3.dp).clip(CircleShape).background(MaterialTheme.colorScheme.onSurfaceVariant))
                        Text(AppCtx.s(R.string.ledger_in_progress, g.activeCount), fontSize = 12.sp, color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Medium)
                    }
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(money(g.totalMoney), fontWeight = FontWeight.Bold, fontSize = 16.sp)
                Spacer(Modifier.height(3.dp))
                Text("${Terms.paid(mode)} ${money(g.paidMoney)}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Spacer(Modifier.width(4.dp))
            Icon(
                Icons.Outlined.ChevronRight,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.55f),
                modifier = Modifier.size(18.dp),
            )
        }

        if (g.note.isNotBlank()) {
            Spacer(Modifier.height(11.dp))
            Box(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f))
                    .padding(horizontal = 11.dp, vertical = 9.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(
                        Icons.Outlined.ContactPhone,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.75f),
                        modifier = Modifier.size(13.dp),
                    )
                    Spacer(Modifier.width(5.dp))
                    Text(g.note, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }

        // 图片备注（2026-10-11 加，**仅安卓**）：挂了这个人的图，卡片上直接画出来
        // （最多 3 张、多的折成 +N）—— 「给画师存参考图」的意义就是**一眼能看见**，
        // 藏在详情页里还得专门点进去一趟。点卡片进详情，那儿才是加图 / 删图的地方。
        if (g.photos.isNotEmpty()) {
            Spacer(Modifier.height(11.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                g.photos.take(3).forEachIndexed { i, name ->
                    Box {
                        PhotoThumb(
                            path = pathFor(name),
                            size = 56.dp,
                            modifier = Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .background(MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.5f))
                                .border(1.dp, MaterialTheme.colorScheme.outlineVariant, RoundedCornerShape(10.dp)),
                        )
                        // 还有更多：最后一张压一层「+N」（N = 没画出来的张数）
                        if (i == 2 && g.photos.size > 3) {
                            Box(
                                Modifier
                                    .matchParentSize()
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(Color.Black.copy(alpha = 0.45f)),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    "+${g.photos.size - 3}",
                                    color = Color.White,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }
                    }
                }
            }
        }

        Spacer(Modifier.height(11.dp))
        g.list.take(3).forEach { c ->
            Row(Modifier.fillMaxWidth().padding(vertical = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(6.dp).clip(CircleShape).background(statusColor(c.status)))
                Spacer(Modifier.width(9.dp))
                Text(
                    c.title.ifBlank { AppCtx.s(R.string.common_no_content) },
                    fontSize = 12.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.weight(1f),
                )
                Text(money(c.total), fontSize = 12.sp, fontWeight = FontWeight.Medium)
            }
        }
        if (g.list.size > 3) {
            Spacer(Modifier.height(4.dp))
            Text(AppCtx.s(R.string.ledger_more_orders, g.list.size - 3), fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

/** 归堆用的 key —— 空名字统一成「（没写画师）」 */
// ⚠️ 那个把空名字换成「（没写画师）」的 `it0()` 2026-11-19 删了 ——
//    它把**跟着语言变**的文字当成了存储键，切语言 / 跟 iOS 互导都会让备注「消失」。
//    现在：显示名用 `name.ifBlank { Terms.otherBlank(mode) }`，存储一律用原始名字（`ArtistGroup.key`）。
