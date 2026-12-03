import AppKit
import SwiftUI

/// Orbit's one brand colour, chosen by the user: Rackley #607EA2 (RGB 96, 126, 162).
enum Palette {
  static let rackley = NSColor(srgbRed: 96 / 255, green: 126 / 255, blue: 162 / 255, alpha: 1)
  static let rackleyColor = Color(nsColor: rackley)
}
