import Foundation
import Testing
@testable import KumoriCore

private let a = DropInput(url: URL(filePath: "/x/a.HEIC"), format: .heic)
private let b = DropInput(url: URL(filePath: "/x/b.jpg"), format: .jpg)
private let c = DropInput(url: URL(filePath: "/x/c.docx"), format: .docx)
private let p = DropInput(url: URL(filePath: "/x/p.pdf"), format: .pdf)
private let p2 = DropInput(url: URL(filePath: "/x/p2.pdf"), format: .pdf)

@Test func plans() {
  #expect(dropPlan(target: .jpg, inputs: [a, b, c]) == .convertEach(.jpg, [a]))
  #expect(dropPlan(target: .jpg, inputs: [b]) == .nothing)
  #expect(dropPlan(target: .pdf, inputs: [a]) == .singlePDF(a))
  #expect(dropPlan(target: .pdf, inputs: [a, c]) == .merge([a, c]))
  #expect(dropPlan(target: .pdf, inputs: [p, p2]) == .merge([p, p2]))
  #expect(dropPlan(target: .pdf, inputs: [p]) == .nothing)
}

@Test func bubblePlans() {
  let urls = [URL(filePath: "/x/a.HEIC"), URL(filePath: "/x/d.zip"), URL(filePath: "/x/p.pdf")]
  let a = DropInput(url: urls[0], format: .heic), p = DropInput(url: urls[2], format: .pdf)
  #expect(dropPlan(bubble: .convert(.jpg), urls: urls) == .convertEach(.jpg, [a]))
  #expect(dropPlan(bubble: .recognizeText, urls: urls) == .recognizeText([a, p]))
  #expect(dropPlan(bubble: .copyImage, urls: urls) == .copyImages([a]))
  #expect(dropPlan(bubble: .airdrop, urls: urls) == .airdrop(urls))
  #expect(dropPlan(bubble: .trash, urls: urls) == .trash(urls))
  #expect(dropPlan(bubble: .copyImage, urls: [urls[1]]) == .nothing)
  #expect(dropPlan(bubble: .recognizeText, urls: [urls[1]]) == .nothing)
  #expect(dropPlan(bubble: .trash, urls: []) == .nothing)
  #expect(dropPlan(bubble: .airdrop, urls: []) == .nothing)
  #expect(dropPlan(bubble: .trash, urls: [URL(filePath: "/u/Photos Library.photoslibrary/x.jpeg")]) == .nothing)
}

@Test func zipAndCopyPathPlans() {
  let a = URL(filePath: "/x/a.txt"), t = URL(filePath: "/var/folders/T/s.png")
  #expect(dropPlan(bubble: .zip, urls: [a]) == .zip([a]))
  #expect(dropPlan(bubble: .zip, urls: [a, t]) == .nothing)
  #expect(dropPlan(bubble: .copyPath, urls: [a]) == .copyPaths([a]))
  #expect(dropPlan(bubble: .copyPath, urls: []) == .nothing)
  #expect(dropPlan(bubble: .trash, urls: [t]) == .nothing)
}
