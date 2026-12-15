# 约稿账本 · CommissionBook

自己写的一个约稿记账本 —— 一次约稿记成一条，钱和进度摆在一起，不用再靠脑子记。
给画师和约稿的人用：**免费、没有账号、不收集数据、不联网**（唯一的联网动作是检查更新）。

- 安卓版：Kotlin + Jetpack Compose（M3）→ 在 [`android`](../../tree/android) 分支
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

- **账本**：进行中合计 / 已付 / 未付；按进度筛选、排序；搜索画师、内容、备注、联系方式；新增 / 编辑 / 删除 / 归档
- **画师**：按画师归堆，看每人多少单、花了多少、未结多少；可记备注和联系方式
- **统计**：全部金额、按进度分布、近 6 个月柱状图、花得最多的画师
- **设置**：外观（浅色/深色/跟随系统）、主题颜色（4 套固定 + 自定义 + iOS「跟随图标」）、生物识别锁、截止日提醒、备份导出/导入/扫码传输、水印、崩溃记录、隐私政策
- **四档进度**：待报价 → 已付定金 → 绘制中 → 已交付
- **归档不算进合计**：归档只是收进档案，统计页里仍在（历史不该凭空变小）

## 数据

- 备份 JSON：`{"commissions":[…], "artistNotes":{…}, "artistAvatars":{…}}` —— **这三个键不能动**，两端靠它互通
- 数据只在本机 App 私有目录；卸载 = 全删
- 想留就自己导出：设置 → 备份与恢复
- 水印只加在「看大图 / 分享出去」的图上，原图不动

## 自己编译

**iOS**（Xcode，部署目标 17.0）

```bash
bash tools/build_ipa.sh <build号>     # archive + exportArchive，产物丢到桌面
```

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

⚠️ `version.json` 只在 **`main` 根目录**才生效，安卓 App 读的就是它。

## 隐私

**不账号、不采集设备标识、不埋点、没有服务器。** 崩溃记录只写本机、用户自己点了才发。
完整说明：安卓分支的 [`PRIVACY.md`](../../tree/android/PRIVACY.md) 和 App 里的「设置 → 关于 → 隐私政策」（内嵌，离线可看）。

## 许可

[MIT](LICENSE) © 2026 筱樾 —— 随便用、随便改、可以拿去商用，只要保留署名和这份许可声明。

## 附注

个人自用的小工具，代码随手写的，注释是中文。欢迎看，但不打算做成通用产品。
