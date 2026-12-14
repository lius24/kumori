import Foundation
import Testing
@testable import KumoriCore

@Test func webImageFormatFromPromise() {
  #expect(webImageFormat(promisedType: "public.jpeg", availableTypes: []) == .jpg)
  #expect(webImageFormat(promisedType: "public.png", availableTypes: []) == .png)
  #expect(webImageFormat(promisedType: "org.webmproject.webp", availableTypes: []) == .webp)
  #expect(webImageFormat(promisedType: "com.compuserve.gif", availableTypes: ["public.png"]) == nil)
}

@Test func webImageFormatFromData() {
  #expect(webImageFormat(promisedType: nil, availableTypes: ["public.utf8-plain-text", "public.tiff", "public.png"]) == .png)
  #expect(webImageFormat(promisedType: "", availableTypes: ["public.jpeg", "public.tiff"]) == .jpg)
  #expect(webImageFormat(promisedType: nil, availableTypes: ["public.tiff"]) == .tiff)
}

@Test func webImageFormatIgnoresNonImages() {
  #expect(webImageFormat(promisedType: nil, availableTypes: ["public.url", "public.utf8-plain-text", "public.rtf"]) == nil)
}

@Test(.chinese) func storeWritesFallbackAndCleansOld() throws {
  let store = WebImageStore(root: Fixtures.tempDir("web"))
  let a = try store.makeDropFolder(), b = try store.makeDropFolder()
  #expect(a != b)
  let data = Data([1, 2, 3])
  let file = try store.writeFallback(data, format: .png, in: a)
  #expect(file.lastPathComponent == "网页图片.png")
  #expect(try Data(contentsOf: file) == data)
  try FileManager.default.setAttributes([.modificationDate: Date.now.addingTimeInterval(-7200)], ofItemAtPath: a.path)
  store.removeOld()
  #expect(!FileManager.default.fileExists(atPath: a.path))
  #expect(FileManager.default.fileExists(atPath: b.path))
}

@Test func fallbackPrefersPredictedFormat() {
  #expect(fallbackOrder(preferring: .jpg) == [.jpg, .png, .tiff])
  #expect(fallbackOrder(preferring: .tiff) == [.tiff, .png, .jpg])
  #expect(fallbackOrder(preferring: .png) == [.png, .jpg, .tiff])
  #expect(fallbackOrder(preferring: .webp) == [.png, .jpg, .tiff])   // no WebP data on a drag: keep the usual order
  #expect(fallbackOrder(preferring: nil) == [.png, .jpg, .tiff])
}

@Test func deliveredImageUsability() throws {
  let dir = Fixtures.tempDir()
  let good = dir.appending(path: "Unknown.jpeg")
  Fixtures.write(Fixtures.image(width: 4, height: 4), to: good, type: .jpeg)
  #expect(deliveredImageIsUsable(good))

  let garbage = dir.appending(path: "fake.jpg")
  try Data("<html>not an image</html>".utf8).write(to: garbage)
  #expect(!deliveredImageIsUsable(garbage))                         // CDN sent an error page under an image name

  let jfif = dir.appending(path: "photo.jfif")
  try FileManager.default.copyItem(at: good, to: jfif)
  #expect(!deliveredImageIsUsable(jfif))                            // Kumori can't route this extension

  #expect(!deliveredImageIsUsable(dir.appending(path: "missing.png")))
}
