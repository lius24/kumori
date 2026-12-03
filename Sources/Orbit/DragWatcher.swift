import AppKit
import OrbitCore

/// Watches global mouse and modifier events (no special permission needed — see docs/spike-notes.md)
/// and reports when a Finder file drag should open the ring.
@MainActor
final class DragWatcher {
  var isPaused: () -> Bool = { false }
  var onTrigger: (_ cursor: NSPoint, _ urls: [URL]) -> Void = { _, _ in }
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
    let urls = shift ? fileURLs() : []
    if trigger.dragged(changeCount: pasteboard.changeCount, hasFileURLs: !urls.isEmpty, shift: shift) {
      onTrigger(NSEvent.mouseLocation, urls)
    }
  }

  private func fileURLs() -> [URL] {
    pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
  }
}
