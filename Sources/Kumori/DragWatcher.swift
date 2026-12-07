import AppKit
import KumoriCore

/// Watches global mouse and modifier events (no special permission needed — see docs/spike-notes.md)
/// and reports when a drag should open the ring: files (Finder, screenshot thumbnail, Photos) or an image out of a
/// browser, which carries image data and a file promise instead of a file.
@MainActor
final class DragWatcher {
  var isPaused: () -> Bool = { false }
  var onTrigger: (_ cursor: NSPoint, _ content: DragContent) -> Void = { _, _ in }
  var onMouseUp: () -> Void = {}

  private var trigger = DragTrigger()
  private var monitors: [Any] = []
  private let pasteboard = NSPasteboard(name: .drag)

  func start() {
    watch(.leftMouseDown) { [unowned self] in
      trigger.mouseDown(changeCount: pasteboard.changeCount, shift: NSEvent.modifierFlags.contains(.shift))
    }
    watch(.leftMouseDragged) { [unowned self] in evaluate() }
    // Shift pressed while the cursor is still: no drag events arrive, but flagsChanged does.
    watch(.flagsChanged) { [unowned self] in if NSEvent.pressedMouseButtons & 1 == 1 { evaluate() } }
    watch(.leftMouseUp) { [unowned self] in
      trigger.mouseUp()
      onMouseUp()
    }
  }

  private func watch(_ mask: NSEvent.EventTypeMask, _ handler: @escaping @MainActor () -> Void) {
    if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { _ in MainActor.assumeIsolated { handler() } }) {
      monitors.append(m)
    }
  }

  private func evaluate() {
    guard !isPaused() else { return }
    let shift = NSEvent.modifierFlags.contains(.shift)
    // Only read the pasteboard when it could matter: it's comparatively expensive.
    let content = shift ? dragContent() : nil
    if trigger.dragged(changeCount: pasteboard.changeCount, hasFileURLs: content != nil, shift: shift), let content {
      onTrigger(NSEvent.mouseLocation, content)
    }
  }

  private static let promisedType = NSPasteboard.PasteboardType("com.apple.pasteboard.promised-file-content-type")

  private func dragContent() -> DragContent? {
    let urls = fileURLs()
    if !urls.isEmpty { return .files(urls) }
    let format = webImageFormat(promisedType: pasteboard.string(forType: Self.promisedType),
                                availableTypes: pasteboard.types?.map(\.rawValue) ?? [])
    return format.map(DragContent.webImage)
  }

  private func fileURLs() -> [URL] {
    pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
  }
}
