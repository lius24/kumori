import Foundation
import Testing
@testable import KumoriCore

private actor Log {
  var events: [String] = []
  func add(_ e: String) { events.append(e) }
}

@Test func serialQueueRunsJobsOneAtATime() async throws {
  let queue = SerialQueue(), log = Log()
  async let a: Int = queue.run { await log.add("a+"); try await Task.sleep(for: .milliseconds(80)); await log.add("a-"); return 1 }
  try await Task.sleep(for: .milliseconds(10))
  async let b: Int = queue.run { await log.add("b+"); await log.add("b-"); return 2 }
  #expect(try await a + b == 3)
  #expect(await log.events == ["a+", "a-", "b+", "b-"])
}

@Test func serialQueueKeepsGoingAfterFailure() async throws {
  let queue = SerialQueue()
  struct Boom: Error {}
  await #expect(throws: Boom.self) { try await queue.run { throw Boom() } }
  #expect(try await queue.run { 7 } == 7)
}

@Test func wordScriptTargetsOnlyItsOwnDocument() {
  let script = WordExporter.script(stagedName: "input-ABC.docx", stagedPath: "/s/input-ABC.docx",
                                   outputPath: "/s/output.pdf", quitWhenIdle: true)
  #expect(!script.contains("active document"))
  #expect(script.contains("first document whose name is \"input-ABC.docx\""))
  #expect(script.contains("if (count of documents) is 0 then quit"))
  #expect(!WordExporter.script(stagedName: "x.docx", stagedPath: "/s/x.docx", outputPath: "/s/o.pdf", quitWhenIdle: false)
    .contains("quit"))
}
