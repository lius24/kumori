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

  /// All text, files in the given order separated by a blank line. Unreadable files are skipped (see `recognize`).
  public func text(in inputs: [DropInput]) async throws -> String {
    try await recognize(inputs).text
  }

  /// Like `text(in:)`, but a file that can't be read is skipped and reported instead of failing the batch.
  /// When no text was found at all, throws the first read error if some file couldn't be read (that's the more
  /// useful thing to tell the user), otherwise `noText`.
  public func recognize(_ inputs: [DropInput]) async throws -> (text: String, failed: [FileFailure]) {
    var parts: [String] = [], failed: [FileFailure] = [], firstError: Error?
    for input in inputs {
      try Task.checkCancellation()
      do {
        let text = input.format == .pdf ? try pdfText(input.url) : try recognize(converter.uprightImage(from: input.url).0)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
      } catch {
        firstError = firstError ?? error
        failed.append(FileFailure(url: input.url, reason: error.localizedDescription))
      }
    }
    guard !parts.isEmpty else { throw firstError ?? ConversionError.noText }
    return (parts.joined(separator: "\n\n"), failed)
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

/// A file an action had to skip, and why (already worded for the user).
public struct FileFailure: Sendable, Equatable {
  public let url: URL
  public let reason: String

  public init(url: URL, reason: String) {
    self.url = url
    self.reason = reason
  }
}

/// One notification line for any number of failures: "a.txt：reason" or "a.txt 等 3 个：reason of the first".
public func failureSummary(_ failures: [FileFailure]) -> String {
  guard let first = failures.first else { return "" }
  let who = failures.count == 1 ? first.url.lastPathComponent : L("\(first.url.lastPathComponent) 等 \(failures.count) 个", "\(first.url.lastPathComponent) and \(failures.count - 1) more")
  return L("\(who)：\(first.reason)", "\(who): \(first.reason)")
}

/// For the notification: how many characters (whitespace not counted) and the first 30 of them on one line.
public func textSummary(_ text: String) -> (characters: Int, preview: String) {
  let count = text.filter { !$0.isWhitespace }.count
  let oneLine = text.split(whereSeparator: \.isNewline).joined(separator: " ")
  let preview = oneLine.count > 30 ? String(oneLine.prefix(30)) + "…" : oneLine
  return (count, preview)
}
