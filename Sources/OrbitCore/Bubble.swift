import Foundation

/// One bubble on the ring: a conversion target or an action.
public enum Bubble: Hashable, Sendable {
  case convert(Target)
  case recognizeText
  case copyImage
  case airdrop
  case trash

  public var title: String {
    switch self {
    case .convert(let t): t.title
    case .recognizeText: "识别文字"
    case .copyImage: "复制为图片"
    case .airdrop: "AirDrop"
    case .trash: "废纸篓"
    }
  }

  /// Second line shown on a magnified conversion bubble; actions have none.
  public var subtitle: String? {
    if case .convert(let t) = self { return t.subtitle }
    return nil
  }
}

/// Most bubbles the ring shows; with more, directions get too narrow to pick reliably.
public let maxBubbles = 8

/// The bubbles for a drag, in fill order (conversions, 识别文字, 复制为图片, 废纸篓, AirDrop), at most `maxBubbles`.
/// 废纸篓 never appears for files inside a Photos library, when `trashAvailable` is false (no way to show 放回),
/// or as the only bubble (any release away from the centre would then trash everything).
public func ringBubbles(urls: [URL], webpAvailable: Bool, airdropAvailable: Bool, trashAvailable: Bool = true) -> [Bubble] {
  guard !urls.isEmpty else { return [] }
  let formats = supportedInputs(urls).map(\.format)
  var bubbles = availableTargets(for: formats, webpAvailable: webpAvailable).map(Bubble.convert)
  if formats.contains(where: { $0.isImage || $0 == .pdf }) { bubbles.append(.recognizeText) }
  if formats.contains(where: \.isImage) { bubbles.append(.copyImage) }
  if trashAvailable, !urls.contains(where: isInsidePhotosLibrary) { bubbles.append(.trash) }
  if airdropAvailable { bubbles.append(.airdrop) }
  if bubbles == [.trash] { return [] }
  for dropped in [Bubble.convert(.heic), .convert(.webp)] where bubbles.count > maxBubbles {
    bubbles.removeAll { $0 == dropped }
  }
  return bubbles
}

/// A bubble and its direction on the ring, in radians (0 = right, counter-clockwise positive).
public struct PlacedBubble: Equatable, Sendable {
  public let bubble: Bubble
  public let angle: Double
}

/// Layout A: n evenly spaced slots. AirDrop sits at the bottom, 废纸篓 in the slot counter-clockwise next to it;
/// the rest fill the free slots clockwise from the one nearest the top (ties → the counter-clockwise one).
/// Returned clockwise, starting from that first slot.
public func placeBubbles(_ bubbles: [Bubble]) -> [PlacedBubble] {
  let n = bubbles.count
  guard n > 0 else { return [] }
  let spacing = 360 / Double(n)
  let base: Double = bubbles.contains(.airdrop) ? 180 : 0
  // Degrees clockwise from the top, 0..<360.
  let slotDegrees = (0..<n).map { (base + Double($0) * spacing).truncatingRemainder(dividingBy: 360) }

  var assignment = [Int: Bubble]()
  if bubbles.contains(.airdrop) { assignment[0] = .airdrop }
  if bubbles.contains(.trash) { assignment[n - 1] = .trash }

  func distanceToTop(_ d: Double) -> Double { min(d, 360 - d) }
  func nearestTop(_ slots: [Int]) -> Int? {
    slots.min { a, b in
      let da = distanceToTop(slotDegrees[a]), db = distanceToTop(slotDegrees[b])
      if abs(da - db) > 1e-9 { return da < db }
      return slotDegrees[a] > slotDegrees[b]  // tie: the counter-clockwise (left) one first
    }
  }
  let free = (0..<n).filter { assignment[$0] == nil }
  let start = slotDegrees[nearestTop(free) ?? nearestTop(Array(0..<n))!]
  func clockwiseFromStart(_ slot: Int) -> Double { (slotDegrees[slot] - start + 360).truncatingRemainder(dividingBy: 360) }

  let rest = bubbles.filter { $0 != .airdrop && $0 != .trash }
  for (slot, bubble) in zip(free.sorted { clockwiseFromStart($0) < clockwiseFromStart($1) }, rest) {
    assignment[slot] = bubble
  }
  return (0..<n).sorted { clockwiseFromStart($0) < clockwiseFromStart($1) }.map { slot in
    PlacedBubble(bubble: assignment[slot]!, angle: (90 - slotDegrees[slot]) * .pi / 180)
  }
}
