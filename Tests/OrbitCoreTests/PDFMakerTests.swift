import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import OrbitCore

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

@Test func paperTitles() {
  #expect(PaperSize.allCases.map(\.title) == ["Letter", "A4", "跟随原尺寸"])
}
