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

  /// Copies the items into a private staging folder and zips that folder's contents. The staging folder is the
  /// system's scratch area for the archive's volume (APFS clones the copies, so this is quick and takes no space):
  /// never inside the user's folders, so a dragged folder is never copied into itself and nothing is left beside
  /// their files. Names are made unique up front ("x.txt", "x 2.txt"), so locked items never need renaming.
  private static func zipSeveral(_ items: [URL], to archive: URL) throws {
    let fm = FileManager.default
    let scratch = (try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: archive, create: true))
      ?? fm.temporaryDirectory.appending(path: "Kumori-zip-\(UUID().uuidString)", directoryHint: .isDirectory)
    defer { removeTree(scratch) }
    let staging = scratch.appending(path: "items", directoryHint: .isDirectory)
    try fm.createDirectory(at: staging, withIntermediateDirectories: true)
    for (item, name) in Swift.zip(items, stagedNames(items)) {
      try fm.copyItem(at: item, to: staging.appending(path: name))
    }
    try runTool(ditto, ["-c", "-k", "--sequesterRsrc", staging.path, archive.path], name: "ditto")
  }
}

/// Top-level names inside a several-item archive: each item's own name, with " 2", " 3", … for repeats
/// (case-insensitive, like APFS). Folders never get an extension split off.
func stagedNames(_ items: [URL]) -> [String] {
  var taken = Set<String>()
  return items.map { item in
    let isFolder = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? item.hasDirectoryPath
    let name = item.lastPathComponent
    let ext = isFolder ? "" : item.pathExtension
    let stem = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
    var candidate = name, n = 1
    while taken.contains(candidate.lowercased()) {
      n += 1
      candidate = ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)"
    }
    taken.insert(candidate.lowercased())
    return candidate
  }
}

/// Removes a folder Kumori made, even when it holds Finder-Locked items.
func removeTree(_ url: URL) {
  let fm = FileManager.default
  if let all = fm.enumerator(at: url, includingPropertiesForKeys: nil) {
    for case let item as URL in all { try? fm.setAttributes([.immutable: false], ofItemAtPath: item.path) }
  }
  try? fm.setAttributes([.immutable: false], ofItemAtPath: url.path)
  try? fm.removeItem(at: url)
}
