import Foundation
import PDFKit
import Testing
@testable import KumoriCore

/// Makes a .docx with three paragraphs via the system `textutil`.
private func makeDocx(named name: String) throws -> URL {
  let dir = Fixtures.tempDir("kumori-doc")
  let txt = dir.appending(path: "src.txt"), docx = dir.appending(path: name)
  try "第一段：你好。\n\nKumori 测试段落\n\n第三段：结束。".write(to: txt, atomically: true, encoding: .utf8)
  let p = Process()
  p.executableURL = URL(filePath: "/usr/bin/textutil")
  p.arguments = ["-convert", "docx", "-output", docx.path, txt.path]
  try p.run(); p.waitUntilExit()
  #expect(p.terminationStatus == 0)
  return docx
}

@Test func fallbackProducesText() async throws {
  let src = try makeDocx(named: "报告 \"终稿\".docx")
  let out = src.deletingLastPathComponent().appending(path: "out.pdf")
  try await WordExporter.exportWithSystem(src, to: out)
  let doc = try #require(PDFDocument(url: out))
  #expect(doc.pageCount >= 1)
  #expect(doc.string?.contains("Kumori 测试段落") == true)
}

@Test func unreadableDocumentThrows() async throws {
  let dir = Fixtures.tempDir("kumori-doc"), src = dir.appending(path: "bad.docx")
  try Data([0, 1, 2, 3]).write(to: src)
  await #expect(throws: ConversionError.self) {
    try await WordExporter.exportWithSystem(src, to: dir.appending(path: "bad.pdf"))
  }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["KUMORI_WORD_TESTS"] == "1"))
func wordExport() async throws {
  let src = try makeDocx(named: "报告 \"终稿\".docx")
  let out = src.deletingLastPathComponent().appending(path: "word.pdf")
  let quality = try await WordExporter().exportPDF(src, to: out)
  #expect(quality == .word)
  let doc = try #require(PDFDocument(url: out))
  #expect(doc.string?.contains("Kumori 测试段落") == true)
  let staging = WordExporter.stagingRoot
  let leftovers = (try? FileManager.default.contentsOfDirectory(atPath: staging.path))?.filter { $0.hasPrefix("kumori-") } ?? []
  #expect(leftovers.isEmpty)
}
