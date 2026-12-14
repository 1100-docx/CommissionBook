package com.yifeng.commissionbook

import android.content.Context
import android.net.Uri
import androidx.annotation.StringRes
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

// MARK: - 进度
// 跟 iOS 版一模一样：rawValue 就是存盘值，一个字节都不许改
enum class CommissionStatus(val label: String, @StringRes val labelRes: Int) {
    QUOTING("待报价", R.string.ledger_status_pending_quote),
    DEPOSIT_PAID("已付定金", R.string.ledger_status_deposit_paid),
    DRAWING("绘制中", R.string.ledger_status_in_progress),
    DELIVERED("已交付", R.string.ledger_delivered);

    /**
     * 显示用（跟着语言走）。
     *
     * ⚠️ **`label` 才是存盘值**（`JSONObject.put("status", …)` 用的就是它），
     *    一个字节都不许改 —— 改了老备份认不出来。所以显示另走这一条。
     *    2026-10-03 加：跟 iOS 版同一个毛病，那批「存下来的中文」直接拿去显示，
     *    切语言时纹丝不动。
     */
    val shown: String get() = AppCtx.s(labelRes)

    /** 阶段走了几格：0 / 1 / 2 / 3 */
    val stageIndex: Int get() = ordinal

    companion object {
        const val STAGE_COUNT = 4
        fun from(label: String?): CommissionStatus =
            entries.firstOrNull { it.label == label } ?: QUOTING
    }
}

// MARK: - 使用模式（2026-09-30 加）
//
// 同一个 App，两套身份：
//   · BUYER  买家 —— 我出钱约别人的稿，记「我给了谁多少钱」
//   · ARTIST 画师 —— 别人找我画，记「谁找我、定金收没收、尾款还没收」
//
// ⚠️ 关键：**两边用的是同一套字段**（总价 / deposit / 状态 / 截止日），
// 只有**叫法**不一样。所以加模式切换不用重做数据模型，只需要两件事：
//   ① 每条记录归属一个模式（[Commission.mode]）② 界面上的字从 [Terms] 取。
enum class AppMode(val key: String, @StringRes val labelRes: Int) {
    BUYER("buyer", R.string.common_buyer),
    ARTIST("artist", R.string.common_artist);

    /** 显示用（跟着语言走）。`key` 是存盘值，别动 */
    val label: String get() = AppCtx.s(labelRes)

    companion object {
        fun from(key: String?): AppMode = entries.firstOrNull { it.key == key } ?: BUYER
    }
}

// MARK: - 画师分类（2026-10-13 加）
//
// 筱晞的话：「给客户模式下的画师详情页加个分类吧，这样分得清谁是常稿画师，谁是模版画师」
// → 做完他补了一句「最好还可以新增分类」→ 再补「能新增分类，能改名，能删除」。
//
// 所以**不是写死的两档**，是一份**他自己管的清单**：
//   ① 分类清单：`[CategoryDef(id, name), …]`（顺序就是他看到的一排）
//   ② 谁属于哪一档：`{"画师名": "分类 id"}`
//
// 为什么「归属」存 **id** 而不是分类名：
//   改一次名只要动清单里那一条，不用把每条归属都重写一遍；
//   而且名字是他随便打的，id 才是稳的。
//
// ⚠️ 这份数据**双端形状必须一样**（iOS 那边也叫 `artistCategoryDefs` / `artistCategories`）。

/**
 * 一条画师分类定义。
 *
 * - [id]   稳定标识。预置两档固定是 `regular` / `template`，自定义的是 `c` + 一段随机码。
 * - [name] 他看到的那个名字。预置两档起手是本地化文案，之后随他改。
 */
data class CategoryDef(val id: String, val name: String) {

    /**
     * 预置的两档 —— **能改名，不能删**。
     *
     * 为什么留着它们不给删：它们是「回落默认」的锚点（删掉一个分类时，
     * 名下画师得回到某一档；总得有个兜底的），而且第一档就是「没标过算哪档」。
     */
    val isBuiltIn: Boolean get() = id == REGULAR || id == TEMPLATE

    companion object {
        /** 预置第一档：常稿画师。**也是「没标过」和「分类被删了」的落点。** */
        const val REGULAR = "regular"
        /** 预置第二档：模版画师 */
        const val TEMPLATE = "template"

        /** 给新分类发一个 id。前缀 `c` 一眼看出是自定义的（预置那两条没有前缀）。 */
        fun newId(): String = "c" + UUID.randomUUID().toString().replace("-", "").take(10)
    }
}

/**
 * 预置的两档。清单**没存过**时用它 ——
 * 名字取**当前语言**的文案，所以那种情况下换语言它会跟着变。
 *
 * ⚠️ 必须是个函数（不能是常量）：得等 AppCtx 初始化好之后才取得到字符串。
 */
fun defaultCategoryDefs(): List<CategoryDef> = listOf(
    CategoryDef(CategoryDef.REGULAR,  AppCtx.s(R.string.artist_category_regular)),
    CategoryDef(CategoryDef.TEMPLATE, AppCtx.s(R.string.artist_category_template)),
)

// MARK: - 客户分类（2026-10-16 加）
//
// 把上面那套「画师分类」**原样镜像**到画师模式下的**客户页** ——
// （买家模式那一页列的是画师，画师模式那一页列的是客户，是同一个 ArtistsScreen）。
//
// ⚠️ 键名跟 iOS 端**必须一字不差**（双端备份要互认，键不一样就坏）：
//   文件 `clientCategories.json`     → `{"客户名":"frequent"}`
//   文件 `clientCategoryDefs.json`  → `[{"id":"frequent","name":"常约客户"}, …]`
//   备份 JSON 里也叫 `clientCategories` / `clientCategoryDefs`（形状跟 artist 那两个一模一样）。
//   ⚠️ 名字里的 `client` 指的是**画师模式下的客户**，别按「客户模式（=买家模式）」去理解。

/**
 * 一条客户分类定义。
 *
 * - [id]   稳定标识。预置两档固定是 `frequent` / `infrequent`，自定义的是 `c` + 一段随机码。
 * - [name] 他看到的那个名字。预置两档起手是本地化文案，之后随他改。
 */
data class ClientCategoryDef(val id: String, val name: String) {

    /**
     * 预置的两档 —— **能改名，不能删**（理由跟画师分类那对锚点一样：
     * 删一个分类时名下客户得有地方回落，而第一档就是「没标过算哪档」）。
     */
    val isBuiltIn: Boolean get() = id == FREQUENT || id == INFREQUENT

    companion object {
        /** 预置第一档：常约客户。**也是「没标过」和「分类被删了」的落点。** */
        const val FREQUENT = "frequent"
        /** 预置第二档：不常约客户 */
        const val INFREQUENT = "infrequent"

        /** 给新分类发一个 id。前缀 `c` 一眼看出是自定义的（预置那两条没有前缀）。 */
        fun newId(): String = "c" + UUID.randomUUID().toString().replace("-", "").take(10)
    }
}

