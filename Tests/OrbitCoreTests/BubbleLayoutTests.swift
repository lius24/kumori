import Foundation
import Testing
@testable import OrbitCore

private let heic = URL(filePath: "/x/a.HEIC"), jpg = URL(filePath: "/x/b.jpg"), docx = URL(filePath: "/x/c.docx")
private let zip = URL(filePath: "/x/d.zip")
private let photos = URL(filePath: "/u/Pictures/Photos Library.photoslibrary/r/x.jpeg")

@Test func bubblesForOneHEIC() {
  #expect(ringBubbles(urls: [heic], webpAvailable: true, airdropAvailable: true)
    == [.convert(.jpg), .convert(.png), .convert(.webp), .convert(.pdf), .recognizeText, .copyImage, .trash, .airdrop])
}

@Test func bubblesForOtherInputs() {
  #expect(ringBubbles(urls: [docx], webpAvailable: true, airdropAvailable: true) == [.convert(.pdf), .trash, .airdrop])
  #expect(ringBubbles(urls: [zip], webpAvailable: true, airdropAvailable: true) == [.trash, .airdrop])
  #expect(ringBubbles(urls: [URL(filePath: "/x/s.pdf")], webpAvailable: true, airdropAvailable: true)
    == [.recognizeText, .trash, .airdrop])
  #expect(ringBubbles(urls: [photos], webpAvailable: true, airdropAvailable: true)
    == [.convert(.png), .convert(.heic), .convert(.webp), .convert(.pdf), .recognizeText, .copyImage, .airdrop])
  #expect(ringBubbles(urls: [zip], webpAvailable: true, airdropAvailable: false) == [.trash])
  #expect(ringBubbles(urls: [], webpAvailable: true, airdropAvailable: true) == [])
}

@Test func capAtEightDropsHEICFirst() {
  let b = ringBubbles(urls: [heic, jpg], webpAvailable: true, airdropAvailable: true)
  #expect(b.count == 8)
  #expect(!b.contains(.convert(.heic)))
  #expect(b.contains(.convert(.webp)))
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

@Test func bubbleCopy() {
  #expect(Bubble.recognizeText.title == "识别文字")
  #expect(Bubble.copyImage.title == "复制为图片")
  #expect(Bubble.airdrop.title == "AirDrop")
  #expect(Bubble.trash.title == "废纸篓")
  #expect(Bubble.convert(.png).title == "PNG")
  #expect(Bubble.convert(.png).subtitle == "无损")
  #expect(Bubble.trash.subtitle == nil)
}
