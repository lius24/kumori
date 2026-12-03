import AppKit
import ImageIO
import UniformTypeIdentifiers

/// 复制为图片: puts the images themselves (not file references) on a pasteboard, upright, as PNG and TIFF —
/// PNG for chat apps and browsers, TIFF for older Cocoa apps.
public enum ImageClipboard {
  /// Encoded images, ready for the pasteboard. Safe to compute off the main thread.
  public struct Payload: Sendable {
    public let png: Data
    public let tiff: Data
  }

  public static func payloads(_ inputs: [DropInput], converter: ImageConverter) throws -> [Payload] {
    try inputs.map { input in
      let (image, _) = try converter.uprightImage(from: input.url)
      return Payload(png: try encode(image, as: .png), tiff: try encode(image, as: .tiff))
    }
  }

  /// Replaces the pasteboard's contents with one item per image. Returns how many images were copied.
  @discardableResult
  public static func write(_ payloads: [Payload], to pasteboard: NSPasteboard) throws -> Int {
    let items = payloads.map { payload in
      let item = NSPasteboardItem()
      item.setData(payload.png, forType: .png)
      item.setData(payload.tiff, forType: .tiff)
      return item
    }
    pasteboard.clearContents()
    guard pasteboard.writeObjects(items) else { throw ConversionError.writeFailed(URL(filePath: "/dev/clipboard")) }
    return items.count
  }

  @discardableResult
  public static func write(_ inputs: [DropInput], converter: ImageConverter, to pasteboard: NSPasteboard) throws -> Int {
    try write(payloads(inputs, converter: converter), to: pasteboard)
  }

  private static func encode(_ image: CGImage, as type: UTType) throws -> Data {
    let data = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else {
      throw ConversionError.writeFailed(URL(filePath: "/dev/clipboard"))
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw ConversionError.writeFailed(URL(filePath: "/dev/clipboard")) }
    return data as Data
  }
}
