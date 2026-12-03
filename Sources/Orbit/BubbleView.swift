import AppKit
import OrbitCore

/// One glass bubble: format name + one-line purpose. Highlighted = accent fill, white text, 1.18× size.
@MainActor
final class BubbleView: NSView {
  let target: Target
  private let glass = NSVisualEffectView()
  private let accent = NSView()
  private let title = NSTextField(labelWithString: "")
  private let subtitle = NSTextField(labelWithString: "")
  private let restingFrame: NSRect
  private(set) var isHighlighted = false

  init(target: Target, center: NSPoint) {
    self.target = target
    let d = RingGeometry.bubbleDiameter
    restingFrame = NSRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d)
    super.init(frame: restingFrame)
    wantsLayer = true
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.18
    layer?.shadowRadius = 9
    layer?.shadowOffset = CGSize(width: 0, height: -3)

    glass.material = .popover
    glass.blendingMode = .behindWindow
    glass.state = .active
    accent.wantsLayer = true
    accent.alphaValue = 0

    title.stringValue = target.title
    title.font = .systemFont(ofSize: 13, weight: .semibold)
    subtitle.stringValue = target.subtitle
    subtitle.font = .systemFont(ofSize: 9.5)
    subtitle.alphaValue = 0.65
    for label in [title, subtitle] { label.alignment = .center; label.textColor = .labelColor }

    for v in [glass, accent, title, subtitle] as [NSView] { addSubview(v) }
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  override func layout() {
    super.layout()
    let b = bounds
    glass.frame = b
    glass.maskImage = Self.circleMask(size: b.size)
    accent.frame = b
    accent.layer?.cornerRadius = b.width / 2
    let titleH: CGFloat = 17, subH: CGFloat = 13
    let top = (b.height + titleH + subH) / 2
    title.frame = NSRect(x: 2, y: top - titleH, width: b.width - 4, height: titleH)
    subtitle.frame = NSRect(x: 2, y: top - titleH - subH, width: b.width - 4, height: subH)
  }

  func setHighlighted(_ on: Bool) {
    guard on != isHighlighted else { return }
    isHighlighted = on
    let grow = on ? RingGeometry.bubbleDiameter * (RingGeometry.highlightScale - 1) / 2 : 0
    let frame = restingFrame.insetBy(dx: -grow, dy: -grow)
    let text: NSColor = on ? .white : .labelColor
    title.textColor = text
    subtitle.textColor = text
    accent.layer?.backgroundColor = Self.highlightColor.cgColor
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      self.frame = frame
      accent.alphaValue = on ? 1 : 0
    } else {
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = 0.12
        self.animator().frame = frame
        accent.animator().alphaValue = on ? 1 : 0
      }
    }
  }

  /// Highlight fill chosen by the user: Rackley #607EA2 (RGB 96, 126, 162). Same in light and dark mode.
  static let highlightColor = NSColor(srgbRed: 96 / 255, green: 126 / 255, blue: 162 / 255, alpha: 1)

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
    a.toValue = scaled(chosen ? 1.22 : 0.82)
    a.duration = duration
    a.timingFunction = CAMediaTimingFunction(name: .easeIn)
    a.fillMode = .forwards
    a.isRemovedOnCompletion = false
    layer.add(a, forKey: "out")
  }

  func resetAnimations() {
    layer?.removeAllAnimations()
  }

  private static func circleMask(size: NSSize) -> NSImage {
    NSImage(size: size, flipped: false) { rect in
      NSColor.black.setFill()
      NSBezierPath(ovalIn: rect).fill()
      return true
    }
  }
}
