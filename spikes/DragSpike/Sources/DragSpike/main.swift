// THROWAWAY SPIKE — answers plan Task 1 questions (a)–(f). Not product code.
import AppKit

let logURL = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("spike.log")
try? "".write(to: logURL, atomically: true, encoding: .utf8)
func log(_ s: String) {
  let line = "\(String(format: "%.3f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))) \(s)\n"
  NSLog("%@", s)
  if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
}

@MainActor final class DropView: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    registerForDraggedTypes([.fileURL])
    wantsLayer = true
    layer?.backgroundColor = NSColor.gray.withAlphaComponent(0.45).cgColor
    layer?.cornerRadius = frame.width / 2
  }
  required init?(coder: NSCoder) { fatalError() }
  override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { log("PANEL draggingEntered mask=\(s.draggingSourceOperationMask.rawValue)"); return .copy }
  override func draggingUpdated(_ s: NSDraggingInfo) -> NSDragOperation { .copy }
  override func draggingExited(_ s: NSDraggingInfo?) { log("PANEL draggingExited") }
  override func prepareForDragOperation(_ s: NSDraggingInfo) -> Bool { log("PANEL prepareForDragOperation"); return true }
  override func concludeDragOperation(_ s: NSDraggingInfo?) { log("PANEL concludeDragOperation") }
  override func draggingEnded(_ s: NSDraggingInfo) { log("PANEL draggingEnded") }
  override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
    let urls = s.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    log("PANEL performDragOperation urls=\(urls.map(\.path))")
    return true
  }
}

@MainActor final class Spike: NSObject, NSApplicationDelegate {
  var panel: NSPanel?
  var downCount = 0, shiftAtDown = false, armed = false, shown = false, dragEvents = 0
  var lastPollShift = false, lastPollDown = false
  var monitors: [Any] = []

  func applicationDidFinishLaunching(_ n: Notification) {
    log("START DragSpike pid=\(getpid()) AXTrusted=\(AXIsProcessTrusted())")
    let pb = NSPasteboard(name: .drag)
    func files() -> Int { (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.count ?? 0 }

    monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [self] _ in
      downCount = pb.changeCount; shiftAtDown = NSEvent.modifierFlags.contains(.shift)
      armed = !shiftAtDown; shown = false; dragEvents = 0
      log("mouseDown changeCount=\(downCount) shift=\(shiftAtDown)")
    }!)
    monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [self] _ in
      dragEvents += 1
      let shift = NSEvent.modifierFlags.contains(.shift)
      if dragEvents % 15 == 1 { log("dragged #\(dragEvents) shift=\(shift) changeCount=\(pb.changeCount) files=\(files())") }
      evaluate(source: "drag", shift: shift)
    }!)
    monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [self] _ in
      log("mouseUp after \(dragEvents) drag events — hiding in 1.5s")
      DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in hide() }
    }!)
    monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [self] e in
      log("flagsChanged shift=\(e.modifierFlags.contains(.shift))")
      evaluate(source: "flags", shift: e.modifierFlags.contains(.shift))
    }!)
    monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { e in
      log("keyDown keyCode=\(e.keyCode)")
    }!)
    // Permission-free fallback signal: poll mouse button + modifier state.
    Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [self] _ in
      MainActor.assumeIsolated {
        let down = NSEvent.pressedMouseButtons & 1 == 1, shift = NSEvent.modifierFlags.contains(.shift)
        if down != lastPollDown || shift != lastPollShift { log("POLL down=\(down) shift=\(shift) changeCount=\(pb.changeCount) files=\(files())") }
        lastPollDown = down; lastPollShift = shift
        if down { evaluate(source: "poll", shift: shift) }
      }
    }
  }

  func evaluate(source: String, shift: Bool) {
    let pb = NSPasteboard(name: .drag)
    if !shift { armed = true; return }
    guard armed, !shown, pb.changeCount > downCount else { return }
    let n = (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.count ?? 0
    guard n > 0 else { return }
    shown = true
    log("TRIGGER via \(source) files=\(n)")
    show(at: NSEvent.mouseLocation)
  }

  func show(at p: NSPoint) {
    let side: CGFloat = 284
    let panel = NSPanel(contentRect: NSRect(x: p.x - side / 2, y: p.y - side / 2, width: side, height: side),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
    panel.level = .popUpMenu
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.contentView = DropView(frame: NSRect(x: 0, y: 0, width: side, height: side))
    panel.orderFrontRegardless()
    self.panel = panel
  }
  func hide() { panel?.orderOut(nil); panel = nil }
}

MainActor.assumeIsolated {
  let app = NSApplication.shared
  app.setActivationPolicy(.accessory)
  let delegate = Spike()
  app.delegate = delegate
  app.run()
}
