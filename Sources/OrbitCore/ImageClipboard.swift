import AppKit
import ImageIO
import UniformTypeIdentifiers

/// 复制为图片: puts the images themselves (not file references) on a pasteboard, upright, as PNG and TIFF —
/// PNG for chat apps and browsers, TIFF for older Cocoa apps.
public enum ImageClipboard {
  /// Replaces the pasteboard's contents with one item per image. Returns how many images were copied.
  @discardableResult
  public static func write(_ inputs: [DropInput], converter: ImageConverter, to pasteboard: NSPasteboard) throws -> Int {
    let items = try inputs.map { input in
      let (image, _) = try converter.uprightImage(from: input.url)
      let item = NSPasteboardItem()
      item.setData(try encode(image, as: .png), forType: .png)
      item.setData(try encode(image, as: .tiff), forType: .tiff)
      return item
    }
    pasteboard.clearContents()
    guard pasteboard.writeObjects(items) else { throw ConversionError.writeFailed(URL(filePath: "/dev/clipboard")) }
    return items.count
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
