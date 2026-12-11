import AppKit
import KumoriCore
import SwiftUI
import UniformTypeIdentifiers

/// Opens one 合并为 PDF window per multi-file drop onto the PDF bubble.
@MainActor
final class MergeWindowController: NSObject, NSWindowDelegate {
  private static var open: Set<MergeWindowController> = []
  static var isAnyOpen: Bool { !open.isEmpty }
  /// Called after the last window closes (a pending language relaunch waits for it).
  static var onAllClosed: () -> Void = {}

  private let document: MergeDocument
  private let window: NSWindow
  private let notifier = Notifier()

  static func show(inputs: [DropInput]) {
    let controller = MergeWindowController(inputs: inputs)
    open.insert(controller)
    controller.present()
  }

  private init(inputs: [DropInput]) {
    document = MergeDocument(inputs: inputs)
    window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 600),
                      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                      backing: .buffered, defer: false)
    super.init()
    let host = NSHostingController(rootView: MergeView(document: document, onExport: { [weak self] in self?.export() }))
    host.sceneBridgingOptions = [.toolbars, .title]
    window.contentViewController = host
    window.title = L("合并为 PDF", "Combine into PDF")
    window.minSize = NSSize(width: 640, height: 440)
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.setContentSize(NSSize(width: 860, height: 600))
    window.center()
  }

  private func present() {
    NSApp.activate()
    window.makeKeyAndOrderFront(nil)
    Task {
      await document.load()
      for url in document.fallbackSources { notifier.fallback(url) }
    }
  }

  private func export() {
    switch document.mode {
    case .single:
      guard let first = document.inputs.first?.url else { return }
      let panel = NSSavePanel()
      panel.allowedContentTypes = [.pdf]
      panel.directoryURL = first.deletingLastPathComponent()
      panel.nameFieldStringValue = mergeDefaultName(first: first, fileCount: document.inputs.count)
      panel.beginSheetModal(for: window) { [weak self] response in
        MainActor.assumeIsolated {
          guard let self, response == .OK, let url = panel.url else { return }
          do {
            try self.document.exportSingle(to: url)
            NSWorkspace.shared.activateFileViewerSelecting([url])
            self.window.close()
          } catch {
            self.notifier.failure(url, error)
          }
        }
      }
    case .perFile:
      do {
        let urls = try document.exportPerFile()
        NSWorkspace.shared.activateFileViewerSelecting(urls)
        window.close()
      } catch {
        notifier.failure(document.inputs.first?.url ?? URL(filePath: "/"), error)
      }
    }
  }

  func windowWillClose(_ notification: Notification) {
    Self.open.remove(self)
    if Self.open.isEmpty { Self.onAllClosed() }
  }
}
