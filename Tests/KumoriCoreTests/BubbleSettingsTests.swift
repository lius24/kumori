import Foundation
import Testing
@testable import KumoriCore

@Test func settingsRoundTrip() throws {
  let d = try #require(UserDefaults(suiteName: "kumori-test-\(UUID().uuidString)"))
  #expect(BubbleSettings.load(d).isEmpty)
  BubbleSettings.save([.webp, .trash], to: d)
  #expect(BubbleSettings.load(d) == [.webp, .trash])
  d.set(["webp", "nonsense"], forKey: "disabledBubbles")
  #expect(BubbleSettings.load(d) == [.webp])
}

@Test(.chinese) func menuTitles() {
  #expect(BubbleKind.allCases.map(\.menuTitle)
    == ["转 JPG", "转 PNG", "转 HEIC", "转 WebP", "转 PDF", "识别文字", "复制为图片", "压缩为 zip", "复制路径", "AirDrop", "废纸篓"])
  #expect(Bubble.convert(.webp).kind == .webp)
  #expect(Bubble.copyPath.kind == .copyPath)
}
