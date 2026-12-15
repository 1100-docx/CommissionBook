package com.yifeng.commissionbook

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.Autorenew
import androidx.compose.material.icons.outlined.BugReport
import androidx.compose.material.icons.outlined.BlurOn
import androidx.compose.material.icons.outlined.SystemUpdate
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.animation.core.tween
import androidx.compose.material.icons.outlined.Calculate
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Language
import androidx.compose.material.icons.outlined.Warning
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.material.icons.outlined.DarkMode
import androidx.compose.material.icons.outlined.Palette
import androidx.compose.material.icons.outlined.Email
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.FileDownload
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.HelpOutline
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.NotificationsActive
import androidx.compose.material.icons.outlined.Schedule
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.PrivacyTip
import androidx.compose.material.icons.outlined.Restore
import androidx.compose.material.icons.outlined.TableChart
import androidx.compose.material.icons.outlined.QrCode
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.SwapHoriz
import androidx.compose.material.icons.outlined.Vibration
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.HorizontalDivider
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Switch
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.OutlinedTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.material3.TextButton
import androidx.compose.material3.TimePicker
import androidx.compose.material3.TimePickerLayoutType
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.fragment.app.FragmentActivity
import kotlinx.coroutines.launch

@Composable
fun SettingsScreen(
    modifier: Modifier,
    state: AppState,
    prefs: Prefs,
    onExport: (String) -> Unit,
    // 导出 Excel 报表（2026-10-07 加，**同日撤掉**）—— 原来这儿有个 onExportReport 回调，
    // 撤功能时一起删了。捡回来的清单见 tools/已撤掉-导出Excel报表-2026-10-07.md。
    onImport: () -> Unit,
    // 二维码传输（2026-10-08 加，见 QrTransfer.kt）：
    //   onQrScan   = 让 Activity 去开相机扫码（权限、取景页都在那边）
    //   onQrImport = 扫到的内容已经解成备份文本了，交给 Activity 导进去
    onQrScan: () -> Unit,
    onQrImport: (String) -> Unit,
    onShare: (String, String) -> Unit,
    onOpenPrivacy: () -> Unit,
    onOpenFeedback: () -> Unit,
    onOpenCalculator: () -> Unit,
    onOpenHelp: () -> Unit,
    onOpenSponsor: () -> Unit,
    // 崩溃记录（2026-10-07 加）：崩过之后自己弹的那张单子还在，但**设置里也得有个入口** ——
    // 逸风报「iOS 版设置里没有发送崩溃日志功能」，安卓这边一起补。
    // 为什么必须在设置里能翻到：陌生用户崩了没法重装、也没法等下一次闪退，
    // 得让她能自己翻出来发我。`crashCount` = 本机存着几条（0 时右边什么都不显示）。
    crashCount: Int = 0,
    onOpenCrashLog: () -> Unit = {},
    // 常用语管理（2026-10-09 加，#7）：设置页这一行进去增删改。
    // 为什么管理放设置、插入放表单：管理是「偶尔整理一次」，写单时才是天天要用的那一下。
    onOpenPhrases: () -> Unit = {},
) {
    val context = LocalContext.current

    // 搜索（2026-11-19 加，逸风要的「B」：标题 / 说明 / 别名都能搜）——
    // 跟账本页 / 画师页同一个样子：大标题右边一颗放大镜，点开淡入撑出输入框。
    // 关键词表在 `SettingsSearch.kt`；这里只负责「这一块露不露」。
    var setSearching by remember { mutableStateOf(false) }
    var setSearch by remember { mutableStateOf("") }
    /** 这一块要不要露出来（没在搜 = 全都露） */
    fun hit(s: SettingSec): Boolean = s.matches(setSearch)

    /**
     * 色点上那颗圆用什么颜色（2026-12-14 第二轮加）。
     * 「自定义」那颗画**用户挑的原色**（不然看不出自己挑的是啥），其余四颗就是各自的主色。
     */
    fun paletteDotColor(p: ThemePalette): Color =
        if (p == ThemePalette.CUSTOM) Color(parseHex(state.themeCustomHex) ?: 0xFF2E74CA.toInt())
        else p.accent
    /** 搜了、但一个分区都没命中 → 摆一句「没找到」，别让页面空着像坏了 */
    val setNoHit = setSearch.isNotBlank() && SettingSec.entries.none { it.matches(setSearch) }

    var lockOn by remember { mutableStateOf(prefs.lockEnabled) }
    // 切到后台时模糊（2026-10-08 拆出来）：以前跟保护绑死，现在自己一个开关
    var blurOn by remember { mutableStateOf(prefs.blurInBackground) }
    var reminderOn by remember { mutableStateOf(prefs.reminderEnabled) }
    // 提醒时间（2026-10-05 加，3.5.36）：默认 19:00，用户点「提醒时间」那行自己改
    var reminderHour by remember { mutableIntStateOf(prefs.reminderHour) }
    var reminderMinute by remember { mutableIntStateOf(prefs.reminderMinute) }
    var showTimePicker by remember { mutableStateOf(false) }
    var showLangSheet by remember { mutableStateOf(false) }
    // 自定义主题色的取色器（2026-12-14 第二轮加）
    var showThemePicker by remember { mutableStateOf(false) }
    // 选完语言后的「要现在重启吗」确认框（2026-10-03 加）
    //
    // ⚠️ 为什么不直接重启：直接闪一下重启，界面「刷」地没了，太难看。
    //    所以选完先弹这个框问一句 —— 选「稍后」也不亏：
    //    locale 已经存进系统了（AppCompatDelegate.setApplicationLocales），
    //    下次自然打开 App 就是新语言，数据一点不受影响。
    var askRestart by remember { mutableStateOf(false) }
    // 设置页这一行要显示「当前语言」，选完当场刷新（不用等重启）
    var langNow by remember { mutableStateOf(prefs.appLanguage) }

    // 检查更新（2026-10-03 加，**只有安卓版有**）
    var autoUpdate by remember { mutableStateOf(prefs.updateAutoCheck) }
    // 「分享备份」前的隐私提醒（2026-10-05 加，逸风要的）
    // 老机兼容版：点了灰掉的「更新」那两行 → 弹这句说明（2026-10-07 加）
    var showUpdateLocked by remember { mutableStateOf(false) }
    var askShare by remember { mutableStateOf(false) }

    // 加密备份（2026-11-17 加，逸风选的 A 方案）：分享前先让他设个密码。
    // pwdErr 非空时把那句话显示在输入框下面（太短 / 两次不一样）。
    var askPwd by remember { mutableStateOf(false) }
    var pwd by remember { mutableStateOf("") }
    var pwd2 by remember { mutableStateOf("") }
    var pwdErr by remember { mutableStateOf<String?>(null) }

    // 二维码传输（2026-10-08 加）：先弹「新手机还是旧手机」，
    // 选了「旧手机」才把要发的那份算出来放进 qrSheetText（见 QrShowSheet 里那段 ⚠️）。
    var qrRole by remember { mutableStateOf(false) }
    var qrSheetText by remember { mutableStateOf<String?>(null) }
    // null = 不显示那个框
    var updateStatus by remember { mutableStateOf<UpdateStatus?>(null) }
    val updateScope = rememberCoroutineScope()

    // 彩蛋（2026-10-06 加）：版本号连点了多少下、要不要弹那张小单子。
    // 为什么是七下：安卓查「开发者选项」就是连点版本号七下 —— 借这个老规矩当暗门，
    // 界面上不加任何提示，愿意乱点的人自己会发现。
    var versionTaps by remember { mutableIntStateOf(0) }
    var showEgg by remember { mutableStateOf(false) }
    val eggHaptic = LocalHapticFeedback.current

    // 版本号从安装包里读，不写死 —— 免得包升了、设置页还写着旧号
    // （iOS 版那边栽过一次：两个人对着两份包争论到底装没装上）
    val versionName = remember {
        runCatching {
            val pm = context.packageManager
            val info = if (android.os.Build.VERSION.SDK_INT >= 33) {
                pm.getPackageInfo(context.packageName,
                    android.content.pm.PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                pm.getPackageInfo(context.packageName, 0)
            }
            info.versionName ?: "?"
        }.getOrDefault("?")
    }

    // 滚动位置 → 大标题跟着缩
    // 不显示功能描述（2026-11-05）—— 总开关，见 R.string.settings_hide_desc
    val hideDesc = state.hideDescriptions

    val scroll = rememberScrollState()
    val collapse = (scroll.value / 150f).coerceIn(0f, 1f)

    // 安卓 13（API 33）起，弹通知要用户点头。
    // 系统弹的那个「允许通知吗」框是原生的，我们不自己画。
    val notifPermission = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (!granted) {
            android.widget.Toast
                .makeText(context, AppCtx.s(R.string.notify_no_permission), android.widget.Toast.LENGTH_LONG)
                .show()
        }
    }
    val askNotif = {
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            notifPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    ScreenSurface(modifier) {
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(scroll),
        ) {
            CollapsibleLargeTitle(
                title = AppCtx.s(R.string.settings_title),
                collapse = collapse,
                caption = AppCtx.s(R.string.common_data_local_only),
            ) {
                // 搜索（2026-11-19 加）：跟账本页 / 画师页那颗一模一样的圆钮
                CircleIconButton(Icons.Outlined.Search, AppCtx.s(R.string.common_search)) {
                    setSearching = !setSearching
                    if (!setSearching) setSearch = ""
                }
            }

            // 搜索框：跟账本页同一个动效（淡入 + 向下撑开，别「刷的一下」蹦出来）。
            // ⚠️ 放在滚动列**外面**：搜不到时下面整块换成一句提示，输入框不能跟着消失。
            AnimatedVisibility(
                visible = setSearching,
                enter = fadeIn(tween(180)) + expandVertically(tween(220)),
                exit = fadeOut(tween(120)) + shrinkVertically(tween(180)),
            ) {
                TextField(
                    value = setSearch,
                    onValueChange = { setSearch = it },
                    placeholder = { Text(AppCtx.s(R.string.settings_search_hint), fontSize = 14.sp) },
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

            if (setNoHit) {
                Text(
                    AppCtx.s(R.string.settings_search_none),
                    fontSize = 14.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 18.dp),
                )
            }

            Column(
                Modifier.padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {

                // ⓪ 不显示功能描述（2026-11-05 加）
                // 逸风：「给功能描述加一个总开关，显示为不显示功能描述，默认开启」，
                // 并补一句「我指的是每项功能下方的小字描述」。
                // 摆最顶上：默认是开着（说明全藏着），他得一眼找得到怎么放回来。
                // ⚠️ 这一行自己的说明**不跟着藏** —— 它解释的是开关本身。
                if (hit(SettingSec.Display)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_display))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_hide_desc),
                            subtitle = AppCtx.s(R.string.settings_hide_desc_note),   // ⚠️ 这行不跟着藏
                            icon = Icons.Outlined.Info,
                            divider = false,
                            trailing = {
                                Switch(
                                    checked = state.hideDescriptions,
                                    onCheckedChange = { state.switchHideDescriptions(it) },
                                )
                            },
                        )
                    }
                }
                }

                // ① 使用模式（2026-09-30 加）
                // 同一套数据模型、两套叫法。切一下：界面用词、列表、底栏、统计全都跟着换。
                // 两边账本各记各的 —— 当买家约的稿、当画师接的单，是两摞。
                if (hit(SettingSec.Mode)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_usage_mode))
                    InsetGroup {
                        GroupRow(
                            title = if (state.appMode == AppMode.BUYER) AppCtx.s(R.string.common_buyer) else AppCtx.s(R.string.common_artist),
                            subtitle = if (hideDesc) null else if (state.appMode == AppMode.BUYER)
                                AppCtx.s(R.string.settings_mode_buyer_desc)
                            else
                                AppCtx.s(R.string.settings_mode_client_desc),
                            icon = Icons.Outlined.SwapHoriz,
                            divider = false,
                            trailing = {
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    AppMode.entries.forEach { m ->
                                        SlimChip(m.label, state.appMode == m) { state.switchMode(m) }
                                    }
                                }
                            },
                        )
                    }
                    if (!hideDesc) {
                        Text(
                            AppCtx.s(R.string.settings_mode_separate),
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(start = 8.dp, top = 8.dp, end = 8.dp),
                        )
                    }
                }
                }

                // ①.5 外观（2026-10-03 加）
                //
                // 深浅色三选一。**为什么不跳系统设置**：深浅色是 App 自己能定的事，
                // 改完当场生效；语言才必须跳出去（系统规定，见下面「语言」一节）。
                if (hit(SettingSec.Appearance)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_appearance))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_theme),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_theme_desc),
                            icon = Icons.Outlined.DarkMode,
                            // ⚠️ 2026-10-03 改了三版，别再来回折腾：
                            //   ① 「长说明塞中间那列 + 英文三颗长胶囊」→ 标题被压成「一个字母一行」；
                            //   ② stackTrailing（胶囊另起一行）→ 逸风：「三颗另起一行看着不和谐」；
                            //   ③ stackSubtitle（说明另起一行）→ 逸风：「还是想要（模式那行那样的）排列」。
                            //   终版 = **跟上面「模式」那行完全同一个排列**：
                            //   图标 + 标题说明 + 胶囊，全在同一行，胶囊靠右、垂直居中。
                            //   能装下的前提是两件事一起做：
                            //     a. 胶囊文案短（System / Light / Dark，别再写 Follow System）；
                            //     b. 中间那句说明写短（settings_theme_desc 已压到 ~20 字，
                            //        窄列里自然折三行，跟「模式」那行一样高）。
                            //   哪天真装不下了，问题在文案长度，不是这个排列。
                            divider = false,
                            trailing = {
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    AppAppearance.entries.forEach { a ->
                                        SlimChip(a.label, state.appearance == a) {
                                            state.switchAppearance(a)
                                        }
                                    }
                                }
                            },
                        )
                    }
                }
                }

                // ①·6 主题颜色（2026-12-14 加）
                //
                // 跟 iOS 那边同一格功能（iOS 在「换个图标」下面）—— 4 套固定色。
                // ⚠️ 安卓**没有**「跟随图标」那个开关：系统不让 App 换图标，
                //    没东西可跟。（iOS 那个 setAlternateIconName 是苹果的 API。）
                if (hit(SettingSec.ThemeColor)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_theme_color))
                    InsetGroup {
                        Column(Modifier.padding(horizontal = 12.dp, vertical = 12.dp)) {
                            // 5 颗色点（4 套固定色 + 自定义）—— 一行铺开，字在下面
                            Row(
                                Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceEvenly,
                            ) {
                                ThemePalette.entries.forEach { p ->
                                    Column(
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        modifier = Modifier.clickable(
                                            interactionSource = remember { MutableInteractionSource() },
                                            indication = null,
                                        ) { state.switchThemeColor(p) },
                                    ) {
                                        PaletteDot(
                                            color = paletteDotColor(p),
                                            label = p.label,
                                            selected = state.themePalette == p,
                                        ) { state.switchThemeColor(p) }
                                        Spacer(Modifier.height(5.dp))
                                        Text(
                                            p.label,
                                            fontSize = 11.sp,
                                            color = if (state.themePalette == p)
                                                MaterialTheme.colorScheme.primary
                                            else MaterialTheme.colorScheme.onSurfaceVariant,
                                            fontWeight = if (state.themePalette == p) FontWeight.SemiBold
                                            else FontWeight.Normal,
                                        )
                                    }
                                }
                            }
                            Spacer(Modifier.height(12.dp))
                            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                            Spacer(Modifier.height(12.dp))
                            // 自定义颜色那一行 —— 点开自绘取色器（跟水印颜色同一支）
                            Row(
                                Modifier
                                    .fillMaxWidth()
                                    .clickable(
                                        interactionSource = remember { MutableInteractionSource() },
                                        indication = null,
                                    ) { showThemePicker = true },
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    AppCtx.s(R.string.settings_theme_custom_color),
                                    fontSize = 14.sp,
                                    color = MaterialTheme.colorScheme.onSurface,
                                )
                                Spacer(Modifier.weight(1f))
                                if (state.themePalette == ThemePalette.CUSTOM) {
                                    Box(
                                        Modifier
                                            .size(18.dp)
                                            .background(
                                                customColors(state.themeCustomHex).accent,
                                                CircleShape,
                                            ),
                                    )
                                    Spacer(Modifier.width(8.dp))
                                }
                                Text(
                                    state.themeCustomHex.ifBlank { "#2E74CA" },
                                    fontSize = 13.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }

                            // 2026-12-15 逸风：「用户选什么颜色就显示什么颜色就好」→「加个提示就行了」。
                            // ⚠️ 颜色**照原样用**，一点都不改；只有挑到在浅底/深底上看不清的
                            //    颜色时才提这一句。跟 iOS 同一个阈值（对比度 3:1）。
                            if (state.themePalette == ThemePalette.CUSTOM &&
                                needsReadabilityHint(parseHex(state.themeCustomHex) ?: 0xFF2E74CA.toInt())
                            ) {
                                Spacer(Modifier.height(8.dp))
                                Row(verticalAlignment = Alignment.Top) {
                                    Icon(
                                        Icons.Outlined.Warning,
                                        contentDescription = null,
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.size(14.dp),
                                    )
                                    Spacer(Modifier.width(6.dp))
                                    Text(
                                        AppCtx.s(R.string.settings_theme_low_contrast),
                                        fontSize = 12.sp,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                        }
                    }
                    if (!hideDesc) {
                        Spacer(Modifier.height(6.dp))
                        Text(
                            AppCtx.s(R.string.settings_theme_color_desc),
                            fontSize = 12.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 6.dp),
                        )
                    }
                }
                }

                // ①.7 触感（2026-10-07 加）
                //
                // 逸风原话：「我发现 Android 版软件没有震动欸，加上震动，
                // 同样是轻中重三档调节」。
                //
                // ⚠️ 「没震动」的真凶不是没写，是原来那条路（Compose 的
                //    HapticFeedbackType）在 ColorOS 上等于没有 —— 详见 Haptics.kt。
                //    这里只是把档位开关摆出来，实现在那边。
                //
                // 排列跟上面「深浅色」那行完全一致：图标 + 标题说明在左，
                // 三颗胶囊靠右、同一行、垂直居中。
                if (hit(SettingSec.Haptic)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_haptic))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_haptic_title),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_haptic_desc),
                            icon = Icons.Outlined.Vibration,
                            divider = false,
                            trailing = {
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    HapticLevel.entries.forEach { l ->
                                        SlimChip(l.label, state.hapticLevel == l) {
                                            // 换档那一瞬间自己就震一下（见 switchHaptic），
                                            // 所以「选中」这件事不用再额外震。
                                            state.switchHaptic(l)
                                        }
                                    }
                                }
                            },
                        )
                    }
                }
                }

                // ①.55 账本（2026-12-08 加，逸风提的「已交付自动归档」）
                //
                // 默认开着：推到「已交付」的单子自动收进归档，账本页少一条。
                // 关掉就还是老样子 —— 什么时候归档他自己说了算。
                if (hit(SettingSec.Ledger)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_ledger))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_auto_archive),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_auto_archive_note),
                            icon = Icons.Outlined.Archive,
                            divider = false,
                            trailing = {
                                Switch(
                                    checked = state.autoArchiveDelivered,
                                    onCheckedChange = { state.switchAutoArchiveDelivered(it) },
                                )
                            },
                        )
                    }
                }
                }

                // ①.6 语言（2026-10-03 加）
                //
                // ⚠️ 跟 iOS 版走的是**两条路**，别以为是没对齐：
                //    iOS 规定 per-App 语言只能由系统改，所以 iOS 那一行是「跳系统设置」；
                //    安卓 App 自己就能改（AppCompatDelegate），所以是弹 Sheet 选。
                if (hit(SettingSec.Language)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_language))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_language),
                            // 显示**当前这门语言**，比干列一串支持的语言有用
                            // ⚠️ 这行 subtitle 是「当前是哪门语言」的**值**，不是描述 —— 不跟着藏
                            subtitle = if (langNow.isEmpty())
                                AppCtx.s(R.string.settings_language_system)
                            else
                                LANGUAGES.firstOrNull { it.first == langNow }?.second
                                    ?: AppCtx.s(R.string.settings_language_system),
                            icon = Icons.Outlined.Language,
                            divider = false,
                            onClick = { showLangSheet = true },
                        )
                    }
                    if (!hideDesc) {
                        Text(
                            AppCtx.s(R.string.settings_language_note),
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(start = 8.dp, top = 8.dp, end = 8.dp),
                        )
                    }
                }
                }

                if (showLangSheet) {
                    LanguagePickerSheet(
                        prefs = prefs,
                        onDismiss = { showLangSheet = false },
                        onPicked = {
                            langNow = prefs.appLanguage     // 这一行当场显示新语言
                            showLangSheet = false
                            askRestart = true               // 不直接重启，先问一句
                        },
                    )
                }

                // 「要现在重启吗」—— 选语言之后才出现（2026-10-03 加）
                //
                // ⚠️ 这个 AlertDialog 必须挂在 Sheet **外面**：
                //    选完那一瞬间 Sheet 就被关掉了（showLangSheet = false），
                //    挂在里面的话它会跟着 Sheet 一起消失，用户根本看不见。
                if (askRestart) {
                    AlertDialog(
                        onDismissRequest = { askRestart = false },
                        title = { Text(AppCtx.s(R.string.settings_language_restart_title)) },
                        text = { Text(AppCtx.s(R.string.settings_language_restart_msg)) },
                        confirmButton = {
                            TextButton(onClick = {
                                askRestart = false
                                applyLocaleNow(context)
                            }) { Text(AppCtx.s(R.string.settings_language_restart_now)) }
                        },
                        dismissButton = {
                            TextButton(onClick = { askRestart = false }) {
                                Text(AppCtx.s(R.string.settings_language_restart_later))
                            }
                        },
                    )
                }

                // ② 保护 + 后台模糊（2026-10-08 拆成两行）
                //
                // 以前这两件事是一根绳：「保护」一开就必糊、关不了。
                // 逸风报「背景模糊不能单独关闭」+「关闭保护不需要验证」——
                // 两条 iOS 版早就有了（关保护前先验身、模糊单独一个开关），安卓这边补齐。
                if (hit(SettingSec.Security)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_security))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_protection),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_lock_desc),
                            icon = Icons.Outlined.Lock,
                            // 模糊那一行跟着出现时，这里要画分隔线
                            divider = lockOn,
                            trailing = {
                                Switch(checked = lockOn, onCheckedChange = { v ->
                                    val act = context as? FragmentActivity
                                    when {
                                        // 开：这台手机连指纹/锁屏密码都没有 → 开了就把自己锁在外面，先拦
                                        v && !BioLock.available(context) -> android.widget.Toast
                                            .makeText(context, AppCtx.s(R.string.settings_no_passcode_2), android.widget.Toast.LENGTH_LONG)
                                            .show()

                                        // 关：先验一次本人 —— 免得手机在别人手上被随手关掉。
                                        // ⚠️ 没验过就**什么都不做**：开关绑的是 lockOn，
                                        //    不动它 = 自动弹回原样（就是 iOS 那边 refused 回调干的事）。
                                        !v -> {
                                            if (act == null || !BioLock.available(context)) {
                                                // 没什么可验的（保护本来也不生效）→ 直接放行
                                                lockOn = false
                                                prefs.lockEnabled = false
                                                act?.syncPrivacyShield(prefs)
                                            } else {
                                                BioLock.authenticate(
                                                    activity = act,
                                                    // 说清楚「这次验身是为了关掉什么」——
                                                    // 系统弹窗上那句说明（跟 iOS 版一致）
                                                    reason = AppCtx.s(R.string.settings_lock_verify_reason),
                                                    onOk = {
                                                        lockOn = false
                                                        prefs.lockEnabled = false
                                                        act.syncPrivacyShield(prefs)
                                                    },
                                                    onNo = {
                                                        android.widget.Toast
                                                            .makeText(context, AppCtx.s(R.string.settings_lock_verify_failed), android.widget.Toast.LENGTH_LONG)
                                                            .show()
                                                    },
                                                )
                                            }
                                        }

                                        // 开：直接开
                                        else -> {
                                            lockOn = true
                                            prefs.lockEnabled = true
                                            act?.syncPrivacyShield(prefs)
                                        }
                                    }
                                })
                            },
                        )
                        // 模糊：只在保护开着的时候才有意义（保护一关，既不锁也不糊）
                        if (lockOn) {
                            GroupRow(
                                title = AppCtx.s(R.string.settings_blur),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_blur_desc),
                                icon = Icons.Outlined.BlurOn,
                                divider = false,
                                trailing = {
                                    Switch(checked = blurOn, onCheckedChange = { v ->
                                        blurOn = v
                                        prefs.blurInBackground = v
                                        (context as? FragmentActivity)?.syncPrivacyShield(prefs)
                                    })
                                },
                            )
                        }
                    }
                }
                }

                // ② 提醒
                if (hit(SettingSec.Reminders)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_reminders))
                    // 系统没给「精确闹钟」资格时下面会多一行（见 3.5.28 的注释）——
                    // 这一行决定的是「谁是这组里的最后一行」，好让分隔线画对
                    val showExactRow = !Reminders.exactAllowed(context)
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_remind_before_due),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_deadline_reminder_desc),
                            icon = Icons.Outlined.NotificationsActive,
                            // 开着提醒时下面还有「提醒时间」那行 → 这行要画分隔线
                            divider = reminderOn,
                            trailing = {
                                Switch(checked = reminderOn, onCheckedChange = { v ->
                                    reminderOn = v
                                    prefs.reminderEnabled = v
                                    Reminders.reschedule(context, state.items, v, reminderHour, reminderMinute)
                                    if (v) {
                                        // ① 先问通知权限（系统弹窗）
                                        askNotif()
                                        // ② 2026-10-05 晚加（3.5.35）：隔 0.9 秒再请一次
                                        //    「允许后台运行」—— 两个系统框前后脚出现，叠一起会看不清。
                                        //    这一下是**能一键授权**的那个（加进电池优化白名单），
                                        //    国产 ROM 的省电策略就不再压着闹钟，提醒才能自己准点响。
                                        //    「允许自启动」没做：安卓没有标准 API，各家的页面都不一样。
                                        android.os.Handler(android.os.Looper.getMainLooper()).postDelayed({
                                            Reminders.requestRunInBackground(context)
                                        }, 900)
                                    }
                                })
                            },
                        )

                        // 提醒时间（2026-10-05 加，3.5.36）
                        //
                        // 逸风原话：「显示通知的时间让用户自己决定比较好点，加一个时间选择器」。
                        // 之前是写死的 19:00；现在这行点一下弹 M3 的表盘选择器，改完立刻重排闹钟。
                        // ⚠️ 只在开关打开时出现 —— 提醒默认关着，关着的时候这行没有意义，
                        //    设置页也能保持着「一眼看清」的样子。
                        if (reminderOn) {
                            GroupRow(
                                title = AppCtx.s(R.string.settings_reminder_time),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_reminder_time_desc),
                                icon = Icons.Outlined.Schedule,
                                // 长说明另起一行通铺（规矩见 GroupRow 的 stackSubtitle 注释）
                                stackSubtitle = true,
                                divider = showExactRow,
                                trailing = {
                                    Text(
                                        clockText(
                                            reminderHour,
                                            reminderMinute,
                                            android.text.format.DateFormat.is24HourFormat(context),
                                        ),
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = MaterialTheme.colorScheme.primary,
                                    )
                                },
                                onClick = { showTimePicker = true },
                            )
                        }

                        // ⚠️ 2026-10-05 晚加（3.5.28）：系统没给「精确闹钟」资格时，多一行入口。
                        //    起因：逸风那台 OPPO（Android 16）只声明 USE_EXACT_ALARM 不管用，
                        //    闹钟 window=+1h —— 19:00 的提醒最晚能拖到 20:00。
                        //    这行**只在真没资格时出现**，开了以后自己就没了（不用手动摘）。
                        if (showExactRow) {
                            GroupRow(
                                title = AppCtx.s(R.string.settings_exact_alarm_title),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_exact_alarm_desc),
                                icon = Icons.Outlined.Schedule,
                                divider = false,
                                onClick = {
                                    // 跳到系统的「闹钟和提醒」授权页（安卓 12+ 才有这个页面）
                                    runCatching {
                                        context.startActivity(
                                            Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM)
                                                .setData(Uri.fromParts("package", context.packageName, null))
                                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                        )
                                    }
                                },
                            )
                        }
                    }
                    if (!hideDesc) {
                        Text(
                            AppCtx.s(R.string.settings_notification_hint),
                            fontSize = 11.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(start = 8.dp, top = 8.dp, end = 8.dp),
                        )
                    }
                }
                }

                // ③ 备份与恢复
                if (hit(SettingSec.Backup)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_backup_restore_2))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_export_backup),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_export_backup_desc),
                            icon = Icons.Outlined.FileDownload,
                            onClick = { onExport(state.toJsonString()) },
                        )
                        GroupRow(
                            title = AppCtx.s(R.string.settings_share_backup),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_share_backup_desc),
                            icon = Icons.Outlined.Share,
                            // 2026-10-05 改：不再直接弹分享面板，先过一道隐私提醒
                            onClick = { askShare = true },
                        )
                        // 导出 Excel 报表那一行 2026-10-07 撤掉了（逸风：「算了，撤掉这个功能，双端」）
                        GroupRow(
                            title = AppCtx.s(R.string.settings_restore_from_file),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_restore_ios_note),
                            icon = Icons.Outlined.Restore,
                            onClick = onImport,
                        )
                        // 二维码传输（2026-10-08 加，见 QrTransfer.kt）——
                        // 逸风要的「局域网扫码传输」。摆在这一节最后一行：
                        // 前面三条都是「跟文件打交道」，这条是「跟另一台手机打交道」。
                        GroupRow(
                            title = AppCtx.s(R.string.qr_entry),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.qr_entry_desc),
                            icon = Icons.Outlined.QrCode,
                            divider = false,
                            onClick = { qrRole = true },
                        )
                    }

                    // 二维码传输用的那两个窗（2026-10-08 加）。
                    // ⚠️ 它俩都是**窗口级**的（Dialog / BottomSheet 自己浮在最上面），
                    //    所以摆在哪里都行，别费劲去调位置。
                    if (qrRole) {
                        QrRoleDialog(
                            onNew = {
                                qrRole = false
                                onQrScan()
                            },
                            onOld = {
                                qrRole = false
                                // ⚠️ 现算：这里算出来的就是「码背后要发出去的那份东西」，
                                //    带着参考图可能好几 MB —— 只在用户真点「旧手机」时才做。
                                qrSheetText = state.toJsonString()
                            },
                            onDismiss = { qrRole = false },
                        )
                    }
                    // 出码那张走 **Sheet 弹出来**（逸风 2026-10-08 明确）—— 不占满屏。
                    qrSheetText?.let { text ->
                        QrShowSheet(
                            backupText = text,
                            onClose = { qrSheetText = null },
                        )
                    }
                }
                }

                // ③.5 小工具（2026-09-30 第三批）
                // ⚠️ 只在**画师模式**出现：报价计算器是画师向的（算价、报给客户）。
                //    2026-10-01 逸风：「买家模式不应出现这个」。
                if (state.appMode == AppMode.ARTIST) {
                if (hit(SettingSec.Tools)) {
                    Column {
                        SectionLabel(AppCtx.s(R.string.common_tools))
                        InsetGroup {
                            GroupRow(
                                title = AppCtx.s(R.string.artist_quote_calculator),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.common_tools_desc),
                                icon = Icons.Outlined.Calculate,
                                divider = false,
                                onClick = onOpenCalculator,
                            )
                        }
                    }
                }
                }

                // ③.6 常用语（2026-10-09 加，#7）
                //
                // ⚠️ 单独一组、**两种模式都显示**：买家和画师都要写备注，
                //    所以不能塞进上面那个「只在画师模式出现」的小工具组里。
                if (hit(SettingSec.Phrases)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.phrase_section))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.phrase_title),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.phrase_subtitle),
                            icon = Icons.Outlined.Checklist,
                            divider = false,
                            // 右边显示「已存几条」——跟崩溃记录那一行一个做法（0 条不显示）
                            trailing = {
                                if (state.phrases.isNotEmpty()) InfoValue("${state.phrases.size}")
                            },
                            onClick = onOpenPhrases,
                        )
                    }
                }
                }

                // ③.7 帮助（2026-10-01 加）
                // 逸风：「建议出帮助选项，因为后续功能越多，用户越难以自己摸索」。
                // 放这儿（小工具之后、关于之前）—— 顺序上刚好是「用的东西 → 不会就查 → 别的」。
                if (hit(SettingSec.Help)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.help_title))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.help_how_to_use_2),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.help_how_to_use_desc_2),
                            icon = Icons.Outlined.HelpOutline,
                            divider = false,
                            onClick = onOpenHelp,
                        )
                    }
                }
                }

                // ③.7 更新（2026-10-03 加，**只有安卓版有**）
                //
                // 逸风要的「自动更新功能仅限于 Android」——
                // iOS 那边沙盒里本来就不让自装、只能走 App Store，所以那边没有这一块，
                // 别以为是漏做了。
                //
                // ⚠️ 这一块给 App 带来了**第一个网络权限**，隐私政策里那几条
                //    「完全不联网」的文案全跟着改了（见 PrivacyScreen.kt 顶部注释）。
                if (hit(SettingSec.Update)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_update_section))
                    InsetGroup {
                        // ⚠️ 老机兼容版（2026-10-07 加）：这一整块**锁死**。
                        //
                        //    为什么：这台华为老机（nova 3 / 鸿蒙 2.0）上新版跑不好，
                        //    专门给它做了这份兼容版。要是她还能「检查更新」升回通用版，
                        //    前面这趟适配就白做了 —— 所以两行都压成灰的。
                        //
                        //    ⚠️ 灰归灰，**onClick 还挂着**：逸风要的是「点了弹窗说一句」，
                        //       不是彻底点不动（那是 Material 的 `enabled = false`，会一声不吭）。
                        //    ⚠️ 那个 `Switch(onCheckedChange = null)` 是**故意的**：
                        //       Material 的 Switch 在 onCheckedChange 传 null 时不挂 toggleable，
                        //       于是点它判不到「开关」上、会冒泡给整行 → 正好走弹窗那条路。
                        if (BuildConfig.LEGACY_COMPAT) {
                            GroupRow(
                                title = AppCtx.s(R.string.settings_update_check),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_update_locked_short),
                                icon = Icons.Outlined.SystemUpdate,
                                dimmed = true,
                                onClick = { showUpdateLocked = true },
                            )
                            GroupRow(
                                title = AppCtx.s(R.string.settings_update_auto),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_update_locked_short),
                                icon = Icons.Outlined.Autorenew,
                                divider = false,
                                dimmed = true,
                                trailing = { Switch(checked = false, onCheckedChange = null) },
                                onClick = { showUpdateLocked = true },
                            )
                        } else {
                            GroupRow(
                                title = AppCtx.s(R.string.settings_update_check),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_update_check_desc, versionName),
                                icon = Icons.Outlined.SystemUpdate,
                                onClick = {
                                    // 手动点 = 他明确要，忽略之前「跳过这个版本」的记录
                                    updateScope.launch { doCheck(context, prefs, ignoreSkip = true) { updateStatus = it } }
                                },
                            )
                            GroupRow(
                                title = AppCtx.s(R.string.settings_update_auto),
                                subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_update_auto_desc),
                                icon = Icons.Outlined.Autorenew,
                                divider = false,
                                trailing = {
                                    Switch(checked = autoUpdate, onCheckedChange = { v ->
                                        autoUpdate = v
                                        prefs.updateAutoCheck = v
                                    })
                                },
                            )
                        }
                    }
                }
                }

                // ④ 关于
                if (hit(SettingSec.About)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_about))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_version),
                            icon = Icons.Outlined.Info,
                            trailing = { InfoValue(AppCtx.s(R.string.settings_version_android, versionName)) },
                            // 彩蛋入口：连点七下（2026-10-06 加）。
                            // 每下都轻轻震一次，不然「点着没反应」很容易被当成卡了。
                            onClick = {
                                lightTick(eggHaptic)
                                versionTaps += 1
                                if (versionTaps >= 7) {
                                    versionTaps = 0
                                    showEgg = true
                                }
                            },
                        )
                        // 首次启动已经强制读过一遍，这里留个入口随时能翻回来
                        GroupRow(
                            title = AppCtx.s(R.string.privacy_policy_title),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_offline_note),
                            icon = Icons.Outlined.PrivacyTip,
                            onClick = onOpenPrivacy,
                        )
                        // 反馈渠道（2026-09-29 加）：App 不联网，所以是「帮你写好，你自己发」
                        GroupRow(
                            title = AppCtx.s(R.string.help_feedback_title),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_feedback_desc),
                            icon = Icons.Outlined.Email,
                            onClick = onOpenFeedback,
                        )
                        // 崩溃记录（2026-10-07 加）：本机存着的崩溃记录，手动翻 / 手动发。
                        // 右边那个数字**有记录才显示**（没记录不摆 0，不给红点压力）。
                        GroupRow(
                            title = AppCtx.s(R.string.crash_log_title),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.crash_log_desc),
                            icon = Icons.Outlined.BugReport,
                            trailing = { if (crashCount > 0) InfoValue("$crashCount") },
                            onClick = onOpenCrashLog,
                        )
                        GroupRow(title = AppCtx.s(R.string.common_count), subtitle = AppCtx.s(R.string.common_current_mode_all), trailing = { InfoValue(AppCtx.s(R.string.common_count_of_total, state.modeItems.size, state.items.size)) })
                        GroupRow(title = AppCtx.s(R.string.common_archived), trailing = { InfoValue("${state.modeItems.count { it.archived }} 条") })
                        GroupRow(
                            title = AppCtx.s(R.string.settings_data_storage),
                            divider = false,
                            trailing = { InfoValue(AppCtx.s(R.string.settings_local_storage)) },
                        )
                    }
                }
                }

                // ⑤ 支持作者（2026-10-06 加，**只有安卓版有**）
                //
                // 逸风要的「加赞助功能」就落成这一行 —— 刻意做成**安静的入口**：
                // 放在设置页最底下、只有一枚小爱心、不做计数、主界面一个字都不出现。
                // 理由：他现在缺的不是钱，是「有人在用」的确认；而收不到的时候，
                // 任何计数都只是在提醒他「没人给」。
                //
                // ⚠️ iOS 版没有这一块（那边必须走 App Store 内购），别以为是漏做了。
                if (hit(SettingSec.Support)) {
                Column {
                    SectionLabel(AppCtx.s(R.string.settings_support_section))
                    InsetGroup {
                        GroupRow(
                            title = AppCtx.s(R.string.settings_support_title),
                            subtitle = if (hideDesc) null else AppCtx.s(R.string.settings_support_desc),
                            icon = Icons.Outlined.FavoriteBorder,
                            divider = false,
                            onClick = onOpenSponsor,
                        )
                    }
                }
                }

                // 检查更新那个框（2026-10-03 加）——
                // 「分享备份」的隐私提醒（2026-10-05 加）
                //
                // ⚠️ 备份 JSON 是**明文**：画师名、金额、备注、联系方式、参考图（base64）全在里面，
                //    发出去就等于全交出去。所以分享前先拦一句，别指望人记得。
                //    逸风原话：「分享 json 文件的时候建议弹窗提醒请妥善保管文件，
                //    因为里面保存了隐私信息」。
                if (askShare) {
                    AlertDialog(
                        onDismissRequest = { askShare = false },
                        title = { Text(AppCtx.s(R.string.share_warn_title)) },
                        text = {
                            Text(
                                AppCtx.s(R.string.share_warn_body),
                                fontSize = 13.sp,
                                lineHeight = 20.sp,
                            )
                        },
                        confirmButton = {
                            TextButton(onClick = {
                                askShare = false
                                // 2026-11-17 起：不再直接分享明文 —— 先让他设个密码，加密后才发出去
                                pwd = ""; pwd2 = ""; pwdErr = null; askPwd = true
                            }) { Text(AppCtx.s(R.string.share_warn_continue)) }
                        },
                        dismissButton = {
                            TextButton(onClick = { askShare = false }) {
                                Text(AppCtx.s(R.string.common_cancel))
                            }
                        },
                    )
                }

                // 设密码（2026-11-17 加）：两个框防手滑 —— 密码打错一次，这份备份就再也打不开了
                if (askPwd) {
                    AlertDialog(
                        onDismissRequest = { askPwd = false },
                        title = { Text(AppCtx.s(R.string.pwd_set_title)) },
                        text = {
                            Column {
                                Text(
                                    AppCtx.s(R.string.pwd_set_note),
                                    fontSize = 13.sp,
                                    lineHeight = 19.sp,
                                )
                                Spacer(Modifier.height(10.dp))
                                OutlinedTextField(
                                    value = pwd,
                                    onValueChange = { pwd = it; pwdErr = null },
                                    label = { Text(AppCtx.s(R.string.pwd_ph)) },
                                    singleLine = true,
                                    visualTransformation = PasswordVisualTransformation(),
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                                    modifier = Modifier.fillMaxWidth(),
                                )
                                Spacer(Modifier.height(8.dp))
                                OutlinedTextField(
                                    value = pwd2,
                                    onValueChange = { pwd2 = it; pwdErr = null },
                                    label = { Text(AppCtx.s(R.string.pwd_ph2)) },
                                    singleLine = true,
                                    visualTransformation = PasswordVisualTransformation(),
                                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                                    modifier = Modifier.fillMaxWidth(),
                                )
                                val err = pwdErr
                                if (err != null) {
                                    Spacer(Modifier.height(8.dp))
                                    Text(err, fontSize = 12.5.sp, color = MaterialTheme.colorScheme.error)
                                }
                            }
                        },
                        confirmButton = {
                            TextButton(onClick = {
                                when {
                                    pwd.length < 6 -> pwdErr = AppCtx.s(R.string.pwd_err_short)
                                    pwd != pwd2 -> pwdErr = AppCtx.s(R.string.pwd_err_mismatch)
                                    else -> {
                                        val sealed = BackupCrypto.seal(state.toJsonString(), pwd)
                                        if (sealed == null) {
                                            pwdErr = AppCtx.s(R.string.pwd_err_seal)
                                        } else {
                                            askPwd = false
                                            onShare(sealed, Backup.fileName(manual = true))
                                        }
                                    }
                                }
                            }) { Text(AppCtx.s(R.string.pwd_do)) }
                        },
                        dismissButton = {
                            TextButton(onClick = { askPwd = false }) {
                                Text(AppCtx.s(R.string.common_cancel))
                            }
                        },
                    )
                }

                // 老机兼容版点了灰掉的「更新」→ 说明一句（2026-10-07 加）。
                // 文案是逸风定的：「为保障您的使用体验，更新功能无法对您开放」。
                if (showUpdateLocked) {
                    AlertDialog(
                        onDismissRequest = { showUpdateLocked = false },
                        title = { Text(AppCtx.s(R.string.settings_update_check)) },
                        text = {
                            Text(
                                AppCtx.s(R.string.settings_update_locked),
                                fontSize = 13.5.sp,
                                lineHeight = 20.sp,
                            )
                        },
                        confirmButton = {
                            TextButton(onClick = { showUpdateLocked = false }) {
                                Text(AppCtx.s(R.string.update_ok))
                            }
                        },
                    )
                }

                // 彩蛋（2026-10-06 加）：连点七下版本号弹的小单子。
                // 跟上面那些框一个规矩：挂在最下面，别挤乱设置项的缩进。
                if (showEgg) {
                    EasterEggSheet(onDismiss = { showEgg = false })
                }

                // 提醒时间选择器（2026-10-05 加，3.5.36）
                // 跟上面那些框一个规矩：挂在最下面，不挤乱设置项的缩进。
                // 自定义主题色取色器（2026-12-14 第二轮加）——
                // 跟水印颜色同一个自绘取色器（安卓没有系统取色器）
                if (showThemePicker) {
                    ColorPickerDialog(
                        initialArgb = parseHex(state.themeCustomHex) ?: 0xFF2E74CA.toInt(),
                        onPick = { argb ->
                            state.switchThemeCustomHex(
                                String.format("#%06X", 0xFFFFFF and argb)
                            )
                            showThemePicker = false
                        },
                        onDismiss = { showThemePicker = false },
                    )
                }

                if (showTimePicker) {
                    ReminderTimeDialog(
                        hour = reminderHour,
                        minute = reminderMinute,
                        is24 = android.text.format.DateFormat.is24HourFormat(context),
                        onDismiss = { showTimePicker = false },
                        onConfirm = { h, m ->
                            reminderHour = h
                            reminderMinute = m
                            prefs.reminderHour = h
                            prefs.reminderMinute = m
                            // 改完**立刻**按新时点重排一遍闹钟 ——
                            // 不然得等下次改数据/重开 App 才生效（那个「改时间不重排」的坑见知识库）
                            Reminders.reschedule(context, state.items, reminderOn, h, m)
                            showTimePicker = false
                        },
                    )
                }

                // 挂在最下面而不是上面那块里：Dialog 是另一个窗口，放哪儿都行，
                // 放这儿是为了别把上面那串设置项的缩进搞乱。
                UpdateDialog(updateStatus, prefs) { updateStatus = it }

                Spacer(Modifier.height(28.dp))
            }
        }
    }
}

