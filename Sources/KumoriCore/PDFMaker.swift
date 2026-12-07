import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum PDFMaker {
  /// Max embedded resolution for images placed on a page.
  static let maxDPI: CGFloat = 300

  /// One page with `image` scaled to fit and centred (no margin). The embedded image is
  /// downsampled to ≤300 dpi at its drawn size and stored as JPEG (PNG if it has alpha).
  public static func imagePage(_ image: CGImage, paper: PaperSize) throws -> PDFPage {
    let w = CGFloat(image.width), h = CGFloat(image.height)
    let pageSize = paper.pageSize(forContentAspect: w / h)
    let scale = min(pageSize.width / w, pageSize.height / h)
    let drawn = CGRect(x: (pageSize.width - w * scale) / 2, y: (pageSize.height - h * scale) / 2,
                       width: w * scale, height: h * scale)
    let embedded = try compressed(downsampled(image, maxPixelWidth: Int((drawn.width * maxDPI / 72).rounded(.up))))
    return try renderPage(size: pageSize) { ctx in ctx.draw(embedded, in: drawn) }
  }

  /// Scales a document/PDF page onto `paper`, centred. Uses the cropBox (what viewers show), so content cropped
  /// away in Preview stays hidden. `.original` returns the page unchanged.
  public static func fittedPage(_ page: PDFPage, paper: PaperSize) -> PDFPage {
    guard paper != .original else { return page }
    var src = page.bounds(for: .cropBox).size
    if page.rotation % 180 != 0 { src = CGSize(width: src.height, height: src.width) }
    let pageSize = paper.pageSize(forContentAspect: src.width / src.height)
    let scale = min(pageSize.width / src.width, pageSize.height / src.height)
    let fitted = try? renderPage(size: pageSize) { ctx in
      ctx.translateBy(x: (pageSize.width - src.width * scale) / 2, y: (pageSize.height - src.height * scale) / 2)
      ctx.scaleBy(x: scale, y: scale)
      page.draw(with: .cropBox, to: ctx)  // applies the page's rotation and cropBox origin itself
    }
    return fitted ?? page
  }

  /// Single-page Letter PDF of one image file. Never replaces an existing file; returns the file actually written.
  @discardableResult
  public static func writeImagePDF(source: URL, destination: URL, converter: ImageConverter) throws -> URL {
    let (image, _) = try converter.uprightImage(from: source)
    let doc = PDFDocument()
    doc.insert(try imagePage(image, paper: .letter), at: 0)
    let temp = temporarySibling(of: destination)
    defer { try? FileManager.default.removeItem(at: temp) }
    guard doc.write(to: temp) else { throw ConversionError.writeFailed(destination) }
    return try commitExclusive(temp, to: destination)
  }

  /// One page at the image's own shape, as PDF bytes. Safe to call off the main thread (no PDFKit objects).
  public static func imagePageData(source: URL, converter: ImageConverter) throws -> Data {
    let (image, _) = try converter.uprightImage(from: source)
    let w = CGFloat(image.width), h = CGFloat(image.height)
    let pageSize = PaperSize.original.pageSize(forContentAspect: w / h)
    let embedded = try compressed(downsampled(image, maxPixelWidth: Int((pageSize.width * maxDPI / 72).rounded(.up))))
    return try renderData(size: pageSize) { ctx in ctx.draw(embedded, in: CGRect(origin: .zero, size: pageSize)) }
  }

  // MARK: - Helpers

  static func renderPage(size: CGSize, draw: (CGContext) -> Void) throws -> PDFPage {
    guard let page = PDFDocument(data: try renderData(size: size, draw: draw))?.page(at: 0) else {
      throw ConversionError.writeFailed(URL(filePath: "/dev/null"))
    }
    return page
  }

  static func renderData(size: CGSize, draw: (CGContext) -> Void) throws -> Data {
    let data = NSMutableData()
    var box = CGRect(origin: .zero, size: size)
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
          let ctx = CGContext(consumer: consumer, mediaBox: &box, nil)
    else { throw ConversionError.writeFailed(URL(filePath: "/dev/null")) }
    ctx.beginPDFPage(nil)
    draw(ctx)
    ctx.endPDFPage()
    ctx.closePDF()
    return data as Data
  }

  static func downsampled(_ image: CGImage, maxPixelWidth: Int) -> CGImage {
    guard image.width > maxPixelWidth, maxPixelWidth > 0 else { return image }
    let height = max(1, Int((CGFloat(image.height) * CGFloat(maxPixelWidth) / CGFloat(image.width)).rounded()))
    let alpha = ImageConverter.hasAlpha(image)
    guard let ctx = CGContext(data: nil, width: maxPixelWidth, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: (alpha ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast).rawValue)
    else { return image }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: maxPixelWidth, height: height))
    return ctx.makeImage() ?? image
  }

  /// Re-encodes as JPEG 0.85 (PNG if alpha) and decodes again, so the PDF embeds the compressed stream.
  static func compressed(_ image: CGImage) throws -> CGImage {
    let alpha = ImageConverter.hasAlpha(image)
    let data = NSMutableData()
    let type = (alpha ? UTType.png : UTType.jpeg).identifier as CFString
    guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, type, 1, nil)
    else { throw ConversionError.writeFailed(URL(filePath: "/dev/null")) }
    CGImageDestinationAddImage(dest, image, (alpha ? [:] : [kCGImageDestinationLossyCompressionQuality: 0.85]) as CFDictionary)
    guard CGImageDestinationFinalize(dest),
          let src = CGImageSourceCreateWithData(data as CFData, nil),
          let decoded = CGImageSourceCreateImageAtIndex(src, 0, nil)
    else { throw ConversionError.writeFailed(URL(filePath: "/dev/null")) }
    return decoded
  }
}
