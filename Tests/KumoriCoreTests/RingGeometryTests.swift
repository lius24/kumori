import CoreGraphics
import Testing
@testable import KumoriCore

@Test func clamping() {
  let f = CGRect(x: 0, y: 0, width: 1440, height: 900), h = RingGeometry.panelSide / 2
  #expect(RingGeometry.ringCenter(cursor: CGPoint(x: 5, y: 450), visibleFrame: f) == CGPoint(x: h, y: 450))
  #expect(RingGeometry.ringCenter(cursor: CGPoint(x: 700, y: 450), visibleFrame: f) == CGPoint(x: 700, y: 450))
  #expect(RingGeometry.ringCenter(cursor: CGPoint(x: 1439, y: 899), visibleFrame: f) == CGPoint(x: 1440 - h, y: 900 - h))
}

@Test func selectionByAngles() {
  let angles = [Double.pi / 2, 0, -Double.pi / 2, Double.pi]  // top, right, bottom, left
  let s: (CGFloat, CGFloat) -> Int? = {
    RingGeometry.selectedIndex(pointerOffset: CGVector(dx: $0, dy: $1), angles: angles)
  }
  #expect(s(0, 50) == 0); #expect(s(50, 0) == 1); #expect(s(0, -50) == 2); #expect(s(-50, 0) == 3)
  #expect(s(10, 5) == nil)
  #expect(RingGeometry.selectedIndex(pointerOffset: CGVector(dx: 40, dy: 40), angles: []) == nil)
}

@Test func sizesNeverOverlapAtRest() {
  for n in 2...8 {
    let d = RingGeometry.restingDiameter(count: n), r = RingGeometry.radius(count: n)
    #expect(2 * r * CGFloat(sin(.pi / Double(n))) >= d + 4)
  }
  #expect(RingGeometry.restingDiameter(count: 4) == 54)
  #expect(RingGeometry.restingDiameter(count: 8) == 46)
  #expect(RingGeometry.radius(count: 4) == 58)
  #expect(RingGeometry.radius(count: 8) == 66)
}

@Test func magnification() {
  let angles = (0..<8).map { Double.pi / 2 - Double($0) * .pi / 4 }, r = RingGeometry.radius(count: 8)
  let at = RingGeometry.scales(pointerOffset: CGVector(dx: 0, dy: r), angles: angles, radius: r)
  #expect(abs(at[0] - 1.45) < 0.001)
  #expect(abs(at[1] - 1.15) < 0.001)
  #expect(abs(at[7] - 1.15) < 0.001)
  #expect(at[2] == 1)
  #expect(RingGeometry.scales(pointerOffset: CGVector(dx: 0, dy: 10), angles: angles, radius: r).allSatisfy { $0 == 1 })
  let half = RingGeometry.scales(pointerOffset: CGVector(dx: 0, dy: (r + RingGeometry.deadZone) / 2), angles: angles, radius: r)
  #expect(abs(half[0] - 1.225) < 0.001)
}

@Test func magnifiedBubbleMovesOutward() {
  let c = RingGeometry.center(angle: .pi / 2, radius: 60, diameter: 50, scale: 1.4)
  #expect(abs(c.dx) < 0.001)
  #expect(abs(c.dy - 70) < 0.001)
}

@Test func panelFitsEveryMagnifiedRing() {
  for n in 1...8 {
    let d = RingGeometry.restingDiameter(count: n), r = RingGeometry.radius(count: n)
    let reach = r + (RingGeometry.peakScale - 1) * d / 2 + RingGeometry.peakScale * d / 2
    #expect(RingGeometry.panelSide >= 2 * reach)
  }
}

