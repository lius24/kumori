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
    case .unreadable: "文件读不出来，可能已损坏或格式不受支持"
    case .writeFailed: "写入输出文件失败"
    case .toolMissing(let tool): "找不到 \(tool)"
    case .toolFailed(let tool, let code, let msg): "\(tool) 出错（\(code)）：\(msg)"
    case .wordFailed(let msg): "Word 导出失败：\(msg)"
    case .noText: "没有识别到文字"
    case .notInTrash: "已不在废纸篓里，无法放回"
    case .insidePhotosLibrary: "这是“照片”图库里的文件，Kumori 不会动它"
    case .crossVolume: "原位置和废纸篓不在同一个磁盘上，没能搬回去"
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
