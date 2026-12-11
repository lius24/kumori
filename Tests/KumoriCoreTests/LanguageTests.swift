import Testing
@testable import KumoriCore

@Test func languagePick() {
  #expect(Language.pick(["zh-Hans"]) == .zh)
  #expect(Language.pick(["zh-Hant"]) == .zh)
  #expect(Language.pick(["zh-HK", "en"]) == .zh)
  #expect(Language.pick(["en"]) == .en)
  #expect(Language.pick(["fr", "zh-Hans"]) == .en)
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