/**
 * 预置的两档客户分类。清单**没存过**时用它 ——
 * 名字取**当前语言**的文案，所以那种情况下换语言它会跟着变。
 *
 * ⚠️ 跟 [defaultCategoryDefs] 一样必须是个函数（不能是常量）：
 *    得等 AppCtx 初始化好之后才取得到字符串。
 */
fun defaultClientCategoryDefs(): List<ClientCategoryDef> = listOf(
    ClientCategoryDef(ClientCategoryDef.FREQUENT,   AppCtx.s(R.string.client_category_frequent)),
    ClientCategoryDef(ClientCategoryDef.INFREQUENT, AppCtx.s(R.string.client_category_infrequent)),
)

/**
 * 两套叫法。界面上跟「对方」「钱」有关的字**全从这里取** ——
 * 以后想改词只改这一个地方，不用满工程找字符串。
 */
object Terms {
    /** 对方：买家模式下是「画师」，画师模式下是「客户」 */
    fun other(m: AppMode): String = if (m == AppMode.BUYER) AppCtx.s(R.string.common_artist) else AppCtx.s(R.string.common_client)
    fun otherBlank(m: AppMode): String =
        if (m == AppMode.BUYER) AppCtx.s(R.string.ledger_no_artist) else AppCtx.s(R.string.ledger_no_client)
    /** 通知里指代某个没写名字的人 */
    fun otherSome(m: AppMode): String = if (m == AppMode.BUYER) AppCtx.s(R.string.artist_someone) else AppCtx.s(R.string.ledger_some_client)

    /** 已收/已付那格 */
    fun paid(m: AppMode): String = if (m == AppMode.BUYER) AppCtx.s(R.string.ledger_paid) else AppCtx.s(R.string.ledger_deposit_received)
    /** 还差的那部分 */
    fun unpaid(m: AppMode): String = if (m == AppMode.BUYER) AppCtx.s(R.string.ledger_unpaid) else AppCtx.s(R.string.ledger_awaiting_balance)

    /**
     * 未结清单在**统计页那一行右边**的小字（一笔没欠时）。
     *
     * ⚠️ 逸风 2026-10-09 对着真机圈出来的：这几句原来写死的是画师口气
     *    （「全收齐了」「钱都收齐了」）—— 买家模式下是我在**往外付钱**，
     *    说「收齐」等于站错了队。**凡是跟钱的方向有关的词，都得跟着 mode 走。**
     */
    fun unpaidNone(m: AppMode): String =
        if (m == AppMode.BUYER) AppCtx.s(R.string.unpaid_none_paid) else AppCtx.s(R.string.unpaid_none)

    /** 未结清单**那一页空着时**那句（同一个坑，一并改掉） */
    fun unpaidEmpty(m: AppMode): String =
        if (m == AppMode.BUYER) AppCtx.s(R.string.unpaid_empty_paid) else AppCtx.s(R.string.unpaid_empty)

    fun empty(m: AppMode): String = if (m == AppMode.BUYER) AppCtx.s(R.string.ledger_no_commissions_yet) else AppCtx.s(R.string.ledger_no_jobs_yet)
    fun searchHint(m: AppMode): String = AppCtx.s(R.string.common_search_placeholder, other(m))
    fun topSpender(m: AppMode): String =
        if (m == AppMode.BUYER) AppCtx.s(R.string.stats_top_spend_artist) else AppCtx.s(R.string.stats_top_earning_client)

    // ——— 第二刀（2026-09-30）：排期 + 稿酬统计 ———

    /** 排期卡片的标题 */
    fun scheduleTitle(m: AppMode): String = if (m == AppMode.BUYER) AppCtx.s(R.string.artist_delivery_schedule) else AppCtx.s(R.string.artist_order_schedule)
    /** 手上还有几单 */
    fun handWord(m: AppMode): String = if (m == AppMode.BUYER) AppCtx.s(R.string.ledger_pending_delivery) else AppCtx.s(R.string.ledger_pending_submission)
    /** 本月 / 本年 那张卡的标题 */
    fun periodTitle(m: AppMode): String =
        if (m == AppMode.BUYER) AppCtx.s(R.string.stats_month_year_spend) else AppCtx.s(R.string.stats_month_year_earnings)

    /**
     * 状态的**显示名**。
     * ⚠️ 存盘用的是 `CommissionStatus.label`（一个字节都不许改），这个只管显示。
     */
    fun status(s: CommissionStatus, m: AppMode): String =
        if (m == AppMode.ARTIST && s == CommissionStatus.DEPOSIT_PAID) AppCtx.s(R.string.ledger_deposit_received) else s.label
}

// MARK: - 一条约稿

/**
 * 一张参考图 + 它的说明（2026-10-04 加，逸风要的「给图加说明」，来自用户反馈「建议加上图片备注」）。
 *
 * ⚠️ 存盘用的就是这个形状：`"photos": [{"name":"p1.jpg","caption":"配色参考"}]`。
 *    最老的数据存的是纯字符串数组 `["p1.jpg"]` —— 读的时候两种都认，见 [Json.decodePhotos]。
 *    **iOS 端对应 `PhotoItem`，两边的键名必须一模一样**，不然备份互导会丢说明。
 */
data class Photo(
    val name: String,

)

// MARK: - 使用权等级（2026-10-09 加，#6）
//
// 绘圈最容易吵起来的一条：「这张图我能拿去做商用吗？能二创吗？」
// 以前只能写在备注里的一句话，谁也搜不出来。现在做成**结构化字段**。
//
// ⚠️ 存盘值用 `key`（英文小写），**不是** 中文标签 —— 标签要跟语言走，
//    存进去的话一切语言就再也显示不回中文了（进度那栏 2026-10-03 就是这么栽的）。
// ⚠️ 枚举构造参数里**绝对不能**调 AppCtx.s()（非界面代码取字符串会崩，
//    见工程里 3.5.14 那次）。所以这里只存 `@StringRes`，显示走下面的 `label`。
enum class UsageRight(val key: String, @StringRes val labelRes: Int) {
    NONE("none", R.string.usage_none),
    PERSONAL("personal", R.string.usage_personal),
    NONCOMMERCIAL("noncommercial", R.string.usage_noncommercial),
    COMMERCIAL("commercial", R.string.usage_commercial),
    DERIVATIVE("derivative", R.string.usage_derivative);

    /** 显示用（跟着语言走）。`key` 是存盘值，一个字节都别改 */
    val label: String get() = AppCtx.s(labelRes)

    companion object {
        fun from(key: String?): UsageRight = entries.firstOrNull { it.key == key } ?: NONE
    }
}

