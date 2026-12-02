# 3.9.48 IPA 深挖报告（2026-11-28）

对象：`~/Desktop/约稿账本_iOS_3.9.48.ipa`（1.8MB，arm64，bundle `com.xiaoxi.commissionbook`）
另有一份 `~/iCloud/Desktop/密码功能草稿/约稿账本_iOS_3.9.45.ipa`（1.9MB）可做版本间 diff。

## 一、能做到什么

| 能拿到 | 数量 | 手段 |
|---|---|---|
| zh-Hans 本地化文案 | **650 条** | `*.lproj/Localizable.strings`（二进制 plist → json），5 种语言全有 |
| Swift 反射属性名 | **408 个** | `__swift5_reflstr` 段（反射元数据，**没被 strip**） |
| 二进制中文串 | **458 条** | 全文 UTF-8 扫描 |
| 图标/图片资源 | 978KB | `Assets.car`（`assetutil --info` 可导目录） |
| Info.plist | 全 | 版本 3.9.48 / build 127 |

## 二、做不到什么（关键结论）

- **Swift 类型名 / 方法名 / 函数体拿不到。**
  `nm` 里 1345 个 Swift 符号**全是 SwiftUI / PhotosUI 等框架的**，`CommissionBook.` 前缀 **0 命中**
  ⇒ 应用自己的符号在打包时被 strip 干净了。
- 没有 `__debug_info` / `__debug_line` 段 ⇒ **文件名、行号也没有**。
- ⇒ **文案能 100% 还原，代码逻辑还原不了。** 想靠反编译重建 SwiftUI 视图，工作量远大于重写。

**所以正确做法不是逆向，而是找源码。** 这次找到了：
1. `iCloud/Developer/SwiftLearning/CommissionBook/` —— 完整 132 文件（本地那份 19:42 被清空）
2. `~/.workbuddy/workspace/sessions/6a9999eb…/modify_backup_v2/commits/6/snapshots/` —— 7 个 Swift 快照
3. `原生来源`：iCloud `Desktop/回滚前存档-20261109/`（Views.swift 92K + Settings.swift 59K，**真源码**）
   + `Desktop/密码功能草稿/`（Passcode.swift 390 行 + ios-passcode.diff）
4. `~/.Trash/cb.zip` 是**被截断**的安卓源码包（403,283 字节，中央目录丢了）。
   写了个顺序切割器（`/tmp/carve_zip.py`）按本地文件头切出来了 —— 内容与 GitHub 那份一致，无新增。

## 三、恢复出来的代码 vs 3.9.48 的真实差距

- **本地化：完全对齐。** 源码 650 条 vs IPA 650 条，重合 634（16 条差异是换行/格式，
  因为源码那份本来就是从这包提的）。⇒ **UI 文案不缺。**
- **类型：还缺 24 个。** IPA 符号清单提到 62 个，源码已声明 77 个（含重构后改名），重合 38：

```
AppIconOption        ArtistPhotoRef       ArtistPhotoSection   ArtistProfile
ArtistSortOrder      BackupPayload        CameraPreview        CommissionShareCard
PhotoFullPage        PhotoRef             PhotoThumbView       PolicyBottomKey
PolicySection        PreviewView          PrivacyConsentView   PrivacyPolicyBody
QRCodeGenerator      QrScanModel          QrTransfer           QuoteExtraFormView
QuoteExtrasEditorView ShareCard           ShareTarget          CommissionBook(模块名,噪声)
```

按功能归堆，就是 **3.9.40 → 3.9.48 加的东西**：
- 画师详情页（`ArtistPhotoSection` / `ArtistPhotoRef` / `ArtistProfile` / `ArtistSortOrder`）
- 二维码传输（`QrTransfer` / `QrScanModel` / `QRCodeGenerator`）
- 分享卡（`ShareCard` / `CommissionShareCard` / `ShareTarget`）
- 隐私同意页（`PrivacyConsentView` / `PrivacyPolicyBody` / `PolicySection` / `PolicyBottomKey`）
- 报价附加项（`QuoteExtraFormView` / `QuoteExtrasEditorView`）
- 相册浏览（`PhotoFullPage` / `PhotoThumbView` / `CameraPreview` / `PreviewView` / `PhotoRef`）
- 备份载荷（`BackupPayload`）、外观图标（`AppIconOption`）

## 四、编译验证的拦路石

- Xcode 装在 `/Applications/Xcode-beta.app`，但 `xcode-select -p` 指向
  `/Library/Developer/CommandLineTools`（重装系统后没重设）。
- 用 `DEVELOPER_DIR=…` 可绕过一部分，但 `swift-plugin-server`（`@State` 等 SwiftUI 宏）
  仍然报 `produced malformed response` ⇒ **根因还是 active developer dir 不对**。
- 修它需要 `sudo xcode-select -s /Applications/Xcode-beta.app/Contents/Developer`，
  Hermes 的 shell 被限制不能 sudo（`/usr/bin/sudo: Operation not permitted`）。
- ⇒ **待筱樾手动跑这一行**，之后即可编译验证。

## 五、产物

`docs/ipa-extract/` 下：`zh-Hans.json` / `zh-TW.json` / `en-US.json`（650 条文案）、
`refl_fields.txt`（408 个属性名）、`binary_zh.txt`（458 条二进制中文）、
`GAP_本地化缺口.txt`、`GAP_二进制缺口.txt`。
