package com.yifeng.commissionbook

import android.content.Context
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * 全局状态。
 *
 * 跟 iOS 版一个思路：**改状态 = 改界面**。界面只读这里的数据，
 * 想让它变，不碰界面，改这里就行（改完存盘）。
 */
class AppState(private val context: Context) {

    private val store = Store(context)
    val prefs = Prefs(context)

    var items by mutableStateOf<List<Commission>>(emptyList())
        private set

    var notes by mutableStateOf<Map<String, String>>(emptyMap())
        private set

    /**
     * 联系方式（2026-12-08 加，双端同键）：名字 → 一段联系方式。
     * 跟 [notes] 分开存 —— 备注是随笔，联系方式要能一眼找到。
     */
    var contacts by mutableStateOf<Map<String, String>>(emptyMap())
        private set

    /**
     * 画师图片备注（2026-10-11 加，**仅安卓**）：名字 → 图文件名列表。
     * Compose 状态 —— 详情页里加/删一张，画师卡片上的缩略图立刻跟着变。
     */
    var artistPhotos by mutableStateOf<Map<String, List<String>>>(emptyMap())
        private set

    /**
     * 画师分类归属（2026-10-13 加）：名字 → 分类 id。
     * Compose 状态 —— 详情页里一选，卡片上那个标签立刻跟着变。
     */
    var artistCategories by mutableStateOf<Map<String, String>>(emptyMap())
        private set

    /**
     * 分类清单**存盘那一份**。
     *
     * ⚠️ `null` 是有含义的：**「他没改过清单，用预置的常稿 / 模版」**。
     *    所以对外一律走 [categoryDefs]（算好的那份），这个只在存盘 / 备份时用 ——
     *    没改过就**不落盘、不进备份**（跟 artistAvatars / artistPhotos 一个规矩）。
     */
    private var storedCategoryDefs by mutableStateOf<List<CategoryDef>?>(store.loadCategoryDefs())

    /**
     * 现在该显示的分类清单。
     * 他改过就用他的（顺序就是他排的），没改过就用预置两档（名字跟语言走）。
     *
     * ⚠️ 2026-10-13（改成「按分类分段显示」那轮加的保险）：**第一档必须在**。
     *    因为 [categoryIdOf] 的兜底是「不认识就落回 REGULAR」——
     *    可要是清单里压根没有 REGULAR（比如从别处导进来一份被手改过的备份），
     *    那就**谁都不认**：分段时这些人一段都进不去，直接在列表上**凭空消失**。
     *    数据其实还在，但看着就是「人没了」—— 这种静默丢人最吓人，所以在这儿堵住。
     */
    val categoryDefs: List<CategoryDef>
        get() {
            val d = storedCategoryDefs ?: return defaultCategoryDefs()
            if (d.any { it.id == CategoryDef.REGULAR }) return d
            return listOf(CategoryDef(CategoryDef.REGULAR, AppCtx.s(R.string.artist_category_regular))) + d
        }

    /**
     * 某个画师属于哪一档的 id。
     *
     * ⚠️ 兜底很要紧：**没标过 / 标了个已经不存在的 id（分类被删了）→ 落回预置第一档**。
     *    不然删掉一个分类之后，原来标着它的画师会变成「查不到分类」那种半死不活的状态。
     */
    fun categoryIdOf(artist: String): String {
        val stored = artistCategories[artist].orEmpty()
        return if (categoryDefs.any { it.id == stored }) stored else CategoryDef.REGULAR
    }

    /** 某个画师那条分类的名字（卡片上显示用）。 */
    fun categoryNameOf(artist: String): String =
        categoryDefs.firstOrNull { it.id == categoryIdOf(artist) }?.name.orEmpty()

    /**
     * 这个画师该不该在列表上挂标签。
     *
     * ⚠️ **只挂「不是预置第一档」的** —— 常稿是绝大多数、也是默认那一档，
     *    每张卡都贴一个「常稿」只是噪音；把少数那几个分类标出来才真叫「一眼分得清」。
     */
    fun showsCategoryBadge(artist: String): Boolean = categoryIdOf(artist) != CategoryDef.REGULAR

    fun setCategory(artist: String, defId: String) {
        artistCategories = artistCategories.toMutableMap().also { it[artist] = defId }
        persist()
    }

    /**
     * 新增一个分类（2026-10-13 加，筱晞：「最好还可以新增分类」）。
     *
     * @param assignTo 给谁顺手也设成这个新分类（一般是当前正在看的那个人 ——
     *                 他多半就是为了这位才加的）。null = 不设。
     * @return 新分类的 id；名字空着返回 null（调用方据此提示 / 不关弹窗）
     */
    fun addCategory(name: String, assignTo: String? = null): String? {
        val n = name.trim()
        if (n.isEmpty()) return null
        val id = CategoryDef.newId()
        storedCategoryDefs = categoryDefs + CategoryDef(id, n)
        // ⚠️ 先把清单落盘，再设归属 —— 反过来的话中间那一刻归属指向的分类还不存在
        persist()
        if (assignTo != null) setCategory(assignTo, id)
        return id
    }

