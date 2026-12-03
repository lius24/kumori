# 项目简报：拖拽转格式小工具（工作名 filewheel，名字可改）

写于 2026-12-03，由另一个 Claude Code 会话交接。用户用中文交流。

## 要做什么

一个 macOS 菜单栏小工具：在 Finder 里拖动文件时按住 Shift，光标周围弹出一圈环形菜单，
每一格是一种目标格式/操作；把文件拖到某一格上松手，就在原文件旁边生成转换后的文件。
全部本地处理，不上传。

先做给用户自己用（不签名、不公证、不上架）。

## 背景

- 灵感来自付费 app Tangerine（$29.99）和它的一堆开源仿版（最多星的是 github.com/kelvin715/Kumquat）。
- 做原创的：不用 Tangerine 的名字、图标、界面素材，也不抄仿版的代码。可以读别人的实现学思路。

## 第一步：先跟用户定需求，别直接写代码

先用 brainstorming 流程（superpowers:brainstorming）跟用户确认：
1. 他最常用的转换有哪些（候选：HEIC→JPG、PNG↔JPG、图片压缩/缩放、PDF 合并/压缩、视频→MP4/GIF、音频格式、docx→PDF……），第一版只做最常用的几种。
2. 环形菜单的样子。他有自己的审美：每个产品要专门设计，不要紫色系，不要生成器默认风格，不要照搬别的项目的主题。
3. 名字。

## 已知的技术要点（供参考，以实测为准）

- 识别"正在拖文件 + 按住 Shift"：全局鼠标拖动监听 + 读拖拽剪贴板（NSPasteboard .drag）判断是不是文件 URL。
- 环形菜单：透明的非激活浮动面板（NSPanel），每个扇区接收拖放。
- 转换：图片用 ImageIO/Core Image，PDF 用 PDFKit，音视频用 AVFoundation，文档可用系统 textutil；系统不支持的格式（如 WebP 写出）再考虑 ffmpeg。
- 已知难点：从邮件附件、照片 app 拖出来的不是普通文件路径；后台监听可能需要用户在系统设置里授权。

## 环境

- 16" MacBook Pro M5 Pro，48GB，Apple Silicon，macOS（Darwin 27.2）。
- Xcode 27.2 由用户在 App Store 手动点安装（mas 需要 sudo，没装成），开始时检查 /Applications/Xcode.app 是否已存在。装好前只有 Command Line Tools（/Library/Developer/CommandLineTools）。装好后需要 `sudo xcode-select -s /Applications/Xcode.app` 并同意许可——sudo 要请用户自己运行。
- 用户以前做过类似的打包 macOS app：~/photocull（`dist/photocull.app`），可以参考它的打包方式。

## 规则

- 建 GitHub 仓库前先问用户，默认私有。
- 动这个目录以外的东西、删数据、对外发布之前先问。
