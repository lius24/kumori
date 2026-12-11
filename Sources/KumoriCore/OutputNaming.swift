import Foundation

/// Where outputs go when the source sits somewhere the user can't see (see `outputDirectory`).
public var defaultFallbackDirectory: URL {
  FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads")
}

/// The folder an output for `source` goes in: normally the source's own folder. Sources with no real location
/// (inside Photos' library, or a system temporary folder such as a screenshot thumbnail's) send outputs to `fallback`,
/// so Kumori never writes into Photos' private data or somewhere that is cleaned up behind the user's back.
public func outputDirectory(for source: URL, fallback: URL = defaultFallbackDirectory) -> URL {
  hasNoRealLocation(source) ? fallback : source.deletingLastPathComponent()
}

/// True for files in the per-user temporary area (`/var/folders/…`): screenshot thumbnails, images Kumori received
/// from a browser. They vanish on their own, so nothing should be written next to them, trashed, zipped or linked.
public func isTemporaryItem(_ url: URL) -> Bool {
  let path = url.path
  return path.hasPrefix("/var/folders/") || path.hasPrefix("/private/var/folders/")
}

/// Places the user can't see or keep: Photos' library and the temporary area.
public func hasNoRealLocation(_ url: URL) -> Bool {
  isInsidePhotosLibrary(url) || isTemporaryItem(url)
}

/// True for files inside a Photos library package — Photos' private data, never to be written or trashed.
public func isInsidePhotosLibrary(_ url: URL) -> Bool {
  url.pathComponents.contains { $0.lowercased().hasSuffix(".photoslibrary") }
}

/// Output next to `source` with a new extension; adds " 2", " 3", … Finder-style when taken. Never overwrites.
public func uniqueOutputURL(for source: URL, fileExtension: String, fallbackDirectory: URL = defaultFallbackDirectory,
                            isTaken: (URL) -> Bool) -> URL {
  let dir = outputDirectory(for: source, fallback: fallbackDirectory)
  let stem = source.deletingPathExtension().lastPathComponent
  var n = 1
  while true {
    let name = n == 1 ? stem : "\(stem) \(n)"
    let candidate = dir.appending(path: name).appendingPathExtension(fileExtension)
    if !isTaken(candidate) { return candidate }
    n += 1
  }
}

/// Unique outputs for a batch, so two sources with the same stem never get the same output.
/// Names are compared case-insensitively, like the default APFS volume does.
public func plannedOutputs(for sources: [URL], fileExtension: String, fallbackDirectory: URL = defaultFallbackDirectory,
                           isTaken: (URL) -> Bool) -> [URL] {
  var reserved = Set<String>()
  return sources.map { src in
    let url = uniqueOutputURL(for: src, fileExtension: fileExtension, fallbackDirectory: fallbackDirectory) { isTaken($0) || reserved.contains($0.path.lowercased()) }
    reserved.insert(url.path.lowercased())
    return url
  }
}

/// A hidden temporary file next to `destination` (same volume, so the final rename is atomic).
public func temporarySibling(of destination: URL) -> URL {
  destination.deletingLastPathComponent().appending(path: ".kumori-\(UUID().uuidString).\(destination.pathExtension)")
}

/// Moves `temp` to `destination` without ever replacing an existing file — the check happens atomically at
/// rename time (RENAME_EXCL). If the name is taken by then, uses "name 2.ext", "name 3.ext", … Returns the final URL.
/// On failure the temporary file is removed.
public func commitExclusive(_ temp: URL, to destination: URL) throws -> URL {
  do {
    return try moveExclusive(temp, to: destination)
  } catch {
    try? FileManager.default.removeItem(at: temp)
    throw error
  }
}

/// Moves a file or folder to `destination` (same volume) without ever replacing anything: atomic RENAME_EXCL,
/// stepping to "name 2", "name 3", … when taken. Numbers already in the name are kept as they are
/// ("Invoice 2024.pdf" → "Invoice 2024 2.pdf"); folders never get an extension split off. Never deletes `source`.
public func moveExclusive(_ source: URL, to destination: URL) throws -> URL {
  let isFolder = (try? source.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
  let dir = destination.deletingLastPathComponent(), name = destination.lastPathComponent
  let ext = isFolder ? "" : destination.pathExtension
  let stem = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
  var candidate = destination
  var n = 1
  while true {
    if renamex_np(source.path, candidate.path, UInt32(RENAME_EXCL)) == 0 { return candidate }
    guard errno == EEXIST else { throw errno == EXDEV ? ConversionError.crossVolume : ConversionError.writeFailed(candidate) }
    n += 1
    candidate = dir.appending(path: ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)")
  }
}

/// Like `moveExclusive`, but also across volumes: when the rename can't cross (EXDEV), the item is first moved
/// (copied, then removed) next to the destination under a temporary name, then renamed exclusively there.
/// `rename` is `moveExclusive` (tests inject a cross-volume failure).
public func relocateExclusive(_ source: URL, to destination: URL,
                              rename: (URL, URL) throws -> URL = moveExclusive) throws -> URL {
  do {
    return try rename(source, destination)
  } catch ConversionError.crossVolume {
    let temp = temporarySibling(of: destination)
    try FileManager.default.moveItem(at: source, to: temp)
    do {
      return try rename(temp, destination)
    } catch {
      try? FileManager.default.moveItem(at: temp, to: source)  // best effort: leave it where it was
      throw error
    }
  }
}

/// Where 压缩为 zip writes, Finder-style: one item → "<its full name>.zip" next to it ("a.txt.zip", "Fold.zip");
/// several → "归档.zip" next to the first. Adds " 2", " 3", … when taken.
public func zipDestination(for items: [URL], isTaken: (URL) -> Bool) -> URL {
  let dir = items[0].deletingLastPathComponent()
  let stem = items.count == 1 ? items[0].lastPathComponent : L("归档", "Archive")
  var n = 1
  while true {
    let candidate = dir.appending(path: (n == 1 ? stem : "\(stem) \(n)") + ".zip")
    if !isTaken(candidate) { return candidate }
    n += 1
  }
}

/// 复制路径: one full path per line, as is (no quoting or escaping).
public func copyPathsText(_ urls: [URL]) -> String {
  urls.map(\.path).joined(separator: "\n")
}

/// Default name for the merged PDF: "IMG_2041 等 4 个文件.pdf".
public func mergeDefaultName(first: URL, fileCount: Int) -> String {
  let stem = first.deletingPathExtension().lastPathComponent
  return L("\(stem) 等 \(fileCount) 个文件.pdf", "\(stem) and \(fileCount - 1) more.pdf")
}

/// Default `isTaken` for real use.
public func fileExists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
