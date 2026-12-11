import AppKit
import CoreText
import Foundation

public enum ExportQuality: Sendable, Equatable {
  /// Exported by Microsoft Word: same layout as "Save as PDF" in Word.
  case word
  /// Word unavailable or failed; rendered by the system text engine, layout may differ.
  case fallback
}

public protocol DocumentPDFExporting: Sendable {
  func exportPDF(_ source: URL, to destination: URL) async throws -> ExportQuality
}

/// docx/doc/rtf → PDF. Prefers Microsoft Word via AppleScript; falls back to a CoreText render.
public struct WordExporter: DocumentPDFExporting {
  static let bundleID = "com.microsoft.Word"

  /// Inside Word's sandbox container, so Word can read and write there without a file-access prompt.
  static var stagingRoot: URL {
    FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Containers/\(bundleID)/Data/tmp")
  }

  public static var isWordInstalled: Bool {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
  }

  public init() {}

  public func exportPDF(_ source: URL, to destination: URL) async throws -> ExportQuality {
    if Self.isWordInstalled {
      do {
        try await Self.exportWithWord(source, to: destination)
        return .word
      } catch {
        // fall through to the system renderer; the caller tells the user layout may differ
        KumoriLog.write("Word export failed for \(source.lastPathComponent): \(error.localizedDescription) [\(error)]")
      }
    }
    try await Self.exportWithSystem(source, to: destination)
    return .fallback
  }

  // MARK: - Word

  /// Word exports never overlap: each script addresses Word's document list, so two at once could cross wires.
  static let queue = SerialQueue()
  private static let session = WordSession()

  static func exportWithWord(_ source: URL, to destination: URL) async throws {
    try await queue.run {
      let fm = FileManager.default
      let stage = stagingRoot.appending(path: "kumori-\(UUID().uuidString)")
      try fm.createDirectory(at: stage, withIntermediateDirectories: true)
      defer { try? fm.removeItem(at: stage) }
      // Unique ASCII name: identifies our document in Word, and the user's file name never enters the script.
      let stagedName = "input-\(UUID().uuidString).\(source.pathExtension.lowercased())"
      let input = stage.appending(path: stagedName)
      let output = stage.appending(path: "output.pdf")
      try fm.copyItem(at: source, to: input)

      let running = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
      let launchedByKumori = await session.noteJobStart(wordRunning: running)
      let othersWaiting = await queue.pending > 1
      let quitWhenIdle = launchedByKumori && !othersWaiting
      if quitWhenIdle { await session.forgetLaunch() }
      do {
        try await runOsascript(script(stagedName: stagedName, stagedPath: input.path, outputPath: output.path,
                                      quitWhenIdle: quitWhenIdle), timeout: 120)
      } catch {
        // Best effort: close only our own document if it is still open (e.g. after a timeout).
        try? await runOsascript("""
          tell application id "\(bundleID)" to close (every document whose name is "\(appleScriptEscaped(stagedName))") saving no
          """, timeout: 10)
        throw error
      }
      guard fm.fileExists(atPath: output.path) else { throw ConversionError.wordFailed(L("Word 没有生成 PDF", "Word didn't produce a PDF")) }
      let temp = temporarySibling(of: destination)
      defer { try? fm.removeItem(at: temp) }
      try fm.moveItem(at: output, to: temp)            // may cross volumes; the exclusive rename below never does
      _ = try commitExclusive(temp, to: destination)
    }
  }

  /// The AppleScript for one export. It finds the document it opened by its unique staged name and closes only that
  /// one. `quitWhenIdle` quits Word only if no documents are left open — so the user's own documents are never lost.
  static func script(stagedName: String, stagedPath: String, outputPath: String, quitWhenIdle: Bool) -> String {
    let name = appleScriptEscaped(stagedName)
    return """
      tell application id "\(bundleID)"
        open POSIX file "\(appleScriptEscaped(stagedPath))"
        set theDoc to missing value
        repeat 100 times
          try
            set theDoc to first document whose name is "\(name)"
            exit repeat
          end try
          delay 0.1
        end repeat
        if theDoc is missing value then error "Kumori: document did not open"
        save as theDoc file name "\(appleScriptEscaped(outputPath))" file format format PDF
        close theDoc saving no
        \(quitWhenIdle ? "if (count of documents) is 0 then quit" : "")
      end tell
      """
  }

  static func appleScriptEscaped(_ s: String) -> String {
    s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
  }

  static func runOsascript(_ script: String, timeout: TimeInterval) async throws {
    try await Task.detached {
      let p = Process()
      p.executableURL = URL(filePath: "/usr/bin/osascript")
      p.arguments = ["-e", script]
      let err = Pipe()
      p.standardError = err
      p.standardOutput = FileHandle.nullDevice
      try p.run()
      let deadline = Date().addingTimeInterval(timeout)
      while p.isRunning && Date() < deadline { try await Task.sleep(for: .milliseconds(100)) }
      if p.isRunning {
        p.terminate()
        throw ConversionError.wordFailed(L("超时（\(Int(timeout)) 秒）", "timed out after \(Int(timeout)) seconds"))
      }
      if p.terminationStatus != 0 {
        let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        throw ConversionError.wordFailed(msg.trimmingCharacters(in: .whitespacesAndNewlines))
      }
    }.value
  }

  // MARK: - System fallback

  /// Reads the document with the system importer and lays it out on Letter pages (72 pt margins) with CoreText.
  public static func exportWithSystem(_ source: URL, to destination: URL) async throws {
    let type: NSAttributedString.DocumentType
    switch source.pathExtension.lowercased() {
    case "docx": type = .officeOpenXML
    case "doc": type = .docFormat
    case "rtf": type = .rtf
    default: throw ConversionError.unreadable(source)
    }
    let text: NSAttributedString
    do {
      text = try NSAttributedString(url: source, options: [.documentType: type], documentAttributes: nil)
    } catch {
      throw ConversionError.unreadable(source)
    }
    guard text.length > 0 else { throw ConversionError.unreadable(source) }
    let temp = temporarySibling(of: destination)
    defer { try? FileManager.default.removeItem(at: temp) }
    try renderPaginated(text, to: temp)
    _ = try commitExclusive(temp, to: destination)
  }

  static func renderPaginated(_ text: NSAttributedString, to destination: URL) throws {
    var page = CGRect(x: 0, y: 0, width: 612, height: 792)
    let frameRect = page.insetBy(dx: 72, dy: 72)
    guard let ctx = CGContext(destination as CFURL, mediaBox: &page, nil)
    else { throw ConversionError.writeFailed(destination) }
    let setter = CTFramesetterCreateWithAttributedString(text)
    var location = 0
    repeat {
      ctx.beginPDFPage(nil)
      let frame = CTFramesetterCreateFrame(setter, CFRange(location: location, length: 0), CGPath(rect: frameRect, transform: nil), nil)
      CTFrameDraw(frame, ctx)
      let visible = CTFrameGetVisibleStringRange(frame)
      ctx.endPDFPage()
      if visible.length == 0 { break }
      location += visible.length
    } while location < text.length
    ctx.closePDF()
  }
}

/// Remembers whether Kumori started Word, so it only quits a Word it launched itself.
actor WordSession {
  private var launchedByKumori = false

  /// Returns whether Word was launched by Kumori for the current run of jobs.
  func noteJobStart(wordRunning: Bool) -> Bool {
    if !wordRunning { launchedByKumori = true }
    return launchedByKumori
  }

  /// Called when the last queued job is about to ask Word to quit; a later job starts the bookkeeping afresh.
  func forgetLaunch() {
    launchedByKumori = false
  }
}
