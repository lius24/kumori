import AppKit
import SwiftUI

/// Orbit's one brand colour, chosen by the user: Dark Lava #47423A (RGB 71, 66, 58).
enum Palette {
  static let accent = NSColor(srgbRed: 71 / 255, green: 66 / 255, blue: 58 / 255, alpha: 1)
  static let accentColor = Color(nsColor: accent)
}
