# Task 1 实验结论（2026-12-03，macOS 27.2，用户手动操作 + spike.log）

| # | 问题 | 结论 | 证据 |
|---|---|---|---|
| a | 不开权限能收到 Finder 拖拽中的 `leftMouseDragged` 吗 | **能**。`AXIsProcessTrusted()==false` 时全局 mouseDown/Dragged/Up 都收到 | spike.log `AXTrusted=false` + `dragged #N` |
| b | 不开权限能读到 Shift 吗 | **能**。`NSEvent.modifierFlags` 和全局 `.flagsChanged` 都可用；光标不动时按 Shift 也能靠 `flagsChanged` 触发 | `TRIGGER via flags` ×3 |
| c | changeCount 什么时候变 | 文件拖拽开始后**稍晚一点**才 +1（第一个 dragged 事件时还是旧值）；剪贴板里一直留着上次拖拽的旧文件 URL（启动时 files=13） | `dragged #1 changeCount=50` → `POLL changeCount=51` |
| d | 面板能接住拖拽吗？原文件会被移动吗 | **能接住**，`performDragOperation` 收到 URL；返回 `.copy`，原文件/文件夹留在原处 | `PANEL performDragOperation urls=[...]`，`ls` 确认原路径仍在 |
| e | 全局 `keyDown`（Esc）要权限吗 | **要**。整个实验期间用户在终端打过字，`keyDown` 事件 0 条 | `grep -c keyDown spike.log` = 0 |
| f | 需要哪些权限 | 主流程**一个都不需要**。只有 Esc 需要（辅助功能/输入监控），所以不做 Esc | — |

**Shift 规则验证**：拖之前按住 Shift 的拖拽、按住 Shift 拖选文字，都没有触发。

## 对后续任务的影响

1. **第一版实验的坑**：全局 `leftMouseUp` 一来就关面板，会抢在系统把文件交给面板之前，导致投放失败、文件弹回。正式代码里面板要在 `draggingEnded`/`concludeDragOperation` 时关；拖到面板外松手的情况，在 mouseUp 后延迟约 1.5 秒兜底关闭。
2. 触发信号同时用全局 `.leftMouseDragged` 和 `.flagsChanged`（后者处理"停住不动按 Shift"）。
3. 不做 Esc 取消（设计文档 §5.2 的条件分支）。
4. 主流程不需要辅助功能权限。自签名证书仍然要做：Word 的"自动化"权限也跟签名绑定。
5. 用户拖的可能是文件夹（实验里拖的就是文件夹），Orbit 会忽略文件夹，不弹菜单。
