import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Photo format conversion: ImageIO for JPG/PNG/HEIC, cwebp for WebP.
public struct ImageConverter: Sendable {
  public let cwebpURL: URL?

  public static func locateCwebp() -> URL? {
    ["/opt/homebrew/bin/cwebp", "/usr/local/bin/cwebp"]
      .first { FileManager.default.isExecutableFile(atPath: $0) }
      .map { URL(filePath: $0) }
  }

  public init(cwebpURL: URL? = ImageConverter.locateCwebp()) {
    self.cwebpURL = cwebpURL
  }

  public var webpAvailable: Bool { cwebpURL != nil }

  /// Decodes `source` with its EXIF orientation applied. Returned metadata has Orientation = 1.
  public func uprightImage(from source: URL) throws -> (CGImage, [CFString: Any]) {
    guard let src = CGImageSourceCreateWithURL(source as CFURL, nil),
          CGImageSourceGetCount(src) > 0,
          var props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
          let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int
    else { throw ConversionError.unreadable(source) }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(w, h),
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    else { throw ConversionError.unreadable(source) }
    props[kCGImagePropertyOrientation] = 1
    if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
      tiff[kCGImagePropertyTIFFOrientation] = 1
      props[kCGImagePropertyTIFFDictionary] = tiff
    }
    for key in [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight] { props.removeValue(forKey: key) }
    return (image, props)
  }

  /// Converts one image. `target` must be jpg, png, heic or webp. The caller picks a free `destination`.
  public func convert(_ source: URL, to target: Target, destination: URL) throws {
    let (image, props) = try uprightImage(from: source)
    switch target {
    case .jpg: try Self.write(Self.flattenedOnWhite(image), props: props, type: .jpeg, quality: 0.9, to: destination)
    case .png: try Self.write(image, props: props, type: .png, quality: nil, to: destination)
    case .heic: try Self.write(image, props: props, type: .heic, quality: 0.9, to: destination)
    case .webp: try writeWebP(image, props: props, to: destination)
    case .pdf: preconditionFailure("PDF output goes through PDFMaker")
    }
  }

  private func writeWebP(_ image: CGImage, props: [CFString: Any], to destination: URL) throws {
    guard let cwebp = cwebpURL else { throw ConversionError.toolMissing("cwebp") }
    let tmp = FileManager.default.temporaryDirectory.appending(path: "orbit-\(UUID().uuidString).png")
    defer { try? FileManager.default.removeItem(at: tmp) }
    try Self.write(image, props: props, type: .png, quality: nil, to: tmp)
    try runTool(cwebp, ["-quiet", "-q", "90", tmp.path, "-o", destination.path], name: "cwebp")
  }

  static func write(_ image: CGImage, props: [CFString: Any], type: UTType, quality: Double?, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)
    else { throw ConversionError.writeFailed(url) }
    var p = props
    if let quality { p[kCGImageDestinationLossyCompressionQuality] = quality }
    CGImageDestinationAddImage(dest, image, p as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { throw ConversionError.writeFailed(url) }
  }

  static func hasAlpha(_ image: CGImage) -> Bool {
    switch image.alphaInfo {
    case .none, .noneSkipFirst, .noneSkipLast: false
    default: true
    }
  }

  /// JPG has no alpha: composite onto white so transparent areas don't turn black.
  static func flattenedOnWhite(_ image: CGImage) -> CGImage {
    guard hasAlpha(image),
          let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return image }
    let rect = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    ctx.setFillColor(CGColor(gray: 1, alpha: 1))
    ctx.fill(rect)
    ctx.draw(image, in: rect)
    return ctx.makeImage() ?? image
  }
}
