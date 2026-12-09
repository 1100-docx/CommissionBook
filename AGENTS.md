# AGENTS.md —— 安卓版「约稿账本」工程说明（给 Codex 读）

> 你每次开跑会自动读这个文件。里面是这个工程用**真金白银和返工**换来的规矩。
> ⚠️ 违反其中任何一条，通常**不会在编译期报错**，而是**装到真机上才炸**。
> 最后更新：2026-10-12（逸晨风 写）

---

## 一、你是谁、边界在哪

- 你（Codex）负责**本工程 = 安卓版**。
- ⚠️ **2026-10-12 起分工改了**：**两端默认都由逸晨风做** —— 逸风原话「这次 Android 版 iOS 版你都来，Codex 要批准次数太多，还有点慢」。iOS 也归逸晨风。
- ⇒ **你（Codex）现在只在逸风明确指名时才动手**；平时不要自己开工，尤其**不要顺手重编**（2026-10-11 深夜你重编过一次，发出的包 sha 和我验过的对不上）。
- ⛔ **推更新通道必须经逸风明确同意** —— 真实用户会收到更新，不许自己推。
- 产品决定权在逸风（16 岁，非专业开发者）。方案你可以提，别自作主张改产品行为。
- ⛔ **内测人选由逸风自己挑**（2026-12-09 他明确说「内测这事儿还是我来挑选用户吧」）：
  助手**不选人、不打听用户是谁、不主动联系任何用户**，只负责把包做好放到桌面。
  要发内测包就等他说发给谁、发哪一版。
- 一个工程一次只让一个 AI 改 —— 你干活时逸晨风不会进来，反之亦然。

## 二、工程事实

- 包名 `com.yifeng.commissionbook`；minSdk 26 / targetSdk 36 / compileSdk 36
- 构建环境（2026-11-28 更新：**没有 Homebrew 了**）：JDK 21 在
  `~/Library/Java/jdk-21.0.13.1+2/Contents/Home`（`build_release.sh` 会自动找），
  `ANDROID_HOME=$HOME/Library/Android/sdk`（cmdline-tools + platform 36 + build-tools 36）
- ⛔ 打正式包走 **`tools/build_release.sh`**，别绕过。它会：
  1. 编译前扫 7 个危险方法名 —— `.reversed .getFirst .getLast .addFirst .addLast .removeFirst .removeLast`
  2. 编译后**拆 dex 再扫一遍**
  **原因**：华为 nova 3（Android 9 / HUAWEI PAR-AL00 / kirin970）上就因为
  `SortedSet.reversed()` 报 `NoSuchMethodError` 崩过 —— 这是真用户报的闪退。
- 产物：`app/build/outputs/apk/release/app-release.apk`（另 `compat/` 给老机型）
- ⚠️ **签名（2026-11-28 起已变更，旧规矩作废）**：
  3.9.39 及以前用的是 debug 证书（`CN=Android Debug`，`~/.android/debug.keystore`）。
  **2026-11-28 整机恢复出厂，那个文件随旧账户一起消失**，全盘 `find` 无任何 keystore，
  ⇒ 再也编不出同签名包（新 debug key 是 `066a2028…`，线上包是 `51057c20…`）。
  ⇒ 从 **3.9.40/128** 起改用**专用 release key**：
  `~/Developer/keys/commissionbook-release.jks`，密码在工程根 `keystore.properties`（gitignore）。
  指纹核对：`keytool -list -v -keystore ~/Developer/keys/commissionbook-release.jks -alias commissionbook`。
  ⛔ **这个 jks + 密码必须三重备份**（iCloud / 手机 / 另一台机器）——见 `~/Developer/keys/密钥备份说明.txt`。
  ⛔ 再换一次签名 = 全体用户必须「导出备份 → 卸载 → 重装 → 导入」，**绝不允许**。
  📌 有 `keystore.properties` 就用 release key，没有就退回 debug（保证别人 clone 下来能编）。
  ⚠️ 因为这次是被迫换签名，**3.9.40 推给老用户前必须先让他们导出备份**，别直接推。
- 版本线：`code100`(3.9.12，已推) → **`code101`(3.9.13，通道最新，已推 10-11 深夜)**；
  本地未推测试包：`code102`(3.9.14)、`code103`(3.9.15，画师页排序) → **下次真发版从 104 起**
- ⛔ **推通道前必须 `shasum` 比一次「待发文件」和「已验文件」** —— 不一致先查货源，别硬推。
- 发版：`tools/publish_android.py`；**更新通道 = GitHub 上的 `version.json`（不是上传文件）**
- 真实用户：小红书 2 / QQ 3 / 微信 1 = **6 位。推坏了有人会装。**

### ⛔ 强制更新 / 可选更新（2026-12-09 加，硬规矩）

