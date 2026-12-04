import Foundation
import Testing
@testable import OrbitCore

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

@Test func storeWritesFallbackAndCleansOld() throws {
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