    /** 改分类的名字。只动清单里那一条，**谁属于这一档完全不受影响**。 */
    fun renameCategory(id: String, name: String) {
        val n = name.trim()
        if (n.isEmpty()) return
        storedCategoryDefs = categoryDefs.map { if (it.id == id) it.copy(name = n) else it }
        persist()
    }

    /**
     * 删掉一个分类。
     *
     * ⚠️ 预置的两档**不给删**（它们是「回落默认」的锚点，删了就没人兜底了）。
     * ⚠️ 标着它的画师**回到「常稿画师」**：这里把那些归属直接抹掉，
     *    读的时候 `categoryIdOf` 会兜底成常稿。
     *    抹掉而不是留着 —— 留着就成了「指向一个不存在的分类」的脏数据。
     */
    fun deleteCategory(id: String) {
        if (id == CategoryDef.REGULAR || id == CategoryDef.TEMPLATE) return
        storedCategoryDefs = categoryDefs.filterNot { it.id == id }
        artistCategories = artistCategories.filterValues { it != id }
        persist()
    }

    // MARK: - 客户分类（2026-10-16 加）
    //
    // 把上面那套画师分类**原样镜像**到画师模式下的客户页。
    // 规矩一条不差：清单可空（没改过 = 不落盘 / 不进备份）、
    // 第一档是兜底落点、预置两档不给删、删除时名下客户抹回第一档。
    // ⚠️ 落盘 / 备份的键名固定是 `clientCategories` / `clientCategoryDefs`（跟 iOS 一致）。

    /** 客户分类归属（2026-10-16 加）：客户名 → 分类 id。 */
    var clientCategories by mutableStateOf<Map<String, String>>(emptyMap())
        private set

    /**
     * 客户分类清单**存盘那一份**。
     * ⚠️ `null` 的含义跟 [storedCategoryDefs] 一模一样：
     *    **「他没改过客户分类清单，用预置的常约 / 不常约」** → 不落盘、不进备份。
     */
    private var storedClientCategoryDefs by mutableStateOf<List<ClientCategoryDef>?>(store.loadClientCategoryDefs())

    /**
     * 现在该显示的客户分类清单。
     * ⚠️ 跟 [categoryDefs] 同一道保险：**第一档必须在** ——
     *    [clientCategoryIdOf] 的兜底是「不认识就落回 frequent」，
     *    清单里要是没有 frequent，分段时这些人一段都进不去，直接在列表上**凭空消失**。
     */
    val clientCategoryDefs: List<ClientCategoryDef>
        get() {
            val d = storedClientCategoryDefs ?: return defaultClientCategoryDefs()
            if (d.any { it.id == ClientCategoryDef.FREQUENT }) return d
            return listOf(ClientCategoryDef(ClientCategoryDef.FREQUENT, AppCtx.s(R.string.client_category_frequent))) + d
        }

    /**
     * 某个客户属于哪一档的 id。
     * ⚠️ 兜底：**没标过 / 标了个已经不存在的 id（分类被删了）→ 落回 frequent**。
     */
    fun clientCategoryIdOf(client: String): String {
        val stored = clientCategories[client].orEmpty()
        return if (clientCategoryDefs.any { it.id == stored }) stored else ClientCategoryDef.FREQUENT
    }

    /** 某个客户那条分类的名字（分段标题用）。 */
    fun clientCategoryNameOf(client: String): String =
        clientCategoryDefs.firstOrNull { it.id == clientCategoryIdOf(client) }?.name.orEmpty()

    fun setClientCategory(client: String, defId: String) {
        clientCategories = clientCategories.toMutableMap().also { it[client] = defId }
        persist()
    }

    /**
     * 新增一个客户分类（2026-10-16 加）。
     *
     * @param assignTo 给谁顺手也设成这个新分类；null = 不设。
     * @return 新分类的 id；名字空着返回 null（调用方据此提示 / 不关弹窗）
     */
    fun addClientCategory(name: String, assignTo: String? = null): String? {
        val n = name.trim()
        if (n.isEmpty()) return null
        val id = ClientCategoryDef.newId()
        storedClientCategoryDefs = clientCategoryDefs + ClientCategoryDef(id, n)
        // ⚠️ 先把清单落盘，再设归属（同画师那套：反过来的话归属会指向还不存在的分类）
        persist()
        if (assignTo != null) setClientCategory(assignTo, id)
        return id
    }

