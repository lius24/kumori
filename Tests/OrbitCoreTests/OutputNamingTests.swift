import Foundation
import Testing
@testable import OrbitCore

@Test func naming() {
  let src = URL(filePath: "/x/IMG_2041.HEIC")
  #expect(uniqueOutputURL(for: src, fileExtension: "jpg") { _ in false }.path == "/x/IMG_2041.jpg")
  let taken: Set = ["/x/IMG_2041.jpg", "/x/IMG_2041 2.jpg"]
  #expect(uniqueOutputURL(for: src, fileExtension: "jpg") { taken.contains($0.path) }.path == "/x/IMG_2041 3.jpg")
  #expect(uniqueOutputURL(for: URL(filePath: "/x/报告 \"终稿\".docx"), fileExtension: "pdf") { _ in false }.path == "/x/报告 \"终稿\".pdf")
  #expect(mergeDefaultName(first: src, fileCount: 4) == "IMG_2041 等 4 个文件.pdf")
}

@Test func batchOutputsDoNotCollide() {
  let out = plannedOutputs(for: [URL(filePath: "/x/a.HEIC"), URL(filePath: "/x/a.png")], fileExtension: "jpg") { _ in false }
  #expect(out.map(\.path) == ["/x/a.jpg", "/x/a 2.jpg"])
}