`version.json` 多了一个 `mandatory` 字段，两级：

| 这一版的内容 | `mandatory` | 用户看到 |
|---|---|---|
| **只是加了新功能** | `false`（或不写） | 可选更新，弹窗里有「跳过这个版本」 |
| **含 Bug 修复** | `true` | 强制更新，**没有**跳过按钮，点旁边/返回键也关不掉 |

- 强制更新**没装完**（用户在系统安装界面点了取消）→ 下次启动接着说，
  用的是 Prefs 里 `mandatoryPending` 存下的清单，**不发网络请求**（隐私政策那句「关掉自动检查就一次请求都不发」还算数）。
- 装不上也有生路：下载失败 / 打不开安装界面那两个弹窗能关，App 不会变砖。
- ⛔⛔ **`mandatory` 到底填 true 还是 false，发版前必须问逸风一句** —— 这是他 12-09 明确交代的
  （「走不走强制更新最后还得问我一句」）。你可以给建议（这一版含修复 → 建议 true），
  **但不许自己定**。含 Bug 修复 ≠ 自动强制，最终由他点头。
- 发版命令：`python3 tools/publish_android.py 3.9.53 141 "" true`（第 4 个参数 = mandatory）。

### ⛔ 安全红线（2026-12-09 自查后立的，别回退）

这四条是那一轮安全自查修掉的真问题，谁改回去谁负责：

1. **更新包必须验签名再装** —— `Updater.download()` 里 `signedBySameKey()` 必须留着。
   清单里的 sha256 只证明"下载完整"，**证明不了"这包是逸风发的"**（清单走第三方镜像）。
2. **数据文件必须原子写** —— `writeTextAtomic()`（tmp → fsync → rename）。不许改回 `writeText`：
   写一半被杀 = 半截 JSON = 用户看到空账本，这比崩溃严重。
3. **`allowBackup` 必须是 false** —— 改回 true 就等于让系统云备份 / `adb backup` 把整本账拷走，
   跟「数据只在你自己手机上」的说法矛盾。配套的 `res/xml/data_extraction_rules.xml` 一起留着。
4. **二维码传输的钥匙不许上网** —— 钥匙只放在二维码 URL 的 `#` 片段里（`Session.keyText`），
   请求用它加密成 AES-GCM 密文。别"为了方便"把钥匙塞进请求头或 URL 路径：
   同一个 Wi-Fi 抓包的人就等着这个。
5. **`Update.kt` 里的 `RELEASE_CERT_SHA256` 必须跟 release keystore 的证书指纹一致**
   （现在是 `3d231308…e6b220`，`keytool -list -v` 可核对）。
   ⛔ **将来换 keystore 必须同步改这个常量**，否则老客户端会把一切新包判成
   「更新包校验失败」，更新通道当场断掉。配套：`checkSignatures()` 里两条都要满足 ——
   包是 release 指纹签的 + 本机装的也是同一把（不然装上去必报 -7）。

6. **签名预检必须排在「弹更新框」之前** —— `Updater.installedIsReleaseSigned()` 那个判断
   不许删、不许挪到下载之后（2026-12-09 逸风提的顺序问题，第二轮修的）。
   ⛔ 为什么：强制更新弹窗是**关不掉**的，它唯一的按钮就是「下载并安装」。
   如果本机装的是别的钥匙签的（3.9.39 及以前那批 debug 签名），这条路注定 -7 ——
   关不掉的框 + 必死的路 = 用户连「稍后」都没得点，还白下 2.5 MB。
   现在 `doCheck()` 和 `MainActivity` 的 `mandatoryPending` 支路**都先预检**：
   本机不是 release 签的 → 直接给可关闭的 `UpdateStatus.Incompatible`，
   **不返回 `Available`、不写 `mandatoryPending`、不发起下载**。
   预检是纯本地的（PackageManager 读本机证书），不发网络请求，
   跟隐私政策里「关掉自动检查就一次请求都不发」不冲突。

## 三、🚨 硬规矩

### 1. i18n（踩过多次）
- 界面文字用 `stringResource()`（**仅 `@Composable` 内**）；非界面用 `AppCtx.s(R.string.x)`
- ⛔ **枚举的构造参数里绝对不要调用 `AppCtx.s(...)`** → 一律「资源 ID + 计算属性」
- ⛔ **切语言后字符串会「钉死」**：页面第一次打开时取一次就固定了 → **每次重组必须重新取**
- 语言：`values`(简中) / `values-en` / `values-zh-rTW` / `values-zh-rHK` —— **加词条要四个都加**
- XML：`'` 要转义成 `\'`；**注释里不能有连续两个减号**
- ⛔ **文案里不能有裸 `%`** —— 想显示一个 % 就写 `%%`，带参数写 `%1$s` / `%2$d`。
  **原因**：`AppCtx.s(id, vararg args)` 是**始终**走 `getString(id, *args)` 的，
  等于每次取串都过一遍 `String.format`。裸 `%`（尤其后面跟空格/斜杠）会抛
  `UnknownFormatConversionException: Conversion = '/'`，**一进主界面就崩**。
  2026-12-08 的 3.9.46/134 就是这么闪退的（文案「…20–40% / 50–70%」）。
  `build_release.sh` 已加 ①·6 道护栏（`tools/check_strings_percent.py`），别绕过它。

