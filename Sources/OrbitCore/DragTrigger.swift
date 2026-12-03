/// Decides when a mouse drag should open the ring. Pure state machine fed by global mouse/modifier events.
/// Fires at most once per drag, only when:
/// - the drag pasteboard changed since mouse-down (old drags leave stale file URLs behind),
/// - it holds file URLs,
/// - Shift was pressed *during* the drag (Shift already held at mouse-down — e.g. Shift-select then drag — doesn't count
///   until it is released and pressed again).
public struct DragTrigger: Sendable {
  private var active = false
  private var fired = false
  private var armed = false
  private var baseline = 0

  public init() {}

  public mutating func mouseDown(changeCount: Int, shift: Bool) {
    active = true
    fired = false
    armed = !shift
    baseline = changeCount
  }

  /// Call on every drag or modifier event while the button is down. Returns true exactly when the ring should open.
  public mutating func dragged(changeCount: Int, hasFileURLs: Bool, shift: Bool) -> Bool {
    guard active, !fired else { return false }
    guard shift else { armed = true; return false }
    guard armed, changeCount > baseline, hasFileURLs else { return false }
    fired = true
    return true
  }

  public mutating func mouseUp() {
    active = false
  }
}
