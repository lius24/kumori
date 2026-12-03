import CoreGraphics
import Foundation

/// Layout and direction-based hit testing for the bubble ring. AppKit coordinates (y up).
public enum RingGeometry {
  public static let bubbleDiameter: CGFloat = 66
  public static let radius: CGFloat = 72
  public static let deadZone: CGFloat = 22
  public static let highlightScale: CGFloat = 1.18

  /// Side of the square panel that holds the ring, with room for a highlighted bubble.
  public static var panelSide: CGFloat { 2 * (radius + bubbleDiameter * highlightScale / 2) + 16 }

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
