import Foundation
import Testing
@testable import OrbitCore

/// A stand-in Trash folder, so tests never touch the real Trash.
private func fakeTrasher() -> (Trasher, URL) {
  let trash = Fixtures.tempDir("orbit-fake-trash")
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
