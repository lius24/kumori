import AppKit

/// AirDrop's sheet belongs to the frontmost app, so Kumori has to come forward to show it. Afterwards — sent,
/// cancelled or failed — the app the user was in gets the focus back.
@MainActor
final class AirDropSender: NSObject, NSSharingServiceDelegate {
  private var previous: NSRunningApplication?
  /// Held until a delegate callback arrives; nothing else in Kumori keeps the service alive.
  private var service: NSSharingService?

  static var isAvailable: Bool { NSSharingService(named: .sendViaAirDrop) != nil }

  func send(_ urls: [URL]) {
    guard let service = NSSharingService(named: .sendViaAirDrop) else { return }
    let front = NSWorkspace.shared.frontmostApplication
    if front?.processIdentifier != ProcessInfo.processInfo.processIdentifier { previous = front }  // keep the first one
    service.delegate = self
    self.service = service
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
    service = nil
  }
}
