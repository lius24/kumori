import AppKit
import SwiftUI

/// Kumori's one brand colour, chosen by the user on 2026-12-07: coral clay 珊瑚陶 #D7785A (RGB 215, 120, 90).
/// It sits under the apricot app icon; white text on it is about 3.1:1, fine for the bold bubble and label text.
enum Palette {
  static let accent = NSColor(srgbRed: 215 / 255, green: 120 / 255, blue: 90 / 255, alpha: 1)
  static let accentColor = Color(nsColor: accent)
}
