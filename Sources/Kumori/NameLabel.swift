import AppKit
import KumoriCore

/// The selected bubble's name, as a tab hanging off the bubble's outer shoulder (see `RingGeometry.labelFrame`) — the
/// file image being dragged covers the bubble's own text. A capsule in the bubble's selected colour (coral clay 珊瑚陶, red
/// for 废纸篓). Lives in its own window that ignores the mouse, so it never takes the drag and the ring's drop area
/// doesn't grow to fit it.
@MainActor
final class NameLabelPanel: NSPanel {
  static let height: CGFloat = 22
  private static let padding: CGFloat = 10
  private let capsule = NSView()
  private let text = NSTextField(labelWithString: "")
  private var shown: Bubble?

  init() {
    super.init(contentRect: NSRect(x: 0, y: 0, width: 80, height: Self.height), styleMask: [.borderless, .nonactivatingPanel],
               backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    ignoresMouseEvents = true
    level = .popUpMenu
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    isReleasedWhenClosed = false
    capsule.wantsLayer = true
    capsule.layer?.cornerRadius = Self.height / 2
    Self.configure(text)
    capsule.addSubview(text)
    contentView = capsule
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  /// One line, never wrapped: an attributed string's default paragraph style word-wraps, which pushed the last
  /// character onto an invisible second line ("AirDro", "废纸").
  private static func string(for bubble: Bubble) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineBreakMode = .byClipping
    let s = NSMutableAttributedString(string: bubble.title, attributes: [
      .font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white, .paragraphStyle: paragraph,
    ])
    if let sub = bubble.subtitle {
      s.append(NSAttributedString(string: " · \(sub)", attributes: [
        // Full white, medium: on coral clay (#D7785A) 0.8-alpha regular text fell to about 2.5:1.
        .font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.white,
        .paragraphStyle: paragraph,
      ]))
    }
    return s
  }

  /// Measured with a field configured exactly like the shown one: a text field needs a few points more than the bare
  /// string (cell insets), and measuring the string alone cut off the last character ("AirDro", "废纸").
  private static let measurer: NSTextField = {
    let f = NSTextField(labelWithString: "")
    configure(f)
    return f
  }()

  private static func configure(_ field: NSTextField) {
    field.alignment = .center
    field.lineBreakMode = .byClipping
    field.usesSingleLineMode = true
    field.maximumNumberOfLines = 1
    field.cell?.wraps = false
  }

  static func size(for bubble: Bubble) -> CGSize {
    measurer.attributedStringValue = string(for: bubble)
    return CGSize(width: ceil(measurer.intrinsicContentSize.width) + 2 * padding, height: height)
  }

  /// Shows `bubble`'s name in `screenFrame`, or hides the label when `bubble` is nil.
  func show(_ bubble: Bubble?, in screenFrame: NSRect) {
    guard let bubble else { hide(); return }
    if bubble != shown {
      text.attributedStringValue = Self.string(for: bubble)
      capsule.layer?.backgroundColor = (bubble == .trash ? NSColor.systemRed : Palette.accent).cgColor
    }
    setFrame(screenFrame.integral, display: false)
    let h = ceil(text.intrinsicContentSize.height)
    text.frame = NSRect(x: Self.padding, y: (Self.height - h) / 2, width: frame.width - 2 * Self.padding, height: h)
    if shown == nil {
      alphaValue = 0
      orderFrontRegardless()
      NSAnimationContext.runAnimationGroup { ctx in
        ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.1
        animator().alphaValue = 1
      }
    }
    shown = bubble
  }

  func hide() {
    shown = nil
    orderOut(nil)
  }
}
