import Foundation
import Testing
@testable import KumoriCore

private let heic = URL(filePath: "/x/a.HEIC"), jpg = URL(filePath: "/x/b.jpg"), docx = URL(filePath: "/x/c.docx")
private let zip = URL(filePath: "/x/d.zip")
private let photos = URL(filePath: "/u/Pictures/Photos Library.photoslibrary/r/x.jpeg")

@Test func bubblesForOneHEIC() {
  #expect(ringBubbles(urls: [heic], webpAvailable: true, airdropAvailable: true)
    == [.convert(.jpg), .convert(.png), .convert(.pdf), .recognizeText, .copyImage, .zip, .trash, .airdrop])
}

@Test func bubblesForOneJPG() {
  #expect(ringBubbles(urls: [jpg], webpAvailable: true, airdropAvailable: true)
    == [.convert(.png), .convert(.pdf), .recognizeText, .copyImage, .zip, .copyPath, .trash, .airdrop])
}

@Test func bubblesForOtherInputs() {
  #expect(ringBubbles(urls: [docx], webpAvailable: true, airdropAvailable: true) == [.convert(.pdf), .zip, .copyPath, .trash, .airdrop])
  #expect(ringBubbles(urls: [zip], webpAvailable: true, airdropAvailable: true) == [.zip, .copyPath, .trash, .airdrop])
  #expect(ringBubbles(urls: [URL(filePath: "/x/s.pdf")], webpAvailable: true, airdropAvailable: true)
    == [.recognizeText, .zip, .copyPath, .trash, .airdrop])
  #expect(ringBubbles(urls: [photos], webpAvailable: true, airdropAvailable: true)
    == [.convert(.png), .convert(.heic), .convert(.webp), .convert(.pdf), .recognizeText, .copyImage, .airdrop])
  #expect(ringBubbles(urls: [URL(filePath: "/var/folders/xb/T/Shot.png")], webpAvailable: true, airdropAvailable: true)
    == [.convert(.jpg), .convert(.heic), .convert(.webp), .convert(.pdf), .recognizeText, .copyImage, .airdrop])
  #expect(ringBubbles(urls: [], webpAvailable: true, airdropAvailable: true) == [])
}

@Test func webImageBubbles() {
  #expect(ringBubbles(.webImage(.jpg), webpAvailable: true, airdropAvailable: true)
    == [.convert(.png), .convert(.heic), .convert(.webp), .convert(.pdf), .recognizeText, .copyImage, .airdrop])
}

@Test func capAtEightDropsInOrder() {
  #expect(ringBubbles(urls: [heic, jpg], webpAvailable: true, airdropAvailable: true)
    == [.convert(.jpg), .convert(.png), .convert(.pdf), .recognizeText, .copyImage, .zip, .trash, .airdrop])
}

@Test func disabledBubblesAreHidden() {
  #expect(ringBubbles(urls: [docx], webpAvailable: true, airdropAvailable: true, disabled: [.trash, .pdf])
    == [.zip, .copyPath, .airdrop])
  #expect(ringBubbles(urls: [jpg], webpAvailable: true, airdropAvailable: true, disabled: [.heic, .webp]).contains(.copyPath))
}

@Test func onlyTrashLeftShowsNothing() {
  #expect(ringBubbles(urls: [zip], webpAvailable: true, airdropAvailable: true, disabled: [.zip, .copyPath, .airdrop]) == [])
}

@Test(.chinese) func overflowHintText() {
  #expect(overflowHint(disabled: [], webpAvailable: true) == "拖图片时会有气泡放不下，先藏：转 HEIC、转 WebP、复制路径")
  #expect(overflowHint(disabled: [.heic, .webp, .copyPath], webpAvailable: true) == nil)
}

@Test func placementPutsAirDropAtBottomAndTrashBesideIt() {
  let placed = placeBubbles([.convert(.jpg), .convert(.png), .convert(.webp), .convert(.pdf), .recognizeText, .copyImage,
                             .trash, .airdrop])
  func deg(_ b: Bubble) -> Double {  // clockwise from top, 0..<360
    let a = placed.first { $0.bubble == b }!.angle
    return ((90 - a * 180 / .pi).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
  }
  #expect(abs(deg(.airdrop) - 180) < 0.01)
  #expect(abs(deg(.trash) - 135) < 0.01)
  #expect(abs(deg(.convert(.jpg)) - 0) < 0.01)
  #expect(abs(deg(.convert(.webp)) - 90) < 0.01)
  #expect(abs(deg(.convert(.pdf)) - 225) < 0.01)
  #expect(abs(deg(.copyImage) - 315) < 0.01)
  let three = placeBubbles([.convert(.pdf), .trash, .airdrop])  // odd count: no slot exactly at the top
  #expect(three.map(\.bubble) == [.convert(.pdf), .trash, .airdrop])
  #expect(placeBubbles([]).isEmpty)
}

@Test(.chinese) func bubbleCopy() {
  #expect(Bubble.recognizeText.title == "识别文字")
  #expect(Bubble.copyImage.title == "复制为图片")
  #expect(Bubble.airdrop.title == "AirDrop")
  #expect(Bubble.trash.title == "废纸篓")
  #expect(Bubble.convert(.png).title == "PNG")
  #expect(Bubble.convert(.png).subtitle == "无损")
  #expect(Bubble.trash.subtitle == nil)
}

/// 废纸篓 must never be the only bubble: any release away from the centre would trash everything.
@Test func trashNeverAlone() {
  #expect(ringBubbles(urls: [zip], webpAvailable: true, airdropAvailable: false, disabled: [.zip, .copyPath]).isEmpty)
  #expect(ringBubbles(urls: [zip], webpAvailable: true, airdropAvailable: true, trashAvailable: false)
    == [.zip, .copyPath, .airdrop])
  #expect(!ringBubbles(urls: [heic], webpAvailable: true, airdropAvailable: true, trashAvailable: false).contains(.trash))
}

/// With few bubbles 废纸篓 would own a huge sector (half the ring for [trash, airdrop]). It is only selected within
/// 22.5° of its own direction and once the pointer reaches the ring.
@Test func trashNeedsAimAndReach() {
  let placed = placeBubbles([.trash, .airdrop])          // trash at the top, AirDrop at the bottom
  let angles = placed.map(\.angle), trash = placed.firstIndex { $0.bubble == .trash }!
  let radius = RingGeometry.radius(count: 2), d = RingGeometry.restingDiameter(count: 2)
  func pick(_ degreesFromTop: Double, _ distance: CGFloat) -> Int? {
    let a = (90 - degreesFromTop) * .pi / 180
    return RingGeometry.selectedIndex(pointerOffset: CGVector(dx: distance * CGFloat(cos(a)), dy: distance * CGFloat(sin(a))),
                                      angles: angles, guarded: [trash], guardReach: radius - d / 2)
  }
  #expect(pick(0, 30) == nil)            // a small flick up: not far enough
  #expect(pick(10, radius) == trash)     // aimed and reached
  #expect(pick(40, radius) == nil)       // reached, but outside trash's 45° wedge
  #expect(pick(180, 30) != nil)          // AirDrop keeps the normal rule
  #expect(pick(180, 30) != trash)
}
