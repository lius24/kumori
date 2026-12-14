import Foundation

/// One bubble on the ring: a conversion target or an action.
public enum Bubble: Hashable, Sendable {
  case convert(Target)
  case recognizeText
  case copyImage
  case zip
  case copyPath
  case airdrop
  case trash

  public var title: String {
    switch self {
    case .convert(let t): t.title
    case .recognizeText: L("识别文字", "Copy Text")
    case .copyImage: L("复制为图片", "Copy as Image")
    case .zip: L("压缩为 zip", "Compress to Zip")
    case .copyPath: L("复制路径", "Copy Path")
    case .airdrop: "AirDrop"
    case .trash: L("废纸篓", "Move to Trash")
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

/// What is being dragged: files (Finder, screenshot thumbnail, Photos) or one image out of a web page, which has
/// no file until it is dropped.
public enum DragContent: Equatable, Sendable {
  case files([URL])
  case webImage(Format)
}

/// When a drag would show more than `maxBubbles`, these go first, in this order.
let overflowOrder: [Bubble] = [.convert(.heic), .convert(.webp), .copyPath, .zip]

/// The bubbles for a drag, in fill order (conversions, 识别文字, 复制为图片, zip, 复制路径, 废纸篓, AirDrop), at most
/// `maxBubbles`. Kinds in `disabled` (unticked in the menu) never appear.
/// 废纸篓, zip and 复制路径 need a real location: not for web images, Photos' library or temporary files.
/// 废纸篓 also needs `trashAvailable` (a way to show 放回) and is never the only bubble (any release away from the
/// centre would then trash everything).
public func ringBubbles(_ content: DragContent, webpAvailable: Bool, airdropAvailable: Bool, trashAvailable: Bool = true,
                        disabled: Set<BubbleKind> = []) -> [Bubble] {
  let all = candidateBubbles(content, webpAvailable: webpAvailable, airdropAvailable: airdropAvailable,
                             trashAvailable: trashAvailable).filter { !disabled.contains($0.kind) }
  if all == [.trash] { return [] }
  return capped(all).kept
}

public func ringBubbles(urls: [URL], webpAvailable: Bool, airdropAvailable: Bool, trashAvailable: Bool = true,
                        disabled: Set<BubbleKind> = []) -> [Bubble] {
  ringBubbles(.files(urls), webpAvailable: webpAvailable, airdropAvailable: airdropAvailable,
              trashAvailable: trashAvailable, disabled: disabled)
}

/// Every bubble that applies, before the user's choices and the cap.
func candidateBubbles(_ content: DragContent, webpAvailable: Bool, airdropAvailable: Bool, trashAvailable: Bool) -> [Bubble] {
  let formats: [Format], located: Bool
  switch content {
  case .files(let urls):
    guard !urls.isEmpty else { return [] }
    formats = supportedInputs(urls).map(\.format)
    located = !urls.contains(where: hasNoRealLocation)
  case .webImage(let format):
    formats = [format]
    located = false
  }
  var bubbles = availableTargets(for: formats, webpAvailable: webpAvailable).map(Bubble.convert)
  if formats.contains(where: { $0.isImage || $0 == .pdf }) { bubbles.append(.recognizeText) }
  if formats.contains(where: \.isImage) { bubbles.append(.copyImage) }
  if located { bubbles += [.zip, .copyPath] }
  if located, trashAvailable { bubbles.append(.trash) }
  if airdropAvailable { bubbles.append(.airdrop) }
  return bubbles
}

/// Removes bubbles in `overflowOrder` until at most `maxBubbles` are left.
func capped(_ bubbles: [Bubble]) -> (kept: [Bubble], dropped: [Bubble]) {
  var kept = bubbles, dropped: [Bubble] = []
  for b in overflowOrder where kept.count > maxBubbles && kept.contains(b) {
    kept.removeAll { $0 == b }
    dropped.append(b)
  }
  return (kept, dropped)
}

/// A line for the menu when, with these choices, dragging one image would show more than `maxBubbles`:
/// which bubbles get hidden first. Checks a JPG and a HEIC (they hide different ones). Nil when everything fits.
public func overflowHint(disabled: Set<BubbleKind>, webpAvailable: Bool) -> String? {
  let dropped = Set(["jpg", "heic"].flatMap { ext in
    capped(candidateBubbles(.files([URL(filePath: "/x/a.\(ext)")]), webpAvailable: webpAvailable,
                            airdropAvailable: true, trashAvailable: true).filter { !disabled.contains($0.kind) }).dropped
  })
  guard !dropped.isEmpty else { return nil }
  let names = overflowOrder.filter(dropped.contains).map(\.kind.menuTitle)
  return L("拖图片时会有气泡放不下，先藏：", "Too many bubbles for an image drag; these hide first: ") + names.joined(separator: L("、", ", "))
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
