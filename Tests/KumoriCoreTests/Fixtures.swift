import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Test-only helpers: build images on the fly and inspect outputs.
enum Fixtures {
  /// Under /private/tmp, not the per-user temporary area (/var/folders): Kumori treats files there as having no real
  /// location and sends their outputs to ~/Downloads, which would make tests write into the user's Downloads.
  static func tempDir(_ name: String = "kumori-test") -> URL {
    let dir = URL(filePath: "/private/tmp/KumoriTests", directoryHint: .isDirectory).appending(path: "\(name)-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  /// Solid-colour image; components are 0...1.
  static func image(width: Int, height: Int, rgba: (CGFloat, CGFloat, CGFloat, CGFloat) = (0.9, 0.6, 0.3, 1),
                    alpha: Bool = false) -> CGImage {
    let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)!
    ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.setFillColor(CGColor(srgbRed: rgba.0, green: rgba.1, blue: rgba.2, alpha: rgba.3))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return ctx.makeImage()!
  }

  static func write(_ image: CGImage, to url: URL, type: UTType, orientation: Int? = nil, dateTaken: String? = nil) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
    var props: [CFString: Any] = [:]
    if let orientation { props[kCGImagePropertyOrientation] = orientation }
    if let dateTaken { props[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifDateTimeOriginal: dateTaken] }
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    precondition(CGImageDestinationFinalize(dest))
  }

  static func properties(_ url: URL) -> [CFString: Any] {
    let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
    return CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as! [CFString: Any]
  }

  static func pixelSize(_ url: URL) -> (Int, Int) {
    let p = properties(url)
    return (p[kCGImagePropertyPixelWidth] as! Int, p[kCGImagePropertyPixelHeight] as! Int)
  }

  static func type(_ url: URL) -> String? {
    CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceGetType($0) as String? }
  }

  /// RGB of the top-left pixel.
  static func topLeftRGB(_ url: URL) -> (Int, Int, Int) {
    let src = CGImageSourceCreateWithURL(url as CFURL, nil)!
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    var px = [UInt8](repeating: 0, count: 4)
    let ctx = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 1 - img.height, width: img.width, height: img.height))
    return (Int(px[0]), Int(px[1]), Int(px[2]))
  }
}
