import Foundation
import PDFKit
import Testing
@testable import KumoriCore

/// Writes an N-page Letter PDF.
private func makePDF(at url: URL, pages: Int) throws {
  let doc = PDFDocument()
  for i in 0..<pages { doc.insert(try PDFMaker.imagePage(Fixtures.image(width: 100, height: 130), paper: .letter), at: i) }
  #expect(doc.write(to: url))
}

/// Stands in for Word: every document becomes a 2-page PDF.
private struct TwoPageExporter: DocumentPDFExporting {
  func exportPDF(_ source: URL, to destination: URL) async throws -> ExportQuality {
    try makePDF(at: destination, pages: 2)
    return .word
  }
}

@MainActor
private func loadedDocument() async throws -> (MergeDocument, URL) {
  let dir = Fixtures.tempDir("kumori-merge")
  let a = dir.appending(path: "a.png"), p = dir.appending(path: "p.pdf"), d = dir.appending(path: "d.docx")
  Fixtures.write(Fixtures.image(width: 400, height: 300), to: a, type: .png)
  try makePDF(at: p, pages: 2)
  try Data("stub".utf8).write(to: d)
  let doc = MergeDocument(inputs: supportedInputs([a, p, d]), documents: TwoPageExporter())
  await doc.load()
  return (doc, dir)
}

@MainActor @Test(.chinese) func loadsInOrder() async throws {
  let (doc, _) = try await loadedDocument()
  #expect(doc.pages.map { $0.source.lastPathComponent } == ["a.png", "p.pdf", "p.pdf", "d.docx", "d.docx"])
  #expect(doc.pages.map(\.sourcePageIndex) == [0, 0, 1, 0, 1])
  #expect(doc.subtitle == "5 页 · 来自 3 个文件")
  #expect(!doc.isBusy)
}

@MainActor @Test(.chinese) func moveRemoveRotate() async throws {
  let (doc, _) = try await loadedDocument()
  doc.move(fromOffsets: [3], toOffset: 0)
  #expect(doc.pages[0].source.lastPathComponent == "d.docx")
  #expect(doc.pages.map { $0.source.lastPathComponent } == ["d.docx", "a.png", "p.pdf", "p.pdf", "d.docx"])
  doc.move(fromOffsets: [0], toOffset: 5)
  #expect(doc.pages.map { $0.source.lastPathComponent } == ["a.png", "p.pdf", "p.pdf", "d.docx", "d.docx"])
  let first = doc.pages[0].id, second = doc.pages[1].id
  doc.rotate(ids: [first], clockwise: true); doc.rotate(ids: [first], clockwise: true)
  doc.rotate(ids: [second], clockwise: false)
  #expect(doc.pages[0].rotation == 180)
  #expect(doc.pages[1].rotation == 270)
  doc.remove(ids: [second])
  #expect(doc.pages.count == 4)
  #expect(doc.subtitle == "4 页 · 来自 3 个文件")
}

@MainActor @Test func exportSingle() async throws {
  let (doc, dir) = try await loadedDocument()
  doc.rotate(ids: [doc.pages[1].id], clockwise: true)
  let out = dir.appending(path: "merged.pdf")
  try doc.exportSingle(to: out)
  let pdf = try #require(PDFDocument(url: out))
  #expect(pdf.pageCount == 5)
  #expect(pdf.page(at: 1)?.rotation == 90)
  let first = try #require(pdf.page(at: 0)).bounds(for: .mediaBox).size
  #expect(abs(first.width - 792) < 0.01 && abs(first.height - 612) < 0.01)   // 400×300 photo → landscape Letter
}

@MainActor @Test func exportPerFile() async throws {
  let (doc, dir) = try await loadedDocument()
  doc.remove(ids: [doc.pages[2].id])                       // p.pdf page 2
  doc.remove(ids: Set(doc.pages.filter { $0.source.pathExtension == "docx" }.map(\.id)))
  let outs = try doc.exportPerFile()
  #expect(outs.map(\.lastPathComponent) == ["a.pdf", "p 2.pdf"])
  #expect(PDFDocument(url: dir.appending(path: "p 2.pdf"))?.pageCount == 1)
  #expect(PDFDocument(url: dir.appending(path: "p.pdf"))?.pageCount == 2)
}

@Test(.chinese) func exportModeTitles() {
  #expect(MergeDocument.ExportMode.allCases.map(\.title) == ["合成一个 PDF", "每个文件各一个 PDF"])
}

@MainActor @Test func hasReadyPagesTracksRemovals() async throws {
  let (doc, _) = try await loadedDocument()
  #expect(doc.hasReadyPages)
  doc.remove(ids: Set(doc.pages.map(\.id)))
  #expect(!doc.hasReadyPages)
}
