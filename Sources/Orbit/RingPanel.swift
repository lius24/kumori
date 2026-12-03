import AppKit
import OrbitCore

/// Transparent, non-activating panel that shows the bubbles and receives the drop.
@MainActor
final class RingPanel: NSPanel {
  var onDrop: (Bubble, [URL]) -> Void = { _, _ in }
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
    ring.onDrop = { [unowned self] bubble, urls in
      onDrop(bubble, urls)
    }
    ring.onFinished = { [unowned self] in hide(animated: true) }
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  func show(bubbles: [Bubble], around cursor: NSPoint) {
    hideGeneration += 1
    let screen = NSScreen.screens.first { NSMouseInRect(cursor, $0.frame, false) } ?? NSScreen.main
    let center = RingGeometry.ringCenter(cursor: cursor, visibleFrame: screen?.visibleFrame ?? .infinite)
    let side = RingGeometry.panelSide
    setFrame(NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side), display: false)
    ring.configure(bubbles: bubbles)
    alphaValue = 1
    orderFrontRegardless()
    ring.animateIn()
  }

  /// Animated: the chosen bubble swells, the rest shrink, everything fades (~0.16 s), then the panel leaves.
  func hide(animated: Bool = false) {
    OrbitLog.write("[ring-debug] hide animated=\(animated) visible=\(isVisible)")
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
    OrbitLog.write("[ring-debug] global mouseUp visible=\(isVisible) selection=\(ring.hasSelection)")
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

/// Draws the bubbles, magnifies them Dock-style and selects by direction while a drag is over the panel.
@MainActor
final class RingView: NSView {
  var onDrop: (Bubble, [URL]) -> Void = { _, _ in }
  var onFinished: () -> Void = {}
  private var bubbles: [BubbleView] = []
  private var angles: [Double] = []
  private var diameter: CGFloat = 54
  private var radius: CGFloat = 58
  /// Selection with hysteresis; 废纸篓 is guarded (deliberate aim and reach only).
  private var tracker = SelectionTracker(angles: [])
  private var selectedIndex: Int? { tracker.selected }
  var hasSelection: Bool { selectedIndex != nil }

  override init(frame: NSRect) {
    super.init(frame: frame)
    registerForDraggedTypes([.fileURL])
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  private var center: NSPoint { NSPoint(x: bounds.midX, y: bounds.midY) }

  func configure(bubbles list: [Bubble]) {
    Self.debug("configure \(list.map(\.title))")
    bubbles.forEach { $0.removeFromSuperview() }
    let placed = placeBubbles(list)
    angles = placed.map(\.angle)
    diameter = RingGeometry.restingDiameter(count: placed.count)
    radius = RingGeometry.radius(count: placed.count)
    bubbles = placed.map { BubbleView(bubble: $0.bubble) }
    resetTracker()
    bubbles.forEach(addSubview)
    update(pointerOffset: nil)
    layoutSubtreeIfNeeded()
  }

  func animateIn() {
    for (i, b) in bubbles.enumerated() { b.animateIn(delay: Double(i) * 0.02) }
  }

  func animateOut(duration: CFTimeInterval) {
    for (i, b) in bubbles.enumerated() { b.animateOut(chosen: i == selectedIndex, duration: duration) }
  }

  private func resetTracker() {
    let guarded = Set(bubbles.indices.filter { bubbles[$0].bubble == .trash })
    tracker = SelectionTracker(angles: angles, guarded: guarded, guardReach: radius - diameter / 2,
                               outerReach: RingGeometry.outerReach(count: bubbles.count))
  }

  /// Lays the bubbles out for a pointer offset from the centre (nil = resting) and updates the selection.
  /// A change of selection — including into or out of the cancel zone — gives a haptic tick.
  /// Bubbles are never removed or re-added here: changing the view tree under the pointer makes AppKit send
  /// draggingExited/Entered, which flickered the selection (and the haptics) at the ring's edge.
  private func update(pointerOffset v: CGVector?) {
    let before = selectedIndex
    let index: Int?
    if let v { index = tracker.update(pointerOffset: v) } else { resetTracker(); index = nil }
    let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    // Outside the ring nothing is magnified either, so it reads as "release here cancels".
    let outside = v.map { hypot($0.dx, $0.dy) > RingGeometry.outerReach(count: bubbles.count) } ?? true
    let scales = v.map { reduceMotion || (outside && index == nil) ? angles.map { _ in 1 }
                          : RingGeometry.scales(pointerOffset: $0, angles: angles, radius: radius) }
      ?? angles.map { _ in 1 }
    for i in bubbles.indices {
      let o = RingGeometry.center(angle: angles[i], radius: radius, diameter: diameter, scale: scales[i])
      bubbles[i].apply(center: NSPoint(x: center.x + o.dx, y: center.y + o.dy), diameter: diameter, scale: scales[i],
                       selected: i == index)
      bubbles[i].layer?.zPosition = scales[i]  // the most magnified bubble draws on top
    }
    if index != before { Self.debug("select \(before.map(String.init) ?? "-") → \(index.map(String.init) ?? "-") at \(v.map(Self.fmt) ?? "nil")") }
    if index != before, v != nil {
      NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }
  }

  private func offset(_ info: NSDraggingInfo) -> CGVector {
    let p = convert(info.draggingLocation, from: nil)
    return CGVector(dx: p.x - center.x, dy: p.y - center.y)
  }

  // TEMPORARY diagnostics for the "selection resets while resting" bug — remove once fixed.
  private static func debug(_ message: String) { OrbitLog.write("[ring-debug] \(message)") }
  private static func fmt(_ v: CGVector) -> String { String(format: "(%.0f, %.0f) r=%.0f", v.dx, v.dy, hypot(v.dx, v.dy)) }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    Self.debug("entered at \(Self.fmt(offset(sender))) seq=\(sender.draggingSequenceNumber)")
    return draggingUpdated(sender)
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    update(pointerOffset: offset(sender))
    return selectedIndex == nil ? [] : .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) {
    Self.debug("exited at \(sender.map { Self.fmt(offset($0)) } ?? "nil") mouse=\(NSEvent.mouseLocation) frame=\(window?.frame ?? .zero)")
    update(pointerOffset: nil)
  }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    // Drop on what is shown as selected — the same hysteresis as while dragging.
    guard let index = tracker.update(pointerOffset: offset(sender)) else { return false }
    let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    guard !urls.isEmpty else { return false }
    onDrop(bubbles[index].bubble, urls)
    return true
  }

  override func concludeDragOperation(_ sender: NSDraggingInfo?) { Self.debug("conclude"); onFinished() }
  override func draggingEnded(_ sender: NSDraggingInfo) { Self.debug("ended"); onFinished() }
}
