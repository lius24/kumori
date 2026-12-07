import Foundation
import Testing
@testable import KumoriCore

@Test func detect() {
  #expect(Format.detect(URL(filePath: "/x/IMG.HEIC")) == .heic)
  #expect(Format.detect(URL(filePath: "/x/a.jpeg")) == .jpg)
  #expect(Format.detect(URL(filePath: "/x/a.HEIF")) == .heic)
  #expect(Format.detect(URL(filePath: "/x/r.Docx")) == .docx)
  #expect(Format.detect(URL(filePath: "/x/s.tif")) == .tiff)
  #expect(Format.detect(URL(filePath: "/x/notes.txt")) == nil)
  #expect(Format.detect(URL(filePath: "/x/dir/", directoryHint: .isDirectory)) == nil)
}

@Test func supportedInputsKeepsOrderAndDropsUnknown() {
  let urls = [URL(filePath: "/x/b.png"), URL(filePath: "/x/n.txt"), URL(filePath: "/x/a.HEIC")]
  #expect(supportedInputs(urls) == [DropInput(url: urls[0], format: .png), DropInput(url: urls[2], format: .heic)])
}
