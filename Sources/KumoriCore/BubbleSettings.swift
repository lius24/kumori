import Foundation

/// A bubble as a menu choice: one per conversion target and one per action.
public enum BubbleKind: String, CaseIterable, Sendable {
  case jpg, png, heic, webp, pdf, recognizeText, copyImage, zip, copyPath, airdrop, trash

  public var menuTitle: String {
    switch self {
    case .jpg: L("转 JPG", "Convert to JPG")
    case .png: L("转 PNG", "Convert to PNG")
    case .heic: L("转 HEIC", "Convert to HEIC")
    case .webp: L("转 WebP", "Convert to WebP")
    case .pdf: L("转 PDF", "Convert to PDF")
    case .recognizeText: L("识别文字", "Copy Text")
    case .copyImage: L("复制为图片", "Copy as Image")
    case .zip: L("压缩为 zip", "Compress to Zip")
    case .copyPath: L("复制路径", "Copy Path")
    case .airdrop: "AirDrop"
    case .trash: L("废纸篓", "Move to Trash")
    }
  }
}

extension Bubble {
  public var kind: BubbleKind {
    switch self {
    case .convert(let t):
      switch t {
      case .jpg: .jpg
      case .png: .png
      case .heic: .heic
      case .webp: .webp
      case .pdf: .pdf
      }
    case .recognizeText: .recognizeText
    case .copyImage: .copyImage
    case .zip: .zip
    case .copyPath: .copyPath
    case .airdrop: .airdrop
    case .trash: .trash
    }
  }
}

/// Which bubbles the user unticked in the menu. Stored as the unticked kinds, so new kinds start ticked.
public enum BubbleSettings {
  public static let key = "disabledBubbles"

  public static func load(_ defaults: UserDefaults) -> Set<BubbleKind> {
    Set((defaults.stringArray(forKey: key) ?? []).compactMap(BubbleKind.init(rawValue:)))
  }

  public static func save(_ disabled: Set<BubbleKind>, to defaults: UserDefaults) {
    defaults.set(disabled.map(\.rawValue).sorted(), forKey: key)
  }
}