/**
 * 交付时段（2026-10-16 加，逸风要的「早 / 中 / 晚交付时间段」）。
 *
 * 为什么值得单独一个字段：截止日只写「哪一天」，可圈里交稿常常是
 * 「那天晚上给你」—— 只写在备注里搜不到，光看日期又容易误会成早上就到。
 *
 * ⚠️ 存盘值用 `key`（英文小写），跟 iOS 的 rawValue **一模一样**，别改单边。
 * ⚠️ 枚举构造参数里**绝对不能**调 AppCtx.s()（非界面代码取字符串会崩，
 *    见工程里 3.5.14 那次）→ 只存 @StringRes，显示走下面的 `label`。
 */
enum class DeliverySlot(val key: String, @StringRes val labelRes: Int) {
    NONE("none", R.string.slot_none),
    MORNING("morning", R.string.slot_morning),
    NOON("noon", R.string.slot_noon),
    /** 下午（2026-10-16 追加，逸风要的）：中午和晚上之间那一段。 */
    AFTERNOON("afternoon", R.string.slot_afternoon),
    EVENING("evening", R.string.slot_evening);

    /** 显示用（跟着语言走）。`key` 是存盘值，一个字节都别改 */
    val label: String get() = AppCtx.s(labelRes)

    companion object {
        fun from(key: String?): DeliverySlot = entries.firstOrNull { it.key == key } ?: NONE
    }
}

data class Commission(
    val id: String = UUID.randomUUID().toString(),
    var artist: String = "",
    var title: String = "",
    var total: Double = 0.0,
    var deposit: Double = 0.0,
    var status: CommissionStatus = CommissionStatus.QUOTING,
    var dateMillis: Long = System.currentTimeMillis(),
    var archived: Boolean = false,
    var deadlineMillis: Long? = null,
    /**
     * 交付时段（2026-10-16 加）：none / morning / noon / evening。
     *
     * ⚠️ 老数据没有这个键 → none（不写时段），**存量数据一条都不动**。
     * ⚠️ 键名与取值跟 iOS 一模一样（`slot`），改一边必须改另一边，
     *    否则两份备份互导之后时段会丢。
     */
    var slot: String = DeliverySlot.NONE.key,
    var note: String = "",
    /**
     * 这条属于哪个模式（"buyer" / "artist"）。
     * ⚠️ 老数据没有这个键 → 默认 buyer，**存量数据一条都不动**。
     */
    var mode: String = AppMode.BUYER.key,

    /**
     * 参考图（2026-10-03 加，逸风要的；2026-10-04 起每张能带一句说明）。
     *
     * 只存**文件名 + 说明**（说明可空），图本体躺在 App 私有目录
     * `files/photos/` 里（见 [Photos]）。为什么不直接把图塞进 json：
     * 每存一次盘都要重写整个文件，塞图片的话改一个数字就得重写几 MB。
     *
     * 老数据没有这个键（或存的是纯文件名数组）→ 读出来是空表 / 只带名字，
     * **存量数据一条都不动**。
     */
    var photos: List<Photo> = emptyList(),

    /**
     * 参考图水印（2026-10-07 加，逸风定的方案 A：**每条自己一套**）。
     *
     * 表单里那个开关（就在「参考图」下面，跟「截止日期」一个样式）管的就是这一组：
     * 开关 / 内容 / 颜色 / 不透明度，**跟着这一单走**，想给这单换句话就单独改。
     *
     * ⚠️ 老数据里没有这几个键 → 一律当「关」（[wmOn] = false）：
     *    存量条目不会因为升级突然冒出水印来。
     * ⚠️ iOS 版读这份 JSON 时认的是同名键（`wm` / `wmText` / `wmColor` / `wmPercent`），
     *    两边改名要一起改，否则互导之后水印会丢。
     */
    var wmOn: Boolean = false,
    var wmText: String = "",
    var wmColorArgb: Int = Watermark.DEFAULT_COLOR,
    var wmPercent: Int = Watermark.DEFAULT_PERCENT,

    /**
     * 水印混合模式（2026-12-07 加）：存 [WatermarkBlend.key]（`normal` / `multiply`）。
     *
     * ⚠️ 键名跟 iOS 的 `wmBlend` **逐字一致**，值也一致 —— 一份备份过一遍另一端的
     *    App 不能把模式悄悄改回「正常」。
     * ⚠️ 老数据没有这个键 → 默认 `normal`：存量条目升级上来观感一个字不变。
     */
    var wmBlend: WatermarkBlend = WatermarkBlend.NORMAL,

    /**
     * 字号刻度 / 倾斜角（2026-12-14 加的高级选项）。
     *
     * ⚠️ 键名跟 iOS 的 `wmSize` / `wmAngle` **逐字一致**（那边是 Double，这边读 Double 再转）。
     *    只在偏离默认值时才写 —— 老备份长什么样，新备份还长什么样。
     */
    var wmSize: Int = Watermark.DEFAULT_SIZE,
    var wmAngle: Float = Watermark.DEFAULT_ANGLE,

    /**
     * 使用权等级（2026-10-09 加，#6）。存的是 [UsageRight.key]。
     *
     * ⚠️ 老数据没有 `usage` 这个键 → 默认 `"none"`（未指定），
     *    升级上来不会给任何一条凭空安一个等级。
     * ⚠️ iOS 版读的是**同名键**（`usage`），两边一起改，否则互导会丢。
     */
    var usage: String = UsageRight.NONE.key,
) {
    /** 还欠多少 */
    val unpaid: Double get() = (total - deposit).coerceAtLeast(0.0)

    /** 使用权（坏值一律当「未指定」，不至于因为一个键读不出来就崩） */
    val usageRight: UsageRight get() = UsageRight.from(usage)

    /** 交付时段（坏值一律当「未指定」，不至于因为一个键读不出来就崩） */
    val slotKind: DeliverySlot get() = DeliverySlot.from(slot)

    /**
     * 这一单要用的水印（开关没开、或者内容空着 → null = 不加印）。
     * 看图页和分享都问它要，接口只有一个，省得两边判断条件写得不一样。
     */
    val watermark: WatermarkStyle?
        get() = if (Watermark.active(wmOn, wmText)) {
            Watermark.styleOf(wmText, wmColorArgb, wmPercent, wmBlend, wmSize, wmAngle)
        } else {
            null
        }

    /** 还剩几天（负数 = 超期） */
    fun daysLeft(nowMillis: Long = System.currentTimeMillis()): Int? {
        val d = deadlineMillis ?: return null
        val dayMs = 86_400_000L
        val today = nowMillis / dayMs
        val target = d / dayMs
        // 用本地时区把「当天 0 点」对齐，避免差一小时算错一天
        val zoneOffset = java.util.TimeZone.getDefault().getOffset(nowMillis)
        val todayStart = (nowMillis + zoneOffset) / dayMs * dayMs - zoneOffset
        val targetStart = (d + zoneOffset) / dayMs * dayMs - zoneOffset
        return ((targetStart - todayStart) / dayMs).toInt()
    }

    /** 时间走过几成（没截止日就是 null） */
    fun timeProgress(nowMillis: Long = System.currentTimeMillis()): Float? {
        val d = deadlineMillis ?: return null
        val total = d - dateMillis
        if (total <= 0) return 1f
        val done = nowMillis - dateMillis
        return (done.toDouble() / total.toDouble()).coerceIn(0.0, 1.0).toFloat()
    }
}

