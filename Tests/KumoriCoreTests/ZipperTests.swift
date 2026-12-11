import Foundation
import Testing
@testable import KumoriCore

/// Unpacks `zip` with ditto and returns every file under the result as "relative/path" → contents.
private func unzip(_ zip: URL) throws -> [String: String] {
  let out = Fixtures.tempDir("unzip")
  let p = Process()
  p.executableURL = URL(filePath: "/usr/bin/ditto")
  p.arguments = ["-x", "-k", zip.path, out.path]
  try p.run()
  p.waitUntilExit()
  #expect(p.terminationStatus == 0)
  var files: [String: String] = [:]
  let root = out.resolvingSymlinksInPath().path + "/"
  for case let url as URL in FileManager.default.enumerator(at: out, includingPropertiesForKeys: nil)! {
    var isDir: ObjCBool = false
    FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
    if isDir.boolValue { continue }
    let rel = url.resolvingSymlinksInPath().path.replacingOccurrences(of: root, with: "")
    files[rel] = try String(contentsOf: url, encoding: .utf8)
  }
  return files
}

private func write(_ text: String, _ url: URL) throws {
  try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
  try text.write(to: url, atomically: true, encoding: .utf8)
}

private func leftovers(_ dir: URL) throws -> [String] {
  try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix(".kumori-") }
}

@Test func zipSingleFolderKeepsParent() throws {
  let dir = Fixtures.tempDir()
  try write("inner", dir.appending(path: "Fold/inner.txt"))
  let folder = dir.appending(path: "Fold", directoryHint: .isDirectory)
  let out = try Zipper.zip([folder], to: zipDestination(for: [folder], isTaken: fileExists))
  #expect(out.lastPathComponent == "Fold.zip")
  #expect(try unzip(out) == ["Fold/inner.txt": "inner"])
  #expect(try leftovers(dir).isEmpty)
}

@Test(.chinese) func zipSeveralItemsAtTopLevel() throws {
  let dir = Fixtures.tempDir()
  try write("a", dir.appending(path: "a.txt"))
  try write("b", dir.appending(path: "Sub/b.txt"))
  let items = [dir.appending(path: "a.txt"), dir.appending(path: "Sub", directoryHint: .isDirectory)]
  let out = try Zipper.zip(items, to: zipDestination(for: items, isTaken: fileExists))
  #expect(out.lastPathComponent == "归档.zip")
  #expect(try unzip(out) == ["a.txt": "a", "Sub/b.txt": "b"])
  #expect(try leftovers(dir).isEmpty)
}

@Test func zipKeepsSameNamedItems() throws {
  let dir = Fixtures.tempDir()
  try write("one", dir.appending(path: "d1/x.txt"))
  try write("two", dir.appending(path: "d2/x.txt"))
  let items = [dir.appending(path: "d1/x.txt"), dir.appending(path: "d2/x.txt")]
  let out = try Zipper.zip(items, to: dir.appending(path: "归档.zip"))
  #expect(try unzip(out) == ["x.txt": "one", "x 2.txt": "two"])
}

@Test func zipNeverOverwrites() throws {
  let dir = Fixtures.tempDir()
  try write("a", dir.appending(path: "a.txt"))
  try write("b", dir.appending(path: "b.txt"))
  try write("old", dir.appending(path: "归档.zip"))
  let items = [dir.appending(path: "a.txt"), dir.appending(path: "b.txt")]
  let out = try Zipper.zip(items, to: dir.appending(path: "归档.zip"))   // name taken by the time it is written
  #expect(out.lastPathComponent == "归档 2.zip")
  #expect(try String(contentsOf: dir.appending(path: "归档.zip"), encoding: .utf8) == "old")
  #expect(try unzip(out) == ["a.txt": "a", "b.txt": "b"])
  #expect(try leftovers(dir).isEmpty)
}

private func setLocked(_ url: URL, _ locked: Bool) throws {
  try FileManager.default.setAttributes([.immutable: locked], ofItemAtPath: url.path)
}

/// Finder-Locked items (uchg) can't be renamed or removed; zipping them must still work and leave nothing behind.
@Test func zipSeveralWithLockedItems() throws {
  let dir = Fixtures.tempDir()
  try write("a", dir.appending(path: "a.txt"))
  try write("c", dir.appending(path: "Sub/c.txt"))
  try setLocked(dir.appending(path: "a.txt"), true)
  try setLocked(dir.appending(path: "Sub/c.txt"), true)
  defer {
    try? setLocked(dir.appending(path: "a.txt"), false)
    try? setLocked(dir.appending(path: "Sub/c.txt"), false)
  }
  let items = [dir.appending(path: "a.txt"), dir.appending(path: "Sub", directoryHint: .isDirectory)]
  let out = try Zipper.zip(items, to: dir.appending(path: "归档.zip"))
  #expect(try unzip(out) == ["a.txt": "a", "Sub/c.txt": "c"])
  #expect(try leftovers(dir).isEmpty)
  #expect(try leftovers(dir.appending(path: "Sub")).isEmpty)
}

/// A folder and a file inside it, child first (Finder search results): staging must not land inside the folder,
/// or copying the folder would copy into itself.
@Test func zipFolderWithItsOwnChild() throws {
  let dir = Fixtures.tempDir()
  try write("a", dir.appending(path: "X/a.txt"))
  let folder = dir.appending(path: "X", directoryHint: .isDirectory)
  let items = [folder.appending(path: "a.txt"), folder]
  let out = try Zipper.zip(items, to: zipDestination(for: items, isTaken: fileExists))
  #expect(try unzip(out) == ["a.txt": "a", "X/a.txt": "a"])
  #expect(try leftovers(folder).isEmpty)
}

@Test func removeTreeClearsLocks() throws {
  let dir = Fixtures.tempDir()
  try write("c", dir.appending(path: "Sub/c.txt"))
  try setLocked(dir.appending(path: "Sub/c.txt"), true)
  try setLocked(dir.appending(path: "Sub"), true)
  removeTree(dir)
  #expect(!FileManager.default.fileExists(atPath: dir.path))
}
