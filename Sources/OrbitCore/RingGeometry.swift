import CoreGraphics
import Foundation

/// Layout and direction-based hit testing for the bubble ring. AppKit coordinates (y up).
public enum RingGeometry {
  // v1 constants, used by the app until plan Task 7 moves it to the adaptive sizes below.
  public static let bubbleDiameter: CGFloat = 66
  public static let radius: CGFloat = 72
  public static let deadZone: CGFloat = 22
  public static let highlightScale: CGFloat = 1.18

  /// The bubble pointed at grows to this; its neighbours to about 1.15.
  public static let peakScale: CGFloat = 1.45
  /// Gap kept between resting bubbles.
  static let restingGap: CGFloat = 4

  /// Resting bubble size: smaller when there are more bubbles.
  public static func restingDiameter(count: Int) -> CGFloat {
    switch count {
    case ...5: 54
    case 6: 50
    case 7: 48
    default: 46
    }
  }

  /// Ring radius: as tight as possible (58) while resting bubbles keep `restingGap` between them.
  public static func radius(count: Int) -> CGFloat {
    guard count > 1 else { return 58 }
    let d = restingDiameter(count: count)
    return max(58, ((d + restingGap) / (2 * CGFloat(sin(.pi / Double(count))))).rounded(.up))
  }

  /// Side of the square panel: room for the fully magnified, pushed-out bubble at any count.
  public static var panelSide: CGFloat {
    let reach = (1...maxBubbles).map { n -> CGFloat in
      let d = restingDiameter(count: n)
      return radius(count: n) + (peakScale - 1) * d / 2 + peakScale * d / 2
    }.max()!
    return (2 * reach + 16).rounded(.up)
  }

  /// Dock-style magnification for each bubble. The one the pointer points at grows to `peakScale`, an immediate
  /// neighbour to ~1.15, falling off linearly to 1 at 1.5 slots away. Scaled by how far the pointer has moved out:
  /// 0 inside the cancel zone, full at the ring radius.
  public static func scales(pointerOffset v: CGVector, angles: [Double], radius: CGFloat) -> [CGFloat] {
    let distance = hypot(v.dx, v.dy)
    let proximity = min(max((distance - deadZone) / (radius - deadZone), 0), 1)
    guard proximity > 0, !angles.isEmpty else { return angles.map { _ in 1 } }
    let pointer = atan2(Double(v.dy), Double(v.dx))
    let spacing = 2 * Double.pi / Double(angles.count)
    return angles.map { a in
      let x = abs(remainder(pointer - a, 2 * .pi)) / spacing
      let falloff = CGFloat(max(0, 1 - x / 1.5))
      return 1 + (peakScale - 1) * falloff * proximity
    }
  }

  /// Centre offset of a bubble; a magnified bubble moves outward so its inner edge stays put.
  public static func center(angle: Double, radius: CGFloat, diameter: CGFloat, scale: CGFloat) -> CGVector {
    let r = radius + (scale - 1) * diameter / 2
    return CGVector(dx: r * CGFloat(cos(angle)), dy: r * CGFloat(sin(angle)))
  }

  /// Angle (radians) of bubble `index`: index 0 at the top, then clockwise, evenly spaced.
  static func angle(index: Int, count: Int) -> Double {
    .pi / 2 - Double(index) * 2 * .pi / Double(count)
  }

  public static func bubbleOffset(index: Int, count: Int) -> CGVector {
    let a = angle(index: index, count: count)
    return CGVector(dx: radius * cos(a), dy: radius * sin(a))
  }

  /// The bubble whose direction is closest to the pointer; nil inside the cancel zone.
  public static func selectedIndex(pointerOffset v: CGVector, angles: [Double]) -> Int? {
    guard !angles.isEmpty, hypot(v.dx, v.dy) >= deadZone else { return nil }
    let pointer = atan2(Double(v.dy), Double(v.dx))
    func distance(_ i: Int) -> Double { abs(remainder(pointer - angles[i], 2 * .pi)) }
    return angles.indices.min { distance($0) < distance($1) }
  }

  /// v1 layout (index 0 at the top, clockwise). Kept until the app moves to `placeBubbles` (plan Task 7).
  public static func selectedIndex(pointerOffset v: CGVector, count: Int) -> Int? {
    selectedIndex(pointerOffset: v, angles: (0..<count).map { angle(index: $0, count: count) })
  }

  /// Moves the ring centre so the whole panel stays inside `visibleFrame`.
  public static func ringCenter(cursor: CGPoint, visibleFrame f: CGRect) -> CGPoint {
    let h = panelSide / 2
    return CGPoint(x: min(max(cursor.x, f.minX + h), f.maxX - h),
                   y: min(max(cursor.y, f.minY + h), f.maxY - h))
  }
}
