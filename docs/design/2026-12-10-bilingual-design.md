# Kumori 中英双语 — 设计（小改动）

日期 2026-12-10 · 状态：已实现

## 为什么

要让英文用户也能用（演示 GIF、README 都要有英文）。原来界面全是中文：119 处文字、17 个文件，另有 Info.plist 里的 Word 权限说明。

## 定下的

- 做中英双语，跟着 Mac 的语言走。
- 主要英文名：

| 中文 | 英文 |
|---|---|
| JPG · 最通用 / PNG · 无损 / HEIC · 省空间 / WebP · 体积小 / PDF · 文档 | JPG · Most compatible / PNG · Lossless / HEIC · Smaller / WebP · Smallest / PDF · Document |
| 识别文字 / 复制为图片 / 压缩为 zip / 复制路径 / 废纸篓 | Copy Text / Copy as Image / Compress to Zip / Copy Path / Move to Trash |
| 暂停 Kumori / 气泡 / 登录时启动 | Pause Kumori / Bubbles / Open at Login |
| 合并为 PDF / 合成一个 PDF / 每个文件各一个 PDF | Combine into PDF / One PDF / One PDF per File |

- 生成的文件名也翻：`归档.zip` → `Archive.zip`（和英文 Finder 一致）；`IMG_2041 等 4 个文件.pdf` → `IMG_2041 and 3 more.pdf`。
- README：`README.md` 改英文（GitHub 首页默认），中文移到 `README.zh-CN.md`，开头互相链接。
- 不翻：设计文档、代码注释。

## 做法

**翻译直接写在代码里**：每处文字写成一对 `L("识别文字", "Copy Text")`。漏翻会编译不过，不用改打包方式。

没选的两种：
- `.strings` 文件放进 SwiftPM 资源：资源包在 app 里的位置会破坏签名，或得改打包脚本去搬。
- String Catalog（`.xcstrings`）：要 Xcode 编译。

代价：以后加第三种语言要改成标准做法。现在用不上。

## 语言怎么定

- app 声明支持 `en` 和 `zh-Hans`（`Packaging/en.lproj`、`Packaging/zh-Hans.lproj`，里面放 `InfoPlist.strings` 翻译 Word 权限说明），开发语言改成 `en`。
- 按语言列表从前往后找（`Locale.preferredLanguages`），第一个中文（简体、繁体、任何地区）或英文的说了算；都没有 → 英文。
  - 实现时改的：原来打算用系统替 app 挑好的语言（`Bundle.main.preferredLocalizations`），实测繁体中文 Mac 会被挑成英文（app 只声明了简体）。
- **菜单里自己选**：菜单栏 → 语言 / Language → 跟随系统 / 简体中文 / English。两种语言的名字永远用它自己的语言写。选了就存成 app 自己的 `AppleLanguages`（和"系统设置 → 语言与地区 → 应用程序"写的是同一个），然后 Kumori 自己重启生效；有转换在跑就等跑完再重启。

## 测试

- 原来 28 处中文核对，固定在中文下跑；关键文字加英文核对。
- 加"挑语言"的测试：`zh-Hans`、`zh-Hant`、`zh-HK` → 中文；`en`、`fr`、空 → 英文。

## 实现时再定的

- 次要文字（通知正文、出错原因）的英文措辞，照着中文意思写，语气简短。
- 英文复数（1 page / 2 pages）。
