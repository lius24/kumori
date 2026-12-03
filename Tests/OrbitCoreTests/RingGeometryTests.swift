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
