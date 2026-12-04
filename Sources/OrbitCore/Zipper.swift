import Foundation

/// 压缩为 zip, with the system's `ditto` (the same format Finder's 压缩 makes).
public enum Zipper {
  private static let ditto = URL(filePath: "/usr/bin/ditto")

  /// Zips `items` and returns where the archive ended up: `destination`, or "name 2.zip" if that was taken by the
  /// time it was written. Never replaces anything. One item keeps its own folder level (Fold.zip → Fold/…);
  /// several sit at the top level of the archive, same-named ones as "x 2.txt".
  public static func zip(_ items: [URL], to destination: URL) throws -> URL {
    let temp = temporarySibling(of: destination)
    do {
      if items.count == 1 {
        try runTool(ditto, ["-c", "-k", "--sequesterRsrc", "--keepParent", items[0].path, temp.path], name: "ditto")
      } else {
        try zipSeveral(items, to: temp)
      }
    } catch {
      try? FileManager.default.removeItem(at: temp)
      throw error
    }
    return try commitExclusive(temp, to: destination)
  }

  /// Copies the items into a hidden folder beside the archive (APFS clones them, so this is quick and takes no
  /// space) and zips that folder's contents.
  private static func zipSeveral(_ items: [URL], to archive: URL) throws {
    let staging = archive.deletingLastPathComponent().appending(path: ".orbit-\(UUID().uuidString)", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: staging) }
    for item in items {
      let copy = staging.appending(path: ".copy-\(UUID().uuidString)")
      try FileManager.default.copyItem(at: item, to: copy)
      _ = try moveExclusive(copy, to: staging.appending(path: item.lastPathComponent))
    }
    try runTool(ditto, ["-c", "-k", "--sequesterRsrc", staging.path, archive.path], name: "ditto")
  }
}
