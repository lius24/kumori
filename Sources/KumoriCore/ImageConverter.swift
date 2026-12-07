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
    guard var image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    else { throw ConversionError.unreadable(source) }
    // ImageIO hands back HEIC photos with an alpha channel even when every pixel is opaque (and the metadata
    // doesn't say). Left alone, PDFs embed them losslessly (10+ MB per page) and PNGs carry a useless alpha channel.
    if Self.hasAlpha(image) { image = Self.droppingAlphaIfOpaque(image) }
    props[kCGImagePropertyOrientation] = 1
    if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
      tiff[kCGImagePropertyTIFFOrientation] = 1
      props[kCGImagePropertyTIFFDictionary] = tiff
    }
    for key in [kCGImagePropertyPixelWidth, kCGImagePropertyPixelHeight] { props.removeValue(forKey: key) }
    return (image, props)
  }

  /// Converts one image. `target` must be jpg, png, heic or webp. Never replaces an existing file: if `destination`
  /// is taken at write time, the next free "name N" is used. Returns the file actually written.
  @discardableResult
  public func convert(_ source: URL, to target: Target, destination: URL) throws -> URL {
    let (image, props) = try uprightImage(from: source)
    let temp = temporarySibling(of: destination)
    defer { try? FileManager.default.removeItem(at: temp) }
    switch target {
    case .jpg: try Self.write(Self.flattenedOnWhite(image), props: props, type: .jpeg, quality: 0.9, to: temp)
    case .png: try Self.write(image, props: props, type: .png, quality: nil, to: temp)
    case .heic: try Self.write(image, props: props, type: .heic, quality: 0.9, to: temp)
    case .webp: try writeWebP(image, props: props, to: temp)
    case .pdf: preconditionFailure("PDF output goes through PDFMaker")
    }
    return try commitExclusive(temp, to: destination)
  }

  private func writeWebP(_ image: CGImage, props: [CFString: Any], to destination: URL) throws {
    guard let cwebp = cwebpURL else { throw ConversionError.toolMissing("cwebp") }
    let tmp = FileManager.default.temporaryDirectory.appending(path: "kumori-\(UUID().uuidString).png")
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

  /// Returns an alpha-less copy when every pixel is fully opaque; otherwise the original image.
  static func droppingAlphaIfOpaque(_ image: CGImage) -> CGImage {
    let w = image.width, h = image.height, rowBytes = w * 4
    let space = image.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
    var pixels = [UInt8](repeating: 0, count: rowBytes * h)
    let drawn: Bool = pixels.withUnsafeMutableBytes { buf in
      guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: rowBytes,
                                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      else { return false }
      ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    guard drawn, !stride(from: 3, to: pixels.count, by: 4).contains(where: { pixels[$0] != 255 }),
          let provider = CGDataProvider(data: Data(pixels) as CFData),
          let opaque = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                               space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { return image }
    return opaque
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
