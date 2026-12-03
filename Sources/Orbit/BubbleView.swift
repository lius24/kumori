import AppKit
import OrbitCore

/// One glass bubble. Conversions show the format name; actions show an icon. When magnified (≥ 1.3×) a second
/// line appears: the format's purpose, or the action's name. Selected = Dark Lava fill (red for 废纸篓), white text.
@MainActor
final class BubbleView: NSView {
  let bubble: Bubble
  private let glass = NSVisualEffectView()
  private let fill = NSView()
  private let title = NSTextField(labelWithString: "")
  private let caption = NSTextField(labelWithString: "")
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
    fill.wantsLayer = true
    fill.alphaValue = 0
    fill.layer?.backgroundColor = (bubble == .trash ? NSColor.systemRed : Palette.accent).cgColor

    for label in [title, caption] {
      label.alignment = .center
      label.textColor = .labelColor
      label.lineBreakMode = .byClipping
    }
    caption.alphaValue = 0
    icon.imageScaling = .scaleProportionallyUpOrDown
    // NSImageView registers itself as a drop target for files and images by default. Over an icon it would take the
    // drag from the ring (draggingExited/Entered on every move — the flicker and reset seen with AirDrop/废纸篓).
    icon.unregisterDraggedTypes()

    switch bubble {
    case .convert:
      title.stringValue = bubble.title
      caption.stringValue = bubble.subtitle ?? ""
    default:
      icon.image = Self.icon(for: bubble)
      caption.stringValue = bubble.title
    }
    for v in [glass, fill, icon, title, caption] as [NSView] { addSubview(v) }
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  /// Bubbles are pictures only: the ring view under them receives the drag, so the destination never changes
  /// as the pointer crosses a bubble.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// AirDrop and 废纸篓 use Apple's own icons; the other actions use SF Symbols.
  private static func icon(for bubble: Bubble) -> NSImage? {
    switch bubble {
    case .airdrop: NSSharingService(named: .sendViaAirDrop)?.image
    case .trash: NSImage(named: NSImage.trashEmptyName)
    case .recognizeText: NSImage(systemSymbolName: "text.viewfinder", accessibilityDescription: bubble.title)
    case .copyImage: NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: bubble.title)
    case .convert: nil
    }
  }

  /// Places the bubble: `center` in the superview, resting `diameter`, current magnification `scale`.
  func apply(center: NSPoint, diameter: CGFloat, scale: CGFloat, selected: Bool) {
    self.diameter = diameter
    self.scale = scale
    let side = diameter * scale
    let resized = abs(side - frame.width) > 0.25
    frame = NSRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    let captionAlpha = min(max((scale - 1.25) / 0.1, 0), 1)
    caption.alphaValue = captionAlpha
    if selected != isSelected {
      isSelected = selected
      let text: NSColor = selected ? .white : .labelColor
      title.textColor = text
      caption.textColor = text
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
    glass.maskImage = Self.circleMask(size: b.size)
    fill.frame = b
    fill.layer?.cornerRadius = b.width / 2
    let k = b.width / 54  // type and icons scale with the bubble
    title.font = .systemFont(ofSize: 13 * k, weight: .semibold)
    caption.font = .systemFont(ofSize: 9 * k, weight: bubble.subtitle == nil ? .medium : .regular)
    let titleH = 17 * k, capH = 12 * k * caption.alphaValue
    if case .convert = bubble {
      let top = (b.height + titleH + capH) / 2
      title.frame = NSRect(x: 2, y: top - titleH, width: b.width - 4, height: titleH)
      caption.frame = NSRect(x: 2, y: top - titleH - 12 * k, width: b.width - 4, height: 12 * k)
    } else {
      let iconSide = b.width * 0.46
      let top = (b.height + iconSide + capH) / 2
      icon.frame = NSRect(x: (b.width - iconSide) / 2, y: top - iconSide, width: iconSide, height: iconSide)
      caption.frame = NSRect(x: 2, y: top - iconSide - 12 * k, width: b.width - 4, height: 12 * k)
    }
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

  private static func circleMask(size: NSSize) -> NSImage {
    NSImage(size: size, flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(ovalIn: rect).fill()
      return true
    }
  }
}
