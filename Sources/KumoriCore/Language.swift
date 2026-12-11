import Foundation

/// The two languages Kumori speaks (user's choice, 2026-12-10). Chinese on a Mac set to any Chinese, English
/// everywhere else. Translations sit next to where they're used, as `L("中文", "English")` pairs: a missing
/// translation doesn't compile, and the app needs no resource bundle.
public enum Language: Sendable {
  case zh, en

  /// The app's language from the localizations macOS picked for it (`Bundle.main.preferredLocalizations`,
  /// which honours the per-app language in System Settings). The bundle declares `en` and `zh-Hans`.
  public static func pick(_ preferredLocalizations: [String]) -> Language {
    preferredLocalizations.first?.lowercased().hasPrefix("zh") == true ? .zh : .en
  }

  /// Tests set this to pin a language; the app never does.
  @TaskLocal public static var override: Language?

  /// Fixed for the life of the process: macOS relaunches an app to change its language.
  private static let detected = pick(Bundle.main.preferredLocalizations)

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
