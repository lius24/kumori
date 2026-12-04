import Foundation

/// A bubble as a menu choice: one per conversion target and one per action.
public enum BubbleKind: String, CaseIterable, Sendable {
  case jpg, png, heic, webp, pdf, recognizeText, copyImage, zip, copyPath, airdrop, trash

  public var menuTitle: String {
    switch self {
    case .jpg: "转 JPG"
    case .png: "转 PNG"
    case .heic: "转 HEIC"
    case .webp: "转 WebP"
    case .pdf: "转 PDF"
    case .recognizeText: "识别文字"
    case .copyImage: "复制为图片"
    case .zip: "压缩为 zip"
    case .copyPath: "复制路径"
    case .airdrop: "AirDrop"
    case .trash: "废纸篓"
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
