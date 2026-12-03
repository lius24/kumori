import AppKit
import Foundation
import ImageIO
import Testing
@testable import OrbitCore

@Test func copiesUprightImagesAsPNGAndTIFF() throws {
  let dir = Fixtures.tempDir()
  let png = dir.appending(path: "a.png"), jpg = dir.appending(path: "b.jpg")
  Fixtures.write(Fixtures.image(width: 40, height: 20), to: png, type: .png)
  Fixtures.write(Fixtures.image(width: 20, height: 40), to: jpg, type: .jpeg, orientation: 6)  // displays 40×20
  let board = NSPasteboard(name: .init("orbit-test-\(UUID().uuidString)"))
  defer { board.releaseGlobally() }
  board.setString("old", forType: .string)

  let count = try ImageClipboard.write([DropInput(url: png, format: .png), DropInput(url: jpg, format: .jpg)],
                                       converter: ImageConverter(), to: board)
  #expect(count == 2)
  let items = try #require(board.pasteboardItems)
  #expect(items.count == 2)
  #expect(board.string(forType: .string) == nil)
  for item in items {
    let data = try #require(item.data(forType: .png))
    let src = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    let image = try #require(CGImageSourceCreateImageAtIndex(src, 0, nil))
    #expect(image.width == 40 && image.height == 20)
    #expect(item.data(forType: .tiff) != nil)
  }
}