/// A pointer resting on a boundary must not flip the selection back and forth (each flip is a haptic tick).
@Test func selectionHasHysteresisBetweenBubbles() {
  let angles = [Double.pi / 2, 0, -Double.pi / 2, Double.pi]  // top, right, bottom, left
  var tracker = SelectionTracker(angles: angles)
  func at(_ degreesFromTop: Double, _ distance: CGFloat = 60) -> Int? {
    let a = (90 - degreesFromTop) * .pi / 180
    return tracker.update(pointerOffset: CGVector(dx: distance * CGFloat(cos(a)), dy: distance * CGFloat(sin(a))))
  }
  #expect(at(10) == 0)
  for wobble in [44.0, 46, 44, 46.5, 45] { #expect(at(wobble) == 0) }   // jitter around the 45° boundary
  #expect(at(52) == 1)                                                   // clearly past it
  for wobble in [46.0, 44, 46] { #expect(at(wobble) == 1) }
}

@Test func selectionHasHysteresisAtTheCancelZone() {
  var tracker = SelectionTracker(angles: [Double.pi / 2, -Double.pi / 2])
  func up(_ distance: CGFloat) -> Int? { tracker.update(pointerOffset: CGVector(dx: 0, dy: distance)) }
  #expect(up(21) == nil)
  #expect(up(23) == nil)     // must clearly leave the cancel zone
  #expect(up(27) == 0)
  #expect(up(21) == 0)       // wobbling back across 22 keeps it
  #expect(up(17) == nil)     // clearly back in the centre: cancel
}

@Test func guardedBubbleHasHysteresisToo() {
  let placed = placeBubbles([.trash, .airdrop]), angles = placed.map(\.angle)
  let trash = placed.firstIndex { $0.bubble == .trash }!
  var tracker = SelectionTracker(angles: angles, guarded: [trash], guardReach: 40)
  func at(_ degreesFromTop: Double, _ distance: CGFloat) -> Int? {
    let a = (90 - degreesFromTop) * .pi / 180
    return tracker.update(pointerOffset: CGVector(dx: distance * CGFloat(cos(a)), dy: distance * CGFloat(sin(a))))
  }
  #expect(at(0, 39) == nil)
  #expect(at(0, 45) == trash)
  #expect(at(0, 38) == trash)      // small slip inward keeps it
  #expect(at(23, 50) == trash)     // just past the 22.5° wedge keeps it
  #expect(at(30, 50) == nil)       // clearly out
  #expect(at(23, 50) == nil)       // and re-entry needs the strict wedge
}

/// Past the outer edge of the (magnified) bubbles counts as outside the ring: release = cancel.
@Test func selectionEndsPastTheRingsOuterEdge() {
  let n = 3, r = RingGeometry.radius(count: n), d = RingGeometry.restingDiameter(count: n)
  let outer = RingGeometry.outerReach(count: n)
  #expect(abs(outer - (r + (RingGeometry.peakScale - 1) * d / 2 + RingGeometry.peakScale * d / 2)) < 0.001)
  var tracker = SelectionTracker(angles: [Double.pi / 2, -Double.pi / 6, -5 * Double.pi / 6], outerReach: outer)
  func up(_ distance: CGFloat) -> Int? { tracker.update(pointerOffset: CGVector(dx: 0, dy: distance)) }
  #expect(up(outer + 10) == nil)      // starting outside: nothing
  #expect(up(outer - 10) == 0)
  #expect(up(outer + 2) == 0)         // a small wobble past the edge keeps it
  #expect(up(outer + 6) == nil)       // clearly outside: cancel
  #expect(up(outer + 2) == nil)       // and re-entry must be clearly inside
  #expect(up(outer - 6) == 0)
}

/// The selected bubble's name hangs off its outer shoulder, like a tab: right half → extends right, left half → left
/// (top and bottom bubbles → right); upper half → top edges aligned, lower half → bottom edges aligned.
@Test func nameLabelHangsOffTheBubblesOuterShoulder() {
  let size = CGSize(width: 80, height: 22), r: CGFloat = 30, tuck = RingGeometry.labelTuck
  func frame(_ degrees: Double, _ c: CGVector) -> CGRect {
    RingGeometry.labelFrame(bubbleCenter: c, bubbleRadius: r, angle: degrees * .pi / 180, size: size)
  }
  #expect(frame(45, CGVector(dx: 50, dy: 50)) == CGRect(x: 50 + r - tuck, y: 50 + r - 22, width: 80, height: 22))
  #expect(frame(90, CGVector(dx: 0, dy: 70)) == CGRect(x: r - tuck, y: 70 + r - 22, width: 80, height: 22))
  #expect(frame(180, CGVector(dx: -70, dy: 0)) == CGRect(x: -70 - r + tuck - 80, y: r - 22, width: 80, height: 22))
  #expect(frame(-90, CGVector(dx: 0, dy: -70)) == CGRect(x: r - tuck, y: -70 - r, width: 80, height: 22))
  #expect(frame(-135, CGVector(dx: -50, dy: -50)) == CGRect(x: -50 - r + tuck - 80, y: -50 - r, width: 80, height: 22))
}

/// Near a screen edge the label switches to the bubble's other side, and is kept on screen whatever happens.
@Test func nameLabelStaysOnScreen() {
  let size = CGSize(width: 80, height: 22), r: CGFloat = 30, tuck = RingGeometry.labelTuck
  let c = CGVector(dx: 70, dy: 0)
  // Room on the right: unchanged.
  let roomy = RingGeometry.labelFrame(bubbleCenter: c, bubbleRadius: r, angle: 0, size: size,
                                      within: CGRect(x: -500, y: -500, width: 1000, height: 1000))
  #expect(roomy.minX == 70 + r - tuck)
  // Screen ends 150 pt right of the ring centre: the tab flips to the bubble's left side.
  let flipped = RingGeometry.labelFrame(bubbleCenter: c, bubbleRadius: r, angle: 0, size: size,
                                        within: CGRect(x: -500, y: -500, width: 650, height: 1000))
  #expect(flipped.maxX == 70 - r + tuck)
  // Screen top 20 pt above the ring centre: pushed down to fit.
  let low = RingGeometry.labelFrame(bubbleCenter: c, bubbleRadius: r, angle: 0, size: size,
                                    within: CGRect(x: -500, y: -500, width: 1000, height: 520))
  #expect(low.maxY == 20)
}