    /** 改客户分类的名字。只动清单里那一条，**谁属于这一档完全不受影响**。 */
    fun renameClientCategory(id: String, name: String) {
        val n = name.trim()
        if (n.isEmpty()) return
        storedClientCategoryDefs = clientCategoryDefs.map { if (it.id == id) it.copy(name = n) else it }
        persist()
    }

    /**
     * 删掉一个客户分类。
     * ⚠️ 预置的两档**不给删**（回落默认的锚点）。
     * ⚠️ 标着它的客户**回到「常约客户」**：这里把那些归属直接抹掉，
     *    读的时候 [clientCategoryIdOf] 会兜底成 frequent。
     */
    fun deleteClientCategory(id: String) {
        if (id == ClientCategoryDef.FREQUENT || id == ClientCategoryDef.INFREQUENT) return
        storedClientCategoryDefs = clientCategoryDefs.filterNot { it.id == id }
        clientCategories = clientCategories.filterValues { it != id }
        persist()
    }

    /**
     * 当前使用模式（买家 / 画师）。
     * ⚠️ 是 Compose 状态，不是直接读 prefs —— 这样在设置页一改，所有页面立刻重画。
     */
    var appMode by mutableStateOf(AppMode.from(prefs.appMode))
        private set

    fun switchMode(m: AppMode) {
        appMode = m
        prefs.appMode = m.key
    }

    /**
     * 深浅色（2026-10-03 加）。
     * Compose 状态 —— 设置页一改，整个 App 立刻重画，不用重启。
     * （语言那一项就做不到这一点，所以那边改完必须重启，见设置页「语言」一节。）
     */
    var appearance by mutableStateOf(AppAppearance.from(prefs.appearance))
        private set

    /**
     * 不显示功能描述（2026-11-05 加，逸风要的总开关）。
     *
     * 默认 `true` = 设置页每项功能下面那行灰色小字**藏起来**；
     * 关掉才显示。跟 iOS 同一套语义、同一个存储键名。
     */
    /** 已交付自动归档（2026-12-08 加）：默认开，跟 iOS 同键名同语义 */
    var autoArchiveDelivered by mutableStateOf(prefs.autoArchiveDelivered)
        private set

    fun switchAutoArchiveDelivered(v: Boolean) {
        autoArchiveDelivered = v
        prefs.autoArchiveDelivered = v
        // 不改任何已有条目的归档状态 —— 开关只管「以后推进到已交付时要不要收」
    }

    var hideDescriptions by mutableStateOf(prefs.hideDescriptions)
        private set

    fun switchHideDescriptions(v: Boolean) {
        hideDescriptions = v
        prefs.hideDescriptions = v
    }

    /**
     * ⚠️ 名字不能叫 `setAppearance`：`var appearance` 自动生成的 setter
     * 在 JVM 上就叫 `setAppearance`，手写一个同名的会撞签名、直接编译不过。
     * 跟隔壁 `switchMode` 保持一致，叫 `switchAppearance`。
     */
    fun switchAppearance(a: AppAppearance) {
        appearance = a
        prefs.appearance = a.key
    }

    /**
     * 主题颜色（2026-12-14 加，见 [ThemePalette]）。
     * 跟 [appearance] 一样是 Compose 状态 —— 设置页一点，整页当场换色，不用重启。
     */
    var themePalette by mutableStateOf(ThemePalette.from(prefs.themeColor))
        private set

    fun switchThemeColor(p: ThemePalette) {
        themePalette = p
        prefs.themeColor = p.key
    }

    /** 自定义主题色的十六进制（2026-12-14 第二轮加，见 [customColors]） */
    var themeCustomHex by mutableStateOf(prefs.themeCustomColor)
        private set

    fun switchThemeCustomHex(hex: String) {
        themeCustomHex = hex
        prefs.themeCustomColor = hex
        // 挑了自定义色 = 就要用自定义那一档（不然拖完色盘界面没反应）
        if (themePalette != ThemePalette.CUSTOM) {
            themePalette = ThemePalette.CUSTOM
            prefs.themeColor = ThemePalette.CUSTOM.key
        }
    }

    /**
     * 触感档位（2026-10-07 加，见 [HapticLevel] / [Haptics]）。
     *
     * ⚠️ 这里改的是**全局内存值** `Haptics.level` —— 所有点击反馈都读它，
     *    不逐个页面传参数。设置页拨一下当场生效，不用重启。
     */
    var hapticLevel by mutableStateOf(HapticLevel.from(prefs.hapticLevel))
        private set

    init {
        // 启动时把存下来的档位灌给全局触感，否则永远是默认的中档，设置白改
        Haptics.level = hapticLevel
    }

