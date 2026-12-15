import Foundation
import Testing
@testable import KumoriCore

/// Feeds selection changes `(from, to, time)` through one gate and returns which ones ticked.
private func ticks(_ changes: [(Int?, Int?, TimeInterval)]) -> [Bool] {
  var gate = HapticGate()
  return changes.map { gate.shouldTick(from: $0.0, to: $0.1, at: $0.2) }
}

struct HapticGateTests {
  let gap = HapticGate.minInterval

  @Test func enteringABubbleTicks() { #expect(ticks([(nil, 2, 0)]) == [true]) }

  @Test func leavingABubbleIsSilent() { #expect(ticks([(2, nil, 0)]) == [false]) }

  @Test func switchingBubblesTicks() { #expect(ticks([(1, 2, 0)]) == [true]) }

  @Test func noChangeIsSilent() { #expect(ticks([(2, 2, 0)]) == [false]) }

  @Test func ticksCloserThanTheMinimumIntervalAreDropped() {
    #expect(ticks([(nil, 0, 1.0), (0, 1, 1.0 + gap * 0.5), (1, 2, 1.0 + gap * 1.01)]) == [true, false, true])
  }

  /// The interval runs from the last tick that played, not from a dropped one.
  @Test func aDroppedTickDoesNotRestartTheInterval() {
    #expect(ticks([(nil, 0, 1.0), (0, 1, 1.0 + gap * 0.9), (1, 2, 1.0 + gap * 1.1)]) == [true, false, true])
  }

  /// Leaving after the interval has passed must not count as a tick either, or the next arrival would be dropped.
  @Test func leavingDoesNotRestartTheInterval() {
    #expect(ticks([(nil, 0, 1.0), (0, nil, 1.0 + gap * 1.5), (nil, 1, 1.0 + gap * 2.1)]) == [true, false, true])
  }
}