- Kotlin **块注释会嵌套**，别在 `/* */` 里再写 `/*`

### 2. 钱的方向必须跟着模式走
- 买家模式 →「付清 / 总支出」；画师模式 →「收齐 / 总稿酬」
- 用 `Terms` / `AppMode`，**不许写死**。同类旧坑：约稿记录 / 接稿记录
- 这类「站错队」的文案 bug **已经犯过至少两次**

### 3. 隐私政策
- ⛔ **条款序号写死在标题里** → 中间插一条，后面**所有**号必须顺延
- `POLICY_VERSION` 当前 = **第六版**；改正文要同步升版
- 首启顺序：隐私政策 → 必要授权 → 使用模式 → 引导。**必留「不同意（退出）」**

### 4. 数据 / 备份格式
- 备份 JSON：`{"commissions":[…], "artistNotes":{…}, "artistAvatars":{…}}`
- ⛔ **这三个键和字段语义不能动** —— 要和 iOS 版**互相认得**
- `mode` 字段（买家/画师）；**没有 `mode` 的旧数据一律归买家**

### 5. 通知隐私
- ⛔ 通知里**不许出现**画师名 / 稿件标题 / 状态 / 金额
- 文案：「您有一单约稿即将到期 / 还有 3 天到期」（前一天「明天到期」）；默认 19:00、**默认关闭**
- **不为提醒索要自启动权限**（ColorOS 会静默降级精确闹钟，别指望）

### 6. 交互一致性
- 删除 → 弹系统确认；**归档 / 放回不弹**
- 触感四档（关/轻/中/重）；水印方案 A（每单独立存 开关/文字/颜色/不透明度 四字段）
- 大图查看走 **Sheet**，不是全屏页
- ⛔ **界面出现/消失别硬切** —— 逸风原话「刷的一下…不太美观」，要有过渡
- 设置页行排布：带胶囊/按钮的行统一「图标+标题在左、胶囊靠右垂直居中，同一行」

### 7. 功能取舍
- 逸风提的 → 做；**自己觉得酷的 → 先放三个月再看**，别直接加

## 四、知识库（全库可读可写）

- 位置 `~/Documents/Knowledge/`（Obsidian 库），**完整规范见库内 `CLAUDE.md`**
- ⚠️ **三个 AI 同时在写这个库**（逸晨风 / 小逸晨风 / 你）
- ⛔ **动任何已存在的页面前，必须先 `cat` / `grep` 读一遍真实内容** ——
  别人可能刚改过，凭记忆或凭旧摘要写会**整段覆盖别人的改动**
- ⛔ 改现有页面一律用 **`apply_patch`**；**不许整份覆盖重写**；**不许删文件**（重了只合并）
- 库是 **git 仓库（纯本地，无远端）**。改完请提交，方便回退：
  ```
  git -C ~/Documents/Knowledge add -A
  git -C ~/Documents/Knowledge -c user.name=Codex -c user.email=codex@local \
      commit -m "Codex: <一句话说清改了什么>"
  ```
- ⚠️ **写权限**：知识库在工程目录**外面**，沙箱默认会拦（你会看到「只有读权限」）。
  已在 `~/.codex/config.toml` 里加了这一段，2026-10-11 实测可写：
  ```toml
  [sandbox_workspace_write]
  writable_roots = ["/Users/liorvyn/Documents/Knowledge"]
  ```
  **如果哪天又提示没写权限 → 先看这一段还在不在**（CC Switch 换 provider 时可能顺手重写 config）。
- 跟本工程最相关的页：`projects/约稿账本-画师版.md`（工程全史，很长）、`index.md`
- 干完活 → 在那一页**追加**记录（写到对应版本段或末尾，**不要改别人写的段**）

## 五、干活习惯

- 改之前先备份到 `tools/改前备份-<改动名>/`（现有先例：`改前备份-收进/`、`*.改前备份`）
- **改完自己编译验证**，别只改不编
- **干完一轮就在本工程 `git commit` 一次** —— 要的是**回退锚点**，不是好看的 commit message
- 他怕费钱：DeepSeek 余额有限，别做无关的重复探索
- 汇报要具体：**改了哪个文件、为什么、怎么验证的**
