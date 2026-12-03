import CoreGraphics
import Foundation

/// Layout and direction-based hit testing for the bubble ring. AppKit coordinates (y up).
public enum RingGeometry {
  public static let deadZone: CGFloat = 22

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

  /// Distance from the centre to the outer edge of a fully magnified, pushed-out bubble. Beyond it is "outside
  /// the ring": nothing is selected, and releasing cancels.
  public static func outerReach(count: Int) -> CGFloat {
    let d = restingDiameter(count: count)
    return radius(count: count) + (peakScale - 1) * d / 2 + peakScale * d / 2
  }

  /// How far the name label tucks into its bubble's edge, so it reads as growing out of the bubble.
  public static let labelTuck: CGFloat = 10

  /// Frame (relative to the ring centre) of the selected bubble's name label: a tab hanging off the bubble's outer
  /// shoulder, clear of the file image under the pointer. Right half → extends right, left half → left (top and
  /// bottom → right); upper half → top edges aligned, lower half → bottom edges aligned, so it points out of the ring.
  /// `within` is the usable screen area (relative to the ring centre): if the tab doesn't fit on its side it switches
  /// to the bubble's other side, and it is always pushed back inside.
  public static func labelFrame(bubbleCenter c: CGVector, bubbleRadius r: CGFloat, angle: Double, size: CGSize,
                                within bounds: CGRect = .infinite) -> CGRect {
    let right = c.dx + r - labelTuck, left = c.dx - r + labelTuck - size.width
    var x = cos(angle) > -1e-9 ? right : left
    if x + size.width > bounds.maxX { x = left } else if x < bounds.minX { x = right }
    var y = sin(angle) > -1e-9 ? c.dy + r - size.height : c.dy - r
    if !bounds.isInfinite {
      x = min(max(x, bounds.minX), bounds.maxX - size.width)
      y = min(max(y, bounds.minY), bounds.maxY - size.height)
    }
    return CGRect(origin: CGPoint(x: x, y: y), size: size)
  }

  /// Side of the square panel: room for the fully magnified, pushed-out bubble at any count.
  public static var panelSide: CGFloat {
    (2 * (1...maxBubbles).map(outerReach).max()! + 16).rounded(.up)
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

  /// Half-width of a guarded bubble's selectable wedge: 22.5°, i.e. never more than an eighth of the ring.
  public static let guardedHalfAngle = Double.pi / 8

  /// The bubble whose direction is closest to the pointer; nil inside the cancel zone. `guarded` bubbles (废纸篓)
  /// are only selected within `guardedHalfAngle` of their own direction and once the pointer is `guardReach` from
  /// the centre — otherwise nothing is selected, so a small or sloppy movement never picks them.
  public static func selectedIndex(pointerOffset v: CGVector, angles: [Double], guarded: Set<Int> = [],
                                   guardReach: CGFloat = 0) -> Int? {
    let length = hypot(v.dx, v.dy)
    guard !angles.isEmpty, length >= deadZone else { return nil }
    let pointer = atan2(Double(v.dy), Double(v.dx))
    func distance(_ i: Int) -> Double { abs(remainder(pointer - angles[i], 2 * .pi)) }
    guard let nearest = angles.indices.min(by: { distance($0) < distance($1) }) else { return nil }
    if guarded.contains(nearest), distance(nearest) > guardedHalfAngle || length < guardReach { return nil }
    return nearest
  }


  /// Moves the ring centre so the whole panel stays inside `visibleFrame`.
  public static func ringCenter(cursor: CGPoint, visibleFrame f: CGRect) -> CGPoint {
    let h = panelSide / 2
    return CGPoint(x: min(max(cursor.x, f.minX + h), f.maxX - h),
                   y: min(max(cursor.y, f.minY + h), f.maxY - h))
  }
}

/// Direction-based selection with hysteresis, so a pointer resting on a boundary doesn't flip the selection back
/// and forth (each flip flashes a bubble and ticks the trackpad). Feed it every pointer position of one drag.
public struct SelectionTracker {
  /// How far past a boundary the pointer must go before the selection changes.
  public static let angleMargin = 5 * Double.pi / 180
  public static let distanceMargin: CGFloat = 4

  let angles: [Double]
  let guarded: Set<Int>
  let guardReach: CGFloat
  let outerReach: CGFloat
  public private(set) var selected: Int?

  public init(angles: [Double], guarded: Set<Int> = [], guardReach: CGFloat = 0, outerReach: CGFloat = .infinity) {
    self.angles = angles
    self.guarded = guarded
    self.guardReach = guardReach
    self.outerReach = outerReach
  }

  @discardableResult
  public mutating func update(pointerOffset v: CGVector) -> Int? {
    let length = hypot(v.dx, v.dy)
    let pointer = atan2(Double(v.dy), Double(v.dx))
    func distance(_ i: Int) -> Double { abs(remainder(pointer - angles[i], 2 * .pi)) }
    guard let nearest = angles.indices.min(by: { distance($0) < distance($1) }) else { selected = nil; return nil }
    let margin = Self.angleMargin, dm = Self.distanceMargin

    if let current = selected {
      let keep: Bool
      if length < RingGeometry.deadZone - dm || length > outerReach + dm {
        keep = false
      } else if guarded.contains(current) {
        keep = distance(current) <= RingGeometry.guardedHalfAngle + margin && length >= guardReach - dm
      } else {
        keep = nearest == current || distance(current) - distance(nearest) <= 2 * margin
      }
      if keep { return current }
      selected = nil
      if length < RingGeometry.deadZone - dm || length > outerReach + dm { return nil }
    }
    // Nothing selected: enter only when clearly inside the ring (out of the cancel zone, not past the outer edge),
    // and a guarded bubble only when aimed and reached.
    guard length >= RingGeometry.deadZone + dm, length <= outerReach - dm else { return nil }
    if guarded.contains(nearest), distance(nearest) > RingGeometry.guardedHalfAngle || length < guardReach { return nil }
    selected = nearest
    return nearest
  }
}
