import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  let statusMenu = StatusMenu()
  private lazy var controller = AppController(status: statusMenu)

  func applicationDidFinishLaunching(_ notification: Notification) {
    statusMenu.install()
    controller.start()
  }
}