    /** 换档 + 当场震一下：不然选完不知道刚才那下是不是变重了 */
    fun switchHaptic(l: HapticLevel) {
        hapticLevel = l
        prefs.hapticLevel = l.key
        Haptics.level = l
        // ⚠️ 选「关」的那一下**不能震**：刚点完「关」还震一下，等于当面骗人。
        //    （选回轻/中/重时照旧震，好让你当场听见自己选的那一档有多重。）
        if (l != HapticLevel.OFF) Haptics.tick()
    }

    /**
     * 首启那一问问过没有（2026-09-30 加）。
     * Compose 状态 —— 选完立刻让弹窗自己消失，不用手动关。
     */
    var modeChosen by mutableStateOf(prefs.modeChosen)
        private set

    /** 在首启弹窗里选定了：切模式 + 记下「问过了」 */
    fun chooseMode(m: AppMode) {
        switchMode(m)
        markModeChosen()
    }

    /** 点了「稍后再说」：模式不动（还是默认买家），但也算问过，别每次开都烦人 */
    fun skipModePicker() = markModeChosen()

    private fun markModeChosen() {
        modeChosen = true
        prefs.modeChosen = true
    }

    /**
     * 「用法都在设置里」那层引导弹窗弹过没有（2026-10-01 加）。
     * Compose 状态 —— 点「知道了 / 现在去看」立刻让弹窗自己消失。
     */
    var guideShown by mutableStateOf(prefs.guideShown)
        private set

    fun markGuideShown() {
        if (guideShown) return
        guideShown = true
        prefs.guideShown = true
    }

    /**
     * 帮助页看过没有（2026-10-01 加）。
     * 决定底栏「设置」那格要不要挂角标 —— 看过就摘掉。
     */
    var helpSeen by mutableStateOf(prefs.helpSeen)
        private set

    fun markHelpSeen() {
        if (helpSeen) return
        helpSeen = true
        prefs.helpSeen = true
    }

    init {
        reload()
        // 每次打开 App 重排一次闹钟：手机重启过、或者被省电模式清过，这一步能补回来
        Reminders.reschedule(context, items, prefs.reminderEnabled, prefs.reminderHour, prefs.reminderMinute)
    }

    fun reload() {
        items = store.loadCommissions()
        notes = store.loadNotes()
        contacts = store.loadContacts()
        artistPhotos = store.loadArtistPhotos()
        artistCategories = store.loadCategories()
        storedCategoryDefs = store.loadCategoryDefs()
        // 客户分类（2026-10-16 加）：跟画师那套一起读
        clientCategories = store.loadClientCategories()
        storedClientCategoryDefs = store.loadClientCategoryDefs()
        migrateLegacyBlankKeys()
    }

    /**
     * 老数据兜底（2026-11-19 修，跟 iOS 对齐）。
     *
     * 空名字的画师，以前存联系方式 / 头像 / 分类用的 key 是**跟着语言变**的那串标签
     * （「（没写画师）」「(No artist)」……），而 iOS 一直用的是空字符串。后果两个：
     *   ① 跟 iOS 互导备份时，这类备注对不上人；
     *   ② 安卓自己一换语言，同一本备注就「读不出来」了。
     * 现在统一成**原始名字**（空名字就是 `""`），这里把老键搬过去。
     * ⚠️ 新键上已经有内容就不覆盖（跟「改名不覆盖目标」同一个规矩）。
     */
    private fun migrateLegacyBlankKeys() {
        val legacy = listOf(
            "（没写画师）", "（没写客户）",
            "(No artist)", "(No client)",
            "（沒寫畫師）", "（沒寫客戶）", "（沒寫客户）",
        )
        var changed = false

        fun <T> moved(map: Map<String, T>): Map<String, T>? {
            if (map.keys.none { it in legacy }) return null
            val out = LinkedHashMap(map)
            legacy.forEach { old ->
                val v = out.remove(old) ?: return@forEach
                if (!out.containsKey("")) out[""] = v
            }
            changed = true
            return out
        }

        moved(notes)?.let { notes = it }
        moved(contacts)?.let { contacts = it }
        moved(artistPhotos)?.let { artistPhotos = it }
        moved(artistCategories)?.let { artistCategories = it }
        moved(clientCategories)?.let { clientCategories = it }
        if (changed) persist()
    }

