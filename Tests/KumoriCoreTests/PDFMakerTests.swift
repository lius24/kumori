import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import KumoriCore

/// Image XObjects on a page: (pixel width, filter name).
private func imageXObjects(_ page: PDFPage) -> [(Int, String)] {
  guard let dict = page.pageRef?.dictionary else { return [] }
  var res: CGPDFDictionaryRef?, xo: CGPDFDictionaryRef?
  guard CGPDFDictionaryGetDictionary(dict, "Resources", &res), let res,
        CGPDFDictionaryGetDictionary(res, "XObject", &xo), let xo else { return [] }
  var out: [(Int, String)] = []
  CGPDFDictionaryApplyBlock(xo, { _, obj, _ in
    var stream: CGPDFStreamRef?
    guard CGPDFObjectGetValue(obj, .stream, &stream), let stream, let sd = CGPDFStreamGetDictionary(stream) else { return true }
    var w: CGPDFInteger = 0
    var name: UnsafePointer<CChar>?
    CGPDFDictionaryGetInteger(sd, "Width", &w)
    CGPDFDictionaryGetName(sd, "Filter", &name)
    out.append((w, name.map { String(cString: $0) } ?? ""))
    return true
  }, nil)
  return out
}

private func size(_ page: PDFPage) -> CGSize { page.bounds(for: .mediaBox).size }
private func close(_ a: CGSize, _ w: CGFloat, _ h: CGFloat) -> Bool { abs(a.width - w) < 0.01 && abs(a.height - h) < 0.01 }

@Test func landscapePhotoOnLetter() throws {
  let page = try PDFMaker.imagePage(Fixtures.image(width: 4032, height: 3024), paper: .letter)
  #expect(close(size(page), 792, 612))
  let images = imageXObjects(page)
  #expect(images.count == 1)
  #expect(images.allSatisfy { $0.0 <= 3300 && $0.1 == "DCTDecode" })
}

@Test func portraitOnA4() throws {
  let page = try PDFMaker.imagePage(Fixtures.image(width: 1000, height: 2000), paper: .a4)
  #expect(close(size(page), 595.28, 841.89))
}

@Test func originalAspect() throws {
  let page = try PDFMaker.imagePage(Fixtures.image(width: 2000, height: 1000), paper: .original)
  #expect(close(size(page), 792, 396))
}

@Test func singleImagePDF() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "p.png"), out = dir.appending(path: "p.pdf")
  Fixtures.write(Fixtures.image(width: 300, height: 400), to: src, type: .png)
  try PDFMaker.writeImagePDF(source: src, destination: out, converter: ImageConverter())
  let doc = try #require(PDFDocument(url: out))
  #expect(doc.pageCount == 1)
  #expect(close(size(doc.page(at: 0)!), 612, 792))
}

@Test func fitDocPageToA4() throws {
  let letterPage = try PDFMaker.imagePage(Fixtures.image(width: 612, height: 792), paper: .letter)
  #expect(close(size(PDFMaker.fittedPage(letterPage, paper: .a4)), 595.28, 841.89))
  #expect(PDFMaker.fittedPage(letterPage, paper: .original) === letterPage)
}

@Test(.chinese) func paperTitles() {
  #expect(PaperSize.allCases.map(\.title) == ["Letter", "A4", "跟随原尺寸"])
}

/// Real-world case: ImageIO decodes HEIC with an alpha channel even when the photo is opaque.
@Test func opaqueHEICEmbedsAsJPEG() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "IMG.HEIC")
  Fixtures.write(Fixtures.image(width: 1200, height: 900), to: src, type: .heic)
  let (image, _) = try ImageConverter().uprightImage(from: src)
  let page = try PDFMaker.imagePage(image, paper: .letter)
  let images = imageXObjects(page)
  #expect(!images.isEmpty)
  #expect(images.allSatisfy { $0.1 == "DCTDecode" })
}

/// Background-safe variant used by the merge window: returns PDF bytes (Sendable), not PDFKit objects.
@Test func imagePageDataIsOnePageAtOriginalAspect() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "w.png")
  Fixtures.write(Fixtures.image(width: 2000, height: 1000), to: src, type: .png)
  let data = try PDFMaker.imagePageData(source: src, converter: ImageConverter())
  let doc = try #require(PDFDocument(data: data))
  #expect(doc.pageCount == 1)
  #expect(close(size(doc.page(at: 0)!), 792, 396))
}

/// A page cropped in Preview must stay cropped: fitting uses the cropBox, not the mediaBox.
@Test func fittingRespectsCropBox() throws {
  let page = try PDFMaker.renderPage(size: CGSize(width: 612, height: 792)) { ctx in
    ctx.setFillColor(.black); ctx.fill(CGRect(x: 0, y: 0, width: 612, height: 792))
  }
  page.setBounds(CGRect(x: 0, y: 0, width: 400, height: 200), for: .cropBox)   // landscape crop of a portrait page
  #expect(close(size(PDFMaker.fittedPage(page, paper: .letter)), 792, 612))
}

/// Which quadrants are dark (TL, TR, BL, BR) on the page as a viewer shows it (rotation applied).
private func quadrants(_ page: PDFPage) -> [Bool] {
  let cg = page.thumbnail(of: NSSize(width: 200, height: 200), for: .cropBox)
    .cgImage(forProposedRect: nil, context: nil, hints: nil)!
  let w = cg.width, h = cg.height
  let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
  let px = ctx.data!.assumingMemoryBound(to: UInt8.self)
  func dark(_ x: Int, _ yFromTop: Int) -> Bool { px[(yFromTop * w + x) * 4] < 128 }
  return [dark(w / 4, h / 4), dark(3 * w / 4, h / 4), dark(w / 4, 3 * h / 4), dark(3 * w / 4, 3 * h / 4)]
}

/// Rotated pages (common in scans) must survive fitting onto paper: same orientation as in a viewer, not blank.
@Test(arguments: [90, 180, 270])
func fittingKeepsRotatedPagesUpright(rotation: Int) throws {
  let page = try PDFMaker.renderPage(size: CGSize(width: 400, height: 200)) { ctx in
    ctx.setFillColor(.black); ctx.fill(CGRect(x: 0, y: 0, width: 200, height: 200))   // left half black
  }
  page.rotation = rotation
  let expected = quadrants(page)
  let fitted = PDFMaker.fittedPage(page, paper: .letter)
  #expect(quadrants(fitted) == expected)
  #expect(quadrants(fitted).contains(true))
}