// MARK: - JSON 编解码
//
// ⚠️ 跟 iOS 版共用同一份文件格式，所以日期是 **Swift 的「参考日期」秒数**
// （2001-01-01 00:00:00 UTC 起算的 Double），不是 Unix 毫秒。
// 这层转换错了，两边的备份就互不认了。
object SwiftDate {
    /** 2001-01-01 00:00:00 UTC 的 Unix 秒数 */
    private const val REFERENCE_UNIX_SECONDS = 978_307_200.0

    fun toSwiftMillis(millis: Long): Double = millis / 1000.0 - REFERENCE_UNIX_SECONDS
    fun fromSwift(seconds: Double): Long = ((seconds + REFERENCE_UNIX_SECONDS) * 1000.0).toLong()
}

object Json {
    /**
     * 把约稿写成 JSON 数组。
     *
     * 参考图有**两种写法**，由 [photoBytes] 决定：
     *  - `null`（App 自己存盘那份）→ `"photos": [{"name":"p1.jpg","caption":"配色参考"}]`，只带文件名和说明，文件小、存盘快；
     *  - 给了取值函数（**导出备份**）→ 每个对象里再多一个 `"b64":"/9j/4AA…"`，
     *    把图本体 base64 一起带上 —— 逸风 2026-10-03 拍板「备份要带图」，换手机才不丢。
     *
     * 读的时候两种都认（见 [decodeCommissions]），所以两边互导没问题。
     */
    fun encodeCommissions(
        items: List<Commission>,
        photoBytes: ((String) -> ByteArray?)? = null,
    ): JSONArray {
        val arr = JSONArray()
        for (c in items) {
            val o = JSONObject()
            o.put("id", c.id.uppercase())
            o.put("artist", c.artist)
            o.put("title", c.title)
            o.put("total", c.total)
            o.put("deposit", c.deposit)
            o.put("status", c.status.label)
            o.put("date", SwiftDate.toSwiftMillis(c.dateMillis))
            o.put("archived", c.archived)
            c.deadlineMillis?.let { o.put("deadline", SwiftDate.toSwiftMillis(it)) }
            o.put("note", c.note)
            o.put("mode", c.mode)
            // 使用权等级（2026-10-09 加）。跟 mode 一样**总是写**：
            // 有没有这个键读出来都是「未指定」，但总是写能少一条「什么情况下会丢」的猜测。
            o.put("usage", c.usage)
            // 交付时段（2026-10-16 加）。跟 usage 一样**总是写**：读写都是「没有就当未指定」，
            // 总是写能少一条「什么情况下会丢」的猜测。键名跟 iOS 一致。
            o.put("slot", c.slot)
            if (c.photos.isNotEmpty()) {
                val ph = JSONArray()
                for (p in c.photos) {
                    // 2026-10-04：存盘也写成对象了（以前是纯字符串），这样说明才有地方放。
                    // 读的那头两种都认，见 decodePhotos。
                    val o2 = JSONObject().put("name", p.name)

                    val bytes = photoBytes?.invoke(p.name)
                    if (bytes == null) {
                        // 取不到图（文件被清掉了）→ 只留名字（说明还在）。
                        // 宁可这一张图丢，也不能让整份备份导不出来。
                        ph.put(o2)
                    } else {
                        o2.put("b64", android.util.Base64.encodeToString(bytes, android.util.Base64.NO_WRAP))
                        ph.put(o2)
                    }
                }
                o.put("photos", ph)
            }
            // 参考图水印（2026-10-07 加）。只在**开了或填过内容**的时候才写这四个键 ——
            // 没碰过的条目一个字节都不多，老版本读这份文件也不受影响（它不认识这些键，忽略）。
            if (c.wmOn || c.wmText.isNotBlank()) {
                o.put("wm", c.wmOn)
                o.put("wmText", c.wmText)
                o.put("wmColor", c.wmColorArgb)
                o.put("wmPercent", c.wmPercent)
                // 只在真是正片叠底时才写这个键 —— 跟「一张都没挂就不写 artistPhotos」
                // 一个规矩：老备份长什么样、新备份还长什么样，不凭空多出字段。
                if (c.wmBlend != WatermarkBlend.NORMAL) o.put("wmBlend", c.wmBlend.key)
                // 字号 / 倾角同理：只在不是默认值时写（老版本读不到这些键 = 用默认）
                if (c.wmSize != Watermark.DEFAULT_SIZE) o.put("wmSize", c.wmSize)
                if (c.wmAngle != Watermark.DEFAULT_ANGLE) o.put("wmAngle", c.wmAngle.toDouble())
            }
            arr.put(o)
        }
        return arr
    }

    /**
     * 读「约稿」这一串。
     *
     * ⚠️ 两种格式都认（2026-09-29 踩的坑）：
     * - **备份格式**（跟 iOS 共用的那个）：`{"commissions":[...],"artistNotes":{...}}`
     * - **光秃秃一个数组**：`[...]`
     *
     * 只认一种的话，把一份 iOS 备份直接放进 App 目录就会**读不出来 → 界面全空**，
     * 而用户看到的是「我的数据没了」。宁可多写两行，也不能让人以为数据丢了。
     */
    fun readCommissions(text: String, onPhoto: ((String, ByteArray) -> Unit)? = null): List<Commission> {
        val t = text.trim()
        if (t.startsWith("[")) return decodeCommissions(JSONArray(t), onPhoto)
        val root = JSONObject(t)
        return decodeCommissions(root.optJSONArray("commissions") ?: JSONArray(), onPhoto)
    }

