import AppKit
import Foundation
import ImageIO
import Testing
@testable import KumoriCore

@Test func copiesUprightImagesAsPNGAndTIFF() throws {
  let dir = Fixtures.tempDir()
  let png = dir.appending(path: "a.png"), jpg = dir.appending(path: "b.jpg")
  Fixtures.write(Fixtures.image(width: 40, height: 20), to: png, type: .png)
  Fixtures.write(Fixtures.image(width: 20, height: 40), to: jpg, type: .jpeg, orientation: 6)  // displays 40×20
  let board = NSPasteboard(name: .init("kumori-test-\(UUID().uuidString)"))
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

/// M5: only PNG is encoded up front; TIFF is made when an app asks for it — and comes out right.
@Test func tiffIsMadeOnDemand() throws {
  let png = Fixtures.tempDir().appending(path: "a.png")
  Fixtures.write(Fixtures.image(width: 40, height: 20), to: png, type: .png)
  let result = try ImageClipboard.payloads([DropInput(url: png, format: .png)], converter: ImageConverter())
  let payload: ImageClipboard.Payload = try #require(result.payloads.first)
  _ = ImageClipboard.Payload(png: payload.png)  // PNG is all a payload holds
  let board = NSPasteboard(name: .init("kumori-test-\(UUID().uuidString)"))
  defer { board.releaseGlobally() }
  try ImageClipboard.write(result.payloads, to: board)
  let tiff = try #require(board.pasteboardItems?.first?.data(forType: .tiff))
  let source = try #require(CGImageSourceCreateWithData(tiff as CFData, nil))
  let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
  #expect(image.width == 40 && image.height == 20)
}

/// M3: a bad file is skipped; the good ones are still copied.
@Test func copySkipsBadFiles() throws {
  let dir = Fixtures.tempDir(), good = dir.appending(path: "good.png"), bad = dir.appending(path: "bad.png")
  Fixtures.write(Fixtures.image(width: 10, height: 10), to: good, type: .png)
  try Data("nope".utf8).write(to: bad)
  let result = try ImageClipboard.payloads([DropInput(url: bad, format: .png), DropInput(url: good, format: .png)],
                                           converter: ImageConverter())
  #expect(result.payloads.count == 1)
  #expect(result.failed.map(\.url) == [bad])
}

/// M4: a slow job must not overwrite something the user copied while it ran.
@Test func clipboardGuardNoticesNewCopies() {
  let board = NSPasteboard(name: .init("kumori-test-\(UUID().uuidString)"))
  defer { board.releaseGlobally() }
  let guardian = ClipboardGuard(board)
  #expect(guardian.isUntouched(board))
  board.clearContents()
  board.setString("copied meanwhile", forType: .string)
  #expect(!guardian.isUntouched(board))
}

/// Review #2: Kumori's own write from another job is not "the user copied something".
@Test func clipboardGuardIgnoresKumorisOwnWrites() {
  let board = NSPasteboard(name: .init("kumori-test-\(UUID().uuidString)"))
  defer { board.releaseGlobally() }
  let guardian = ClipboardGuard(board)
  board.clearContents()
  board.setString("another Kumori job's result", forType: .string)
  let own = board.changeCount
  #expect(guardian.isUntouched(board, lastOwnWrite: own))
  board.clearContents()
  board.setString("the user's copy", forType: .string)
  #expect(!guardian.isUntouched(board, lastOwnWrite: own))
}
