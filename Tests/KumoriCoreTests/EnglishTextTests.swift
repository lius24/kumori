import Foundation
import Testing
@testable import KumoriCore

/// The English side of every KumoriCore text (the Chinese side is pinned by the `.chinese` tests next to the code).
@Suite(.english) struct EnglishText {
  @Test func menuTitles() {
    #expect(BubbleKind.allCases.map(\.menuTitle) == ["Convert to JPG", "Convert to PNG", "Convert to HEIC",
      "Convert to WebP", "Convert to PDF", "Copy Text", "Copy as Image", "Compress to Zip", "Copy Path", "AirDrop",
      "Move to Trash"])
  }

  @Test func bubbleNames() {
    #expect(Bubble.recognizeText.title == "Copy Text")
    #expect(Bubble.copyImage.title == "Copy as Image")
    #expect(Bubble.zip.title == "Compress to Zip")
    #expect(Bubble.copyPath.title == "Copy Path")
    #expect(Bubble.trash.title == "Move to Trash")
    #expect(Bubble.convert(.png).title == "PNG")
    #expect(Target.allCases.map(\.subtitle) == ["Most compatible", "Lossless", "Smaller", "Smallest", "Document"])
  }

  @Test func overflowHint() {
    #expect(KumoriCore.overflowHint(disabled: [], webpAvailable: true)
      == "Too many bubbles for an image drag; these hide first: Convert to HEIC, Convert to WebP, Copy Path")
  }

  @Test func mergeTexts() {
    #expect(PaperSize.allCases.map(\.title) == ["Letter", "A4", "Original Size"])
    #expect(MergeDocument.ExportMode.allCases.map(\.title) == ["One PDF", "One PDF per File"])
    #expect(mergeSubtitle(pages: 5, files: 3) == "5 pages · from 3 files")
    #expect(mergeSubtitle(pages: 1, files: 1) == "1 page · from 1 file")
  }

  @Test func fileNames() {
    let none: (URL) -> Bool = { _ in false }
    #expect(zipDestination(for: [URL(filePath: "/x/a"), URL(filePath: "/y/b")], isTaken: none)
      == URL(filePath: "/x/Archive.zip"))
    #expect(zipDestination(for: [URL(filePath: "/x/a"), URL(filePath: "/x/b")],
                           isTaken: { $0.lastPathComponent == "Archive.zip" }) == URL(filePath: "/x/Archive 2.zip"))
    let src = URL(filePath: "/x/IMG_2041.HEIC")
    #expect(mergeDefaultName(first: src, fileCount: 4) == "IMG_2041 and 3 more.pdf")
    #expect(mergeDefaultName(first: src, fileCount: 2) == "IMG_2041 and 1 more.pdf")
  }

  @Test func webImageName() throws {
    let store = WebImageStore(root: Fixtures.tempDir("web-en"))
    let file = try store.writeFallback(Data([1]), format: .png, in: try store.makeDropFolder())
    #expect(file.lastPathComponent == "Web Image.png")
  }

  @Test func failureSummaryText() {
    let a = URL(filePath: "/x/a.png"), b = URL(filePath: "/x/b.png"), c = URL(filePath: "/x/c.png")
    #expect(failureSummary([FileFailure(url: a, reason: "broken")]) == "a.png: broken")
    #expect(failureSummary([FileFailure(url: a, reason: "broken"), FileFailure(url: b, reason: "x"),
                            FileFailure(url: c, reason: "y")]) == "a.png and 2 more: broken")
  }

  @Test func errorTexts() {
    #expect(ConversionError.unreadable(URL(filePath: "/x/a.png")).localizedDescription
      == "Couldn't read the file; it may be damaged or in an unsupported format")
    #expect(ConversionError.noText.localizedDescription == "No text found")
  }
}

/// The Chinese merge subtitle, through the same function the window uses.
@Test(.chinese) func mergeSubtitleChinese() {
  #expect(mergeSubtitle(pages: 5, files: 3) == "5 页 · 来自 3 个文件")
}