    /**
     * 读约稿数组。
     *
     * @param onPhoto 备份里带着图（base64）时，每张图回调一次 —— 调用方负责把字节落盘。
     *                传 null = 只管名字（App 自己存盘那份就是这么读的）。
     */
    fun decodeCommissions(arr: JSONArray, onPhoto: ((String, ByteArray) -> Unit)? = null): List<Commission> {
        val out = ArrayList<Commission>(arr.length())
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            out.add(
                Commission(
                    id = o.optString("id").ifBlank { UUID.randomUUID().toString() },
                    artist = o.optString("artist"),
                    title = o.optString("title"),
                    total = o.optDouble("total", 0.0),
                    deposit = o.optDouble("deposit", 0.0),
                    status = CommissionStatus.from(o.optString("status")),
                    dateMillis = optMillis(o, "date") ?: System.currentTimeMillis(),
                    archived = o.optBoolean("archived", false),
                    deadlineMillis = optMillis(o, "deadline"),
                    note = o.optString("note"),
                    // 老数据没这个键 → buyer。iOS 版读这份文件时会忽略它，不影响互通
                    mode = o.optString("mode").ifBlank { AppMode.BUYER.key },
                    photos = decodePhotos(o.optJSONArray("photos"), onPhoto),
                    // 参考图水印（2026-10-07 加）。老数据没有这几个键 → 全默认（关、空、白、30%），
                    // 所以升级上来不会突然多出水印。iOS 版读的是同名键，两边一起改。
                    wmOn = o.optBoolean("wm", false),
                    wmText = o.optString("wmText"),
                    wmColorArgb = o.optInt("wmColor", Watermark.DEFAULT_COLOR),
                    wmPercent = o.optInt("wmPercent", Watermark.DEFAULT_PERCENT),
                    // 混合模式（2026-12-07 加）。老数据 / iOS 老版本没这个键 → 正常。
                    // 认不出来的值也一律当正常（不抛异常、不丢整条）。
                    wmBlend = WatermarkBlend.of(o.optString("wmBlend")),
                    // 字号 / 倾角（2026-12-14 加）。老数据 / iOS 老版本没这两个键 → 默认。
                    wmSize = o.optInt("wmSize", Watermark.DEFAULT_SIZE)
                        .coerceIn(Watermark.MIN_SIZE, Watermark.MAX_SIZE),
                    wmAngle = o.optDouble("wmAngle", Watermark.DEFAULT_ANGLE.toDouble())
                        .toFloat().coerceIn(Watermark.MIN_ANGLE, Watermark.MAX_ANGLE),
                    // 使用权等级（2026-10-09 加）。老数据 / iOS 老版本没这个键 → 未指定。
                    // 认不出来的值也一律当未指定（不抛异常、不丢整条）。
                    usage = UsageRight.from(o.optString("usage").ifBlank { UsageRight.NONE.key }).key,
                    // 交付时段（2026-10-16 加）。老数据 / iOS 老版本没这个键 → 不指定。
                    // 认不出来的值也一律当未指定（不抛异常、不丢整条）。
                    slot = DeliverySlot.from(o.optString("slot").ifBlank { DeliverySlot.NONE.key }).key,
                )
            )
        }
        return out
    }

    /**
     * 读参考图这一串，**两种写法都认**：
     *  - `["p1.jpg", …]`                          → 最老的存盘，只有文件名
     *  - `[{"name":…,"caption":…,"b64":…}, …]`    → 现在的存盘 / 备份（说明、图本体都是可选的）
     *
     * ⚠️ 文件名走 [Photos.safeName] 消毒：备份是可以从外面塞进来的，
     *    里面要是写着 `../../commissions.json`，直接落盘就等于让人改我的数据。
     */
    private fun decodePhotos(arr: JSONArray?, onPhoto: ((String, ByteArray) -> Unit)?): List<Photo> {
        if (arr == null) return emptyList()
        val out = ArrayList<Photo>(arr.length())
        for (i in 0 until arr.length()) {
            when (val entry = arr.opt(i)) {
                is String -> {
                    val n = Photos.safeName(entry)
                    if (n.isNotBlank()) out.add(Photo(n))
                }
                is JSONObject -> {
                    val n = Photos.safeName(entry.optString("name"))
                    if (n.isBlank()) continue
                    out.add(Photo(n))
                    val b64 = entry.optString("b64")
                    if (b64.isNotBlank() && onPhoto != null) {
                        runCatching { onPhoto(n, android.util.Base64.decode(b64, android.util.Base64.DEFAULT)) }
                    }
                }
            }
        }
        return out
    }

    /** 日期可能是 Swift 的数字，也可能是别的工具导出的字符串 —— 两种都认 */
    private fun optMillis(o: JSONObject, key: String): Long? {
        if (!o.has(key) || o.isNull(key)) return null
        o.optDouble(key, Double.NaN).takeIf { !it.isNaN() }?.let { return SwiftDate.fromSwift(it) }
        val s = o.optString(key, "")
        return runCatching { java.time.Instant.parse(s).toEpochMilli() }.getOrNull()
    }

    fun encodeNotes(notes: Map<String, String>): JSONObject {
        val o = JSONObject()
        for ((k, v) in notes) o.put(k, v)
        return o
    }

    fun decodeNotes(o: JSONObject?): MutableMap<String, String> {
        val m = LinkedHashMap<String, String>()
        if (o == null) return m
        for (k in o.keys()) m[k] = o.optString(k)
        return m
    }

    // MARK: - 画师图片备注（2026-10-11 加，**仅安卓**）
    //
    // 形状：`{"画师名": ["ap1.jpg", "ap2.jpg"]}` —— 跟 artistNotes 一样按名字挂。
    // ⚠️ 这是**安卓独有的键**（逸风 2026-10-11 拍的板：这个功能只做安卓，
    //    不要求 iOS 对齐）。iOS 读备份时会忽略它、导出时也不会带 ——
    //    所以「iOS 恢复再导出」会把这部分丢在 iOS 那侧，这是说好的；
    //    安卓自己的备份带这个键，安卓↔安卓完整。

    fun encodeArtistPhotos(m: Map<String, List<String>>): JSONObject {
        val o = JSONObject()
        for ((k, v) in m) {
            if (v.isEmpty()) continue
            val arr = JSONArray()
            for (n in v) arr.put(n)
            o.put(k, arr)
        }
        return o
    }

    /**
     * 读图片备注。文件名走 [Photos.safeName] 消毒 —— 跟参考图同一个理由：
     * 备份可以从外面塞进来，名字里带 `../` 就能写到别的目录去。
     */
    fun decodeArtistPhotos(o: JSONObject?): MutableMap<String, MutableList<String>> {
        val m = LinkedHashMap<String, MutableList<String>>()
        if (o == null) return m
        for (k in o.keys()) {
            val arr = o.optJSONArray(k) ?: continue
            val list = ArrayList<String>(arr.length())
            for (i in 0 until arr.length()) {
                val n = Photos.safeName(arr.optString(i))
                if (n.isNotBlank()) list.add(n)
            }
            if (list.isNotEmpty()) m[k] = list
        }
        return m
    }

    // MARK: - 画师分类（2026-10-13 加）
    //
    // 形状：`{"画师名": "regular"}` —— 跟 artistNotes 一样，按名字挂一本小册子。
    // ⚠️ 值存的是**英文词**（`regular` / `template`），**不是中文** ——
    //    这份数据要跟着备份跨端走（iOS 那边存的是同两个词），
    //    写中文的话换个语言就认不出来了。
    // ⚠️ 这个键**双端都有**（跟 artistPhotos 那个「仅安卓」的键不一样）：
    //    iOS 从这一版起也读也写，两端形状必须一直保持一致。

    fun encodeCategories(m: Map<String, String>): JSONObject {
        val o = JSONObject()
        for ((k, v) in m) {
            if (v.isBlank()) continue          // 空值不占位，别往 JSON 里塞空壳
            o.put(k, v)
        }
        return o
    }

    /**
     * 读归属。空值直接丢掉 —— 读的时候会回到预置第一档
     * （见 `AppState.categoryIdOf` 里那条兜底：id 找不到对应分类就落回常稿）。
     */
    fun decodeCategories(o: JSONObject?): MutableMap<String, String> {
        val m = LinkedHashMap<String, String>()
        if (o == null) return m
        for (k in o.keys()) {
            val v = o.optString(k)
            if (v.isNotBlank()) m[k] = v
        }
        return m
    }

    // MARK: - 分类清单（2026-10-13 加，跟上面那本配套）
    //
    // 形状：`[{"id":"regular","name":"常稿画师"}, …]` —— 顺序就是他看到的一排。
    // ⚠️ 双端形状必须一样（iOS 那个键也叫 `artistCategoryDefs`）。

    fun encodeCategoryDefs(defs: List<CategoryDef>): JSONArray {
        val arr = JSONArray()
        for (d in defs) {
            if (d.id.isBlank()) continue
            arr.put(JSONObject().put("id", d.id).put("name", d.name))
        }
        return arr
    }

    /** 读清单。id 空的那条直接丢掉；name 空就拿 id 顶 —— 读坏了也绝不崩。 */
    fun decodeCategoryDefs(a: JSONArray?): MutableList<CategoryDef> {
        val out = mutableListOf<CategoryDef>()
        if (a == null) return out
        for (i in 0 until a.length()) {
            val o = a.optJSONObject(i) ?: continue
            val id = o.optString("id")
            if (id.isBlank()) continue
            out.add(CategoryDef(id, o.optString("name").ifBlank { id }))
        }
        return out
    }

    // MARK: - 客户分类清单（2026-10-16 加，跟上面那本镜像）
    //
    // ⚠️ 形状跟 `artistCategoryDefs` **一模一样**（双端备份要互认）：
    //    `[{"id":"frequent","name":"常约客户"}, …]` —— 顺序就是他看到的一排。
    //    归属那本（`clientCategories`）是纯 `String→String`，
    //    形状跟 `artistCategories` 一样，所以**直接复用**上面那两个函数，不另写。

    fun encodeClientCategoryDefs(defs: List<ClientCategoryDef>): JSONArray {
        val arr = JSONArray()
        for (d in defs) {
            if (d.id.isBlank()) continue
            arr.put(JSONObject().put("id", d.id).put("name", d.name))
        }
        return arr
    }

    /** 读客户分类清单。id 空的那条直接丢掉；name 空就拿 id 顶 —— 读坏了也绝不崩。 */
    fun decodeClientCategoryDefs(a: JSONArray?): MutableList<ClientCategoryDef> {
        val out = mutableListOf<ClientCategoryDef>()
        if (a == null) return out
        for (i in 0 until a.length()) {
            val o = a.optJSONObject(i) ?: continue
            val id = o.optString("id")
            if (id.isBlank()) continue
            out.add(ClientCategoryDef(id, o.optString("name").ifBlank { id }))
        }
        return out
    }
}

