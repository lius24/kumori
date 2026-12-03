import Foundation
import Testing
@testable import OrbitCore

private let a = DropInput(url: URL(filePath: "/x/a.HEIC"), format: .heic)
private let b = DropInput(url: URL(filePath: "/x/b.jpg"), format: .jpg)
private let c = DropInput(url: URL(filePath: "/x/c.docx"), format: .docx)
private let p = DropInput(url: URL(filePath: "/x/p.pdf"), format: .pdf)
private let p2 = DropInput(url: URL(filePath: "/x/p2.pdf"), format: .pdf)

@Test func plans() {
  #expect(dropPlan(target: .jpg, inputs: [a, b, c]) == .convertEach(.jpg, [a]))
  #expect(dropPlan(target: .jpg, inputs: [b]) == .nothing)
  #expect(dropPlan(target: .pdf, inputs: [a]) == .singlePDF(a))
  #expect(dropPlan(target: .pdf, inputs: [a, c]) == .merge([a, c]))
  #expect(dropPlan(target: .pdf, inputs: [p, p2]) == .merge([p, p2]))
  #expect(dropPlan(target: .pdf, inputs: [p]) == .nothing)
}
