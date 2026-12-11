import Foundation

/// The two languages Kumori speaks (user's choice, 2026-12-10). Chinese on a Mac set to any Chinese, English
/// everywhere else. Translations sit next to where they're used, as `L("中文", "English")` pairs: a missing
/// translation doesn't compile, and the app needs no resource bundle.
public enum Language: Sendable {
  case zh, en

  /// Walks the user's languages in order (`Locale.preferredLanguages`, which includes a per-app language set in
  /// System Settings) and takes the first Chinese (any script or region) or English one; neither → English.
  /// Not `Bundle.main.preferredLocalizations`: the bundle declares only zh-Hans, so macOS would give a
  /// Traditional Chinese Mac English.
  public static func pick(_ preferredLanguages: [String]) -> Language {
    for tag in preferredLanguages.map({ $0.lowercased() }) {
      if tag.hasPrefix("zh") { return .zh }
      if tag.hasPrefix("en") { return .en }
    }
    return .en
  }

  /// Tests set this to pin a language; the app never does.
  @TaskLocal public static var override: Language?

  /// Fixed for the life of the process: macOS relaunches an app to change its language.
  private static let detected = pick(Locale.preferredLanguages)

  public static var current: Language { override ?? detected }
}

/// The user-facing text in the app's language.
public func L(_ zh: String, _ en: String) -> String {
  Language.current == .zh ? zh : en
}

/// "1 page", "3 pages" — English counts only; Chinese text has no plural.
public func plural(_ n: Int, _ one: String, _ many: String) -> String {
  "\(n) \(n == 1 ? one : many)"
}
