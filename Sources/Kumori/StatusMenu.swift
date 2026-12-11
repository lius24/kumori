import AppKit
import KumoriCore
import ServiceManagement

/// The menu bar icon and its menu: 暂停/恢复, 气泡 (which bubbles show), 语言, 登录时启动, 关于, 退出.
@MainActor
final class StatusMenu: NSObject {
  private var item: NSStatusItem?
  private let pauseItem = NSMenuItem(title: L("暂停 Kumori", "Pause Kumori"), action: #selector(togglePause), keyEquivalent: "")
  private let loginItem = NSMenuItem(title: L("登录时启动", "Open at Login"), action: #selector(toggleLogin), keyEquivalent: "")
  private let bubblesMenu = NSMenu()
  private let languageMenu = NSMenu()
  private var busyCount = 0
  /// A new language was picked while something was in progress: relaunch once nothing is.
  private var relaunchWhenIdle = false
  /// Work a relaunch would lose that `busyCount` doesn't cover (an open 合并为 PDF window, a web image the
  /// browser hasn't handed over yet). Set by AppController.
  var otherWorkInProgress: () -> Bool = { false }
  /// Last chance before a language relaunch quits (AppController withdraws a held 复制 result).
  var willRelaunch: () -> Void = {}
  /// Bubbles the user unticked under 气泡; saved in UserDefaults.
  private(set) var disabledBubbles = BubbleSettings.load(.standard)
  /// Whether WebP conversion is possible (cwebp installed) — the overflow hint counts it.
  var webpAvailable: () -> Bool = { true }

  private(set) var isPaused = false {
    didSet { pauseItem.title = isPaused ? L("恢复 Kumori", "Resume Kumori") : L("暂停 Kumori", "Pause Kumori"); refreshIcon() }
  }

  func install() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    self.item = item
    let menu = NSMenu()
    pauseItem.target = self
    isPaused = RelaunchState.takePaused(from: .standard)
    menu.addItem(pauseItem)
    let bubbles = NSMenuItem(title: L("气泡", "Bubbles"), action: nil, keyEquivalent: "")
    bubbles.submenu = bubblesMenu
    bubblesMenu.delegate = self
    menu.addItem(bubbles)
    // Only in the installed app: an unbundled `swift run` has no defaults domain of its own to store the choice in
    // and nothing to reopen.
    if Bundle.main.bundleIdentifier != nil {
      let language = NSMenuItem(title: L("语言", "Language"), action: nil, keyEquivalent: "")
      language.submenu = languageMenu
      languageMenu.delegate = self
      menu.addItem(language)
    }
    loginItem.target = self
    menu.addItem(loginItem)
    menu.addItem(.separator())
    let about = NSMenuItem(title: L("关于 Kumori", "About Kumori"), action: #selector(showAbout), keyEquivalent: "")
    about.target = self
    menu.addItem(about)
    menu.addItem(NSMenuItem(title: L("退出 Kumori", "Quit Kumori"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    menu.delegate = self
    item.menu = menu
    refreshIcon()
  }

  /// Nested calls are counted, so overlapping conversions keep the busy icon until the last one ends.
  func setBusy(_ busy: Bool) {
    busyCount = max(0, busyCount + (busy ? 1 : -1))
    refreshIcon()
    relaunchIfIdle()
  }

  private func refreshIcon() {
    let image = isPaused && busyCount == 0
      ? NSImage(systemSymbolName: "pause.circle", accessibilityDescription: L("Kumori 已暂停", "Kumori is paused"))
      : MenuBarGlyph.image(busy: busyCount > 0)
    image?.isTemplate = true
    item?.button?.image = image
    item?.button?.toolTip = busyCount > 0 ? L("Kumori：正在转换…", "Kumori: converting…") : "Kumori"
  }

  @objc private func togglePause() { isPaused.toggle() }

  @objc private func toggleBubble(_ sender: NSMenuItem) {
    guard let raw = sender.representedObject as? String, let kind = BubbleKind(rawValue: raw) else { return }
    if disabledBubbles.contains(kind) { disabledBubbles.remove(kind) } else { disabledBubbles.insert(kind) }
    BubbleSettings.save(disabledBubbles, to: .standard)
  }

  /// One tick per bubble; below them, which bubbles get hidden first when an image drag has too many.
  private func rebuildBubblesMenu() {
    bubblesMenu.removeAllItems()
    for kind in BubbleKind.allCases {
      let item = NSMenuItem(title: kind.menuTitle, action: #selector(toggleBubble), keyEquivalent: "")
      item.target = self
      item.representedObject = kind.rawValue
      item.state = disabledBubbles.contains(kind) ? .off : .on
      bubblesMenu.addItem(item)
    }
    if let hint = overflowHint(disabled: disabledBubbles, webpAvailable: webpAvailable()) {
      bubblesMenu.addItem(.separator())
      let item = NSMenuItem(title: hint, action: nil, keyEquivalent: "")
      item.isEnabled = false
      bubblesMenu.addItem(item)
    }
  }

  private var languageDomain: String { Bundle.main.bundleIdentifier ?? "" }

  private func rebuildLanguageMenu() {
    languageMenu.removeAllItems()
    let current = LanguageChoice.load(.standard, domain: languageDomain)
    for (i, choice) in LanguageChoice.allCases.enumerated() {
      let item = NSMenuItem(title: choice.title, action: #selector(chooseLanguage), keyEquivalent: "")
      item.target = self
      item.tag = i
      item.state = choice == current ? .on : .off
      languageMenu.addItem(item)
      if choice == .system { languageMenu.addItem(.separator()) }
    }
    if relaunchWhenIdle {
      languageMenu.addItem(.separator())
      let note = NSMenuItem(title: L("手头的事完成后重启生效", "Kumori relaunches when the current work finishes"),
                            action: nil, keyEquivalent: "")
      note.isEnabled = false
      languageMenu.addItem(note)
    }
  }

  /// The texts are read once at launch, so a new language needs a relaunch (about a second) — only when the
  /// language shown would actually change. The choice is always saved, so 跟随系统 also clears a language set
  /// for Kumori in System Settings.
  @objc private func chooseLanguage(_ sender: NSMenuItem) {
    let choice = LanguageChoice.allCases[sender.tag]
    choice.save(to: .standard)
    let system = UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?[LanguageChoice.key]
    relaunchWhenIdle = choice.resolved(systemLanguages: system as? [String] ?? []) != Language.current
    relaunchIfIdle()
  }

  /// Opens a fresh copy once this one has exited, so the two never watch drags at the same time. Waits while a
  /// conversion, a 合并为 PDF window or a web image is still in progress; called again when each of them ends.
  func relaunchIfIdle() {
    guard relaunchWhenIdle, busyCount == 0, !otherWorkInProgress() else { return }
    let reopen = Process()
    reopen.executableURL = URL(filePath: "/bin/sh")
    reopen.arguments = ["-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; /usr/bin/open \"$0\"",
                        Bundle.main.bundlePath, String(ProcessInfo.processInfo.processIdentifier)]
    do {
      try reopen.run()
    } catch {
      KumoriLog.write("language relaunch failed: \(error)")
      relaunchWhenIdle = false
      let alert = NSAlert()
      alert.messageText = L("退出并重新打开 Kumori 后，新语言才会生效", "Quit and reopen Kumori to use the new language")
      NSApp.activate()
      alert.runModal()
      return
    }
    willRelaunch()
    RelaunchState.save(paused: isPaused, to: .standard)
    NSApp.terminate(nil)
  }

  @objc private func toggleLogin() {
    let service = SMAppService.mainApp
    do {
      if service.status == .enabled { try service.unregister() } else { try service.register() }
    } catch {
      let alert = NSAlert()
      alert.messageText = L("无法更改登录时启动", "Couldn't change Open at Login")
      alert.informativeText = error.localizedDescription
      NSApp.activate()
      alert.runModal()
    }
  }

  @objc private func showAbout() {
    NSApp.activate()
    NSApp.orderFrontStandardAboutPanel(options: [
      .credits: NSAttributedString(string: L("拖文件时按 Shift，往气泡方向松手就能转格式。全部在本机处理。", "Press Shift while dragging a file, then let go toward a bubble to convert it. Everything is processed on this Mac.")),
    ])
  }
}

extension StatusMenu: NSMenuDelegate {
  func menuNeedsUpdate(_ menu: NSMenu) {
    if menu === bubblesMenu { rebuildBubblesMenu(); return }
    if menu === languageMenu { rebuildLanguageMenu(); return }
    loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
  }
}
