import CoreGraphics
import Foundation
import PDFKit
import Vision

/// 识别文字: text from images (Vision OCR) and PDFs (the text layer when there is one, otherwise OCR of the page).
/// Everything runs on the calling task — callers run it off the main thread.
public struct TextRecognizer: Sendable {
  let converter: ImageConverter

  public init(converter: ImageConverter = .init()) {
    self.converter = converter
  }

  /// All text, files in the given order separated by a blank line. Throws `noText` when nothing was found.
  public func text(in inputs: [DropInput]) async throws -> String {
    var parts: [String] = []
    for input in inputs {
      try Task.checkCancellation()
      let text = input.format == .pdf ? try pdfText(input.url) : try recognize(converter.uprightImage(from: input.url).0)
      let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmed.isEmpty { parts.append(trimmed) }
    }
    guard !parts.isEmpty else { throw ConversionError.noText }
    return parts.joined(separator: "\n\n")
  }

  private func pdfText(_ url: URL) throws -> String {
    guard let doc = PDFDocument(url: url) else { throw ConversionError.unreadable(url) }
    var pages: [String] = []
    for i in 0..<doc.pageCount {
      guard let page = doc.page(at: i) else { continue }
      if let layer = page.string, !layer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        pages.append(layer)
      } else if let image = Self.render(page) {
        pages.append(try recognize(image))
      }
    }
    return pages.joined(separator: "\n\n")
  }

  /// The page as seen in a viewer (cropBox, rotation), at 2× on white.
  private static func render(_ page: PDFPage) -> CGImage? {
    let box = page.bounds(for: .cropBox)
    let rotated = page.rotation % 180 != 0
    let size = CGSize(width: rotated ? box.height : box.width, height: rotated ? box.width : box.height)
    let scale: CGFloat = 2
    guard let ctx = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                              bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.setFillColor(.white)
    ctx.fill(CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale))
    ctx.scaleBy(x: scale, y: scale)
    page.draw(with: .cropBox, to: ctx)
    return ctx.makeImage()
  }

  private func recognize(_ image: CGImage) throws -> String {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
    request.usesLanguageCorrection = true
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
  }
}

/// For the notification: how many characters (whitespace not counted) and the first 30 of them on one line.
public func textSummary(_ text: String) -> (characters: Int, preview: String) {
  let count = text.filter { !$0.isWhitespace }.count
  let oneLine = text.split(whereSeparator: \.isNewline).joined(separator: " ")
  let preview = oneLine.count > 30 ? String(oneLine.prefix(30)) + "…" : oneLine
  return (count, preview)
}
