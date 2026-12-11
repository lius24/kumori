import AppKit
import KumoriCore

/// Wires the drag watcher, the ring and the converters together.
@MainActor
final class AppController {
  private let status: StatusMenu
  private let watcher = DragWatcher()
  private let panel = RingPanel()
  private let notifier = Notifier()
  private let converter = ImageConverter()
  private let airdrop = AirDropSender()
  private let webStore = WebImageStore()
  /// A finished 识别文字 / 复制为图片 result held back because the user copied something else meanwhile; written when
  /// they press 复制 on its notification. Only the latest is kept.
  private var pendingCopy: (id: String, write: () throws -> Void)?
  /// The clipboard's change count right after Kumori's latest write, so one job finishing doesn't look like the user
  /// copying something to another job still running.
  private var lastOwnWrite: Int?
  /// Web images dropped but not yet handed over by the browser (up to 15 s each); a language relaunch waits.
  private var pendingWebDrops = 0

  init(status: StatusMenu) {
    self.status = status
  }

  func start() {
    watcher.isPaused = { [unowned self] in status.isPaused }
    status.otherWorkInProgress = { [unowned self] in MergeWindowController.isAnyOpen || pendingWebDrops > 0 }
    status.willRelaunch = { [unowned self] in
      if let id = pendingCopy?.id { notifier.withdraw(id) }  // its 复制 would do nothing in the new instance
    }
    MergeWindowController.onAllClosed = { [unowned self] in status.relaunchIfIdle() }
    status.webpAvailable = { [unowned self] in converter.webpAvailable }
    watcher.onTrigger = { [unowned self] cursor, content in
      let bubbles = ringBubbles(content, webpAvailable: converter.webpAvailable,
                                airdropAvailable: AirDropSender.isAvailable,
                                trashAvailable: notifier.canShowAlerts, disabled: status.disabledBubbles)
      notifier.refreshSettings()  // picks up a change in System Settings for the next drag
      guard !bubbles.isEmpty else { return }
      var webFormat: Format?
      if case .webImage(let format) = content { webFormat = format }
      panel.show(bubbles: bubbles, around: cursor, webFormat: webFormat)
    }
    watcher.onMouseUp = { [unowned self] in panel.handleMouseUp() }
    panel.onDrop = { [unowned self] bubble, items in
      resolve(items) { [unowned self] urls in
        let plan = dropPlan(bubble: bubble, urls: urls)
        if case .nothing = plan, case .promised = items, let url = urls.first {
          // The browser's image turned out not to fit the bubble (e.g. it came as PNG and 转 PNG was chosen).
          notifier.failures(L("这张网页图片没法这样处理", "Can't use this web image for that"),
                            [FileFailure(url: url, reason: L("浏览器给的是 \(url.pathExtension.uppercased()) 图片，这个操作用不上", "The browser gave a \(url.pathExtension.uppercased()) image, which this action can't use"))])
        }
        handle(plan)
      }
    }
    watcher.start()
    notifier.onPutBack = { [unowned self] items in putBack(items) }
    notifier.onCopy = { [unowned self] id in
      // Older ones are withdrawn (see clipboardJob), and so is the held one before a language relaunch; a click
      // that still reaches here says so rather than doing nothing.
      guard let pending = pendingCopy, pending.id == id else { notifier.expired(); return }
      pendingCopy = nil
      do {
        try pending.write()
        lastOwnWrite = NSPasteboard.general.changeCount
      } catch {
        notifier.failures(L("复制失败", "Copy failed"), [FileFailure(url: URL(filePath: L("/剪贴板", "/Clipboard")), reason: error.localizedDescription)])
      }
    }
    notifier.start()
  }

