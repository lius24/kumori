import Foundation

/// The two languages Kumori speaks (user's choice, 2026-12-10). Chinese on a Mac set to any Chinese, English
/// everywhere else. Translations sit next to where they're used, as `L("中文", "English")` pairs: a missing
/// translation doesn't compile, and the app needs no resource bundle.
public enum Language: Sendable {
  case zh, en

  /// Walks the user's languages in order (`Locale.preferredLanguages`, which includes a per-app language set in
  /// System Settings) and takes the first Chinese (any script or region) or English one; neither → English.
  /// Not `Bundle.main.preferredLocalizations`: that depends on which `.lproj` folders ship (before zh-Hant was
  /// declared it gave a Traditional Chinese Mac English); the user's list doesn't.
  public static func pick(_ preferredLanguages: [String]) -> Language {
    for tag in preferredLanguages.map({ $0.lowercased() }) {
      if tag.hasPrefix("zh") { return .zh }
      if tag.hasPrefix("en") { return .en }
    }
    return .en
  }

  /// Tests set this to pin a language; the app never does. Like any task-local it doesn't reach `Task.detached`
  /// (e.g. the Word export timeout text), so a pinned test can't check text built there.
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

/// The 语言 / Language menu: follow the Mac, or pin Kumori to one language (user's request, 2026-12-10).
/// Stored as the app's own `AppleLanguages`, the key System Settings → Language & Region → Applications writes, so
/// `Locale.preferredLanguages` (and `Language.pick`) see it after the relaunch that applies it.
public enum LanguageChoice: CaseIterable, Sendable {
  case system, zh, en

  public static let key = "AppleLanguages"

  /// The two languages are named in themselves, so they stay recognisable whatever the menu's language.
  public var title: String {
    switch self {
    case .system: L("跟随系统", "System Default")
    case .zh: "简体中文"
    case .en: "English"
    }
  }

  /// What goes in the app's `AppleLanguages`; nil removes it.
  public var appleLanguages: [String]? {
    switch self {
    case .system: nil
    case .zh: ["zh-Hans"]
    case .en: ["en"]
    }
  }

  /// From the app's own `AppleLanguages`. A language Kumori doesn't have (e.g. French set in System Settings)
  /// replaces the Mac's list, so Kumori shows English; it reads as 跟随系统 here, and choosing 跟随系统 clears it.
  public init(appleLanguages: [String]?) {
    switch appleLanguages?.first?.lowercased() {
    case let tag? where tag.hasPrefix("zh"): self = .zh
    case let tag? where tag.hasPrefix("en"): self = .en
    default: self = .system
    }
  }

  /// Reads only the app's own domain: `defaults.array(forKey:)` would also see the Mac-wide list.
  public static func load(_ defaults: UserDefaults, domain: String) -> LanguageChoice {
    LanguageChoice(appleLanguages: defaults.persistentDomain(forName: domain)?[key] as? [String])
  }

  public func save(to defaults: UserDefaults) {
    defaults.set(appleLanguages, forKey: Self.key)
  }

  /// The language Kumori would show with this choice, given the Mac's own language list.
  public func resolved(systemLanguages: [String]) -> Language {
    switch self {
    case .system: Language.pick(systemLanguages)
    case .zh: .zh
    case .en: .en
    }
  }
}

/// What a language relaunch carries over to the next launch: only 暂停, which otherwise isn't saved.
public enum RelaunchState {
  static let pausedKey = "relaunchPaused"

  public static func save(paused: Bool, to defaults: UserDefaults) {
    defaults.set(paused, forKey: pausedKey)
  }

  /// Read once: the key is removed, so an ordinary launch later starts unpaused as before.
  public static func takePaused(from defaults: UserDefaults) -> Bool {
    defer { defaults.removeObject(forKey: pausedKey) }
    return defaults.bool(forKey: pausedKey)
  }
}
