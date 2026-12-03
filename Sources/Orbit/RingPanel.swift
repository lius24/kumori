import AppKit
import OrbitCore

/// Transparent, non-activating panel that shows the bubbles and receives the drop.
@MainActor
final class RingPanel: NSPanel {
  var onDrop: (Target, [DropInput]) -> Void = { _, _ in }
  private let ring: RingView
  private var hideGeneration = 0

  init() {
    let side = RingGeometry.panelSide
    ring = RingView(frame: NSRect(x: 0, y: 0, width: side, height: side))
    super.init(contentRect: ring.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    level = .popUpMenu
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    isReleasedWhenClosed = false
    contentView = ring
    ring.onDrop = { [unowned self] target, inputs in
      onDrop(target, inputs)
    }
    ring.onFinished = { [unowned self] in hide(animated: true) }
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  func show(targets: [Target], around cursor: NSPoint) {
    hideGeneration += 1
    let screen = NSScreen.screens.first { NSMouseInRect(cursor, $0.frame, false) } ?? NSScreen.main
    let center = RingGeometry.ringCenter(cursor: cursor, visibleFrame: screen?.visibleFrame ?? .infinite)
    let side = RingGeometry.panelSide
    setFrame(NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side), display: false)
    ring.configure(targets: targets)
    alphaValue = 1
    orderFrontRegardless()
    ring.animateIn()
  }

  /// Animated: the chosen bubble swells, the rest shrink, everything fades (~0.16 s), then the panel leaves.
  func hide(animated: Bool = false) {
    hideGeneration += 1
    guard isVisible else { return }
    guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      orderOut(nil)
      return
    }
    let generation = hideGeneration
    let duration: CFTimeInterval = 0.16
    ring.animateOut(duration: duration)
    NSAnimationContext.runAnimationGroup({ ctx in
      ctx.duration = duration
      ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
      animator().alphaValue = 0
    }, completionHandler: { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.hideGeneration == generation else { return }
        self.orderOut(nil)
        self.alphaValue = 1
      }
    })
  }

  /// Global mouse-up can arrive before the drop is delivered; closing then would make the drop fail (spike v1).
  /// So: no bubble selected → nothing will be dropped → close now. A bubble selected → the drop callbacks close
  /// the panel; the delayed close is only a safety net.
  func handleMouseUp() {
    guard isVisible else { return }
    if ring.hasSelection {
      hideSoonIfStillVisible()
    } else {
      hide(animated: true)
    }
  }

  private func hideSoonIfStillVisible() {
    let generation = hideGeneration
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.hideGeneration == generation, self.isVisible else { return }
        self.hide(animated: true)
      }
    }
  }
}

/// Draws the bubbles and does direction-based selection while a drag is over the panel.
@MainActor
final class RingView: NSView {
  var onDrop: (Target, [DropInput]) -> Void = { _, _ in }
  var onFinished: () -> Void = {}
  private var bubbles: [BubbleView] = []
  var hasSelection: Bool { bubbles.contains(where: \.isHighlighted) }

  override init(frame: NSRect) {
    super.init(frame: frame)
    registerForDraggedTypes([.fileURL])
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  private var center: NSPoint { NSPoint(x: bounds.midX, y: bounds.midY) }

  func configure(targets: [Target]) {
    bubbles.forEach { $0.removeFromSuperview() }
    bubbles = targets.enumerated().map { i, t in
      let o = RingGeometry.bubbleOffset(index: i, count: targets.count)
      return BubbleView(target: t, center: NSPoint(x: center.x + o.dx, y: center.y + o.dy))
    }
    bubbles.forEach(addSubview)
    layoutSubtreeIfNeeded()
  }

  func animateIn() {
    for (i, b) in bubbles.enumerated() { b.animateIn(delay: Double(i) * 0.025) }
  }

  func animateOut(duration: CFTimeInterval) {
    for b in bubbles { b.animateOut(chosen: b.isHighlighted, duration: duration) }
  }

  private func selected(_ info: NSDraggingInfo) -> Int? {
    let p = convert(info.draggingLocation, from: nil)
    return RingGeometry.selectedIndex(pointerOffset: CGVector(dx: p.x - center.x, dy: p.y - center.y), count: bubbles.count)
  }

  private func highlight(_ index: Int?) {
    for (i, b) in bubbles.enumerated() { b.setHighlighted(i == index) }
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    let index = selected(sender)
    highlight(index)
    return index == nil ? [] : .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) { highlight(nil) }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard let index = selected(sender) else { return false }
    let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    let inputs = supportedInputs(urls)
    guard !inputs.isEmpty else { return false }
    onDrop(bubbles[index].target, inputs)
    return true
  }

  override func concludeDragOperation(_ sender: NSDraggingInfo?) { onFinished() }
  override func draggingEnded(_ sender: NSDraggingInfo) { onFinished() }
}
