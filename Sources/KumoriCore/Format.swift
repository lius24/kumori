import Foundation

/// A file format Kumori knows how to read.
public enum Format: String, Sendable, CaseIterable {
  case jpg, png, heic, webp, tiff, pdf, docx, doc, rtf

  /// Detects the format from the file extension. Folders and unknown extensions return nil.
  public static func detect(_ url: URL) -> Format? {
    if url.hasDirectoryPath { return nil }
    switch url.pathExtension.lowercased() {
    case "jpg", "jpeg": return .jpg
    case "png": return .png
    case "heic", "heif": return .heic
    case "webp": return .webp
    case "tif", "tiff": return .tiff
    case "pdf": return .pdf
    case "docx": return .docx
    case "doc": return .doc
    case "rtf": return .rtf
    default: return nil
    }
  }

  public var isImage: Bool { [.jpg, .png, .heic, .webp, .tiff].contains(self) }
  public var isDocument: Bool { [.docx, .doc, .rtf].contains(self) }
}

/// One dragged file Kumori can handle.
public struct DropInput: Sendable, Equatable {
  public let url: URL
  public let format: Format
  public init(url: URL, format: Format) {
    self.url = url
    self.format = format
  }
}

/// Keeps the drag order; drops folders and formats Kumori can't read.
public func supportedInputs(_ urls: [URL]) -> [DropInput] {
  urls.compactMap { url in
    var isDir: ObjCBool = false
    if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue { return nil }
    return Format.detect(url).map { DropInput(url: url, format: $0) }
  }
}
