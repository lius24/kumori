import Testing
@testable import KumoriCore

@Test func targets() {
  #expect(availableTargets(for: [.heic], webpAvailable: true) == [.jpg, .png, .webp, .pdf])
  #expect(availableTargets(for: [.docx], webpAvailable: true) == [.pdf])
  #expect(availableTargets(for: [.heic, .jpg], webpAvailable: true) == [.jpg, .png, .heic, .webp, .pdf])
  #expect(availableTargets(for: [.jpg], webpAvailable: false) == [.png, .heic, .pdf])
  #expect(availableTargets(for: [.pdf], webpAvailable: true) == [])
  #expect(availableTargets(for: [.pdf, .pdf], webpAvailable: true) == [.pdf])
  #expect(availableTargets(for: [], webpAvailable: true) == [])
}

@Test(.chinese) func targetCopy() {
  #expect(Target.allCases.map(\.title) == ["JPG", "PNG", "HEIC", "WebP", "PDF"])
  #expect(Target.allCases.map(\.subtitle) == ["最通用", "无损", "省空间", "体积小", "文档"])
  #expect(Target.allCases.map(\.fileExtension) == ["jpg", "png", "heic", "webp", "pdf"])
}
