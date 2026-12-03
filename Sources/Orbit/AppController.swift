import AppKit
import OrbitCore

/// Wires the drag watcher, the ring and the converters together.
@MainActor
final class AppController {
  private let status: StatusMenu
  private let watcher = DragWatcher()
  private let panel = RingPanel()
  private let notifier = Notifier()
  private let converter = ImageConverter()

  init(status: StatusMenu) {
    self.status = status
  }

  func start() {
    watcher.isPaused = { [unowned self] in status.isPaused }
    watcher.onTrigger = { [unowned self] cursor, urls in
      let bubbles = ringBubbles(urls: urls, webpAvailable: converter.webpAvailable,
                                airdropAvailable: NSSharingService(named: .sendViaAirDrop) != nil,
                                trashAvailable: notifier.canShowAlerts)
      notifier.refreshSettings()  // picks up a change in System Settings for the next drag
      guard !bubbles.isEmpty else { return }
      panel.show(bubbles: bubbles, around: cursor)
    }
    watcher.onMouseUp = { [unowned self] in panel.handleMouseUp() }
    panel.onDrop = { [unowned self] bubble, urls in handle(dropPlan(bubble: bubble, urls: urls)) }
    watcher.start()
    notifier.onPutBack = { [unowned self] items in putBack(items) }
    notifier.start()
  }

  private func handle(_ plan: DropPlan) {
    switch plan {
    case .nothing:
      return
    case .recognizeText(let inputs):
      let converter = self.converter
      runBusy {
        do {
          let text = try await Task.detached { try await TextRecognizer(converter: converter).text(in: inputs) }.value
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(text, forType: .string)
          self.notifier.copiedText(text)
        } catch {
          self.notifier.actionFailed("识别文字失败", inputs[0].url, error)
        }
      }
    case .copyImages(let inputs):
      let converter = self.converter
      runBusy {
        do {
          let payloads = try await Task.detached { try ImageClipboard.payloads(inputs, converter: converter) }.value
          self.notifier.copiedImages(try ImageClipboard.write(payloads, to: .general))
        } catch {
          self.notifier.actionFailed("复制图片失败", inputs[0].url, error)
        }
      }
    case .airdrop(let urls):
      guard let service = NSSharingService(named: .sendViaAirDrop) else { return }
      NSApp.activate()  // the AirDrop sheet belongs to the frontmost app
      service.perform(withItems: urls)
    case .trash(let urls):
      let result = Trasher().trash(urls)
      notifier.trashed(result.trashed)
      for (url, error) in result.failed { notifier.actionFailed("没能移到废纸篓", url, error) }
    case .merge(let inputs):
      MergeWindowController.show(inputs: inputs)
    case .convertEach(let target, let inputs):
      let outputs = plannedOutputs(for: inputs.map(\.url), fileExtension: target.fileExtension, isTaken: fileExists)
      runBusy {
        var relocated: [URL] = []
        for (input, output) in zip(inputs, outputs) {
          let converter = self.converter
          do {
            let written = try await Task.detached { try converter.convert(input.url, to: target, destination: output) }.value
            if Self.wasRelocated(input.url, written) { relocated.append(written) }
          } catch {
            self.notifier.failure(input.url, error)
          }
        }
        Self.reveal(relocated)
        if !relocated.isEmpty { self.notifier.savedToDownloads(relocated) }
      }
    case .singlePDF(let input):
      let output = uniqueOutputURL(for: input.url, fileExtension: "pdf", isTaken: fileExists)
      runBusy {
        do {
          if input.format.isImage {
            let converter = self.converter
            let written = try await Task.detached {
              try PDFMaker.writeImagePDF(source: input.url, destination: output, converter: converter)
            }.value
            if Self.wasRelocated(input.url, written) {
              Self.reveal([written])
              self.notifier.savedToDownloads([written])
            }
          } else if try await WordExporter().exportPDF(input.url, to: output) == .fallback {
            self.notifier.fallback(input.url)
          }
        } catch {
          self.notifier.failure(input.url, error)
        }
      }
    }
  }

  /// Silent when everything is back under its own name; says so when a name had to change or it failed.
  private func putBack(_ items: [TrashedItem]) {
    for item in items {
      let result = Trasher().putBack([item])
      for (failed, error) in result.failed { notifier.actionFailed("无法放回", failed.original, error) }
      if let restored = result.restored.first, restored.lastPathComponent != item.original.lastPathComponent {
        notifier.restoredRenamed(item.original, as: restored)
      }
    }
  }

  /// True when the output went to the fallback folder (e.g. a photo dragged out of Photos).
  private static func wasRelocated(_ source: URL, _ output: URL) -> Bool {
    output.deletingLastPathComponent().standardizedFileURL != source.deletingLastPathComponent().standardizedFileURL
  }

  /// Shows relocated outputs in Finder, since they are not where the user dragged from.
  private static func reveal(_ urls: [URL]) {
    guard !urls.isEmpty else { return }
    NSWorkspace.shared.activateFileViewerSelecting(urls)
  }

  private func runBusy(_ work: @escaping @MainActor () async -> Void) {
    status.setBusy(true)
    Task { @MainActor in
      await work()
      status.setBusy(false)
    }
  }
}
