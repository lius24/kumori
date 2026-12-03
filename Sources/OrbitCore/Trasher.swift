import Foundation

/// Something Orbit moved to the Trash: where it was and where it is now.
public struct TrashedItem: Codable, Equatable, Sendable {
  public let original: URL
  public let trashed: URL

  public init(original: URL, trashed: URL) {
    self.original = original
    self.trashed = trashed
  }
}

/// 废纸篓 and 放回. Nothing inside a Photos library is ever trashed; putting back never replaces anything.
public struct Trasher: Sendable {
  let trashItem: @Sendable (URL) throws -> URL

  /// `trashItem` moves one item to the Trash and returns its new location (tests pass a fake).
  public init(trashItem: @escaping @Sendable (URL) throws -> URL = Trasher.systemTrash) {
    self.trashItem = trashItem
  }

  public static let systemTrash: @Sendable (URL) throws -> URL = { url in
    var resulting: NSURL?
    try FileManager.default.trashItem(at: url, resultingItemURL: &resulting)
    guard let moved = resulting as URL? else { throw ConversionError.writeFailed(url) }
    return moved
  }

  public func trash(_ urls: [URL]) -> (trashed: [TrashedItem], failed: [(URL, Error)]) {
    var trashed: [TrashedItem] = [], failed: [(URL, Error)] = []
    for url in urls {
      guard !isInsidePhotosLibrary(url) else { failed.append((url, ConversionError.insidePhotosLibrary)); continue }
      do { trashed.append(TrashedItem(original: url, trashed: try trashItem(url))) } catch { failed.append((url, error)) }
    }
    return (trashed, failed)
  }

  /// Moves items back to where they were; if that name is taken now, uses "name 2". Returns where each landed.
  public func putBack(_ items: [TrashedItem]) -> (restored: [URL], failed: [(TrashedItem, Error)]) {
    var restored: [URL] = [], failed: [(TrashedItem, Error)] = []
    for item in items {
      guard FileManager.default.fileExists(atPath: item.trashed.path) else {
        failed.append((item, ConversionError.notInTrash)); continue
      }
      do {
        try FileManager.default.createDirectory(at: item.original.deletingLastPathComponent(), withIntermediateDirectories: true)
        restored.append(try moveExclusive(item.trashed, to: item.original))
      } catch {
        failed.append((item, error))
      }
    }
    return (restored, failed)
  }
}
