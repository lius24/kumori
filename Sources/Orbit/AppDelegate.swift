import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  let statusMenu = StatusMenu()
  /// Wired by the drag pipeline (Task 9).
  var onLaunch: (() -> Void)?

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusMenu.install()
    onLaunch?()
  }
}