// MARK: - 选语言（2026-10-03 加）
//
// ⚠️ 走的路子跟 iOS 版**不一样**，别以为是没对齐：
//    iOS 规定 per-App 语言只能由系统改，所以那边是「跳系统设置」；
//    安卓 App 自己就能改（AppCompatDelegate.setApplicationLocales），所以是弹 Sheet。
//
// ⚠️ 还有个容易误会「按钮点了没用」的地方：
//    光把选择存下来，界面**不会**自己变 —— 资源是启动时按语言加载好的。
//    真正换语言靠三件事一起  ——
//      ① 存进 [Prefs.appLanguage]（自己存，不用 AppCompatDelegate，原因见那边的注释）
//      ② MainActivity.attachBaseContext 把语言塞进 Configuration
//      ③ MainActivity.onCreate 里 AppCtx.init(...) 连 applicationContext 一起包上
//          （少这一步：App 自己的字一个都不会变，只有系统弹的字变）
//    ⚠️ 但**不在这里直接重启**（2026-10-03 改）：直接闪重启太难看，
//    这里只负责存选择 + 回调出去，由设置页弹一个确认框问「要现在重启吗」。

/** 语言选项：tag 为空 = 跟随系统 */
private val LANGUAGES: List<Pair<String, String>> = listOf(
    "" to "",                          // 显示名运行时再取（要跟着语言走）
    "zh-CN" to "简体中文",
    "zh-HK" to "繁體中文（香港）",
    "zh-TW" to "繁體中文（台灣）",
    "en-GB" to "English (UK)",
    "en-US" to "English (US)",
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun LanguagePickerSheet(
    prefs: Prefs,
    onDismiss: () -> Unit,
    onPicked: () -> Unit,
) {
    val current = remember { prefs.appLanguage }

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.padding(bottom = 28.dp)) {
            Text(
                AppCtx.s(R.string.settings_language),
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(start = 20.dp, bottom = 6.dp),
            )
            LANGUAGES.forEach { (tag, name) ->
                val label = if (tag.isEmpty()) AppCtx.s(R.string.settings_language_system) else name
                val picked = current == tag
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clickable {
                            prefs.appLanguage = tag
                            // 点的是当前这门语言 → 无事发生，别拿重启框烦他
                            if (picked) onDismiss() else onPicked()
                        }
                        .padding(horizontal = 20.dp, vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(label, fontSize = 15.sp, modifier = Modifier.weight(1f))
                    if (picked) {
                        Icon(Icons.Outlined.Check, contentDescription = null,
                             tint = MaterialTheme.colorScheme.primary)
                    }
                }
            }
        }
    }
}

