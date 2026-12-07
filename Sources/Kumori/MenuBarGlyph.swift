import AppKit

/// The menu-bar version of the app icon: a ring with one dot breaking out at the upper right, as a template image
/// so it follows the menu bar's light or dark look. While Kumori is busy the ring is dashed.
enum MenuBarGlyph {
  static func image(busy: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
      guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
      ctx.setStrokeColor(NSColor.black.cgColor)
      ctx.setLineWidth(1.6)
      if busy { ctx.setLineDash(phase: 0, lengths: [2, 1.6]) }
      ctx.strokeEllipse(in: CGRect(x: 8 - 5.5, y: 8 - 5.5, width: 11, height: 11))
      // The gap around the dot, then the dot.
      let dot = CGPoint(x: 13.2, y: 13.2), r: CGFloat = 2.6, gap: CGFloat = 1.2
      ctx.setBlendMode(.clear)
      ctx.fillEllipse(in: CGRect(x: dot.x - r - gap, y: dot.y - r - gap, width: 2 * (r + gap), height: 2 * (r + gap)))
      ctx.setBlendMode(.normal)
      ctx.setFillColor(NSColor.black.cgColor)
      ctx.fillEllipse(in: CGRect(x: dot.x - r, y: dot.y - r, width: 2 * r, height: 2 * r))
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Kumori"
    return image
  }
}
