# 3.9.48 IPA 逆向分析报告

分析对象：`~/Desktop/约稿账本_iOS_3.9.48.ipa`
分析时间：2026-11-28
结论：**无法恢复原始 Swift 源码，但成功提取了全部内部数据结构和字段名，足以支撑重建。**

## 二进制状态

- 架构：arm64
- 加密：`cryptid 0`（未加密，企业签/自签包，可直接分析）
- 符号表：已 strip（`nm` 只剩 1 个符号 `__mh_execute_header`）
- Mach-O 段：保留 `__swift5_fieldmd`、`__swift5_reflstr`、`__swift5_typeref`、`__swift5_types` 等 Swift 反射元数据

## 提取成果

### 1. Swift 反射字符串（`__swift5_reflstr` 段，449 个字段/属性名）

这是本次逆向最有价值的部分——Swift 为了支持 `Mirror` 反射，把**所有结构体/类的字段名、所有 @State 属性名、所有枚举 case 名**都编进了二进制。

**Commission 完整字段**（19 个）：
```
id, artist, title, total, deposit, status, date, archived, deadline,
slot, note, mode, photos, wmOn, wmText, wmColorArgb, wmPercent, usage, photoBlobs
```
其中 `photoBlobs` 是导出备份时内嵌的图片二进制（重建时已用 `PhotoStore` + base64 方案覆盖）。

**BackupPayload 完整字段**（10 个）：
```
commissions, artistNotes, artistAvatars, phrases, artistPhotos,
artistCategories, artistCategoryDefs, clientCategories, clientCategoryDefs, isSealed
```
`isSealed` = 备份加密标记。已据此修正重建的 `Backup.swift`。

**枚举 case 名**：
- 进度：`quoting` / `depositPaid` / `drawing` / `delivered`
- 时段：`none` / `morning` / `noon` / `afternoon` / `evening`
- 模式：`buyer` / `artist`
- 使用权：`none` / `personal` / `noncommercial` / `commercial` / `derivative`

⚠️ 注意：iCloud 里幸存的 Swift 源码用的是 `.deposit`（旧 case 名），说明源码是稍早版本。重建时**以现有源码为准**（case 名不影响存盘格式，rawValue 才是存盘值）。

### 2. 原工程文件清单（从 `View.task` 的源码路径字符串）

```
App.swift         ArtistViews.swift   CrashLog.swift   PhotoViews.swift
QrShowView.swift  Settings.swift      ShareCard.swift  Views.swift
Watermark.swift
```
加上反射数据里出现但源码路径没打印的：`Backup.swift`、`Models.swift`、`Storage.swift`、`Reminders.swift`、`Haptics.swift`、`PhraseBook.swift`、`Passcode.swift`、`QrTransfer.swift`。

### 3. Objective-C 类名（暴露了隐藏类型）

```
_TtC14CommissionBook10AvatarBook        （头像册）
_TtC14CommissionBook11QrScanModel
_TtCO14CommissionBook10QrTransfer7Session
_TtCV14CommissionBook13CameraPreview11PreviewView
```

### 4. 本地化文案

从 IPA 提取三语 `Localizable.strings`（二进制 plist），转成可读文本各 **650 条**，含隐私政策全文。已放入工程各 `.lproj/` 目录。

## 无法恢复的部分

- **函数实现**：`__text` 段是纯机器码，没有符号表，反汇编只能得到汇编/伪代码，还原不出 Swift 语句。
- **注释和变量名**：局部变量名在 Release 优化后不存在；注释从不进二进制。
- **SwiftUI 声明式代码**：编译后只剩一堆 closure 和 view 构建调用，无法还原成 `VStack { ... }` 结构。
- **类型签名**：`__swift5_typeref` 里的 mangled 类型字符串被裁得只剩协议名（`View`、`App`、`Codable` 等）。

## 对重建的实际贡献

1. 确认了 `Commission`、`BackupPayload` 的**全部字段名**，一字不差——这保证了重建后的 App 能读写原有备份文件。
2. 确认了所有枚举 case 和 rawValue，保证双端备份互认。
3. 提取了 650×3 条本地化文案，UI 不用重写文案。
4. 提取了原工程文件清单，重建结构对齐原工程。

**结论**：源码级恢复不可能，但数据级恢复完整。重建工程已经用上以上成果。
