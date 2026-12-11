import AppKit
import CoreText
import Foundation
import Testing
@testable import KumoriCore

/// White 1200×300 image with black text drawn by CoreText.
private func textImage(_ text: String) -> CGImage {
  let ctx = CGContext(data: nil, width: 1200, height: 300, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  ctx.setFillColor(.white)
  ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 300))
  let font = CTFontCreateWithName("PingFang SC" as CFString, 96, nil)
  let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
    .font: font, .foregroundColor: CGColor.black,
  ]))
  ctx.textPosition = CGPoint(x: 40, y: 110)
  CTLineDraw(line, ctx)
  return ctx.makeImage()!
}

private func input(_ url: URL) -> DropInput { DropInput(url: url, format: Format.detect(url)!) }

@Test func recognizesImageText() async throws {
  let url = Fixtures.tempDir().appending(path: "shot.png")
  Fixtures.write(textImage("Kumori 2026 识别"), to: url, type: .png)
  let text = try await TextRecognizer().text(in: [input(url)])
  #expect(text.contains("Kumori"))
  #expect(text.contains("2026"))
  #expect(text.contains("识别"))
}

@Test func usesPDFTextLayer() async throws {
  let url = Fixtures.tempDir().appending(path: "layer.pdf")
  try WordExporter.renderPaginated(NSAttributedString(string: "Hello PDF layer"), to: url)
  #expect(try await TextRecognizer().text(in: [input(url)]).contains("Hello PDF layer"))
}

@Test func recognizesScannedPDF() async throws {
  let dir = Fixtures.tempDir(), png = dir.appending(path: "scan.png"), pdf = dir.appending(path: "scan.pdf")
  Fixtures.write(textImage("Scan 2026"), to: png, type: .png)
  try PDFMaker.imagePageData(source: png, converter: ImageConverter()).write(to: pdf)
  #expect(try await TextRecognizer().text(in: [input(pdf)]).contains("2026"))
}

@Test func joinsFilesInOrder() async throws {
  let dir = Fixtures.tempDir(), a = dir.appending(path: "a.png"), b = dir.appending(path: "b.png")
  Fixtures.write(textImage("First 111"), to: a, type: .png)
  Fixtures.write(textImage("Second 222"), to: b, type: .png)
  let text = try await TextRecognizer().text(in: [input(a), input(b)])
  let first = try #require(text.range(of: "111")), second = try #require(text.range(of: "222"))
  #expect(first.lowerBound < second.lowerBound)
  #expect(text.contains("\n\n"))
}

@Test func blankImageThrowsNoText() async {
  let url = Fixtures.tempDir().appending(path: "blank.png")
  Fixtures.write(Fixtures.image(width: 400, height: 200, rgba: (1, 1, 1, 1)), to: url, type: .png)
  await #expect(throws: ConversionError.noText) { try await TextRecognizer().text(in: [input(url)]) }
}

@Test func summary() {
  let s = textSummary("ab c\nd")
  #expect(s.characters == 4)
  #expect(s.preview == "ab c d")
  #expect(textSummary(String(repeating: "字", count: 40)).preview == String(repeating: "字", count: 30) + "…")
}

/// M3: one unreadable file doesn't throw away the rest of the batch.
@Test func badFileDoesNotSinkTheBatch() async throws {
  let dir = Fixtures.tempDir(), good = dir.appending(path: "good.png"), bad = dir.appending(path: "bad.png")
  Fixtures.write(textImage("Kumori 2026"), to: good, type: .png)
  try Data("not an image".utf8).write(to: bad)
  let result = try await TextRecognizer().recognize([input(bad), input(good)])
  #expect(result.text.contains("Kumori"))
  #expect(result.failed.map(\.url) == [bad])
}

/// M7: several failures read as one notification line.
@Test(.chinese) func failureSummaryNamesTheFirstAndCounts() {
  let a = URL(filePath: "/x/a.txt"), b = URL(filePath: "/x/b.txt"), c = URL(filePath: "/x/c.txt")
  #expect(failureSummary([FileFailure(url: a, reason: "坏了")]) == "a.txt：坏了")
  #expect(failureSummary([FileFailure(url: a, reason: "坏了"), FileFailure(url: b, reason: "别的"),
                          FileFailure(url: c, reason: "又一个")]) == "a.txt 等 3 个：坏了")
}

/// Review #7: when nothing readable had text but some files couldn't be read, the read error is what's reported.
@Test func readErrorBeatsNoText() async throws {
  let dir = Fixtures.tempDir(), blank = dir.appending(path: "blank.png"), bad = dir.appending(path: "bad.png")
  Fixtures.write(Fixtures.image(width: 40, height: 40), to: blank, type: .png)
  try Data("not an image".utf8).write(to: bad)
  await #expect(throws: ConversionError.unreadable(bad)) {
    try await TextRecognizer().recognize([input(bad), input(blank)])
  }
}
