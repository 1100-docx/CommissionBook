# 约稿账本 · CommissionBook

自己写的一个约稿记账本 —— 一次约稿记成一条，钱和进度摆在一起，不用再靠脑子记。
给画师和约稿的人用：**免费、没有账号、不收集数据**。

约稿这件事，细节能碎到让人放弃记账：画师是谁、约的什么、多少钱、付了多少、画到哪了、什么时候要交、参考图放哪了。时间一长就对不上账 —— 想回头看看自己约过些什么，得翻半天聊天记录。所以这个 App 只做一件事：**一次约稿记成一条**。

- 安卓版：Kotlin + Jetpack Compose（M3），零第三方 UI 库 → 在 [`android`](https://github.com/1100-docx/CommissionBook/tree/android) 分支
- iOS 版：SwiftUI，零第三方库 → 就是本分支（`main`）
- 两边代码不共用，但**备份文件互通**（纯 JSON，导出的能互相恢复）

## 下载

[Releases](../../releases) 里挂着最新的两个包：

| 平台 | 文件 | 装法 |
|---|---|---|
| 安卓 | `CommissionBook_x.y.z_<code>.apk` | 点开装（要有「未知来源」权限） |
| iOS | `CommissionBook_4.0.0_build<N>.ipa` | 用爱思助手这类工具装（**从微信里点开装不了**） |

安卓有应用内更新（读仓库根目录的 `version.json`）；iOS 没有自动更新，只能手工装 IPA。

## 功能

| 页面 | 内容 |
|---|---|
| **账本** | 进行中合计 / 已付 / 未付；按进度筛选、排序（下单日、金额、截止日）；搜索画师名、内容、备注、联系方式；新增 / 编辑 / 删除 / 归档 |
| **画师** | 按画师归堆：每人多少单、花了多少、还没结多少；可记备注、联系方式、头像 |
| **统计** | 全部金额（含已归档）、按进度分布、近 6 个月柱状图、花得最多的画师 |
| **设置** | 外观与主题色、生物识别锁、截止日提醒、备份导出 / 导入、二维码传输、换图标、报价计算器、崩溃记录、隐私政策 |

- **四档进度**：待报价 → 已付定金 → 绘制中 → 已交付
- **归档不算进合计**：归档只是收进档案，统计页里仍在（历史不该凭空变小）
- **参考图**：每条约稿可以配照片，存在账本自己里面（不进系统相册）
- **截止日提醒**：到期前 3 天、1 天各提醒一次（本地通知，不联网）
- 还有一些零碎但实用的：报价计算器、催稿话术、已交付自动归档、年度报告卡

## 外观

- 浅色 / 深色跟随系统（也可以手动指定）
- 主题色：固定几套（冰蓝 / 薄荷 / 樱粉 / 紫罗 / 暗夜）+ **自定义取色**（选什么颜色就是什么颜色，太浅只会提一句、不改你的选择）
- iOS 还能「跟随图标」：换了桌面图标，界面主色自己跟过去。四套图标：冰蓝 / 暗夜 / 薄荷 / 樱粉
- 界面文案 5 套语言：简体中文 / 繁體中文（台灣）/ 繁體中文（香港）/ English (US) / English (UK)
- 切页整页滑过去，列表、卡片、进度条、柱状图都有过渡，不硬切

## 导出的图

- **分享卡**：把一条约稿（或一份账单）导出成一张图
- **年度报告卡**：一年约了多少、花了多少、花得最多的画师
- **水印**：只加在「看大图」「分享出去」的图上，**原图一个像素都不动**。自定义文字、颜色、不透明度、字号（12–72）、角度（0–360°），位置按短边比例算，预览和导出一致

## 数据

- 备份 JSON：`{"commissions":[…], "artistNotes":{…}, "artistAvatars":{…}}` —— **这三个键不能动**，两端靠它互通
- 数据只在本机 App 私有目录；卸载 = 全删
- 想留就自己导出：设置 → 备份与恢复
- **加密备份**：PBKDF2-SHA256（20 万次）+ AES-256-GCM，和安卓版**字节级互通**；密码不落盘、不进钥匙串，忘了解不开
- **二维码传输**：两台手机连同一个 Wi-Fi 扫码直传整份备份 —— 数据不出局域网、不经服务器。那张码 5 分钟后失效，只能扫一次

## 自己编译

**iOS**（Xcode 26+，部署目标 17.0）

```bash
open CommissionBook.xcodeproj         # 选好自己的 Team 和 Bundle ID，直接 Run
bash build.sh                         # 命令行 Debug（真机）
bash tools/build_ipa.sh <build号>      # archive + exportArchive，产物丢到桌面
```

⚠️ 这台机器上 Xcode 的 sandbox 会拦住编译器，所以两个脚本都带 `OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'` —— 换机器报 sandbox 错误就照抄这段。
⚠️ 工程是**显式文件引用**：新增 `.swift` 必须在 `project.pbxproj` 里登记，否则不参与编译。

**安卓**（JDK 17+、Android SDK，compileSdk 36 / minSdk 26）

```bash
export ANDROID_HOME=$HOME/Library/Android/sdk
./gradlew assembleRelease              # 产物在 app/build/outputs/apk/release/
```

⚠️ 安卓发版走 `tools/build_release.sh`，别绕过它 —— 里面有「编译完校对包里版本号」和「扫 Java 21 才有的集合方法」两道护栏（华为 nova 3 上因为它崩过）。

## 发版（安卓更新通道）

1. `bash tools/build_release.sh`
2. `python3 tools/publish_android.py <版本名> <versionCode> "" true|false`（第 4 个参数 = 强制更新）
3. 把 `dist/` 里的新 APK 和 `version.json` 一起提到 `main` 根目录推上去
4. `python3 tools/push_release_asset.py <apk> <ipa>` 换掉 Releases 里的旧附件（不在名单里的会被删）

⚠️ `version.json` 只在 **`main` 根目录**才生效，安卓 App 读的就是它。
⚠️ 含 Bug 修复建议 `mandatory: true`（强制），纯新增功能 `false`（可选，可跳过这个版本）。

## 目录结构（iOS 端 43 个 `.swift`，按功能拆的）

| 文件 | 干什么 |
|---|---|
| `CommissionBookApp.swift` | 入口、外观、主题主色往下传 |
| `Models.swift` | 数据模型、进度、排序筛选 |
| `Storage.swift` `Backup.swift` `BackupCrypto.swift` | 存盘（原子写）、导入导出、加密 |
| `Ledger.swift` `Editor.swift` | 账本页与编辑表单 |
| `Artists.swift` `Photo.swift` `PhotoBackup.swift` `Avatar.swift` | 画师页、参考图、头像 |
| `Stats.swift` `YearReport.swift` `Share.swift` `ShareImage.swift` | 统计、年度报告卡、分享卡 |
| `Quotes.swift` `Phrases.swift` `Nudge.swift` | 报价计算器、常用语、催稿 |
| `Theme.swift` `AppIcon.swift` | 主题色（含自定义取色、跟随图标）、换图标 |
| `Support.swift` | 触感反馈、一些零碎工具 |
| `QRTransfer.swift` `Lock.swift` `Biometrics.swift` | 二维码传输、隐私门、生物识别 |
| `Settings.swift` `SettingsSearch.swift` `Help.swift` `Privacy.swift` `Feedback.swift` | 设置、帮助、隐私政策、反馈 |
| `Watermark.swift` | 水印（逐像素合成，两端同一套算法） |
| `zh-*.lproj` `en-*.lproj` | 5 套语言包 |

## 隐私

**不账号、不采集设备标识、不埋点、没有服务器。** 数据只在这台手机上。

- 权限只有四个：相机（扫码）、Face ID、本地网络、存图到相册
- 唯一用到网络的地方是「二维码传输」，而且只走局域网 —— App 里没有任何服务器地址
- 崩溃记录只写本机、用户自己点了才发
- 首次启动必须**划到底**才能点「已阅读并同意」，也可以点「不同意（退出）」

完整说明：安卓分支的 [`PRIVACY.md`](https://github.com/1100-docx/CommissionBook/blob/android/PRIVACY.md) 和 App 里的「设置 → 关于 → 隐私政策」（内嵌，离线可看）。

## 许可

[MIT](LICENSE) © 2026 筱樾 —— 随便用、随便改、可以拿去商用，只要保留署名和这份许可声明。

## 联系

- 反馈：App 里「设置 → 关于 → 反馈与建议」（会调起系统邮件，不经过 App）
- 邮箱：error1100@icloud.com
- Issue：[github.com/1100-docx/CommissionBook/issues](../../issues)

## 附注

个人自用的小工具，代码随手写的，注释是中文。欢迎看，但不打算做成通用产品。