/**
 * 让新语言真正生效。**用户点了「现在重启」才走这里。**
 *
 * 优先 `recreate()`：只把当前 Activity 重建一遍 ——
 *   `attachBaseContext` 会重新塞一次 locale，界面原地切过来，
 *   不会「唰」地跳出 App 再跳回来（逸风 2026-10-03 说那样太难看）。
 * 万一 context 拿不到 Activity，退回整进程重启兜底。
 *
 * ⚠️ 为什么不能只调 setApplicationLocales 就完事：
 *    AppCompat 那套「自动重建界面」只对 AppCompatActivity 生效，
 *    而 MainActivity 继承的是 FragmentActivity（要用它自带的下滑返回），
 *    所以得自己动手 —— 见 MainActivity.attachBaseContext 的注释。
 */
private fun applyLocaleNow(context: Context) {
    val activity = context as? android.app.Activity
    if (activity != null) {
        activity.recreate()
    } else {
        restartApp(context)
    }
}

/**
 * 兜底：整进程重启。
 *
 * 为什么需要重启：安卓的资源是**启动时**按当前 locale 加载好的，
 * 不重启的话已经画出来的界面不会自己换（除非整个工程改用 `stringResource()` 走 Compose 重组，
 * 但那样「非界面代码」那 200 多处又够不着了 —— 见 AppCtx 的注释）。
 */