    private fun persist() {
        store.saveCommissions(items)
        store.saveNotes(notes)
        store.saveContacts(contacts)
        store.saveArtistPhotos(artistPhotos)
        store.saveCategories(artistCategories)
        // 清单：**只有他改过才落盘**（storedCategoryDefs != null）。
        // 没改过就不写文件 —— 备份那边也就连键都不写
        // （跟 artistAvatars / artistPhotos 一个规矩：一本都没有就不留键）。
        storedCategoryDefs?.let { store.saveCategoryDefs(it) }
        // 客户分类（2026-10-16 加）：同样「没改过清单就一个字都不写」
        // ⚠️ 老数据一个字节不动 —— 没标过 / 没改过清单时这两个文件压根不会生成。
        store.saveClientCategories(clientCategories)
        storedClientCategoryDefs?.let { store.saveClientCategoryDefs(it) }
        // 数据一变就把提醒闹钟重排一遍 —— 最简单的做法，也最不容易漏
        Reminders.reschedule(context, items, prefs.reminderEnabled, prefs.reminderHour, prefs.reminderMinute)
        // 顺手清掉没人引用的参考图（删单、改单、恢复备份之后都走这儿）。
        // ⚠️ 只在这儿清、**不在启动时清**：万一 commissions.json 读坏了，
        //    [Store.loadCommissions] 会把文件改名留档、返回空表 ——
        //    那种时候要是也清一遍孤儿图，等于把用户的图全删了，数据事故雪上加霜。
        store.prunePhotos(referencedPhotos())
        // ⚠️ 2026-10-14 加：缩略图缓存跟着失效 —— 不然刚删掉的图还在内存里被交出去（见 Photos.clearCache）
        Photos.clearCache()
    }

    /** 现在还挂在某条约稿上的图（**含另一模式**，别只算当前模式那份） */
    private fun referencedPhotos(): Set<String> = items.flatMap { it.photos.map { p -> p.name } }.toSet()

    // MARK: - 参考图（2026-10-03 加）

    fun photoFile(name: String): java.io.File = store.photoFile(name)

    fun photoExists(name: String): Boolean = store.photoExists(name)

    /** 从系统图片选择器收下的那张图：压好落盘，返回文件名（失败 null） */
    fun addPhoto(uri: Uri): String? = store.savePhotoFrom(uri)

    fun writePhotoBytes(name: String, bytes: ByteArray): Boolean = store.writePhoto(name, bytes)

    // MARK: - 画师图片备注（2026-10-11 加，**仅安卓**）
    //
    // 「给这个画师挂几张备注图」——截图、画风参考之类。
    // 定义上跟头像分开：头像是**那一张脸**（圆形、全列表都在用），
    // 这里是**随手记的图**，几张都行（上限沿用参考图的 [Photos.MAX_COUNT]）。

    /** 这个画师挂的图（按添加顺序） */
    fun artistPhotosOf(artist: String): List<String> = artistPhotos[artist].orEmpty()

    fun artistPhotoFile(name: String): java.io.File = store.artistPhotoFile(name)

    /** 从系统图片选择器收下一张挂到画师名下（失败返回 false，调用方提示一句） */
    fun addArtistPhoto(artist: String, uri: Uri): Boolean {
        if (artistPhotosOf(artist).size >= Photos.MAX_COUNT) return false
        val name = store.saveArtistPhotoFrom(uri) ?: return false
        artistPhotos = artistPhotos.toMutableMap().also {
            it[artist] = it[artist].orEmpty() + name
        }
        persist()
        return true
    }

    fun removeArtistPhoto(artist: String, name: String) {
        val cur = artistPhotosOf(artist)
        if (name !in cur) return
        store.deleteArtistPhotos(listOf(name))
        artistPhotos = artistPhotos.toMutableMap().also {
            val next = cur - name
            // 空列表不占位 —— JSON 里别留 "画师": [] 这种空壳
            if (next.isEmpty()) it.remove(artist) else it[artist] = next
        }
        persist()
    }

    /** 恢复备份时把图落到磁盘（解码回调里用）；名字先消毒 */
    fun writeArtistPhotoBytes(name: String, bytes: ByteArray): Boolean =
        store.writeArtistPhoto(Photos.safeName(name), bytes)

    // MARK: - 增删改

    fun upsert(c: Commission) {
        val i = items.indexOfFirst { it.id == c.id }
        val before = if (i >= 0) items[i] else null
        // 已交付自动归档（2026-12-08 加，设置里可关）：
        //   · **只在刚变成「已交付」那一刻**收进归档 —— 改别的字段不会把他手动
        //     放回列表的单子又塞回去（那样「放回」这个动作等于没有）
        //   · 开关关着就一点都不动，仍旧手动归档
        val next = if (c.status == CommissionStatus.DELIVERED &&
            before?.status != CommissionStatus.DELIVERED &&
            autoArchiveDelivered
        ) c.copy(archived = true) else c
        items = if (i >= 0) items.toMutableList().also { it[i] = next } else items + next
        persist()
    }

