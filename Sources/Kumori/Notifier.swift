import AppKit
import KumoriCore
import UserNotifications

/// System notifications: failures, Word fallbacks, and results that land somewhere other than next to the original
/// (clipboard, ~/Downloads, the Trash — the last with a 放回 button). Ordinary conversions stay silent.
/// Failures of a batch are always one notification, never one per file.
@MainActor
final class Notifier: NSObject {
  /// Called when the user presses 放回 on a trash notification.
  var onPutBack: ([TrashedItem]) -> Void = { _ in }
  /// Called with the notification's id when the user presses 复制 on a "ready to copy" notification.
  var onCopy: (String) -> Void = { _ in }
  /// Whether banners can appear — without them there is no 放回, so the ring hides 废纸篓. Refreshed on every drag.
  private(set) var canShowAlerts = false

  private nonisolated static let trashCategory = "trash"
  private nonisolated static let putBackAction = "putBack"
  private nonisolated static let copyCategory = "copy"
  private nonisolated static let copyAction = "copy"
  private nonisolated static let itemsKey = "items"

  func start() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    center.setNotificationCategories([
      UNNotificationCategory(identifier: Self.trashCategory,
                             actions: [UNNotificationAction(identifier: Self.putBackAction, title: L("放回", "Put Back"))],
                             intentIdentifiers: []),
      UNNotificationCategory(identifier: Self.copyCategory,
                             actions: [UNNotificationAction(identifier: Self.copyAction, title: L("复制", "Copy"))],
                             intentIdentifiers: []),
    ])
    center.requestAuthorization(options: [.alert]) { granted, error in
      if !granted { KumoriLog.write("notifications not authorized: \(error.map { "\($0)" } ?? "user declined or not asked")") }
      Task { @MainActor in self.refreshSettings() }
    }
  }

  func refreshSettings() {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let ok = settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
      Task { @MainActor in self.canShowAlerts = ok }
    }
  }

  /// One notification for any number of failed files: "a.png 等 3 个：reason".
  func failures(_ title: String, _ failures: [FileFailure], id: String? = nil) {
    guard !failures.isEmpty else { return }
    post(title: failures.count == 1 ? title : L("\(title)（\(failures.count) 个）", "\(title) (\(failures.count))"), body: failureSummary(failures), id: id, log: true)
  }

  func failure(_ file: URL, _ error: Error) {
    failures(L("转换失败", "Conversion failed"), [FileFailure(url: file, reason: error.localizedDescription)])
  }

  func fallback(_ file: URL) {
    post(title: L("已改用系统方式转换", "Converted with macOS instead"), body: L("\(file.lastPathComponent)：未能用 Word 转换，排版可能有出入", "\(file.lastPathComponent): Word couldn't convert it, so the layout may differ"), log: true)
  }

  /// "正在…" for a job that is taking a while; the result posted later with the same `id` replaces it.
  func working(_ title: String, id: String) {
    post(title: title, body: L("完成后会放进剪贴板", "It'll be copied to the clipboard when it's done"), id: id)
  }

  func copiedText(_ text: String, skipped: [FileFailure], id: String) {
    let s = textSummary(text)
    post(title: L("已复制识别出的文字", "Copied the recognized text"), body: L("\(s.characters) 个字 · \(s.preview)", "\(plural(s.characters, "character", "characters")) · \(s.preview)") + Self.skippedLine(skipped), id: id)
  }

  func copiedImages(_ count: Int, skipped: [FileFailure], id: String) {
    post(title: L("已复制 \(count) 张图片", "Copied \(plural(count, "image", "images"))"), body: L("可以直接粘贴到聊天或文档里", "Ready to paste into a chat or document") + Self.skippedLine(skipped), id: id)
  }

  /// The result is ready, but the user copied something else meanwhile: don't overwrite it, offer 复制 instead.
  func readyToCopy(_ title: String, _ detail: String, skipped: [FileFailure], id: String) {
    post(title: title, body: L("\(detail)\n期间你复制了别的内容，没有覆盖它。点“复制”再放进剪贴板。", "\(detail)\nYou copied something else in the meantime, so Kumori left your clipboard alone. Click Copy to copy this result.") + Self.skippedLine(skipped),
         category: Self.copyCategory, id: id)
  }

  /// 复制路径 has no visible effect, so it always says so.
  func copiedPaths(_ urls: [URL]) {
    guard let first = urls.first?.path else { return }
    post(title: urls.count == 1 ? L("已复制路径", "Copied path") : L("已复制 \(urls.count) 个路径", "Copied \(urls.count) paths"), body: urls.count == 1 ? first : L("\(first) 等", "\(first) and \(urls.count - 1) more"))
  }

  func savedToDownloads(_ urls: [URL]) {
    post(title: L("已存到“下载”", "Saved to Downloads"), body: Self.names(urls))
  }

  func trashed(_ items: [TrashedItem]) {
    guard !items.isEmpty, let data = try? JSONEncoder().encode(items) else { return }
    post(title: L("已移到废纸篓", "Moved to Trash"), body: Self.names(items.map(\.original)), category: Self.trashCategory,
         userInfo: [Self.itemsKey: data])
  }

  /// Items that came back under another name because the original name was taken.
  func restoredRenamed(_ renamed: [(original: URL, restored: URL)]) {
    guard let first = renamed.first else { return }
    if renamed.count == 1 {
      post(title: L("已放回为“\(first.restored.lastPathComponent)”", "Put back as “\(first.restored.lastPathComponent)”"),
           body: L("原位置已经有同名的“\(first.original.lastPathComponent)”，没有覆盖它", "“\(first.original.lastPathComponent)” already exists there, so it wasn't replaced"))
    } else {
      post(title: L("已放回，其中 \(renamed.count) 个改了名", "Put back; \(renamed.count) renamed"),
           body: L("原位置已经有同名文件，没有覆盖：\(Self.names(renamed.map(\.restored)))", "Files with the same names already exist there, so none were replaced: \(Self.names(renamed.map(\.restored)))"))
    }
  }

  /// A 复制 click for a result Kumori no longer holds (withdrawn, or from before a relaunch).
  func expired() {
    post(title: L("这个结果已失效", "This result is no longer available"),
         body: L("请重新拖一次文件。", "Drag the files again."))
  }

  /// Removes a delivered notification (a held result's 复制 that no longer works).
  func withdraw(_ id: String) {
    UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
  }

  private static func skippedLine(_ skipped: [FileFailure]) -> String {
    skipped.isEmpty ? "" : L("\n跳过了读不出的文件：\(failureSummary(skipped))", "\nSkipped unreadable files: \(failureSummary(skipped))")
  }

  private static func names(_ urls: [URL]) -> String {
    guard let first = urls.first?.lastPathComponent else { return "" }
    return urls.count == 1 ? first : L("\(first) 等 \(urls.count) 个项目", "\(first) and \(urls.count - 1) more")
  }

  private func post(title: String, body: String, category: String? = nil, userInfo: [String: Any] = [:],
                    id: String? = nil, log: Bool = false) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    if let category { content.categoryIdentifier = category }
    content.userInfo = userInfo
    if log { KumoriLog.write("notify: \(title) — \(body)") }
    let request = UNNotificationRequest(identifier: id ?? UUID().uuidString, content: content, trigger: nil)
    UNUserNotificationCenter.current().add(request) { error in
      if let error { KumoriLog.write("notification failed: \(error)") }
    }
  }
}

extension Notifier: UNUserNotificationCenterDelegate {
  /// Show banners even while one of Kumori's windows (the merge window) is in front.
  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                          withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .list])
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                          withCompletionHandler completionHandler: @escaping () -> Void) {
    defer { completionHandler() }
    switch response.actionIdentifier {
    case Self.putBackAction:
      guard let data = response.notification.request.content.userInfo[Self.itemsKey] as? Data,
            let items = try? JSONDecoder().decode([TrashedItem].self, from: data) else { return }
      Task { @MainActor in self.onPutBack(items) }
    case Self.copyAction:
      let id = response.notification.request.identifier
      Task { @MainActor in self.onCopy(id) }
    default:
      return
    }
  }
}
