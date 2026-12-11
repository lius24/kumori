import Foundation

/// A bubble in the ring. Case order is ring order: clockwise from the top.
public enum Target: String, Sendable, CaseIterable {
  case jpg, png, heic, webp, pdf

  public var title: String {
    switch self {
    case .jpg: "JPG"
    case .png: "PNG"
    case .heic: "HEIC"
    case .webp: "WebP"
    case .pdf: "PDF"
    }
  }

  public var subtitle: String {
    switch self {
    case .jpg: L("最通用", "Most compatible")
    case .png: L("无损", "Lossless")
    case .heic: L("省空间", "Smaller")
    case .webp: L("体积小", "Smallest")
    case .pdf: L("文档", "Document")
    }
  }

  public var fileExtension: String { rawValue }

  var format: Format {
    switch self {
    case .jpg: .jpg
    case .png: .png
    case .heic: .heic
    case .webp: .webp
    case .pdf: .pdf
    }
  }
}

/// Bubbles to show for a drag. An image target appears when at least one image isn't already
/// in that format; PDF appears for 2+ files or any non-PDF file.
public func availableTargets(for inputs: [Format], webpAvailable: Bool) -> [Target] {
  Target.allCases.filter { target in
    switch target {
    case .pdf:
      return inputs.count >= 2 || inputs.contains { $0 != .pdf }
    case .webp where !webpAvailable:
      return false
    default:
      return inputs.contains { $0.isImage && $0 != target.format }
    }
  }
}