    fun delete(id: String) {
        val gone = items.filter { it.id == id }
        items = items.filterNot { it.id == id }
        // 单子删了，它配的参考图也一起走（不留垃圾文件。persist 里还会再兜一次底）
        store.deletePhotos(gone.flatMap { it.photos.map { p -> p.name } })
        persist()
    }

    fun toggleArchive(id: String) {
        items = items.map { if (it.id == id) it.copy(archived = !it.archived) else it }
        persist()
    }

    // MARK: - 批量操作（2026-10-01 加）
    //
    // 单子攒多了，一条条进菜单去归档 / 删除太烦 —— 多选一次搞定。

    /** 选中的一起归档（on = false 就是一起放回去） */
    fun archiveMany(ids: Collection<String>, on: Boolean) {
        if (ids.isEmpty()) return
        val set = ids.toSet()
        items = items.map { if (it.id in set) it.copy(archived = on) else it }
        persist()
    }

    /** 选中的一起删掉 */
    fun deleteMany(ids: Collection<String>) {
        if (ids.isEmpty()) return
        val set = ids.toSet()
        items = items.filterNot { it.id in set }
        persist()
    }

    // MARK: - 首次打开那两条示例（2026-10-01 加）

    /** 示例的 id —— 列表顶上那条「点这里清掉」认它 */
    val demoIds: Set<String> get() = store.demoIds()

    /** 一键清掉示例，并把记号抹掉（之后不会再出现） */
    fun clearDemo() {
        val ids = store.demoIds()
        if (ids.isEmpty()) return
        items = items.filterNot { it.id in ids }
        store.clearDemoIds()
        persist()
    }

    fun setNote(artist: String, note: String) {
        notes = notes.toMutableMap().also { it[artist] = note }
        persist()
    }

    /**
     * 联系方式（2026-12-08 加）：按**人**记，不是按单记。
     * 空字符串 = 把这个人留的联系方式清掉（键一起删，别留一条空串在备份里）。
     */
    fun setContact(artist: String, contact: String) {
        val name = artist.trim()
        if (name.isEmpty()) return
        val v = contact.trim()
        val next = contacts.toMutableMap()
        if (v.isEmpty()) {
            if (!next.containsKey(name)) return
            next.remove(name)
        } else {
            if (next[name] == v) return
            next[name] = v
        }
        contacts = next
        persist()
    }

    /**
     * 查联系方式（2026-12-31 改）：先精确，再忽略大小写。
     *
     * ⚠️ 原来是 `contacts[artist.trim()].orEmpty()` —— **只认一模一样的写法**，
     *    "Sora" 和 "sora" 算两个人，查不到就当没有（看着就是「联系方式不见了」）。
     *    iOS 那边对应的是 `Storage.contact(for:)`，两边同语义。
     */
    fun contactOf(artist: String): String {
        val key = artist.trim()
        if (key.isEmpty()) return ""
        contacts[key]?.takeIf { it.isNotBlank() }?.let { return it }
        return contacts.entries
            .firstOrNull { it.key.equals(key, ignoreCase = true) && it.value.isNotBlank() }
            ?.value.orEmpty()
    }

