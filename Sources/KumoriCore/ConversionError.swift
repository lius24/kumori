import Foundation

public enum ConversionError: Error, Equatable, Sendable {
  case unreadable(URL)
  case writeFailed(URL)
  case toolMissing(String)
  case toolFailed(String, Int32, String)
  case wordFailed(String)
  case noText
  case notInTrash
  case insidePhotosLibrary
  /// A rename between two volumes (EXDEV): the caller moves the file onto the target volume first.
  case crossVolume
}

extension ConversionError: LocalizedError {
  public var errorDescription: String? {
    switch self {
    case .unreadable: L("文件读不出来，可能已损坏或格式不受支持", "Couldn't read the file. It may be damaged or in an unsupported format.")
    case .writeFailed: L("写入输出文件失败", "Couldn't write the output file")
    case .toolMissing(let tool): L("找不到 \(tool)", "\(tool) not found")
    case .toolFailed(let tool, let code, let msg): L("\(tool) 出错（\(code)）：\(msg)", "\(tool) failed (\(code)): \(msg)")
    case .wordFailed(let msg): L("Word 导出失败：\(msg)", "Word export failed: \(msg)")
    case .noText: L("没有识别到文字", "No text found")
    case .notInTrash: L("已不在废纸篓里，无法放回", "It's no longer in the Trash, so it can't be put back")
    case .insidePhotosLibrary: L("这是“照片”图库里的文件，Kumori 不会动它", "This file is inside the Photos library; Kumori leaves it alone")
    case .crossVolume: L("原位置和废纸篓不在同一个磁盘上，没能搬回去", "The original location is on a different disk from the Trash, so it couldn't be moved back")
    }
  }
}

/// Runs an executable with an argument array (no shell). Throws `toolFailed` on non-zero exit.
func runTool(_ executable: URL, _ arguments: [String], name: String) throws {
  let p = Process()
  p.executableURL = executable
  p.arguments = arguments
  let err = Pipe()
  p.standardError = err
  p.standardOutput = FileHandle.nullDevice
  try p.run()
  p.waitUntilExit()
  if p.terminationStatus != 0 {
    let msg = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    throw ConversionError.toolFailed(name, p.terminationStatus, msg.trimmingCharacters(in: .whitespacesAndNewlines))
  }
}
