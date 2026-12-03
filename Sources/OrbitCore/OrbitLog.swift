import Foundation

/// Append-only diagnostics at ~/Library/Logs/Orbit.log (readable in Console.app). Records failures only.
public enum OrbitLog {
  public static let url = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Logs/Orbit.log")
  private static let lock = NSLock()

  public static func write(_ message: String) {
    let line = "\(Date().formatted(.iso8601)) \(message)\n"
    lock.lock(); defer { lock.unlock() }
    if let h = try? FileHandle(forWritingTo: url) {
      _ = try? h.seekToEnd(); try? h.write(contentsOf: Data(line.utf8)); try? h.close()
    } else {
      try? Data(line.utf8).write(to: url)
    }
  }
}
