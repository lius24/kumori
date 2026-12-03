import Foundation

/// Output next to `source` with a new extension; adds " 2", " 3", … Finder-style when taken. Never overwrites.
public func uniqueOutputURL(for source: URL, fileExtension: String, isTaken: (URL) -> Bool) -> URL {
  let dir = source.deletingLastPathComponent()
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
public func plannedOutputs(for sources: [URL], fileExtension: String, isTaken: (URL) -> Bool) -> [URL] {
  var reserved = Set<String>()
  return sources.map { src in
    let url = uniqueOutputURL(for: src, fileExtension: fileExtension) { isTaken($0) || reserved.contains($0.path) }
    reserved.insert(url.path)
    return url
  }
}

/// Default name for the merged PDF: "IMG_2041 等 4 个文件.pdf".
public func mergeDefaultName(first: URL, fileCount: Int) -> String {
  "\(first.deletingPathExtension().lastPathComponent) 等 \(fileCount) 个文件.pdf"
}

/// Default `isTaken` for real use.
public func fileExists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
