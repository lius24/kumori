import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import KumoriCore

private let converter = ImageConverter()

@Test func pngToJpg() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "a.png"), out = dir.appending(path: "a.jpg")
  Fixtures.write(Fixtures.image(width: 30, height: 20), to: src, type: .png)
  try converter.convert(src, to: .jpg, destination: out)
  #expect(Fixtures.type(out) == UTType.jpeg.identifier)
  #expect(Fixtures.pixelSize(out) == (30, 20))
}

@Test func orientationBaked() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "r.jpg"), out = dir.appending(path: "r.png")
  Fixtures.write(Fixtures.image(width: 40, height: 20), to: src, type: .jpeg, orientation: 6)
  try converter.convert(src, to: .png, destination: out)
  #expect(Fixtures.pixelSize(out) == (20, 40))
  let o = Fixtures.properties(out)[kCGImagePropertyOrientation] as? Int
  #expect(o == nil || o == 1)
}

@Test func keepsDateTaken() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "d.jpg"), out = dir.appending(path: "d.heic")
  Fixtures.write(Fixtures.image(width: 16, height: 16), to: src, type: .jpeg, dateTaken: "2026:11:30 10:00:00")
  try converter.convert(src, to: .heic, destination: out)
  let exif = Fixtures.properties(out)[kCGImagePropertyExifDictionary] as? [CFString: Any]
  #expect(exif?[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:11:30 10:00:00")
}

@Test func transparentToJpgIsWhite() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "t.png"), out = dir.appending(path: "t.jpg")
  Fixtures.write(Fixtures.image(width: 10, height: 10, rgba: (0, 0, 0, 0), alpha: true), to: src, type: .png)
  try converter.convert(src, to: .jpg, destination: out)
  let (r, g, b) = Fixtures.topLeftRGB(out)
  #expect(r >= 250 && g >= 250 && b >= 250)
}

@Test func heicOut() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "h.png"), out = dir.appending(path: "h.heic")
  Fixtures.write(Fixtures.image(width: 64, height: 48), to: src, type: .png)
  try converter.convert(src, to: .heic, destination: out)
  #expect(Fixtures.type(out) == UTType.heic.identifier)
  #expect(Fixtures.pixelSize(out) == (64, 48))
}

@Test(.enabled(if: ImageConverter.locateCwebp() != nil)) func webpOut() throws {
  let dir = Fixtures.tempDir().appending(path: "dir with space")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  let src = dir.appending(path: "a \"b\" 照片.png"), out = dir.appending(path: "a \"b\" 照片.webp")
  Fixtures.write(Fixtures.image(width: 32, height: 32), to: src, type: .png)
  try converter.convert(src, to: .webp, destination: out)
  let bytes = try Data(contentsOf: out)
  #expect(String(decoding: bytes[0..<4], as: UTF8.self) == "RIFF")
  #expect(String(decoding: bytes[8..<12], as: UTF8.self) == "WEBP")
}

@Test func unreadableThrows() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "x.jpg")
  try "not an image".write(to: src, atomically: true, encoding: .utf8)
  #expect(throws: ConversionError.unreadable(src)) {
    try converter.convert(src, to: .png, destination: dir.appending(path: "x.png"))
  }
}

@Test func convertNeverOverwritesFileThatAppearedLater() throws {
  let dir = Fixtures.tempDir(), src = dir.appending(path: "a.png"), planned = dir.appending(path: "a.jpg")
  Fixtures.write(Fixtures.image(width: 8, height: 8), to: src, type: .png)
  try Data("someone else's file".utf8).write(to: planned)       // appeared after planning
  let written = try converter.convert(src, to: .jpg, destination: planned)
  #expect(written.lastPathComponent == "a 2.jpg")
  #expect(try String(contentsOf: planned, encoding: .utf8) == "someone else's file")
}
