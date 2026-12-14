import Foundation
import ImageIO

/// The format of an image dragged out of a browser (or another app that offers a file promise instead of a file).
/// With a promised file type, only that counts — a GIF also offers a PNG of its first frame, which isn't what the
/// user dragged. Without one, the image data on the drag: PNG, then JPEG, then TIFF. Nil for anything else (text,
/// links), so dragging those never opens the ring.
public func webImageFormat(promisedType: String?, availableTypes: [String]) -> Format? {
  if let promised = promisedType, !promised.isEmpty {
    switch promised {
    case "public.jpeg": return .jpg
    case "public.png": return .png
    case "public.heic", "public.heif": return .heic
    case "org.webmproject.webp": return .webp
    case "public.tiff": return .tiff
    default: return nil
    }
  }
  if availableTypes.contains("public.png") { return .png }
  if availableTypes.contains("public.jpeg") { return .jpg }
  if availableTypes.contains("public.tiff") { return .tiff }
  return nil
}

/// Kumori's own temporary folders for images received from a browser. They live in the per-user temporary area, so
/// outputs made from them go to Downloads (`hasNoRealLocation`). They are not removed right away — AirDrop may
/// still be reading them — but an hour later, the next time a web image is dropped.
public struct WebImageStore: Sendable {
  public let root: URL

  public init(root: URL = FileManager.default.temporaryDirectory.appending(path: "Kumori-web", directoryHint: .isDirectory)) {
    self.root = root
  }

  /// A new empty folder for one drop.
  public func makeDropFolder() throws -> URL {
    let folder = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }

  /// Writes the image data carried by the drag when the browser didn't deliver its file: "网页图片.png" etc.
  public func writeFallback(_ data: Data, format: Format, in folder: URL) throws -> URL {
    let url = folder.appending(path: "\(L("网页图片", "Web Image")).\(format.rawValue)")
    do {
      try data.write(to: url, options: .withoutOverwriting)
    } catch {
      throw ConversionError.writeFailed(url)
    }
    return url
  }

  /// Removes drop folders last changed more than `olderThan` seconds before `now`.
  public func removeOld(olderThan: TimeInterval = 3600, now: Date = .now) {
    let fm = FileManager.default
    guard let folders = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
    for folder in folders {
      let changed = (try? folder.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
      if changed < now.addingTimeInterval(-olderThan) { try? fm.removeItem(at: folder) }
    }
  }
}

/// Which image data on the drag to fall back to when the browser's file doesn't come: the format the ring's bubbles
/// were chosen for first, so a JPEG never comes back as a PNG (where 转 PNG would then do nothing).
public func fallbackOrder(preferring predicted: Format?) -> [Format] {
  let usual: [Format] = [.png, .jpg, .tiff]
  guard let predicted, usual.contains(predicted) else { return usual }
  return [predicted] + usual.filter { $0 != predicted }
}

/// True when the file a browser delivered is something Kumori can work with: an image extension Kumori routes, and
/// contents ImageIO can actually read (a CDN may hand back an error page under an image name).
public func deliveredImageIsUsable(_ url: URL) -> Bool {
  guard Format.detect(url)?.isImage == true,
        let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return false }
  return CGImageSourceGetCount(source) > 0 && CGImageSourceGetType(source) != nil
}
