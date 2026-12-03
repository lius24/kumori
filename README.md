# Orbit

macOS 菜单栏小工具：在 Finder 里拖文件时按一下 **Shift**，光标旁边弹出一圈气泡，往某个气泡的方向松手：转格式、识别文字、复制图片、AirDrop 或移到废纸篓。全部在本机处理，不联网。个人自用，未签名、未公证。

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
| AirDrop | 任何文件、文件夹 | 弹出系统 AirDrop 窗口（固定在正下方）；发完或取消后回到原来的 app |
| 废纸篓 | 任何文件、文件夹 | 移到废纸篓，通知里有 **放回** 按钮（紧挨 AirDrop 的逆时针一侧；要瞄准并拖到它跟前才会选中，选中变红；通知被关掉时不显示） |

- 输出放在原文件旁边，同名就加 " 2"、" 3"，**从不覆盖**。
- 拖动**开始之后**才按下的 Shift 才算：按住 Shift 多选再拖走文件，不会弹菜单。
- 气泡像 Dock 一样：拖向哪个方向，哪个就放大；在触控板上换选中气泡时会轻轻"咔"一下。
- 在气泡圈中间松手、或拖出圈外松手 = 取消。
- 结果不在原文件旁边时（剪贴板、"下载"、废纸篓）会发通知告诉你去哪了。
- 菜单栏图标可以暂停 Orbit、设置登录时启动。

## 需要

- macOS 26 以上，Apple Silicon，Xcode 27（或对应的命令行工具）。
- WebP 输出需要 `cwebp`：`brew install webp`。没有就不显示 WebP 气泡。
- docx 转 PDF 推荐装 Microsoft Word；第一次会弹"允许 Orbit 控制 Microsoft Word"。
- **不需要**辅助功能、输入监控等权限。

## 编译和安装

```sh
scripts/make-signing-cert.sh   # 只需一次：在登录钥匙串建 "Orbit Local Signing" 自签名证书，
                               # 让系统授权在重新编译后仍然有效
scripts/build-app.sh           # 生成 dist/Orbit.app
scripts/install.sh             # 装到 ~/Applications/Orbit.app 并启动
swift test                     # 跑单元测试
```

## 已知限制

- 从"照片"app 拖出来的照片可以转换（结果存到"下载"），但不会显示废纸篓气泡——Orbit 从不动照片图库。
- Finder 的 Cmd+Z 撤销不了 Orbit 的操作；移到废纸篓的用通知里的"放回"。
- 没有 Esc 取消（需要辅助功能权限，为了零权限没做）。
- 视频、音频、PDF 压缩不在第一版范围内。

## 目录

```
Sources/OrbitCore   纯逻辑和转换器（格式判定、方向判定、命名、ImageIO、PDF、Word、合并模型）——有单元测试
Sources/Orbit       菜单栏 app（拖拽监听、气泡面板、合并窗口）
Tests/OrbitCoreTests
Packaging/          Info.plist、图标
scripts/            打包、签名、安装、画图标
docs/               设计文档、实现计划、实验结论
spikes/DragSpike    第一步的一次性实验代码
```
