import AppKit
import KumoriCore

/// What a drop delivered: files, or (from a browser) a promise to write the image somewhere plus the image data
/// that came with the drag, for when the promise isn't kept.
enum DroppedItems {
  case files([URL])
  case promised(NSFilePromiseReceiver?, fallback: (Data, Format)?)
}

/// Transparent, non-activating panel that shows the bubbles and receives the drop.
@MainActor
final class RingPanel: NSPanel {
  /// Called inside the drop itself: a file promise has to be asked for before the drag session ends.
  var onDrop: (Bubble, DroppedItems) -> Void = { _, _ in }
  private let ring: RingView
  private let label = NameLabelPanel()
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
    ring.onDrop = { [unowned self] bubble, items in
      onDrop(bubble, items)
    }
    ring.onFinished = { [unowned self] in hide(animated: true) }
    ring.onLabel = { [unowned self] bubble, rect in
      label.show(bubble, in: convertToScreen(ring.convert(rect, to: nil)))
    }
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  /// `webFormat`: for a browser image, the format the bubbles were chosen for — the drag's image data in that
  /// format is the one kept for the fallback.
  func show(bubbles: [Bubble], around cursor: NSPoint, webFormat: Format? = nil) {
    hideGeneration += 1
    ring.webFormat = webFormat
    let screen = NSScreen.screens.first { NSMouseInRect(cursor, $0.frame, false) } ?? NSScreen.main
    let center = RingGeometry.ringCenter(cursor: cursor, visibleFrame: screen?.visibleFrame ?? .infinite)
    let side = RingGeometry.panelSide
    setFrame(NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side), display: false)
    // Where the name label may go, relative to the ring centre: the screen minus menu bar and Dock, 6 pt inset.
    ring.labelBounds = (screen?.visibleFrame ?? .infinite).insetBy(dx: 6, dy: 6).offsetBy(dx: -center.x, dy: -center.y)
    ring.configure(bubbles: bubbles)
    alphaValue = 1
    orderFrontRegardless()
    ring.animateIn()
  }

  /// Animated: the chosen bubble swells, the rest shrink, everything fades (~0.16 s), then the panel leaves.
  func hide(animated: Bool = false) {
    hideGeneration += 1
    label.hide()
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

/// Draws the bubbles, magnifies them Dock-style and selects by direction while a drag is over the panel.
@MainActor
final class RingView: NSView {
  var onDrop: (Bubble, DroppedItems) -> Void = { _, _ in }
  var onFinished: () -> Void = {}
  /// The selected bubble's name and where to show it (view coordinates), or nil to hide it.
  var onLabel: (Bubble?, NSRect) -> Void = { _, _ in }
  /// Usable screen area relative to the ring centre; the name label is kept inside it.
  var labelBounds: CGRect = .infinite
  var webFormat: Format?
  private var bubbles: [BubbleView] = []
  private var angles: [Double] = []
  private var diameter: CGFloat = 54
  private var radius: CGFloat = 58
  /// Selection with hysteresis; 废纸篓 is guarded (deliberate aim and reach only).
  private var tracker = SelectionTracker(angles: [])
  private var haptics = HapticGate()
  private var selectedIndex: Int? { tracker.selected }
  var hasSelection: Bool { selectedIndex != nil }

  override init(frame: NSRect) {
    super.init(frame: frame)
    // Browser images come as image data and a file promise, without a file URL; without these types the ring
    // wouldn't even be told such a drag entered.
    let promised: [NSPasteboard.PasteboardType] = NSFilePromiseReceiver.readableDraggedTypes.map { .init($0) }
    registerForDraggedTypes([.fileURL, .png, .tiff, Self.jpeg] + promised)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  private var center: NSPoint { NSPoint(x: bounds.midX, y: bounds.midY) }

  func configure(bubbles list: [Bubble]) {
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
    needsDisplay = true
  }

  /// The window server sends a drag through a borderless window's fully transparent pixels to whatever is below.
  /// Without this disc the ring only noticed a drag once the pointer touched a bubble, so a large drag image (a
  /// photo out of Photos) hid the ring until then, and crossing the gaps between bubbles dropped the selection.
  /// 1% is invisible but not transparent, so the whole ring — out to `outerReach` — receives the drag; beyond it
  /// stays see-through, as "outside the ring" should.
  override func draw(_ dirtyRect: NSRect) {
    let r = RingGeometry.outerReach(count: bubbles.count)
    NSColor(white: 0.5, alpha: 0.01).setFill()
    NSBezierPath(ovalIn: NSRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)).fill()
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
  /// Arriving on a bubble gives a haptic tick; leaving one is silent and quick sweeps are thinned out (HapticGate).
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
    if let i = index {
      let o = RingGeometry.center(angle: angles[i], radius: radius, diameter: diameter, scale: scales[i])
      let r = RingGeometry.labelFrame(bubbleCenter: o, bubbleRadius: diameter * scales[i] / 2, angle: angles[i],
                                      size: NameLabelPanel.size(for: bubbles[i].bubble), within: labelBounds)
      onLabel(bubbles[i].bubble, r.offsetBy(dx: center.x, dy: center.y))
    } else {
      onLabel(nil, .zero)
    }
    if v != nil, haptics.shouldTick(from: before, to: index, at: ProcessInfo.processInfo.systemUptime) {
      // .generic: of the three patterns, the most noticeable one with Trackpad → Click set to Light (2026-12-15 test).
      NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    }
  }

  private func offset(_ info: NSDraggingInfo) -> CGVector {
    let p = convert(info.draggingLocation, from: nil)
    return CGVector(dx: p.x - center.x, dy: p.y - center.y)
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    shrinkDragImage(sender)
    return draggingUpdated(sender)
  }

  /// A browser's drag image is the picture at its size on the page and can hide the whole ring. Over the ring, a
  /// large drag image becomes a 64 pt thumbnail centred on the pointer (drawn from the image data on the drag).
  private func shrinkDragImage(_ sender: NSDraggingInfo) {
    let pointer = convert(sender.draggingLocation, from: nil)
    sender.enumerateDraggingItems(options: [], for: self, classes: [NSPasteboardItem.self], searchOptions: [:]) { item, _, _ in
      let frame = item.draggingFrame
      let longest = max(frame.width, frame.height)
      guard longest > 96, let pbItem = item.item as? NSPasteboardItem,
            let data = [NSPasteboard.PasteboardType.png, Self.jpeg, .tiff].lazy.compactMap({ pbItem.data(forType: $0) }).first,
            let image = NSImage(data: data) else { return }
      let side = 64 / longest
      let size = NSSize(width: frame.width * side, height: frame.height * side)
      item.setDraggingFrame(NSRect(x: pointer.x - size.width / 2, y: pointer.y - size.height / 2,
                                   width: size.width, height: size.height), contents: image)
    }
  }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    update(pointerOffset: offset(sender))
    return selectedIndex == nil ? [] : .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) { update(pointerOffset: nil) }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    // Drop on what is shown as selected — the same hysteresis as while dragging.
    guard let index = tracker.update(pointerOffset: offset(sender)) else { return false }
    let pb = sender.draggingPasteboard
    let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    if !urls.isEmpty {
      onDrop(bubbles[index].bubble, .files(urls))
      return true
    }
    let receiver = (pb.readObjects(forClasses: [NSFilePromiseReceiver.self]) as? [NSFilePromiseReceiver])?.first
    let fallback = Self.imageData(pb, preferring: webFormat)
    guard receiver != nil || fallback != nil else { return false }
    onDrop(bubbles[index].bubble, .promised(receiver, fallback: fallback))
    return true
  }

  private static let jpeg = NSPasteboard.PasteboardType("public.jpeg")

  /// The image data a browser puts on the drag, read now: the pasteboard is gone once the drag ends.
  private static func imageData(_ pb: NSPasteboard, preferring predicted: Format?) -> (Data, Format)? {
    let types: [Format: NSPasteboard.PasteboardType] = [.png: .png, .jpg: jpeg, .tiff: .tiff]
    for format in fallbackOrder(preferring: predicted) {
      if let type = types[format], let data = pb.data(forType: type) { return (data, format) }
    }
    return nil
  }

  override func concludeDragOperation(_ sender: NSDraggingInfo?) { onFinished() }
  override func draggingEnded(_ sender: NSDraggingInfo) { onFinished() }
}
