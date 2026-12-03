# Orbit

macOS 菜单栏小工具：在 Finder 里拖文件时按一下 **Shift**，光标旁边弹出一圈气泡，往某个格式的方向松手，就在原文件旁边生成转换后的文件。全部在本机处理，不联网。个人自用，未签名、未公证。

## 能做什么

| 拖进来的文件 | 可以转成 |
|---|---|
| HEIC / JPG / PNG / WebP / TIFF | JPG、PNG、HEIC、WebP（自己的格式不显示）、PDF |
| docx / doc / rtf | PDF（用 Microsoft Word 导出；Word 不可用时改用系统方式，会发通知提醒排版可能有出入） |
| 多个文件拖到 PDF | 打开"合并为 PDF"窗口：排序、旋转、删页，合成一个或每个文件各一个 |

- 输出放在原文件旁边，同名就加 " 2"、" 3"，**从不覆盖**。
- 拖动**开始之后**才按下的 Shift 才算：按住 Shift 多选再拖走文件，不会弹菜单。
- 在气泡圈中间松手、或拖出圈外松手 = 取消。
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

- 只支持从 Finder 拖出来的文件；从"照片"app、邮件附件直接拖还不支持。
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
