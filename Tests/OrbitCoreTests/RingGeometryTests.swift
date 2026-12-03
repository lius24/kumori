import CoreGraphics
import Testing
@testable import OrbitCore

@Test func offsets() {
  #expect(abs(RingGeometry.bubbleOffset(index: 0, count: 4).dy - 72) < 0.01)
  #expect(abs(RingGeometry.bubbleOffset(index: 0, count: 4).dx) < 0.01)
  #expect(abs(RingGeometry.bubbleOffset(index: 1, count: 4).dx - 72) < 0.01)
}

@Test func selection() {
  let s: (CGFloat, CGFloat) -> Int? = { RingGeometry.selectedIndex(pointerOffset: CGVector(dx: $0, dy: $1), count: 4) }
  #expect(s(0, 50) == 0); #expect(s(50, 0) == 1); #expect(s(0, -50) == 2); #expect(s(-50, 0) == 3)
  #expect(s(10, 5) == nil)
  #expect(s(40, -35) == 1)
  #expect(s(-30, -40) == 2)
  #expect(RingGeometry.selectedIndex(pointerOffset: CGVector(dx: 0, dy: 50), count: 5) == 0)
  #expect(RingGeometry.selectedIndex(pointerOffset: CGVector(dx: -40, dy: -40), count: 1) == 0)
  #expect(RingGeometry.selectedIndex(pointerOffset: CGVector(dx: 40, dy: 40), count: 0) == nil)
}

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