// MARK: - 存盘：一个 JSON 文件，放在 App 自己的目录里
class Store(private val context: Context) {

    private val dataFile: File get() = File(context.filesDir, "commissions.json")
    private val notesFile: File get() = File(context.filesDir, "artistNotes.json")

    fun loadCommissions(): MutableList<Commission> {
        if (!dataFile.exists()) {
            val seed = sampleCommissions().toMutableList()
            saveCommissions(seed)
            // 记着这两条示例的 id —— 列表顶上那条「点这里清掉」认它（2026-10-01 加）
            saveDemoIds(seed.map { it.id })
            return seed
        }
        val text = runCatching { dataFile.readText() }.getOrElse { "" }
        return runCatching {
            Json.readCommissions(text).toMutableList()
        }.getOrElse { e ->
            // ⚠️ 读不出来时**绝对不要**悄悄返回空表就完事 ——
            // 那样用户一操作就会把空表存回去，真数据就没了。
            // 先把原件改名留一份，再返回空。
            android.util.Log.e("CommissionBook", AppCtx.s(R.string.common_archive_read_failed, e))
            runCatching {
                dataFile.renameTo(File(context.filesDir, "commissions-读不出来-${System.currentTimeMillis()}.json"))
            }
            mutableListOf()
        }
    }

    fun saveCommissions(items: List<Commission>) {
        writeTextAtomic(dataFile, Json.encodeCommissions(items).toString())
    }

    fun loadNotes(): MutableMap<String, String> {
        // ① 正常情况：小册子有自己的文件
        if (notesFile.exists()) {
            return runCatching { Json.decodeNotes(JSONObject(notesFile.readText())) }.getOrElse { LinkedHashMap() }
        }
        // ② 没有小册子文件时，看一眼存档 —— 从 iOS 那边拿过来的备份是「一份文件装全部」的，
        //    里面就带着 artistNotes。不然恢复完约稿，画师备注会凭空消失。
        return runCatching {
            val t = dataFile.readText().trim()
            if (t.startsWith("{")) Json.decodeNotes(JSONObject(t).optJSONObject("artistNotes"))
            else LinkedHashMap()
        }.getOrElse { LinkedHashMap() }
    }

    fun saveNotes(notes: Map<String, String>) {
        writeTextAtomic(notesFile, Json.encodeNotes(notes).toString())
    }

    // MARK: - 联系方式（2026-12-08 加，双端同键）
    //
    // 形状 `{"画师名": "QQ 123456 / 微信 abc"}` —— 跟 artistNotes 一个路数，按名字挂。
    // 为什么不并进 artistNotes：备注是「随便写点什么」，联系方式是「要能一眼找到怎么联系」，
    // 表单里点完名字就能顺手补上，不用专门跑到画师页建档。
    private val contactsFile: File get() = File(context.filesDir, "artistContacts.json")

    fun loadContacts(): MutableMap<String, String> {
        // ① 正常情况：自己的文件
        if (contactsFile.exists()) {
            return runCatching { Json.decodeNotes(JSONObject(contactsFile.readText())) }
                .getOrElse { LinkedHashMap() }
        }
        // ② 没有这个文件时看一眼存档 —— iOS 那份「一份文件装全部」的备份里带着 contacts，
        //    不然从 iOS 恢复过来，联系方式会凭空消失（跟 loadNotes 一个道理）
        return runCatching {
            val t = dataFile.readText().trim()
            if (t.startsWith("{")) Json.decodeNotes(JSONObject(t).optJSONObject("contacts"))
            else LinkedHashMap()
        }.getOrElse { LinkedHashMap() }
    }

    fun saveContacts(m: Map<String, String>) {
        writeTextAtomic(contactsFile, Json.encodeNotes(m).toString())
    }

    // MARK: - 画师分类（2026-10-13 加）
    //
    // 名字挂在 `artistCategories.json`（跟 artistNotes.json 一个路数），
    // 值只有两个词：`regular`（常稿）/ `template`（模版）。

    private val categoriesFile: File get() = File(context.filesDir, "artistCategories.json")

