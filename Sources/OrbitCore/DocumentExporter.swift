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
      }
    }
    try await Self.exportWithSystem(source, to: destination)
    return .fallback
  }

  // MARK: - Word

  static func exportWithWord(_ source: URL, to destination: URL) async throws {
    let fm = FileManager.default
    let stage = stagingRoot.appending(path: "orbit-\(UUID().uuidString)")
    try fm.createDirectory(at: stage, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: stage) }
    // Fixed ASCII names: the user's file name never enters the script text.
    let input = stage.appending(path: "input.\(source.pathExtension.lowercased())")
    let output = stage.appending(path: "output.pdf")
    try fm.copyItem(at: source, to: input)

    let wasRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    let script = """
      tell application id "\(bundleID)"
        open POSIX file "\(appleScriptEscaped(input.path))"
        set theDoc to active document
        save as theDoc file name "\(appleScriptEscaped(output.path))" file format format PDF
        close theDoc saving no
        \(wasRunning ? "" : "quit saving no")
      end tell
      """
    try await runOsascript(script, timeout: 120)
    guard fm.fileExists(atPath: output.path) else { throw ConversionError.wordFailed("Word 没有生成 PDF") }
    try fm.moveItem(at: output, to: destination)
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
        throw ConversionError.wordFailed("超时（\(Int(timeout)) 秒）")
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
    try renderPaginated(text, to: destination)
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
