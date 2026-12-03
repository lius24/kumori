import AppKit
import ServiceManagement

/// The menu bar icon and its menu: 暂停/恢复, 登录时启动, 关于, 退出.
@MainActor
final class StatusMenu: NSObject {
  private var item: NSStatusItem?
  private let pauseItem = NSMenuItem(title: "暂停 Orbit", action: #selector(togglePause), keyEquivalent: "")
  private let loginItem = NSMenuItem(title: "登录时启动", action: #selector(toggleLogin), keyEquivalent: "")
  private var busyCount = 0

  private(set) var isPaused = false {
    didSet { pauseItem.title = isPaused ? "恢复 Orbit" : "暂停 Orbit"; refreshIcon() }
  }

  func install() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    self.item = item
    let menu = NSMenu()
    for i in [pauseItem, loginItem] { i.target = self; menu.addItem(i) }
    menu.addItem(.separator())
    let about = NSMenuItem(title: "关于 Orbit", action: #selector(showAbout), keyEquivalent: "")
    about.target = self
    menu.addItem(about)
    menu.addItem(NSMenuItem(title: "退出 Orbit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    menu.delegate = self
    item.menu = menu
    refreshIcon()
  }

  /// Nested calls are counted, so overlapping conversions keep the busy icon until the last one ends.
  func setBusy(_ busy: Bool) {
    busyCount = max(0, busyCount + (busy ? 1 : -1))
    refreshIcon()
  }

  private func refreshIcon() {
    let name = busyCount > 0 ? "circle.dotted.circle" : (isPaused ? "pause.circle" : "smallcircle.filled.circle")
    let image = NSImage(systemSymbolName: name, accessibilityDescription: "Orbit")
    image?.isTemplate = true
    item?.button?.image = image
    item?.button?.toolTip = busyCount > 0 ? "Orbit：正在转换…" : "Orbit"
  }

  @objc private func togglePause() { isPaused.toggle() }

  @objc private func toggleLogin() {
    let service = SMAppService.mainApp
    do {
      if service.status == .enabled { try service.unregister() } else { try service.register() }
    } catch {
      let alert = NSAlert()
      alert.messageText = "无法更改登录时启动"
      alert.informativeText = error.localizedDescription
      NSApp.activate()
      alert.runModal()
    }
  }

  @objc private func showAbout() {
    NSApp.activate()
    NSApp.orderFrontStandardAboutPanel(options: [
      .credits: NSAttributedString(string: "拖文件时按 Shift，往气泡方向松手就能转格式。全部在本机处理。"),
    ])
  }
}

extension StatusMenu: NSMenuDelegate {
  func menuNeedsUpdate(_ menu: NSMenu) {
    loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
  }
}