    fun loadCategories(): MutableMap<String, String> {
        if (!categoriesFile.exists()) return LinkedHashMap()
        return runCatching {
            Json.decodeCategories(JSONObject(categoriesFile.readText()))
        }.getOrElse { LinkedHashMap() }      // 读坏了当没标过，绝不能崩
    }

    fun saveCategories(m: Map<String, String>) {
        writeTextAtomic(categoriesFile, Json.encodeCategories(m).toString())
    }

    // MARK: - 分类清单（2026-10-13 加，跟上面那本配套）
    //
    // 清单挂在 `artistCategoryDefs.json`，形状 `[{"id":…,"name":…}, …]`。

    private val categoryDefsFile: File get() = File(context.filesDir, "artistCategoryDefs.json")

    /**
     * 读分类清单。
     *
     * ⚠️ **文件不存在就返回 null** —— 这个 null 是有含义的：
     *    「他没改过清单，用预置的常稿 / 模版」。所以存盘和备份那边都靠它决定
     *    「要不要写这个键」（跟 artistAvatars / artistPhotos 一个规矩：
     *    一本都没有就**连键都不写**）。
     *    读坏了 / 空清单 → 也返回 null（宁愿回到预置，也不能给一份没法选的清单）。
     */
    fun loadCategoryDefs(): MutableList<CategoryDef>? {
        if (!categoryDefsFile.exists()) return null
        return runCatching {
            Json.decodeCategoryDefs(JSONArray(categoryDefsFile.readText()))
        }.getOrNull()?.takeIf { it.isNotEmpty() }
    }

    fun saveCategoryDefs(defs: List<CategoryDef>) {
        writeTextAtomic(categoryDefsFile, Json.encodeCategoryDefs(defs).toString())
    }

    // MARK: - 客户分类（2026-10-16 加，跟画师那套镜像）
    //
    // 归属挂在 `clientCategories.json`    → `{"客户名":"frequent"}`
    // 清单挂在 `clientCategoryDefs.json` → `[{"id":…,"name":…}, …]`
    // ⚠️ 文件名 / 键名跟 iOS 端一字不差，别改叫 clientMode* 之类。
    //
    // ⚠️ 老数据一个字节不动：这两个文件现在是**新加**的，
    //    没存过就 load 出空 map / null，**不落盘**（见 AppState.persist）。

    private val clientCategoriesFile: File get() = File(context.filesDir, "clientCategories.json")

    fun loadClientCategories(): MutableMap<String, String> {
        if (!clientCategoriesFile.exists()) return LinkedHashMap()
        return runCatching {
            Json.decodeCategories(JSONObject(clientCategoriesFile.readText()))
        }.getOrElse { LinkedHashMap() }      // 读坏了当没标过，绝不能崩
    }

    fun saveClientCategories(m: Map<String, String>) {
        writeTextAtomic(clientCategoriesFile, Json.encodeCategories(m).toString())
    }

    private val clientCategoryDefsFile: File get() = File(context.filesDir, "clientCategoryDefs.json")

    /**
     * 读客户分类清单。
     *
     * ⚠️ **文件不存在就返回 null** —— 跟画师那本一个含义：
     *    「他没改过清单，用预置的常约 / 不常约」。存盘和备份都靠它决定要不要写这个键。
     *    读坏了 / 空清单 → 也返回 null（宁愿回到预置，也不能给一份没法选的清单）。
     */
    fun loadClientCategoryDefs(): MutableList<ClientCategoryDef>? {
        if (!clientCategoryDefsFile.exists()) return null
        return runCatching {
            Json.decodeClientCategoryDefs(JSONArray(clientCategoryDefsFile.readText()))
        }.getOrNull()?.takeIf { it.isNotEmpty() }
    }

    fun saveClientCategoryDefs(defs: List<ClientCategoryDef>) {
        writeTextAtomic(clientCategoryDefsFile, Json.encodeClientCategoryDefs(defs).toString())
    }

    // MARK: - 画师图片备注（2026-10-11 加，**仅安卓**）
    //
    // 名字挂在 `artistPhotos.json`（跟 artistNotes.json 一个路数），
    // 图放**单独的目录** `files/artistphotos/`。
    //
    // ⚠️ 千万别把图塞进 `files/photos/`（参考图那个目录）：
    //    那边有 [prunePhotos]，按「有没有被某条约稿引用」清孤儿文件 ——
    //    画师的图不在那份引用名单里，第一次 persist 就会被当垃圾全清光。
    //    分开目录之后，参考图那套清理逻辑一行都不用动。

    private val artistPhotosFile: File get() = File(context.filesDir, "artistPhotos.json")

    private val artistPhotosDir: File
        get() = File(context.filesDir, "artistphotos").apply { if (!exists()) mkdirs() }

    fun loadArtistPhotos(): MutableMap<String, MutableList<String>> {
        if (!artistPhotosFile.exists()) return LinkedHashMap()
        return runCatching {
            Json.decodeArtistPhotos(JSONObject(artistPhotosFile.readText()))
        }.getOrElse { LinkedHashMap() }
    }

    fun saveArtistPhotos(m: Map<String, List<String>>) {
        writeTextAtomic(artistPhotosFile, Json.encodeArtistPhotos(m).toString())
    }

    fun artistPhotoFile(name: String): File = File(artistPhotosDir, Photos.safeName(name))

    /** 读一张画师图的原字节（导出备份时 base64 进 JSON） */
    fun readArtistPhoto(name: String): ByteArray? = runCatching { artistPhotoFile(name).readBytes() }.getOrNull()

    /**
     * 从系统选择器给的 uri 收下一张：压好落盘，返回文件名（失败 null）。
     * 压缩规格跟参考图**一模一样**（长边 1400 / JPEG 82，见 [Photos.compress]）——
     * 都是「存个参考」，没必要两套参数。名字前缀 `ap` 跟参考图的 `p` 分开，
     * 万一以后两个目录合并了也能一眼认出谁是谁。
     */
    fun saveArtistPhotoFrom(uri: Uri): String? {
        val bytes = Photos.compress(context, uri) ?: return null
        val name = "ap" + UUID.randomUUID().toString().replace("-", "").take(14) + ".jpg"
        return if (writeArtistPhoto(name, bytes)) name else null
    }

    /** 落盘一张画师图（恢复备份时用） */
    fun writeArtistPhoto(name: String, bytes: ByteArray): Boolean =
        runCatching { artistPhotoFile(name).writeBytes(bytes); true }.getOrDefault(false)

    fun deleteArtistPhotos(names: Collection<String>) {
        names.forEach { runCatching { artistPhotoFile(it).delete() } }
    }

    /**
     * 清掉没人引用的画师图，返回删了几个。
     *
     * ⚠️ 跟 [prunePhotos] 一样**只在恢复备份之后调**（不能挂进每次 persist）：
     *    artistPhotos.json 万一读坏了 → 内存里是空表 → 随手 persist 一次
     *    就会把全部画师图当孤儿清光。宁可留着几个没人认领的文件，
     *    也不能有「读坏一次就全没了」这条路。
     */
    fun pruneArtistPhotos(referenced: Set<String>): Int {
        var n = 0
        artistPhotosDir.listFiles()?.forEach { f ->
            if (f.name !in referenced && f.delete()) n++
        }
        return n
    }