    /**
     * 改名字（2026-10-08 加，跟 iOS 版同语义）。
     *
     * 把这个人名下**所有**条目一起改名（**两个模式都算** —— 名字是身份证，
     * 备注和头像本来就跨模式共用一份；只改当前模式那几条的话，
     * 另一个模式里同名条目会「人还在、头像没了」，看着像丢了东西）。
     * 备注和头像跟着搬；新名字上**已经有**的不覆盖。
     *
     * @return 改了几条（0 = 名字没变 / 空名字，调用方据此提示）
     */
    fun renameArtist(from: String, to: String): Int {
        // ⚠️ 2026-11-19：`from` 现在是**原始名字**（空名字就是 ""），不再是界面上那个
        //    「（没写画师）」标签。以前这里把空名字换成跟着语言变的标签再去匹配和存盘，
        //    那正是「安卓有备注、iOS 没有」的根。
        val a = from
        val b = to.trim()
        if (b.isEmpty() || b == a) return 0

        var n = 0
        items = items.map { c ->
            if (c.artist == a) {
                n++
                c.copy(artist = b)
            } else c
        }

        // 备注：新名字上已经有就不覆盖（那是他自己写的）
        val moved = notes[a]
        val next = notes.toMutableMap()
        if (!moved.isNullOrBlank() && next[b].isNullOrBlank()) next[b] = moved
        next.remove(a)
        notes = next

        // 图片备注跟着搬。⚠️ 跟上面备注的「不覆盖」**故意不一样**：两边都有图时
        // **合并**，不丢 —— 备注只是一段字，图是真文件，少一张就再也找不回来。
        val movedPhotos = artistPhotosOf(a)
        if (movedPhotos.isNotEmpty()) {
            val nextP = artistPhotos.toMutableMap()
            val had = nextP[b].orEmpty()
            nextP[b] = had + movedPhotos.filter { it !in had }
            nextP.remove(a)
            artistPhotos = nextP
        }

        // 分类跟着搬（2026-10-13 加）。规矩跟备注一样：新名字上**已经有**就不覆盖。
        val movedCat = artistCategories[a]
        if (!movedCat.isNullOrBlank() && artistCategories[b].isNullOrBlank()) {
            artistCategories = artistCategories.toMutableMap().also {
                it[b] = movedCat
                it.remove(a)
            }
        } else if (artistCategories.containsKey(a)) {
            artistCategories = artistCategories.toMutableMap().also { it.remove(a) }
        }

        // 客户分类也跟着搬（2026-10-16 加）。规矩跟画师分类一字不差：
        // 新名字上**已经有**就不覆盖，否则搬过去。
        // ⚠️ 改名字这一页同时管两种模式（买家列画师 / 画师列客户），
        //    两本都得跟着走 —— 只搬一本的话，切到另一边就是「分类不见了」。
        val movedClientCat = clientCategories[a]
        if (!movedClientCat.isNullOrBlank() && clientCategories[b].isNullOrBlank()) {
            clientCategories = clientCategories.toMutableMap().also {
                it[b] = movedClientCat
                it.remove(a)
            }
        } else if (clientCategories.containsKey(a)) {
            clientCategories = clientCategories.toMutableMap().also { it.remove(a) }
        }

        Avatars.rename(a, b)
        persist()
        return n
    }

    /**
     * 常用语模板（2026-10-09 加，#7）。
     * Compose 状态 —— 管理页里改一条，写单那边的「插入常用语」立刻是新的一份。
     */
    var phrases by mutableStateOf(prefs.phrases)
        private set

    /**
     * 整批换掉常用语。顺手**去空白、去重复**：
     * 同一句话存两遍没有任何意义，还会让选择列表看着像坏了。
     */
    fun savePhrases(list: List<String>) {
        val clean = list.map { it.trim() }.filter { it.isNotEmpty() }.distinct()
        phrases = clean
        prefs.phrases = clean
    }

    /**
     * 把一句常用语插进一段文字末尾（备注框那个「插入常用语」用的）。
     * 原来有内容就**另起一行**再插，不会把上一句话黏在一起。
     */
    fun appendPhrase(note: String, phrase: String): String {
        val p = phrase.trim()
        if (p.isEmpty()) return note
        val base = note.trimEnd()
        return if (base.isEmpty()) p else "$base\n$p"
    }