  private func handle(_ plan: DropPlan) {
    switch plan {
    case .nothing:
      return
    case .zip(let items):
      runBusy {
        do {
          _ = try await Task.detached { try Zipper.zip(items, to: zipDestination(for: items, isTaken: fileExists)) }.value
        } catch {
          self.notifier.failures(L("压缩失败", "Compression failed"), [FileFailure(url: items[0], reason: error.localizedDescription)])
        }
      }
    case .copyPaths(let urls):
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(copyPathsText(urls), forType: .string)
      lastOwnWrite = NSPasteboard.general.changeCount
      notifier.copiedPaths(urls)
    case .recognizeText(let inputs):
      let converter = self.converter
      clipboardJob(inputs, working: L("正在识别文字…", "Recognizing text…"), failedTitle: L("识别文字失败", "Couldn't recognize text")) {
        try await Task.detached { try await TextRecognizer(converter: converter).recognize(inputs) }.value
      } write: { text in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
      } done: { notifier, text, skipped, id in
        notifier.copiedText(text, skipped: skipped, id: id)
      } held: { notifier, text, skipped, id in
        let s = textSummary(text)
        notifier.readyToCopy(L("文字已识别好", "Text is ready"), L("\(s.characters) 个字 · \(s.preview)", "\(plural(s.characters, "character", "characters")) · \(s.preview)"), skipped: skipped, id: id)
      }
    case .copyImages(let inputs):
      let converter = self.converter
      clipboardJob(inputs, working: L("正在准备图片…", "Preparing images…"), failedTitle: L("复制图片失败", "Couldn't copy images")) {
        try await Task.detached { try ImageClipboard.payloads(inputs, converter: converter) }.value
      } write: { payloads in
        try ImageClipboard.write(payloads, to: .general)
      } done: { notifier, payloads, skipped, id in
        notifier.copiedImages(payloads.count, skipped: skipped, id: id)
      } held: { notifier, payloads, skipped, id in
        notifier.readyToCopy(L("\(payloads.count) 张图片已准备好", "\(plural(payloads.count, "image", "images")) ready"), L("可以粘贴到聊天或文档里", "You can paste them into a chat or document"), skipped: skipped, id: id)
      }
    case .airdrop(let urls):
      airdrop.send(urls)
    case .trash(let urls):
      let result = Trasher().trash(urls)
      notifier.trashed(result.trashed)
      notifier.failures(L("没能移到废纸篓", "Couldn't move to Trash"), result.failed.map { FileFailure(url: $0.0, reason: $0.1.localizedDescription) })
    case .merge(let inputs):
      MergeWindowController.show(inputs: inputs)
    case .convertEach(let target, let inputs):
      let outputs = plannedOutputs(for: inputs.map(\.url), fileExtension: target.fileExtension, isTaken: fileExists)
      runBusy {
        var relocated: [URL] = [], failed: [FileFailure] = []
        for (input, output) in zip(inputs, outputs) {
          let converter = self.converter
          do {
            let written = try await Task.detached { try converter.convert(input.url, to: target, destination: output) }.value
            if Self.wasRelocated(input.url, written) { relocated.append(written) }
          } catch {
            failed.append(FileFailure(url: input.url, reason: error.localizedDescription))
          }
        }
        self.notifier.failures(L("转换失败", "Conversion failed"), failed)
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
          self.notifier.failures(L("转换失败", "Conversion failed"), [FileFailure(url: input.url, reason: error.localizedDescription)])
        }
      }
    }
  }

  /// Turns a drop into files. A browser image is asked for right away (this runs inside the drop) and written into a
  /// fresh folder of Kumori's; if the browser hasn't delivered within 15 s, or can't, the image data that came with
  /// the drag is written instead. `then` runs once, on the main actor.
  private func resolve(_ items: DroppedItems, then: @escaping @MainActor ([URL]) -> Void) {
    guard case .promised(let receiver, let fallback) = items else {
      if case .files(let urls) = items { then(urls) }
      return
    }
    let store = webStore
    store.removeOld()
    let failed: @MainActor (String) -> Void = { [unowned self] reason in
      notifier.failures(L("没能拿到网页图片", "Couldn't get the web image"), [FileFailure(url: URL(filePath: L("/网页图片", "/Web Image")), reason: reason)])
    }
    let folder: URL
    do { folder = try store.makeDropFolder() } catch { failed(error.localizedDescription); return }
    let once = Once()
    pendingWebDrops += 1
    let finish: @MainActor (URL?, String) -> Void = { [unowned self] url, reason in
      guard once.claim() else { return }
      pendingWebDrops -= 1
      defer { status.relaunchIfIdle() }  // after `then`, whose conversion counts as busy from its first line
      // A delivered file Kumori can't read (odd extension, an error page under an image name) falls back too.
      if let url, deliveredImageIsUsable(url) { then([url]); return }
      if let (data, format) = fallback, let written = try? store.writeFallback(data, format: format, in: folder) {
        then([written])
      } else {
        failed(url.map { L("浏览器给的文件“\($0.lastPathComponent)”读不出来", "Couldn't read the file “\($0.lastPathComponent)” from the browser") } ?? reason)
      }
    }
    guard let receiver else { finish(nil, L("浏览器没有提供图片文件", "The browser didn't provide an image file")); return }
    // The reader runs on the queue given here. It must be the main queue: this closure is written inside a
    // main-actor method, so Swift 6 checks at run time that it runs on the main thread (a background queue crashed).
    // The browser writes the file before calling it, so nothing slow happens here.
    receiver.receivePromisedFiles(atDestination: folder, options: [:], operationQueue: .main) { url, error in
      MainActor.assumeIsolated { finish(error == nil ? url : nil, error?.localizedDescription ?? "") }
    }
    Task { @MainActor in
      try? await Task.sleep(for: .seconds(15))
      finish(nil, L("浏览器 15 秒内没有交出图片", "The browser didn't hand over the image within 15 seconds"))
    }
  }

  /// Silent when everything is back under its own name; says so when a name had to change or it failed.
  private func putBack(_ items: [TrashedItem]) {
    var renamed: [(original: URL, restored: URL)] = [], failed: [FileFailure] = []
    for item in items {
      let result = Trasher().putBack([item])
      failed += result.failed.map { FileFailure(url: $0.0.original, reason: $0.1.localizedDescription) }
      if let restored = result.restored.first, restored.lastPathComponent != item.original.lastPathComponent {
        renamed.append((item.original, restored))
      }
    }
    notifier.failures(L("无法放回", "Couldn't put items back"), failed)
    notifier.restoredRenamed(renamed)
  }

  /// 识别文字 / 复制为图片: runs `make` off the main thread; after 1.5 s says it's working. When done, writes the result
  /// to the clipboard — unless the user copied something else meanwhile: then it's held for the notification's 复制.
  /// Unreadable files are skipped and named in the result's notification. Every notification of one job shares an
  /// id, so each replaces the previous one.
  private func clipboardJob<Result>(
    _ inputs: [DropInput], working: String, failedTitle: String,
    make: @escaping () async throws -> (Result, [FileFailure]),
    write: @escaping (Result) throws -> Void,
    done: @escaping (Notifier, Result, [FileFailure], String) -> Void,
    held: @escaping (Notifier, Result, [FileFailure], String) -> Void
  ) {
    let guardian = ClipboardGuard(.general)
    let id = UUID().uuidString
    runBusy {
      let slow = Task { @MainActor in
        try await Task.sleep(for: .seconds(1.5))
        // The job may have finished while this wake-up was queued: never let "working" replace its result.
        guard !Task.isCancelled else { return }
        self.notifier.working(working, id: id)
      }
      do {
        let (result, skipped) = try await make()
        slow.cancel()
        // Held results are reachable only through the notification's 复制 — without banners, write anyway.
        if guardian.isUntouched(.general, lastOwnWrite: self.lastOwnWrite) || !self.notifier.canShowAlerts {
          try write(result)
          self.lastOwnWrite = NSPasteboard.general.changeCount
          done(self.notifier, result, skipped, id)
        } else {
          // Only the latest held result is kept (images can be large); withdraw the older one's 复制 notification.
          if let older = self.pendingCopy?.id { self.notifier.withdraw(older) }
          self.pendingCopy = (id, { try write(result) })
          held(self.notifier, result, skipped, id)
        }
      } catch {
        slow.cancel()
        self.notifier.failures(failedTitle, inputs.map { FileFailure(url: $0.url, reason: error.localizedDescription) }, id: id)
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

/// Lets only the first of several racing callbacks through.
@MainActor
private final class Once {
  private var used = false
  func claim() -> Bool {
    defer { used = true }
    return !used
  }
}