    // MARK: - 参考图（2026-10-03 加）

    /**
     * 图放哪：`files/photos/`。
     * 用 filesDir（不是 cacheDir）—— cacheDir 会被系统在空间紧张时**自己删**，
     * 用户配的参考图不能是这种命。
     */
    private val photosDir: File get() = File(context.filesDir, "photos").apply { if (!exists()) mkdirs() }

    fun photoFile(name: String): File = File(photosDir, Photos.safeName(name))

    fun photoExists(name: String): Boolean = photoFile(name).isFile

    /** 读一张图的原字节（导出备份时要把它们 base64 进 JSON） */
    fun readPhoto(name: String): ByteArray? = runCatching { photoFile(name).readBytes() }.getOrNull()

    /**
     * 从系统选择器给的 uri 收下一张图：压好、落盘，返回文件名。
     * 失败（图坏了/读不到）返回 null —— 调用方提示一句就行，别崩。
     */
    fun savePhotoFrom(uri: Uri): String? {
        val bytes = Photos.compress(context, uri) ?: return null
        val name = "p" + UUID.randomUUID().toString().replace("-", "").take(14) + ".jpg"
        return if (writePhoto(name, bytes)) name else null
    }

    /** 落盘一张图（恢复备份时用：备份里带着 base64，直接写下来） */
    fun writePhoto(name: String, bytes: ByteArray): Boolean =
        runCatching { photoFile(name).writeBytes(bytes); true }.getOrDefault(false)

    fun deletePhotos(names: Collection<String>) {
        names.forEach { runCatching { photoFile(it).delete() } }
    }

    /**
     * 把**没有任何一条约稿引用**的图删掉，返回删了几个。
     *
     * 什么时候用：① 删单之后 ② 恢复备份（整批换掉）之后 ③ App 启动。
     * 不做这件事的话，删单只是把记录删了，图会永远堆在目录里 ——
     * 用户看不见，但手机空间实打实地少。
     */
    fun prunePhotos(referenced: Set<String>): Int {
        var n = 0
        photosDir.listFiles()?.forEach { f ->
            if (f.name !in referenced && f.delete()) n++
        }
        return n
    }

    // MARK: - 示例数据的 id（2026-10-01 加）

    /**
     * 首次打开那两条**示例**的 id 存在哪。
     *
     * 为什么单开一个键、而不是往 [Commission] 里加个 isDemo 字段：
     * 加字段就动了 JSON 结构（备份文件、跟 iOS 互换都跟着变）。
     * 单存一串 id 就干净 —— **备份格式一个字节没动**，
     * 用户手动把示例删了也不会出错（id 找不到就当没有）。
     */
    private val sp get() = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    fun demoIds(): Set<String> =
        (sp.getString("demoIds", "") ?: "")
            .split(",")
            .filter { it.isNotBlank() }
            .toSet()

    private fun saveDemoIds(ids: List<String>) {
        sp.edit().putString("demoIds", ids.joinToString(",")).apply()
    }

    fun clearDemoIds() {
        sp.edit().remove("demoIds").apply()
    }

    /**
     * 第一次打开塞两条示例，跟 iOS 版一致（2026-10-01 从 1 条改成 2 条）。
     *
     * 两条各有各的用意：
     *   ① 「绘制中 + 有截止日」→ 一眼看见进度条、还剩几天
     *   ② 「已交付 + 备注」    → 一眼看见走到底的卡片长什么样
     *
     * 画师名统一以「示例 ·」开头，列表顶上还会浮一条「点这里清掉」——
     * 新用户不用自己瞎点一遍才明白这 App 干嘛的，不想要也能一键删干净。
     */
    private fun sampleCommissions(): List<Commission> {
        val now = System.currentTimeMillis()
        val day = 86_400_000L
        return listOf(
            Commission(
                artist = AppCtx.s(R.string.help_sample_blue),
                title = AppCtx.s(R.string.help_sample_fullbody),
                total = 300.0,
                deposit = 150.0,
                status = CommissionStatus.DRAWING,
                dateMillis = now,
                deadlineMillis = now + 10L * day,
                note = AppCtx.s(R.string.help_card_tips),
            ),
            Commission(
                artist = AppCtx.s(R.string.help_sample_white),
                title = AppCtx.s(R.string.help_sample_chibi),
                total = 80.0,
                deposit = 80.0,
                status = CommissionStatus.DELIVERED,
                dateMillis = now - 12L * day,
                note = AppCtx.s(R.string.help_delivered_progress),
            ),
        )
    }
}

// MARK: - 原子写盘（2026-12-09 加）

/**
 * 原子地写一个文本文件：先写同目录的 `<名字>.tmp` → `fsync` → `rename` 盖过去。
 *
 * ⚠️ 为什么必须这么写（这不是洁癖，是修一个真会伤人的 Bug）：
 *    以前是 `dataFile.writeText(...)` 直接覆盖。写到一半被系统杀掉（ColorOS 杀后台很积极）、
 *    断电、或者设备刚好重启 —— 磁盘上留下的是**半截 JSON**。`loadCommissions` 会读失败、
 *    把文件改名成「commissions-读不出来-xxx.json」保留，然后**给用户看一个空账本**。
 *    对记账 App 来说这比崩溃还糟：崩溃他会重开，空账本他会以为数据没了。
 *
 *    `rename(2)` 在同一个文件系统上是**原子**的：要么还是旧文件，要么已经是新文件，
 *    不存在「半个新文件」这种状态。`fsync` 是为了让内容真的落到介质上再改名
 *    （不然断电后可能改名成功、内容还在缓存里 → 空文件）。
 *
 * ⚠️ 极少数文件系统（个别外置存储）`renameTo` 不覆盖已有文件 → 退回直接写，
 *    至少不比以前差，且不会把数据写丢。
 */
internal fun writeTextAtomic(target: File, text: String): Boolean = runCatching {
    val dir = target.parentFile
    if (dir == null) {
        target.writeText(text)
        return@runCatching true
    }
    runCatching { dir.mkdirs() }
    val tmp = File(dir, target.name + ".tmp")
    FileOutputStream(tmp).use { out ->
        out.write(text.toByteArray(Charsets.UTF_8))
        out.flush()
        // 真正落盘再改名 —— 少了这一句，断电后可能换来一个空文件
        runCatching { out.fd.sync() }
    }
    if (tmp.renameTo(target)) return@runCatching true
    // 退路：直接写（内容已经在 tmp 里，算成功过；这里只是保证最终文件存在）
    val ok = runCatching { target.writeText(text) }.isSuccess
    runCatching { tmp.delete() }
    ok
}.getOrDefault(false)
