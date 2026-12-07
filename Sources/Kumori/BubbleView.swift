import AppKit
import KumoriCore

/// One glass bubble. Conversions show the format name; actions show an icon. The full name ("PNG · 无损", "识别文字")
/// is the tab next to the selected bubble (`NameLabelPanel`), clear of the file image that covers the bubble.
/// Selected = coral clay (珊瑚陶) fill (red for 废纸篓), white text.
@MainActor
final class BubbleView: NSView {
  let bubble: Bubble
  private let glass = NSVisualEffectView()
  private let fill = NSView()
  private let title = NSTextField(labelWithString: "")
  private let icon = NSImageView()
  private var scale: CGFloat = 1
  private var diameter: CGFloat = 54
  private(set) var isSelected = false

  init(bubble: Bubble) {
    self.bubble = bubble
    super.init(frame: .zero)
    wantsLayer = true
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.18
    layer?.shadowRadius = 8
    layer?.shadowOffset = CGSize(width: 0, height: -3)

    glass.material = .popover
    glass.blendingMode = .behindWindow
    glass.state = .active
    glass.maskImage = Self.circleMask
    fill.wantsLayer = true
    fill.alphaValue = 0
    fill.layer?.backgroundColor = (bubble == .trash ? NSColor.systemRed : Palette.accent).cgColor

    title.alignment = .center
    title.textColor = .labelColor
    title.lineBreakMode = .byClipping
    icon.imageScaling = .scaleProportionallyUpOrDown
    // NSImageView registers itself as a drop target for files and images by default. Over an icon it would take the
    // drag from the ring (draggingExited/Entered on every move — the flicker and reset seen with AirDrop/废纸篓).
    icon.unregisterDraggedTypes()

    if case .convert = bubble { title.stringValue = bubble.title } else { icon.image = Self.icon(for: bubble) }
    for v in [glass, fill, icon, title] as [NSView] { addSubview(v) }
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  /// Bubbles are pictures only: the ring view under them receives the drag, so the destination never changes
  /// as the pointer crosses a bubble.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// AirDrop and 废纸篓 use Apple's own icons; the other actions use SF Symbols at medium weight (regular looked thin
  /// once scaled into the bubble). zip = a zipped document, 复制路径 = a route between two points (the user found
  /// `archivebox` unclear and `link` read as a web link; picked 2026-12-07).
  private static func icon(for bubble: Bubble) -> NSImage? {
    switch bubble {
    case .airdrop: NSSharingService(named: .sendViaAirDrop)?.image
    case .trash: NSImage(named: NSImage.trashEmptyName)
    case .recognizeText: symbol("text.viewfinder", bubble)
    case .copyImage: symbol("doc.on.clipboard", bubble)
    case .zip: symbol("doc.zipper", bubble)
    case .copyPath: symbol("point.topleft.down.to.point.bottomright.curvepath", bubble)
    case .convert: nil
    }
  }

  private static func symbol(_ name: String, _ bubble: Bubble) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: bubble.title)?
      .withSymbolConfiguration(.init(pointSize: 20, weight: .medium))
  }

  /// Places the bubble: `center` in the superview, resting `diameter`, current magnification `scale`.
  func apply(center: NSPoint, diameter: CGFloat, scale: CGFloat, selected: Bool) {
    self.diameter = diameter
    self.scale = scale
    let side = diameter * scale
    let resized = abs(side - frame.width) > 0.25
    frame = NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    if selected != isSelected {
      isSelected = selected
      title.textColor = selected ? .white : .labelColor
      if icon.image?.isTemplate == true { icon.contentTintColor = selected ? .white : nil }
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.1
        fill.animator().alphaValue = selected ? 1 : 0
      }
    }
    if resized { needsLayout = true }
  }

  override func layout() {
    super.layout()
    let b = bounds
    glass.frame = b
    fill.frame = b
    fill.layer?.cornerRadius = b.width / 2
    let k = b.width / 54  // type and icons scale with the bubble
    // Magnification resizes the bubble on every pointer move; only swap the font when the size moved half a point.
    let fontSize = (13 * k * 2).rounded() / 2
    if fontSize != title.font?.pointSize { title.font = .systemFont(ofSize: fontSize, weight: .semibold) }
    let titleH = 17 * k
    title.frame = NSRect(x: 2, y: (b.height - titleH) / 2, width: b.width - 4, height: titleH)
    let iconSide = b.width * 0.46
    icon.frame = NSRect(x: (b.width - iconSide) / 2, y: (b.height - iconSide) / 2, width: iconSide, height: iconSide)
  }

  // MARK: - Appear / disappear

  private static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// Scale about the bubble's centre (an NSView layer's anchor is its corner, so build T·S·T⁻¹).
  private func scaled(_ k: CGFloat) -> CATransform3D {
    let c = CGPoint(x: bounds.midX, y: bounds.midY)
    var t = CATransform3DMakeTranslation(c.x, c.y, 0)
    t = CATransform3DScale(t, k, k, 1)
    return CATransform3DTranslate(t, -c.x, -c.y, 0)
  }

  /// Pops in from half size with a slight overshoot.
  func animateIn(delay: CFTimeInterval) {
    guard let layer, !Self.reduceMotion else { return }
    let begin = CACurrentMediaTime() + delay
    let spring = CASpringAnimation(keyPath: "sublayerTransform")
    spring.fromValue = scaled(0.5)
    spring.toValue = CATransform3DIdentity
    spring.mass = 1
    spring.stiffness = 320
    spring.damping = 16
    spring.duration = spring.settlingDuration
    spring.beginTime = begin
    spring.fillMode = .backwards
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 0
    fade.toValue = 1
    fade.duration = 0.12
    fade.beginTime = begin
    fade.fillMode = .backwards
    layer.add(spring, forKey: "popIn")
    layer.add(fade, forKey: "fadeIn")
  }

  /// Chosen bubble swells a little; the others shrink. The panel fades at the same time.
  func animateOut(chosen: Bool, duration: CFTimeInterval) {
    guard let layer, !Self.reduceMotion else { return }
    let a = CABasicAnimation(keyPath: "sublayerTransform")
    a.toValue = scaled(chosen ? 1.15 : 0.82)
    a.duration = duration
    a.timingFunction = CAMediaTimingFunction(name: .easeIn)
    a.fillMode = .forwards
    a.isRemovedOnCompletion = false
    layer.add(a, forKey: "out")
  }

  /// One mask for every size — a circle stretched over a square stays a circle — so magnifying no longer builds a new
  /// mask image on every pointer move. 128 pt is above the largest magnified bubble (54 × 1.45 ≈ 79 pt), so the mask
  /// is only ever scaled down and its edge stays sharp.
  private static let circleMask: NSImage = {
    let image = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(ovalIn: rect).fill()
      return true
    }
    image.resizingMode = .stretch
    return image
  }()
}
