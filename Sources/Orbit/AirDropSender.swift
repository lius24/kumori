import AppKit

/// AirDrop's sheet belongs to the frontmost app, so Orbit has to come forward to show it. Afterwards — sent,
/// cancelled or failed — the app the user was in gets the focus back.
@MainActor
final class AirDropSender: NSObject, NSSharingServiceDelegate {
  private var previous: NSRunningApplication?

  static var isAvailable: Bool { NSSharingService(named: .sendViaAirDrop) != nil }

  func send(_ urls: [URL]) {
    guard let service = NSSharingService(named: .sendViaAirDrop) else { return }
    let front = NSWorkspace.shared.frontmostApplication
    previous = front?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : front
    service.delegate = self
    NSApp.activate()
    service.perform(withItems: urls)
  }

  nonisolated func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
    Task { @MainActor in self.returnFocus() }
  }

  nonisolated func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
    Task { @MainActor in self.returnFocus() }
  }

  private func returnFocus() {
    previous?.activate()
    previous = nil
  }
}
