import AppKit
import OrbitCore

/// The selected bubble's name, shown near the ring centre on the side away from the pointer — the file image being
/// dragged covers the bubble itself. A capsule in the bubble's selected colour (Dark Lava, red for 废纸篓).
@MainActor
final class NameLabel: NSView {
  private let text = NSTextField(labelWithString: "")
  private var shown: Bubble?

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.zPosition = 100
    layer?.shadowColor = NSColor.black.cgColor
    layer?.shadowOpacity = 0.2
    layer?.shadowRadius = 6
    layer?.shadowOffset = CGSize(width: 0, height: -2)
    alphaValue = 0
    text.textColor = .white
    text.alignment = .center
    text.lineBreakMode = .byClipping
    addSubview(text)
  }

  required init?(coder: NSCoder) { fatalError("not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows `bubble`'s name centred at `center`, or hides the label when nil.
  func show(_ bubble: Bubble?, at center: NSPoint) {
    if let bubble {
      if bubble != shown {
        let string = NSMutableAttributedString(string: bubble.title, attributes: [
          .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white,
        ])
        if let sub = bubble.subtitle {
          string.append(NSAttributedString(string: " · \(sub)", attributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .regular), .foregroundColor: NSColor.white.withAlphaComponent(0.8),
          ]))
        }
        text.attributedStringValue = string
        layer?.backgroundColor = (bubble == .trash ? NSColor.systemRed : Palette.accent).cgColor
      }
      let size = text.intrinsicContentSize
      let w = ceil(size.width) + 20, h: CGFloat = 22
      frame = NSRect(x: (center.x - w / 2).rounded(), y: (center.y - h / 2).rounded(), width: w, height: h)
      layer?.cornerRadius = h / 2
      text.frame = NSRect(x: 10, y: (h - ceil(size.height)) / 2, width: w - 20, height: ceil(size.height))
    }
    if (bubble == nil) != (shown == nil) {
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.1
        animator().alphaValue = bubble == nil ? 0 : 1
      }
    }
    shown = bubble
  }
}
