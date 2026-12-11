import Foundation
import Testing
@testable import KumoriCore

/// Input is the user's language list in order (`Locale.preferredLanguages`): the first Chinese or English entry wins.
@Test func languagePick() {
  #expect(Language.pick(["zh-Hans-CN"]) == .zh)
  #expect(Language.pick(["zh-Hant-TW"]) == .zh)
  #expect(Language.pick(["zh-HK", "en"]) == .zh)
  #expect(Language.pick(["ja-JP", "zh-Hans"]) == .zh)
  #expect(Language.pick(["en-US", "zh-Hans-US"]) == .en)
  #expect(Language.pick(["fr-FR"]) == .en)
  #expect(Language.pick([]) == .en)
}

@Test func overrideWins() {
  Language.$override.withValue(.en) { #expect(L("复制", "Copy") == "Copy") }
  Language.$override.withValue(.zh) { #expect(L("复制", "Copy") == "复制") }
}

@Test func pluralForms() {
  #expect(plural(1, "page", "pages") == "1 page")
  #expect(plural(0, "page", "pages") == "0 pages")
  #expect(plural(3, "page", "pages") == "3 pages")
}

/// `@Test(.chinese)` / `@Test(.english)`: runs the test with the UI language pinned.
struct LanguageTrait: TestTrait, SuiteTrait, TestScoping {
  let language: Language
  func provideScope(for test: Test, testCase: Test.Case?,
                    performing function: @Sendable () async throws -> Void) async throws {
    try await Language.$override.withValue(language) { try await function() }
  }
}

extension Trait where Self == LanguageTrait {
  static var chinese: Self { LanguageTrait(language: .zh) }
  static var english: Self { LanguageTrait(language: .en) }
}

/// The menu's 语言 choice is stored as the app's own AppleLanguages — the same key System Settings writes for a
/// per-app language — so either place changes it.
@Test func languageChoiceStoredValue() {
  #expect(LanguageChoice.system.appleLanguages == nil)
  #expect(LanguageChoice.zh.appleLanguages == ["zh-Hans"])
  #expect(LanguageChoice.en.appleLanguages == ["en"])
  #expect(LanguageChoice(appleLanguages: nil) == .system)
  #expect(LanguageChoice(appleLanguages: ["zh-Hans"]) == .zh)
  #expect(LanguageChoice(appleLanguages: ["zh-Hant-TW"]) == .zh)
  #expect(LanguageChoice(appleLanguages: ["en-GB"]) == .en)
  #expect(LanguageChoice(appleLanguages: ["fr"]) == .system)
}

@Test func languageChoiceSavesToTheAppsOwnDomain() throws {
  let name = "kumori-test-\(UUID().uuidString)"
  let d = try #require(UserDefaults(suiteName: name))
  defer { d.removePersistentDomain(forName: name) }
  #expect(LanguageChoice.load(d, domain: name) == .system)
  LanguageChoice.en.save(to: d)
  #expect(LanguageChoice.load(d, domain: name) == .en)
  LanguageChoice.zh.save(to: d)
  #expect(LanguageChoice.load(d, domain: name) == .zh)
  LanguageChoice.system.save(to: d)
  #expect(LanguageChoice.load(d, domain: name) == .system)
}

/// The two languages are always written in themselves, so a menu in the wrong language still shows the way back.
@Test(.chinese) func languageChoiceTitlesChinese() {
  #expect(LanguageChoice.allCases.map(\.title) == ["跟随系统", "简体中文", "English"])
}

@Test(.english) func languageChoiceTitlesEnglish() {
  #expect(LanguageChoice.allCases.map(\.title) == ["System Default", "简体中文", "English"])
}

/// Review I1/minor: relaunch only when the language actually shown would change.
@Test func languageChoiceResolves() {
  #expect(LanguageChoice.zh.resolved(systemLanguages: ["en-US"]) == .zh)
  #expect(LanguageChoice.en.resolved(systemLanguages: ["zh-Hans-CN"]) == .en)
  #expect(LanguageChoice.system.resolved(systemLanguages: ["en-US", "zh-Hans-US"]) == .en)
  #expect(LanguageChoice.system.resolved(systemLanguages: ["zh-Hant-TW"]) == .zh)
}

/// Review I1: a language relaunch keeps 暂停 — read once at the next launch, then gone.
@Test func relaunchCarriesPause() throws {
  let name = "kumori-test-\(UUID().uuidString)"
  let d = try #require(UserDefaults(suiteName: name))
  defer { d.removePersistentDomain(forName: name) }
  #expect(RelaunchState.takePaused(from: d) == false)
  RelaunchState.save(paused: true, to: d)
  #expect(RelaunchState.takePaused(from: d) == true)
  #expect(RelaunchState.takePaused(from: d) == false)
}
