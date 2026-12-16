# Kumori

[English](README.md) · 简体中文

（2026-12-07 以前叫 Orbit。名字取自日文「曇り」，阴天。）

macOS 菜单栏小工具：在 Finder 里拖文件（或从浏览器拖图片）时按一下 **Shift**（按一下就松开，不用一直按住），光标旁边弹出一圈气泡，往某个气泡的方向松手：转格式、识别文字、复制图片、压缩、复制路径、AirDrop 或移到废纸篓。全部在本机处理，不联网。以 [MIT 许可证](LICENSE) 开源。可以[直接下载](#安装)，也可以从源码编译。

![拖 Beach.heic，按一下 Shift，依次松手到压缩、JPG、PDF](docs/media/convert.gif)

*开始拖动，按一下 Shift，往气泡方向松手。*

## 能做什么

| 拖进来的文件 | 可以转成 |
|---|---|
| HEIC / JPG / PNG / WebP / TIFF | JPG、PNG、HEIC、WebP（自己的格式不显示）、PDF |
| docx / doc / rtf | PDF（用 Microsoft Word 导出；Word 不可用时改用系统方式，会发通知提醒排版可能有出入） |
| 多个文件拖到 PDF | 打开"合并为 PDF"窗口：排序、旋转、删页，合成一个或每个文件各一个 |

| 动作气泡 | 对什么有效 | 做什么 |
|---|---|---|
| 识别文字 | 图片、PDF | 识别中英文，复制到剪贴板（PDF 有文字层就直接取）。读不出的文件跳过并在通知里说明；等待期间你复制了别的，不会被覆盖，通知里点"复制"再放进去 |
| 复制为图片 | 图片 | 把图片本身放进剪贴板，能直接粘贴进聊天（读不出的跳过；同样不覆盖你期间复制的内容） |
| 压缩为 zip | 任何文件、文件夹 | 在旁边生成 zip（和 Finder 的"压缩"一样：一个项目叫 `名字.zip`，多个叫 `归档.zip`） |
| 复制路径 | 任何文件、文件夹 | 把完整路径放进剪贴板，多个一行一个 |
| AirDrop | 任何文件、文件夹 | 弹出系统 AirDrop 窗口（固定在正下方）；发完或取消后回到原来的 app |
| 废纸篓 | 任何文件、文件夹 | 移到废纸篓，通知里有 **放回** 按钮（紧挨 AirDrop 的逆时针一侧；要瞄准并拖到它跟前才会选中，选中变红；通知被关掉时不显示） |

- 输出放在原文件旁边，同名就加 " 2"、" 3"，**从不覆盖**。
- 拖动**开始之后**才按下的 Shift 才算：按住 Shift 多选再拖走文件，不会弹菜单。
- 气泡像 Dock 一样：拖向哪个方向，哪个就放大；在触控板上换选中气泡时会轻轻"咔"一下。震动强度跟着 系统设置 → 触控板 → 点按 的力度走：设成"轻"时几乎感觉不到，手指移动时尤其如此；设成"中"或"重"就很清楚。
- 在气泡圈中间松手、或拖出圈外松手 = 取消。
- 结果不在原文件旁边时（剪贴板、"下载"、废纸篓）会发通知告诉你去哪了。
- **从 Safari / Chrome 拖图片**也会弹环：可以转格式、转 PDF、识别文字、复制为图片、AirDrop，结果存到"下载"。截图后右下角的小缩略图也一样。
- 环上最多 8 个气泡。菜单栏图标 → **气泡** 里可以取消勾选不用的；拖图片时放不下，会按 HEIC 转换 → WebP 转换 → 复制路径 → zip 的顺序先藏，菜单最下面有提示。
- 菜单栏图标还可以暂停 Kumori、设置登录时启动。
- 界面有中文和英文：菜单栏图标 → **语言** 里选"跟随系统""简体中文"或"English"，Kumori 会自己重启一下生效（有转换或合并窗口没完成时，等它们完成）。跟随系统时，按系统语言列表里排在前面的中文或英文显示，都没有就用英文。

![把 PDF 拖到识别文字，再粘贴到备忘录](docs/media/copy-text.gif)

*识别文字：PDF 里的文字直接进剪贴板。*

![两个 PDF 拖到 PDF 气泡，调整页序后导出](docs/media/combine.gif)

*多个文件拖到 PDF：调好页序再导出。*

## 需要

- macOS 15（Sequoia）以上。在 macOS 15.0.1 和 macOS 27 上测过，都是 Apple 芯片；下载的是通用版本（也包含 Intel），但 Intel Mac 没测过。
- WebP 输出需要 `cwebp`：`brew install webp`。没有就不显示 WebP 气泡。
- docx 转 PDF 推荐装 Microsoft Word；第一次会弹"允许 Kumori 控制 Microsoft Word"。
- **不需要**辅助功能、输入监控等权限。

## 安装

1. 在 [Releases](https://github.com/lius24/kumori/releases/latest) 下载 `Kumori-<版本号>.dmg`，打开后把 Kumori 拖进"应用程序"。
2. 打开 Kumori。它没有用 Apple 开发者证书签名，也没有公证，所以第一次 macOS 会提示**"未打开 Kumori"**，点**完成**。
3. 打开 **系统设置 → 隐私与安全性**，往下滑到**安全性**，在"已阻止 Kumori"旁边点**仍要打开**，输入电脑密码。
4. 再打开一次 Kumori，点**仍要打开**。菜单栏出现图标就好了，只需要做这一次。

也可以跳过第 2–4 步，在终端运行：`xattr -dr com.apple.quarantine /Applications/Kumori.app`

每个版本都附有 `SHA256SUMS.txt` 校验值：`shasum -a 256 Kumori-<版本号>.dmg`。

## 从源码编译

需要 Xcode 27（或对应的命令行工具）。

```sh
scripts/make-signing-cert.sh   # 只需一次：在登录钥匙串建 "Orbit Local Signing" 自签名证书，
                               # 让系统授权在重新编译后仍然有效；证书名沿用改名前的 Orbit
scripts/build-app.sh           # 生成 dist/Kumori.app
scripts/install.sh             # 装到 ~/Applications/Kumori.app 并启动
swift test                     # 跑单元测试
scripts/package-release.sh     # 通用版本 + dist/release/Kumori-<版本号>.dmg、.zip 和 SHA256SUMS.txt
```

## 已知限制

- 从"照片"app 拖出来的照片、截图缩略图、网页图片可以转换（结果存到"下载"），但不会显示废纸篓、zip、复制路径——它们没有真正的原位置，Kumori 也从不动照片图库。
- 网页图片一次只拖一张。
- Finder 的 Cmd+Z 撤销不了 Kumori 的操作；移到废纸篓的用通知里的"放回"。
- 没有 Esc 取消（需要辅助功能权限，为了零权限没做）。
- 视频、音频、PDF 压缩不在第一版范围内。

## 目录

```
Sources/KumoriCore   纯逻辑和转换器（格式判定、方向判定、命名、ImageIO、PDF、Word、合并模型）——有单元测试
Sources/Kumori       菜单栏 app（拖拽监听、气泡面板、合并窗口）
Tests/KumoriCoreTests
Packaging/           Info.plist、图标、语言
scripts/            打包、签名、安装、画图标
docs/               设计文档（docs/design）、实验结论、演示 GIF
```

## 许可证

[MIT](LICENSE) © 2026 lius24
