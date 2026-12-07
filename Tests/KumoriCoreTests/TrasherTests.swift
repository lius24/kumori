import Foundation
import Testing
@testable import KumoriCore

/// A stand-in Trash folder, so tests never touch the real Trash.
private func fakeTrasher() -> (Trasher, URL) {
  let trash = Fixtures.tempDir("kumori-fake-trash")
  let trasher = Trasher { url in
    let dest = trash.appending(path: "\(UUID().uuidString)-\(url.lastPathComponent)")
    try FileManager.default.moveItem(at: url, to: dest)
    return dest
  }
  return (trasher, trash)
}

private func write(_ text: String, _ url: URL) throws { try Data(text.utf8).write(to: url) }
private func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

@Test func trashAndPutBack() throws {
  let (trasher, _) = fakeTrasher()
  let file = Fixtures.tempDir().appending(path: "a.txt")
  try write("hello", file)
  let result = trasher.trash([file])
  #expect(result.failed.isEmpty)
  #expect(!FileManager.default.fileExists(atPath: file.path))
  let back = trasher.putBack(result.trashed)
  #expect(back.restored == [file])
  #expect(try read(file) == "hello")
}

@Test func putBackNeverOverwrites() throws {
  let (trasher, _) = fakeTrasher()
  let dir = Fixtures.tempDir(), file = dir.appending(path: "a.txt")
  try write("old", file)
  let trashed = trasher.trash([file]).trashed
  try write("new", file)                                     // something new took the name
  let back = trasher.putBack(trashed)
  #expect(back.restored == [dir.appending(path: "a 2.txt")])
  #expect(try read(file) == "new")
  #expect(try read(dir.appending(path: "a 2.txt")) == "old")
}

@Test func putBackFolder() throws {
  let (trasher, _) = fakeTrasher()
  let dir = Fixtures.tempDir(), folder = dir.appending(path: "Folder", directoryHint: .isDirectory)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try write("x", folder.appending(path: "inside.txt"))
  let trashed = trasher.trash([folder]).trashed
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let back = trasher.putBack(trashed)
  #expect(back.restored.map(\.lastPathComponent) == ["Folder 2"])
  #expect(try read(dir.appending(path: "Folder 2/inside.txt")) == "x")
}

@Test func putBackMissingFails() throws {
  let (trasher, _) = fakeTrasher()
  let file = Fixtures.tempDir().appending(path: "a.txt")
  try write("x", file)
  let trashed = trasher.trash([file]).trashed
  try FileManager.default.removeItem(at: trashed[0].trashed)   // emptied from the Trash
  let back = trasher.putBack(trashed)
  #expect(back.restored.isEmpty)
  #expect(back.failed.count == 1)
  #expect(back.failed.first?.1 as? ConversionError == .notInTrash)
  #expect(!FileManager.default.fileExists(atPath: file.path))
}

@Test func neverTrashesPhotosLibrary() {
  nonisolated(unsafe) var called = false
  let trasher = Trasher { url in called = true; return url }
  let result = trasher.trash([URL(filePath: "/u/Pictures/Photos Library.photoslibrary/r/x.jpeg")])
  #expect(result.trashed.isEmpty)
  #expect(result.failed.count == 1)
  #expect(!called)
}

@Test func moveExclusiveKeepsSourceOnError() throws {
  let src = Fixtures.tempDir().appending(path: "keep.txt")
  try write("keep", src)
  #expect(throws: (any Error).self) { try moveExclusive(src, to: URL(filePath: "/nonexistent-dir-\(UUID())/keep.txt")) }
  #expect(try read(src) == "keep")
}

@Test func trashedItemsRoundTripThroughJSON() throws {
  let items = [TrashedItem(original: URL(filePath: "/a/b.txt"), trashed: URL(filePath: "/t/b.txt"))]
  #expect(try JSONDecoder().decode([TrashedItem].self, from: JSONEncoder().encode(items)) == items)
}

/// Numbers that are part of a name are not counters: "Invoice 2024.pdf" must not come back as "Invoice 2025.pdf".
@Test(arguments: [("Invoice 2024.pdf", "Invoice 2024 2.pdf"), ("IMG 0001.jpg", "IMG 0001 2.jpg"), ("notes", "notes 2")])
func putBackKeepsTheWholeName(name: String, expected: String) throws {
  let (trasher, _) = fakeTrasher()
  let dir = Fixtures.tempDir(), file = dir.appending(path: name)
  try write("mine", file)
  let trashed = trasher.trash([file]).trashed
  try write("other", file)
  #expect(trasher.putBack(trashed).restored.map(\.lastPathComponent) == [expected])
}

@Test(arguments: [("Trip 2019", "Trip 2019 2"), ("v1.2 backup", "v1.2 backup 2")])
func putBackFolderKeepsTheWholeName(name: String, expected: String) throws {
  let (trasher, _) = fakeTrasher()
  let dir = Fixtures.tempDir(), folder = dir.appending(path: name, directoryHint: .isDirectory)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let trashed = trasher.trash([folder]).trashed
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  #expect(trasher.putBack(trashed).restored.map(\.lastPathComponent) == [expected])
}

/// M1: when the Trash is on another volume than the original location, put back still works (move onto the target
/// volume first, then the exclusive rename).
@Test func relocateFallsBackAcrossVolumes() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "trashed.txt"), dest = dir.appending(path: "a.txt")
  try write("hello", src)
  try write("taken", dest)
  var calls = 0
  let landed = try relocateExclusive(src, to: dest) { s, d in
    calls += 1
    if calls == 1 { throw ConversionError.crossVolume }
    return try moveExclusive(s, to: d)
  }
  #expect(landed.lastPathComponent == "a 2.txt")
  #expect(try read(landed) == "hello")
  #expect(try read(dest) == "taken")
  #expect(!FileManager.default.fileExists(atPath: src.path))
  #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() == ["a 2.txt", "a.txt"])  // no temp left
}

/// M2: an old 放回 must not move a different file that later landed at the same Trash path.
@Test func stalePutBackLeavesALaterItemAlone() throws {
  let (trasher, _) = fakeTrasher()
  let file = Fixtures.tempDir().appending(path: "a.txt")
  try write("first", file)
  let item = try #require(trasher.trash([file]).trashed.first)
  #expect(item.fileNumber != nil)
  try FileManager.default.removeItem(at: item.trashed)   // Trash emptied …
  try write("second", item.trashed)                       // … and another item trashed under the same name
  let back = trasher.putBack([item])
  #expect(back.restored.isEmpty)
  #expect(back.failed.count == 1)
  #expect(!FileManager.default.fileExists(atPath: file.path))
  #expect(try read(item.trashed) == "second")
}

/// Notifications posted by older builds (no file number) still put back.
@Test func putBackWithoutFileNumber() throws {
  let (trasher, _) = fakeTrasher()
  let file = Fixtures.tempDir().appending(path: "a.txt")
  try write("x", file)
  let item = try #require(trasher.trash([file]).trashed.first)
  let old = try JSONDecoder().decode([TrashedItem].self, from: Data("""
    [{"original":"\(item.original.absoluteString)","trashed":"\(item.trashed.absoluteString)"}]
    """.utf8))
  #expect(trasher.putBack(old).restored == [file])
}
