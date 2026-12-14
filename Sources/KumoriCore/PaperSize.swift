import CoreGraphics

public enum PaperSize: String, CaseIterable, Sendable {
  case letter, a4, original

  public var title: String {
    switch self {
    case .letter: "Letter"
    case .a4: "A4"
    case .original: L("跟随原尺寸", "Original Size")
    }
  }

  /// Page size in points for content of the given width/height ratio. Landscape content gets a landscape page.
  /// `.original` keeps the content's shape with the long side at 792 pt (Letter's long side).
  public func pageSize(forContentAspect aspect: CGFloat) -> CGSize {
    let portrait: CGSize
    switch self {
    case .letter: portrait = CGSize(width: 612, height: 792)
    case .a4: portrait = CGSize(width: 595.28, height: 841.89)
    case .original:
      return aspect >= 1 ? CGSize(width: 792, height: 792 / aspect) : CGSize(width: 792 * aspect, height: 792)
    }
    return aspect > 1 ? CGSize(width: portrait.height, height: portrait.width) : portrait
  }
}