private fun restartApp(context: Context) {
    val i = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
    context.startActivity(i)
    Runtime.getRuntime().exit(0)
}

@Composable
private fun InfoValue(v: String) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            v,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

/**
 * 提醒时间选择器（2026-10-05 加，3.5.36）。
 *
 * ⚠️ 为什么自己搭 Dialog 而不是用 AlertDialog：
 *    M3 的表盘 [TimePicker] 自身宽 328dp，而 AlertDialog 左右各留 24dp 内边距，
 *    在 360dp 宽的手机上表盘会被切掉边。自己搭的只留 12dp，什么机器都放得下。
 * ⚠️ 表盘默认是「横排」（表盘 + 右侧输入框并排，给平板/横屏用的），
 *    手机上必须显式给 [TimePickerLayoutType.Vertical]（表盘在上、两个数字框在下）。
 * ⚠️ 点「取消」或点外面 = 没改任何东西（只有 [onConfirm] 才写盘）。
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ReminderTimeDialog(
    hour: Int,
    minute: Int,
    is24: Boolean,
    onDismiss: () -> Unit,
    onConfirm: (Int, Int) -> Unit,
) {
    val st = rememberTimePickerState(initialHour = hour, initialMinute = minute, is24Hour = is24)
    Dialog(onDismissRequest = onDismiss) {
        Surface(
            shape = RoundedCornerShape(28.dp),
            color = MaterialTheme.colorScheme.surface,
            tonalElevation = 6.dp,
        ) {
            Column(
                Modifier.padding(horizontal = 12.dp, vertical = 20.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    AppCtx.s(R.string.settings_reminder_time),
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                )
                Spacer(Modifier.height(12.dp))
                TimePicker(state = st, layoutType = TimePickerLayoutType.Vertical)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                    TextButton(onClick = onDismiss) { Text(AppCtx.s(R.string.common_cancel)) }
                    TextButton(onClick = { onConfirm(st.hour, st.minute) }) {
                        Text(AppCtx.s(R.string.common_done))
                    }
                }
            }
        }
    }
}

/**
 * 彩蛋（2026-10-06 加，3.5.38）。
 *
 * 逸风 2026-10-06 原话：「还是弹一个 Sheet，标题是你真的很闲，内容居中，是"看来你真的很闲了"」——
 * 文案就这两句，别自作聪明往里加东西。
 *
 * ⚠️ 触发方式：设置 → 关于 →「版本」那行**连点七下**（见上面 GroupRow 的 onClick）。
 *    为什么是七下：安卓查「开发者选项」就是连点版本号七下，借这个老规矩当暗门。
 * ⚠️ 文案走词条（easter_title / easter_body），4 个语言包都补了 ——
 *    绝不在代码里写死中文：切语言时那两行会当场露馅（3.5.37 修的就是这一类毛病）。
 * ⚠️ 高度交给自己撑（只有两行字），别给死高 —— 英文那句比中文长，给死了会被裁。
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun EasterEggSheet(onDismiss: () -> Unit) {
    val haptic = LocalHapticFeedback.current
    ModalBottomSheet(
        onDismissRequest = {
            lightTick(haptic)
            onDismiss()
        },
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surface,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .padding(horizontal = 24.dp)
                .padding(bottom = 44.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text(
                AppCtx.s(R.string.easter_title),
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(Modifier.height(30.dp))
            Text(
                AppCtx.s(R.string.easter_body),
                fontSize = 20.sp,
                fontWeight = FontWeight.Medium,
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}
