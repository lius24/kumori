import Foundation
import Testing
@testable import KumoriCore

@Test(.chinese) func naming() {
  let src = URL(filePath: "/x/IMG_2041.HEIC")
  #expect(uniqueOutputURL(for: src, fileExtension: "jpg") { _ in false }.path == "/x/IMG_2041.jpg")
  let taken: Set = ["/x/IMG_2041.jpg", "/x/IMG_2041 2.jpg"]
  #expect(uniqueOutputURL(for: src, fileExtension: "jpg") { taken.contains($0.path) }.path == "/x/IMG_2041 3.jpg")
  #expect(uniqueOutputURL(for: URL(filePath: "/x/报告 \"终稿\".docx"), fileExtension: "pdf") { _ in false }.path == "/x/报告 \"终稿\".pdf")
  #expect(mergeDefaultName(first: src, fileCount: 4) == "IMG_2041 等 4 个文件.pdf")
}

@Test func batchOutputsDoNotCollide() {
  let out = plannedOutputs(for: [URL(filePath: "/x/a.HEIC"), URL(filePath: "/x/a.png")], fileExtension: "jpg") { _ in false }
  #expect(out.map(\.path) == ["/x/a.jpg", "/x/a 2.jpg"])
}

@Test func reservationIgnoresCase() {
  // APFS is case-insensitive by default: Scan.jpg and scan.jpg are the same file.
  let out = plannedOutputs(for: [URL(filePath: "/x/Scan.HEIC"), URL(filePath: "/x/scan.png")], fileExtension: "jpg") { _ in false }
  #expect(out.map(\.path) == ["/x/Scan.jpg", "/x/scan 2.jpg"])
}

@Test func commitNeverReplacesExistingFile() throws {
  let dir = Fixtures.tempDir()
  let existing = dir.appending(path: "a.jpg"), temp = dir.appending(path: ".tmp-new")
  try Data("old".utf8).write(to: existing)
  try Data("new".utf8).write(to: temp)
  let final = try commitExclusive(temp, to: existing)
  #expect(final.lastPathComponent == "a 2.jpg")
  #expect(try String(contentsOf: existing, encoding: .utf8) == "old")
  #expect(try String(contentsOf: final, encoding: .utf8) == "new")
  #expect(!FileManager.default.fileExists(atPath: temp.path))
}

/// Files dragged out of Photos live inside the library package; writing "next to" them would
/// put outputs where the user can't see them — and inside Photos' private database. Those go to the fallback folder.
@Test func hiddenSourcesWriteToFallbackFolder() {
  let downloads = URL(filePath: "/Users/u/Downloads")
  let photos = URL(filePath: "/Users/u/Pictures/Photos Library.photoslibrary/resources/derivatives/A/X_1_105_c.jpeg")
  #expect(outputDirectory(for: photos, fallback: downloads) == downloads)
  #expect(outputDirectory(for: URL(filePath: "/Users/u/Documents/IMG_1.HEIC"), fallback: downloads).path == "/Users/u/Documents")
  #expect(uniqueOutputURL(for: photos, fileExtension: "png", fallbackDirectory: downloads) { _ in false }.path
          == "/Users/u/Downloads/X_1_105_c.png")
}

@Test func temporaryItemsAreDetected() {
  #expect(isTemporaryItem(URL(filePath: "/var/folders/xb/0v/T/TemporaryItems/NSIRD_screencaptureui_1P5aMy/Screenshot.png")))
  #expect(isTemporaryItem(URL(filePath: "/private/var/folders/xb/0v/T/x.png")))
  #expect(isTemporaryItem(FileManager.default.temporaryDirectory.appending(path: "Kumori-web/a/b.jpeg")))
  #expect(!isTemporaryItem(URL(filePath: "/Users/me/var/folders/a.png")))
  #expect(!isTemporaryItem(URL(filePath: "/Users/me/Desktop/a.png")))
}

@Test func temporarySourcesGoToFallback() {
  let dl = URL(filePath: "/dl")
  #expect(outputDirectory(for: URL(filePath: "/var/folders/xb/T/s.png"), fallback: dl) == dl)
  #expect(uniqueOutputURL(for: URL(filePath: "/private/var/folders/xb/T/s.png"), fileExtension: "jpg",
                          fallbackDirectory: dl, isTaken: { _ in false }) == URL(filePath: "/dl/s.jpg"))
  #expect(outputDirectory(for: URL(filePath: "/x/s.png"), fallback: dl) == URL(filePath: "/x/"))
}

@Test(.chinese) func zipDestinationNames() {
  let none: (URL) -> Bool = { _ in false }
  #expect(zipDestination(for: [URL(filePath: "/x/a.txt")], isTaken: none) == URL(filePath: "/x/a.txt.zip"))
  #expect(zipDestination(for: [URL(filePath: "/x/Fold/")], isTaken: none) == URL(filePath: "/x/Fold.zip"))
  #expect(zipDestination(for: [URL(filePath: "/x/a"), URL(filePath: "/y/b")], isTaken: none) == URL(filePath: "/x/归档.zip"))
  #expect(zipDestination(for: [URL(filePath: "/x/a"), URL(filePath: "/x/b")], isTaken: { $0.lastPathComponent == "归档.zip" })
    == URL(filePath: "/x/归档 2.zip"))
}

@Test func copyPathsJoinsLines() {
  #expect(copyPathsText([URL(filePath: "/x/报告 \"终稿\".docx"), URL(filePath: "/y/b")]) == "/x/报告 \"终稿\".docx\n/y/b")
}
