import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Remembers the pasteboard's change count when a slow job starts, so its result never overwrites something the
/// user copied in the meantime.
public struct ClipboardGuard: Sendable {
  let changeCount: Int

  public init(_ pasteboard: NSPasteboard) {
    changeCount = pasteboard.changeCount
  }

  /// True if nobody but Kumori wrote since the job started. `lastOwnWrite` is the change count right after Kumori's
  /// most recent clipboard write (another job finishing first must not count as the user copying something).
  public func isUntouched(_ pasteboard: NSPasteboard, lastOwnWrite: Int? = nil) -> Bool {
    pasteboard.changeCount == changeCount || pasteboard.changeCount == lastOwnWrite
  }
}

/// 复制为图片: puts the images themselves (not file references) on a pasteboard, upright, as PNG — for chat apps
/// and browsers — and TIFF for older Cocoa apps. Only the PNG is kept in memory; TIFF (uncompressed, often 10× the
/// size) is made from it only if an app actually asks for TIFF.
public enum ImageClipboard {
  /// An encoded image, ready for the pasteboard. Safe to compute off the main thread.
  public struct Payload: Sendable {
    public let png: Data

    public init(png: Data) {
      self.png = png
    }
  }

  /// One payload per readable image; unreadable files are skipped and reported. Throws when none could be read.
  public static func payloads(_ inputs: [DropInput], converter: ImageConverter) throws -> (payloads: [Payload], failed: [FileFailure]) {
    var payloads: [Payload] = [], failed: [FileFailure] = [], firstError: Error?
    for input in inputs {
      do {
        let (image, _) = try converter.uprightImage(from: input.url)
        payloads.append(Payload(png: try encode(image, as: .png)))
      } catch {
        firstError = firstError ?? error
        failed.append(FileFailure(url: input.url, reason: error.localizedDescription))
      }
    }
    if payloads.isEmpty, let firstError { throw firstError }
    return (payloads, failed)
  }

  /// Replaces the pasteboard's contents with one item per image. Returns how many images were copied.
  @discardableResult
  public static func write(_ payloads: [Payload], to pasteboard: NSPasteboard) throws -> Int {
    let items = payloads.map { payload in
      let item = NSPasteboardItem()
      item.setData(payload.png, forType: .png)
      let provider = TIFFProvider(png: payload.png)
      item.setDataProvider(provider, forTypes: [.tiff])
      TIFFProvider.keepAlive(provider)
      return item
    }
    pasteboard.clearContents()
    guard pasteboard.writeObjects(items) else { throw ConversionError.writeFailed(URL(filePath: "/dev/clipboard")) }
    return items.count
  }

  @discardableResult
  public static func write(_ inputs: [DropInput], converter: ImageConverter, to pasteboard: NSPasteboard) throws -> Int {
    try write(payloads(inputs, converter: converter).payloads, to: pasteboard)
  }

  /// Makes TIFF from the PNG when a pasting app asks for it. Kept alive until the pasteboard is done with it.
  final class TIFFProvider: NSObject, NSPasteboardItemDataProvider, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var live: Set<TIFFProvider> = []
    let png: Data

    static func keepAlive(_ provider: TIFFProvider) { lock.withLock { _ = live.insert(provider) } }

    init(png: Data) {
      self.png = png
    }

    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
      guard type == .tiff, let source = CGImageSourceCreateWithData(png as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let tiff = try? ImageClipboard.encode(image, as: .tiff) else { return }
      item.setData(tiff, forType: .tiff)
    }

    func pasteboardFinishedWithDataProvider(_ pasteboard: NSPasteboard) {
      Self.lock.withLock { _ = Self.live.remove(self) }
    }
  }

  static func encode(_ image: CGImage, as type: UTType) throws -> Data {
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
      throw ConversionError.writeFailed(URL(filePath: "/dev/clipboard"))
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw ConversionError.writeFailed(URL(filePath: "/dev/clipboard")) }
    return data as Data
  }
}