    /**
     * 恢复备份：整批换掉。
     *
     * @param newArtistPhotos 画师图片备注（2026-10-11 加）。**可空**，语义跟 [newAvatars] 一致：
     *        老备份 / iOS 导出的备份没有这个键 → null → **不动**本机现有的图；
     *        安卓自己导的备份里有 → 整批换掉，顺带清掉没人引用 old 图文件。
     */
    fun replaceAll(
        newItems: List<Commission>,
        newNotes: Map<String, String>,
        newAvatars: Map<String, String>? = null,
        newPhrases: List<String>? = null,
        newArtistPhotos: Map<String, List<String>>? = null,
        /**
         * 画师分类（2026-10-13 加）。**可空**，语义跟 [newAvatars] 一致：
         * 老备份 / 没有这个键的备份 → null → **不动**本机已标好的分类。
         */
        newCategories: Map<String, String>? = null,
        /**
         * 分类清单（2026-10-13 加）。**可空**，语义跟 [newAvatars] 一致：
         * 老备份 / 没有这个键的备份 → null → **不动**本机自己的清单。
         */
        newCategoryDefs: List<CategoryDef>? = null,
        /**
         * 客户分类归属（2026-10-16 加）。**可空**，语义跟 [newCategories] 一致：
         * 老备份 / 没有这个键的备份 → null → **不动**本机已标好的客户分类。
         */
        newClientCategories: Map<String, String>? = null,
        /**
         * 客户分类清单（2026-10-16 加）。**可空**，语义同上：
         * 没有这个键 → null → **不动**本机自己的客户分类清单。
         */
        newClientCategoryDefs: List<ClientCategoryDef>? = null,
        /**
         * 联系方式（2026-12-08 加）。**可空**，语义跟 [newAvatars] 一致：
         * 老备份 / 没有这个键的备份 → null → **不动**本机已经记下的联系方式。
         */
        newContacts: Map<String, String>? = null,
    ) {
        items = newItems
        notes = newNotes
        if (newContacts != null) contacts = newContacts
        // ⚠️ 头像 **备份里有才灌**：老备份根本没有这个键，
        //    写成 `?: emptyMap()` 一股脑灌进去，恢复一份旧备份就会把现在的头像全清掉。
        if (newAvatars != null) Avatars.importBase64(newAvatars)
        // 常用语同样：**备份里有才认**（2026-10-09 加）。而且做成**合并去重**而不是覆盖 ——
        // 常用语是「我的习惯用语」，跟账本数据不是一回事；恢复一份备份顺手把
        // 本机上攒的短语抹掉，那不是用户想要的结果。
        if (newPhrases != null) savePhrases(phrases + newPhrases)
        // 图片备注：备份里有才换（理由同上）。换完清一次「没人认领的图」——
        // 进来的图是在解码那一步刚写好的，所以清之前先把引用集算好，一张都不会误删。
        if (newArtistPhotos != null) {
            artistPhotos = newArtistPhotos
            store.pruneArtistPhotos(newArtistPhotos.values.flatten().toSet())
            Photos.clearCache()   // 同上：换了图就让缩略图缓存失效（2026-10-14 加）
        }
        // 分类清单（2026-10-13 加）：备份里有才认（理由同上）。
        // ⚠️ 放在归属**前面**：先把清单铺好，再认归属 —— 不然中间那一刻
        //    归属指向的分类还不存在，界面会「全部回落成常稿」闪一下。
        if (newCategoryDefs != null && newCategoryDefs.isNotEmpty()) {
            storedCategoryDefs = newCategoryDefs
        }
        // 画师分类归属（2026-10-13 加）：备份里有才换（理由同上）。
        if (newCategories != null) artistCategories = newCategories
        // 客户分类（2026-10-16 加）：跟画师那套一字不差的两步 —— 清单先铺、归属后认。
        if (newClientCategoryDefs != null && newClientCategoryDefs.isNotEmpty()) {
            storedClientCategoryDefs = newClientCategoryDefs
        }
        if (newClientCategories != null) clientCategories = newClientCategories
        persist()
    }

    /** 全部数据打成一个 JSON 字符串（备份用，跟 iOS 版同一个格式）。⚠️ 带图、带头像、带常用语、带分类，见 [Backup.encode] */
    fun toJsonString(): String = Backup.encode(
        items, notes,
        photoBytes = { store.readPhoto(it) },
        avatars = Avatars.exportBase64(),
        phrases = phrases,
        artistPhotos = artistPhotos,
        artistPhotoBytes = { store.readArtistPhoto(it) },
        categories = artistCategories,
        // ⚠️ 传的是 storedCategoryDefs（可空）：他没改过清单就别往备份里塞这个键
        categoryDefs = storedCategoryDefs,
        // 客户分类（2026-10-16 加）：同样「没改过清单就传 null → 连键都不写」
        clientCategories = clientCategories,
        clientCategoryDefs = storedClientCategoryDefs,
        // 联系方式（2026-12-08 加）：一条都没记 → 空表 → 连键都不写
        contacts = contacts,
    )

    // MARK: - 屏幕上要用的几个数

    /**
     * 当前模式下的全部条目（含已归档）。
     * 两边账本**各记各的** —— 当买家约的稿、当画师接的单，是两摞，
     * 切模式只看见自己那一摞。老数据没有 mode → 全归「买家」。
     */
    val modeItems: List<Commission> get() = items.filter { it.mode == appMode.key }

    val active: List<Commission> get() = modeItems.filter { !it.archived }

    val activeTotal: Double get() = modeItems.filter { !it.archived }.sumOf { it.total }

    val activePaid: Double get() = modeItems.filter { !it.archived }.sumOf { it.deposit }

    // MARK: - 未结清单（2026-10-09 加，#1）

    /**
     * 还有钱没结清的单（欠款 > 0）。
     *
     * ⚠️ **含已归档**：归档是「收进档案」，不是「这笔钱不用收了」。
     *    过滤掉它，等于让一笔没到账的钱从账上消失 —— 那才是真会出事的地方。
     * （总价空着的是 0，本来也算不出欠款，自然不会进来。）
     *
     * 排序：有截止日的排前面（早的在前，逾期的自然冒头），没截止日的按日期新的在前。
     */
    val unpaidItems: List<Commission>
        get() = modeItems
            .filter { it.unpaid > 0.0 }
            .sortedWith(
                compareBy(
                    { it.deadlineMillis == null },
                    { it.deadlineMillis ?: Long.MAX_VALUE },
                    { -it.dateMillis },
                )
            )

    /** 所有未结单加起来还欠多少 */
    val unpaidTotal: Double get() = unpaidItems.sumOf { it.unpaid }
}
