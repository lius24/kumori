import Foundation

/// Decides when a change of bubble selection gives a trackpad haptic tick.
///
/// Only arriving on a bubble ticks (from nothing, or from another bubble); leaving a bubble for the cancel zone or
/// outside the ring is silent. Ticks closer together than `minInterval` are dropped, so sweeping quickly across many
/// bubbles gives distinct taps instead of a smeared buzz.
public struct HapticGate {
  /// Shortest gap between two ticks that play. Started at 70 ms (2026-12-15); tune by feel.
  public static let minInterval: TimeInterval = 0.07

  private var lastTick: TimeInterval?

  public init() {}

  /// `time` is any monotonic clock in seconds (e.g. `ProcessInfo.processInfo.systemUptime`).
  public mutating func shouldTick(from old: Int?, to new: Int?, at time: TimeInterval) -> Bool {
    guard let new, new != old else { return false }
    if let lastTick, time - lastTick < Self.minInterval { return false }
    lastTick = time
    return true
  }
}
