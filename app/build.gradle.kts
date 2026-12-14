plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
}

// 3.9.40：读 keystore.properties 用。
// ⚠️ 必须 import，不能在 android{} 里写 `java.util.Properties()` ——
//    那儿的 `java` 会被 Project 的 `java` 扩展抢走，编译报 `Unresolved reference: util`。
import java.util.Properties

android {
    namespace = "com.yifeng.commissionbook"
    compileSdk = 36

    // 🔑 2026-11-28（3.9.40）：签名从「借用 debug key」改成**专用 release key**。
    //
    //   老做法：release 用 `signingConfigs.getByName("debug")` = `~/.android/debug.keystore`。
    //   debug key 是**跟着机器走**的，抹机 / 换账户就没了 —— 2026-11-28 就是这么丢的
    //   （整机恢复出厂，旧账户连同 `~/.android` 一起消失，全盘 find 无任何 keystore）。
    //   后果不是「重编一下」那么简单：**新 key 的证书指纹跟线上包不一致，老用户装不上新版**，
    //   而那位开「保护」就闪退的鸿蒙用户，唯一的解法恰恰是装新版 —— 所以这次是硬伤。
    //
    //   ⇒ 现在：RSA 2048 / 36500 天 / alias `commissionbook`，密码放 `keystore.properties`
    //     （已进 .gitignore，**不进仓库**）。有 properties 就用它，没有就退回 debug，
    //     这样别人 clone 下来照样能编，Codex 那边也不至于卡住。
    //
    //   ⛔ **这个 jks + 密码必须三重备份**（iCloud / 手机 / 另一台机器）。
    //      再丢一次，就又是一次「全体用户卸载重装、本地数据全没」。
    val keystorePropsFile = rootProject.file("keystore.properties")
    val keystoreProps = Properties().apply {
        if (keystorePropsFile.exists()) keystorePropsFile.inputStream().use { load(it) }
    }

    signingConfigs {
        create("release") {
            if (keystorePropsFile.exists()) {
                storeFile = file(keystoreProps.getProperty("storeFile"))
                storePassword = keystoreProps.getProperty("storePassword")
                keyAlias = keystoreProps.getProperty("keyAlias")
                keyPassword = keystoreProps.getProperty("keyPassword")
                enableV1Signing = true
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }

    defaultConfig {
        applicationId = "com.yifeng.commissionbook"
        minSdk = 26
        targetSdk = 36
        // 2026-10-08：二维码传输（局域网扫码，见 QrTransfer.kt / QrScanActivity.kt）。
        // 逸风定的「这算一次大版本」——它第一次给 App 带来**相机权限**，
        // 隐私政策也跟着升到第六版，所以是大版本。
        // 3.9.1：当天第二版 —— 出码 Sheet 改**弹全屏**、底下那行去掉红字。
        // 3.9.3：当天第四版 —— 真凶抓到：安卓 targetSdk 36 **默认禁止明文 HTTP**，
        //        而拉备份用的是 HttpURLConnection → 请求还没出手机就被系统拦掉，
        //        还伪装成「不在同一个 Wi-Fi」（iOS 扫安卓通、反方向不通就是这个原因）。
        //        改成裸 TCP socket 手拼 GET，不碰明文策略；失败原因也一并带到弹窗里。
        // 3.9.2：当天第三版 —— 逸风实测「五分钟倒计时内码也在一直变，这不应该」，
        //        把「口令每 10 秒轮换」撤掉：整场 5 分钟就一张码，不变，到点才作废。
        // 3.9.3：当天第四版 —— 修「安卓扫 iOS 报不在同一个 Wi-Fi」的真凶：
        //        安卓 9 起 targetSdk≥28 默认禁明文 http，HttpURLConnection 直接被系统拦。
        //        拉数据改走**裸 TCP socket 手拼 GET**（明文策略管不到裸 socket），
        //        顺带没给 App 开任何明文口子；失败时把原始报错小字附在弹窗里。
        // 3.9.4：当天第五版 —— 修 3.9.3 带出来的回归：拉数据原来写在主线程，
        //        主线程被占住 → 取景页退不回来，用户看到的是「对着码一直没反应」。
        //        挪到独立线程 + 中间加「正在传输…」。
        // 3.9.5：当天第五版（**这一版推通道**）。四件事一起：
        //        ① 连接超时 4s → 8s；超时弹窗补上「网络禁止设备互连（AP 隔离）/ 建议开热点」这条出路；
        //        ② 扫码页埋面包屑（崩溃记录里能看到「二维码 · 扫码页」）；
        //        ③ 两句**已经不实**的旧文案改准（崩溃记录页那句「不联网、不要权限」+
        //           网络那条补上「二维码传输只在同一个 Wi-Fi 内通信」）；
        //        ④ 出码页去掉红字、Sheet 全屏、码不再每 10 秒轮换。
        // 3.9.6：当天第六版 —— **纯为绕开镜像缓存而升的号**。
        //        起因：3.9.5 推上去之后，四个源里 ghproxy.net 那份 version.json 还是旧的
        //        （size 2441952 ≠ 本次的 2442584），但 versionCode 同样是 92 ——
        //        App「取版本号最大」时可能挑中这份旧清单，拿旧 sha 去校新包会装不上，
        //        就算装上也是没带 AP 隔离提示的那一版，而版本号一样、以后不再提示更新。
        //        升到 93 之后，新鲜的那些源版本号更大，一定赢。**行为与 3.9.5 完全一致。**
        // 3.9.7：政策正文补一条「二维码传输」（跟 iOS 那边对齐）—— **纯文案，行为一行没动**。
        // 3.9.12（2026-10-11）：**回滚版** —— 逸风「算了，全部回滚到 v3.9.10」。
        //        3.9.11 那版（设置页「收进」+「更多」二级页）试完不要了，代码已整份退回
        //        3.9.10 的状态（`git checkout -- app/`，见 commit 3687e62）。
        //        ⚠️ 版本号仍是 3.9.10（逸风要的就是「回到 3.9.10」），
        //           但 versionCode 必须给 99：他手机上装的是 3.9.11（code 98），
        //           安卓**不允许装版本号更低的包**（INSTALL_FAILED_VERSION_DOWNGRADE），
        //           给 97 他会看到「应用未安装」。给 99 就能直接覆盖装、数据一条不丢。
        //           通道那边仍是 code 97 / 3.9.10 → 本地 99 比它大，不会弹更新（这正是我们要的）。
        //           下次真发新版从 100 起，照样是递增的。
        // 3.9.12（2026-10-11 第二次）：**正式发版** —— Codex 接手的首轮界面打磨。
        //        ① 大标题右「+」改实心主色（原来跟搜索两颗长得一模一样、一眼分不出主操作）
        //        ② 进度卡推进/退回箭头视觉减重（原「实心淡底+圈」比进度条还抢眼）→ 无底轻箭头、
        //           按下才浮一层淡底；退回压一档（推进才是主操作）；
        //           ⚠️ **可点区域仍 34dp、两侧位置没变**（「不会点错」是逸风明确要求，不能丢）
        //        ③ 年度报告卡补一句描述（4 语种）；④ 补 debug 的 BuildConfig.LEGACY_COMPAT
        //           （原来 assembleDebug 从来编不过，代码里六处引用它）
        //        ⚠️ versionName 必须离开 3.9.10 —— 否则用户更新完在「关于」里看不出成没成。
        // 3.9.13（2026-10-11 第三次）：**画师图片备注删图补二次确认**。
        //        原来点缩略图右上角 ✕ 是一点就删（`onRemove = { state.removeArtistPhoto(...) }`），
        //        现改成：点 ✕ 先弹系统确认框（Material3 AlertDialog，「删除」红 /「取消」退路），
        //        确认后才真删。删图不可逆，跟约稿条目那边「删除先弹确认」一个规矩
        //        （归档 / 放回那种可逆的才不弹）。⚠️ 只动画师这一侧的**调用点**，
        //        共用的 PhotoStrip 组件一行没改 → 约稿那边「参考图」删除行为不受影响。
        // 3.9.14（2026-10-12）：**画师页加排序**。照账本页那套（圆形按钮 + 下拉、选中打勾）
        //        抄了一份 ArtistSort：按约稿次数（默认，跟原来写死的顺序一致）/ 按最近约稿 / 按名字。
        //        只改列表显示顺序，不碰数据；画师卡片先后 + 卡内那摞**两处**都过排序。
        //        新增 artist_sort_by_count / _recent / _name（4 语种齐）。
        // 3.9.16（2026-10-12）：**画师图片大图页**两处（逸风要的，**只动画师这一侧**）：
        //        ① 左上角加垃圾桶「删除此照片」→ 走原有的二次确认（跟缩略图 ✕ 同一条路）；
        //        ② 右上角分享改成**直接发磁盘上的原图文件**（FileProvider + ACTION_SEND + EXTRA_STREAM，
        //           不烧水印、不重编码）；文件不在就不显示这颗按钮。
        //        ⚠️ 关页方式一字未动（系统小托柄往下拖 / 点旁边黑边 / 系统返回），这页本来就没有 ✕。
        //        ⚠️ 共用的 PhotoViewer 只加了两个**带默认值**的参数（onDelete / shareOriginal），
        //           默认 = 老行为 → 约稿「参考图」那边的调用点一行没改、画面一模一样。
        //        没加新词条：分享复用 common_share、删除复用 common_delete_2（4 语种都现成有）。
        // 3.9.20（2026-10-13）：**画师页也加上分类**（逸风：「在画师页面也加上分类，不只是详情页」）：
        //        ① 买家模式**按分类分段显示**：一档一段，段标题 = 分类名（`SectionLabel`），
        //           顺序 = 分类清单的顺序（常稿在最前，他自己加的在后面）。
        //        ② **空档不画** —— 一个光标题下面啥也没有，比不显示更乱。
        //        ③ 卡片上那个分类小标签**撤了**：段标题已经说清分类，卡片再挂一遍是同一句话说两遍
        //           （`state.showsCategoryBadge` 留着，要恢复把它接回去就行）。
        //        ⚠️ 与 iOS 同日同形状：先在「条目/分组」那层切段，**不动数据**；段里顺序还归排序管。
        //        ⚠️ 段标题 `item` 的 key 用**序号**：分类名是他自己打的、可能重名，
        //           重名 → 抢同一个 key → LazyColumn 直接崩。
        //        ⚠️ `categoryDefs` 加了「REGULAR 必须在」的保险（见 AppState）；
        //           `bySection` 末尾再垫一个 `ifEmpty` —— 宁可不分段，也绝不摆空列表。
        //        ⚠️ 第一版（3.9.19/code107，未发）是「顶上那排筛选胶囊」，逸风看了说「不是这样」
        //           → 当场改成分段。`artist_sort_by_category` / `artist_category_empty`
        //           两条词条暂留未用（4 语种都在），要回到筛选/按分类排序时能直接用。
        // 3.9.21（2026-10-13 中午）：**段标题调大**（逸风：「Android版的分段小标题是不是太小了」）。
        //        第一版直接复用了设置页那个 `SectionLabel`（12sp 灰）——那是「分组说明」的尺寸；
        //        段标题是**一整段的主标题**，改成 **14sp / 半粗 / onSurface**，
        //        非第一段再垫 8dp 上间距（卡片名 16sp 半粗，层次仍压得住）。
        //        ⚠️ 只有安卓这一版；**iOS 那边不动** —— iOS 用的是系统 `Section` 表头，
        //           那是平台自己的样子（他这次指的也是安卓）。
        // 3.9.22（2026-10-13 傍晚）：**画师页的分类段能折叠**（逸风看了 TestFlight 的
        //        「以前测试过」那一栏，说「可以把小标题下的东西折叠起来」）：
        //        ① 点段标题（分类名那一行）→ 收起 / 展开；收起来就只剩标题那一行。
        //        ② 标题右边挂**人数** + 一个小箭头（90°=展开 / 0°=收起，转着走不硬切）。
        //        ③ 折叠状态是 `remember` **不落盘**，重新打开 App 一律**全展开** ——
        //           老用户升级上来看到的东西跟以前一模一样。
        //        ⚠️ 跟 iOS 同日同形状；`ArtistSection`（id/title/items）那个小结构就是为它加的。
        //        ⚠️ 段标题仍是 **14sp / 半粗 / 主文字色**（3.9.21 他拍过「太小了」），
        //           现在包在 `SectionHeaderRow` 里，顺手把「整行可点 + 箭头转」一起做了。
        // 3.9.23（2026-10-13 晚）：段标题那一行的**箭头和数字**照 TestFlight 对齐。
        //        逸风看了真机截图的反馈原话：「我要求尽量使用原生的组件，原生组件是蓝色箭头的，
        //        而且展开的时候没有数字，只有收起的时候会显示一个蓝色箭头跟数字」。
        //        ⇒ ① 数字**只在收起时**出现；② 数字和箭头都改用**主题色**（冰蓝），不再是灰的。
        //        ⚠️ 排序**没动** —— 安卓的 `sortedByDescending` / `groupBy` 天生保序，
        //           不会像 iOS 那样「同次数的人来回跳」（那个是 Swift 不保序 + 字典哈希顺序闹的）。
        // 3.9.24（2026-10-13 晚）：段标题右边那个数字跟标题**一般大**。
        //        逸风原话：「iOS 版箭头跟数字可以跟小标题字号一样大」→ 安卓一起跟（不然两端不一样）。
        //        数字 12sp → **14sp**（=段标题的字号）；箭头图标仍是 18dp（Material 里 18dp 的
        //        chevron 跟 14sp 的字放一起，视觉高度本来就相当，不用动）。
        // 3.9.25（2026-10-13 晚）：**扫码识别提速**。逸风报「现在 Android 版扫码识别很慢」。
        //        ① 解码格式限定成 **QR_CODE** —— 库的默认是「所有格式」：
        //           `CaptureManager.initializeFromIntent` 在 Intent 没带 `SCAN_FORMATS` 时
        //           把 `decodeFormats` 设成 null → `MultiFormatReader` 每帧连一维码
        //           那一堆 reader 也全试一遍。这是慢的头号原因。
        //           ⚠️ 必须写在 `super.onCreate` **之后**，否则会被 `initializeFromIntent` 冲掉。
        //        ② 相机对焦改成**连续对焦**（`continuousFocusEnabled = true` + `FocusMode.CONTINUOUS`）——
        //           出厂值是 false/AUTO，对不上焦要等 2 秒才重对一次，手感就是「举着半天不认」。
        //        ③ 相册那条解码路（`decodeFromImage`）同样补上「只认二维码」的 hints。
        // 3.9.26（2026-10-14）：**缩略图加了内存缓存**（纯优化，不改任何行为/数据）。
        //        原来 `Photos.thumbnail` 每次都从磁盘重解（当初的理由是「一条单最多 6 张、
        //        几毫秒，缓存还得自己管内存」）—— 但画师详情页的图片格子也走它，
        //        看大图（2200）左右翻的时候更是每翻回一页就重解一张。
        //        现在用 `LruCache`（64MB，按位图字节数算），超限自己丢；删图/清孤儿图时 `clearCache()`。
        //        ⚠️ 跟 iOS 3.9.27 同一轮（iOS 那边用 `NSCache`）—— 两端对齐。
        //        ⚠️ 动画那条**安卓不用改**：`.animateItem()` 早就在账本卡片和画师卡片上了。
        // 3.9.27（2026-10-16）：**截止日加「交付时段」**（早 / 中 / 晚，逸风要的）。
        //        - `Commission.slot`（键名 `slot`，取值 none/morning/noon/evening）——
        //          **跟 iOS 3.9.29 一模一样**，备份互导两边都认。
        //        - 老数据没有这个键 → none（不写时段），**存量数据一条都不动**。
        //        - 表单：开了「截止日期」才出现那一排胶囊（没截止日就不问时段）；
        //          保存时若没截止日 → 强制 none，不留「没日期只有时段」的怪状态。
        //        - 卡片：「截止 2026-10-20 · 晚上」。
        //        - ⚠️ **同一版还修了金额框**：`KeyboardType.Number` → `Decimal`
        //          （数字键盘没有小数点键 ⇒ ¥8.75 敲不进去；iOS 3.9.28 是同一个 bug）
        //          ＋ 输入走新的 `cleanMoneyInput()` 清洗（「1.2.3」不再静默存成 0）。
        // 3.9.28（2026-10-16）：**交付时段补「下午」**（逸风要的）——
        //        枚举加 `AFTERNOON("afternoon")`，取值仍是 none/morning/noon/afternoon/evening，
        //        **跟 iOS 3.9.30 一模一样**；4 语种各 +1 条 `slot_afternoon`。
        // 3.9.29（2026-10-16）：**画师模式下的客户页也加分类** ——
        //        把买家模式那套「画师分类」对称镜像过去（新增 / 改名 / 删除 + 按分类分段 + 段可折叠）。
        //        新键名 `clientCategoryDefs` / `clientCategories`、预置 id `frequent` / `infrequent`，
        //        **跟 iOS 一字不差**（双端备份要互认）；4 语种各 +4 条客户分类文案。
        // 3.9.31（2026-10-16 深夜）：**回滚「分享图焕新」**（逸风原话「全部回滚到优化之前」）——
        //        分享卡样式整份退回 3.9.29 的样子，**只保留** `common_author` 的「筱樾」署名。
        //        ⚠️ 焕新那版没丢：收在 git 提交 `bcc99bf`（＋ `tools/改前备份-分享卡焕新-1016/` 是它的**改前**快照），
        //           哪天想装回，`git revert` 一下就能回来。
        // 3.9.32（2026-11-05）：**不显示功能描述（总开关）** —— 逸风要的。
        //        设置页顶上多一行「不显示功能描述」，默认开（= 每项功能下面那行灰色说明全收起），
        //        关掉才显示。存储键 `hideSettingDescriptions`，跟 iOS **一字不差**。
        //        ⚠️ 只藏描述：告警、运行状态、数量、版本号那些值一个都不动。
        // 3.9.33（2026-11-08）：**图标重做**（他挑的 A 方案：颜色一点不动，只修结构）
        //        ① 前景缩进自适应图标安全区（原来竖着占 69%，圆形/水滴遮罩会削到卡片上下边）
        //        ② 补 monochrome 层 → Android 13+「主题图标」跟着壁纸变色，不加就只有它不变色
        //        ③ 线条改圆头、阴影调柔、老图标（pre-26）一并重画
        // 3.9.34（2026-11-09）：图标再校一次 —— 照他手机桌面实测的裁剪比例重算尺寸
        //        他的桌面只显示 108dp 画布的 51.8%（不是标准的 66.7%），
        //        所以按 3.9.33 装上去白卡片显得偏大（占图 69% > iOS 的 53.7%）。
        //        这次把内容缩到画布的 51.8%，让显示出来正好等于 iOS 那张的比例。
        // 3.9.35（2026-11-09）：图标尺寸按他挑的 ③ 定稿（卡片占显示区 60%，他桌面实际显示画布的 51.8%）
        // 3.9.42（2026-12-07）：水印加「混合模式」（正常 / 正片叠底），跟 iOS 的 wmBlend 同键同值
        // 3.9.43（2026-12-08）：正片叠底重做 —— 颜色自动压暗到亮度 0.50 + 深底补一道滤色淡印，
        //        不然浅色（尤其白）乘上去等于没画（筱樾：「正片叠底参考这张图重做」）
        // 3.9.44（2026-12-08）：定版回到纯公式 (上层×下层)/255 + 透明度（星辉Xinghui 给的），
        //        并给两档各标一个推荐不透明度区间（正常 20–40% / 正片叠底 50–70%）
        // 3.9.45（2026-12-08）：默认色改浅蓝 #CFE6FF + 取色器加一排常用色预设 +
        //        换模式时不透明度自动落进推荐区间（正常 20–40 / 正片叠底 50–70）
        // 3.9.46（2026-12-08）：把「正片叠底只压暗」这句判断写进编辑页 + 帮助页新增一条
        // 3.9.47（2026-12-08）：修 3.9.46 真机闪退 —— 文案里裸 % 被 AppCtx.s 拿去
        //        String.format，抛 UnknownFormatConversionException（Conversion = '/'）。
        //        已转义成 %%，并在 build_release.sh 加了 ①·6 道护栏。
        // 3.9.48（2026-12-08）：新建条目时「画师 / 客户」一栏改成可输入可选择的组合框
        //        —— 点箭头列最近 5 个人、打字实时筛选、没这个人就「+ 新建联系人」、
        //        顺便展开补一段联系方式（按人记，存 artistContacts.json，双端同键 contacts）
        // 3.9.49（2026-12-08）：「新建联系人」那条文案改成跟模式走 —— 买家=新建画师 / 画师=新建客户
        // 3.9.50（2026-12-08）：设置里加「已交付自动归档」开关（默认开）
        // 3.9.51（2026-12-08）：修组合框每敲一个字就顶掉输入法（DropdownMenu 抢焦点）
        // 3.9.52（2026-12-09）：手动检查更新时忽略「跳过这个版本」—— 有人手滑跳过就再也装不上了
        // 3.9.53（2026-12-09）：更新分「强制 / 可选」两级 —— 清单多了 mandatory 字段：
        //        纯新功能 = 可选（能跳过）；含 Bug 修复 = 强制（不给跳过按钮，点旁边也关不掉），
        //        并且没装完的话下次启动接着说（用 Prefs 里存的那条清单，不发请求）
        // 3.9.54（2026-12-09）：安全自查后的一轮修复 ——
        //        ① 更新包校验签名（必须和本机同一把钥匙签的，防换包）
        //        ② 账本原子写盘（tmp + fsync + rename，防写一半留空账本）
        //        ③ allowBackup 关死（不再让系统云备份/adb backup 把整本账拷走）
        //        ④ 二维码传输加密（AES-GCM，钥匙只在二维码 # 后面，不上网）
        //        ⑤ 解密参数加上限（防恶意备份把 PBKDF2 拖到天荒地老）
        //        ⑥ 清 cache/share 里的明文分享文件
        //        ⑦ sharePng 文件名消毒（画师名里有 / 会静默失败）
        //        ⑧ 口令常量时间比较
        //        ⑨ 恢复备份加 64 MB 上限
        // 3.9.55（2026-12-09）：强制更新流程加签名兜底 ——
        //        ① 下载完先按**硬编码 release 指纹**校验（getPackageArchiveInfo +
        //          GET_SIGNING_CERTIFICATES），不过就报「更新包校验失败」、不装
        //        ② 装的时候走 launcher 收结果：回来版本号没变 = 没装上
        //        ③ 签名不兼容（本机是别的钥匙签的，会报 -7）→ 弹「导出备份→卸载→重装」
        //        ④ 那个弹窗**不写 mandatoryPending**，关掉后下次照常走检查更新
        //        ⑤ 2026-12-09 第二轮（逸风提的顺序问题）：**查更新时先看本机钥匙**
        //           （`Updater.installedIsReleaseSigned()`，纯本地零网络）。本机不是
        //           release 签的 → 直接给可关闭的「签名不兼容」，**根本不弹强更框、不下载**。
        //           「关不掉的强更框 + 一条必死 -7 的路」这个组合不可能出现。
        //        ⑥ 2026-12-09 第三轮：修「清后台被记成崩溃」的误报 —— 心跳从
        //           onStart/onStop 挪到 onResume/onPause，且退后台那次改成同步写
        //           （commit）。ColorOS 一键清理在 onStop 后立刻杀进程，原来那条异步
        //           apply 来不及落盘，下次启动就补一条子虚乌有的「异常退出」。
        // 3.9.59（2026-12-14）：分享卡 / 年度报告卡导出成图片时，四角是**透明**的 ——
        //        在微信、相册这些白底的地方看就是四个白角（逸风反馈的「白边」）。
        //        原因是圆角 clip 之后角外那四小块 alpha = 0，截图原样保留了 alpha。
        //        修法：导出后调 fillTransparentEdges()，按行从左/右两端往中间找第一块
        //        实色像素，把外面那圈透明都填成同一个颜色（渐变相邻像素几乎同色，看不出接缝）。
        //        iOS 端同一个毛病更严重：ImageRenderer 开了 isOpaque，透明被填成**纯黑**，
        //        那边改成导出时 corner = 0（渐变卡满版，圆角在图片里本来也看不出来）。
        versionCode = 149
        versionName = "3.9.61"
        // ⚠️ 2026-10-03 多语言：这行原来是 `listOf("zh")` ——
        //    意思是「只打包中文资源，其它语言全砍掉」。
        //    留着它的话，values-en / values-zh-rTW 会被 aapt 直接剔出包，
        //    界面上切了语言也还是中文，而且查不出原因（资源压根不在包里）。
        resourceConfigurations += listOf("zh", "en", "zh-rHK", "zh-rTW")
    }

    buildTypes {
        // ⚠️ 2026-10-11 补：debug 一直缺 BuildConfig.LEGACY_COMPAT 这个字段，
        //    所以 `assembleDebug` 从来编不过（代码里六处引用它，只有 release/compat 定义了）。
        //    平时都是直接打 release 包所以没暴露。给 debug 也补上（值同通用版 = false），
        //    这样装到模拟器上跑调试包时行为跟正式版一致。
        debug {
            buildConfigField("boolean", "LEGACY_COMPAT", "false")
        }
        release {
            // 2026-09-30 打开 R8：微信发文件有大小限制，11MB 的包发不出去（CDN 500）。
            // minify = 剔掉没用到的代码（material-icons-extended 那几千个图标是重头）
            // shrinkResources = 顺带剔掉没人用的资源
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            // 3.9.40：有 keystore.properties 就用专用 release key，没有就退回 debug
            //  （旧规矩「绝对不要改签名配置」已失效——旧 debug keystore 随抹机丢了，
            //    见文件上方那段注释。发给用户前必须核对证书指纹。）
            signingConfig = if (keystorePropsFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // 通用版：所有兼容开关都关着
            buildConfigField("boolean", "LEGACY_COMPAT", "false")
        }

        // ⚠️ 老机兼容版（2026-10-07 加）——**只给特定用户**的单独一份包。
        //
        //    起因：一位用户的华为 nova 3（鸿蒙 2.0 / 麒麟 970）打开「年度报告」会闪退。
        //    逸风的决定是「通用版别动，专门给她做一版」——所以这儿不是「降级版」，
        //    而是**同一份代码、另一套开关**，产物跟她手机上的旧版是同一个包名，
        //    装上去是覆盖升级（数据一定在）。
        //
        //    这一版比通用版多的两样：
        //      ① 更新功能整块锁死（灰掉 + 弹窗说明）—— 免得她升回通用版又崩；
        //      ② 年度报告那张卡不再「一进页面就录图」（见 Extras.kt）。
        //
        //    ⚠️ 跟 release 走同一套 R8 + 同一个签名，只有 BuildConfig.LEGACY_COMPAT 是 true。
        //    ⚠️ `assembleRelease` 不受影响 —— 通用版的打包流程一行没改。
        create("compat") {
            initWith(getByName("release"))
            versionNameSuffix = "-compat"
            buildConfigField("boolean", "LEGACY_COMPAT", "true")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
        // FlowRow（报价计算器里那排可变的加价项胶囊）还是试验 API，
        // 统一在这里开一次，省得每个用到的 composable 都挂 @OptIn
        freeCompilerArgs += "-opt-in=androidx.compose.foundation.layout.ExperimentalLayoutApi"
    }

    buildFeatures {
        compose = true
        // 2026-10-03 打开：隐私政策里那行「适用版本：安卓版 3.5.x（versionCode N）」
        // 以前是**写死**在四份语种资源里的，一升版本就悄悄过期
        // （刚就踩了：包里是 3.5.9、政策上还写着 3.5.8）。
        // 改成从 BuildConfig 现取，以后升版本不必再手动改四份语言包。
        buildConfig = true
    }

    packaging {
        resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.fragment:fragment-ktx:1.8.5")
    implementation("androidx.biometric:biometric:1.1.0")

    implementation(platform("androidx.compose:compose-bom:2024.10.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")

    // 二维码传输（2026-10-08 加，见 QrTransfer.kt / QrScanActivity.kt）
    //   core     = 造二维码（出码那端）+ 从一张图片里解二维码（扫码页的「相册」那颗）
    //   embedded = 相机预览、对焦、连续解码、相机权限申请全包了；
    //              我们的取景页只是**换掉它的布局**（见 QrScanActivity），
    //              比自己拉 CameraX 重写一遍快得多，也少一堆型号坑。
    implementation("com.google.zxing:core:3.5.3")
    implementation("com.journeyapps:zxing-android-embedded:4.3.0")

    debugImplementation("androidx.compose.ui:ui-tooling")
}
