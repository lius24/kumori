import AppKit
import OrbitCore
import UserNotifications

/// System notifications: failures, Word fallbacks, and results that land somewhere other than next to the original
/// (clipboard, ~/Downloads, the Trash — the last with a 放回 button). Ordinary conversions stay silent.
@MainActor
final class Notifier: NSObject {
  /// Called when the user presses 放回 on a trash notification.
  var onPutBack: ([TrashedItem]) -> Void = { _ in }
  /// Whether banners can appear — without them there is no 放回, so the ring hides 废纸篓. Refreshed on every drag.
  private(set) var canShowAlerts = false

  private nonisolated static let trashCategory = "trash"
  private nonisolated static let putBackAction = "putBack"
  private nonisolated static let itemsKey = "items"

  func start() {
    let center = UNUserNotificationCenter.current()
    center.delegate = self
    center.setNotificationCategories([
      UNNotificationCategory(identifier: Self.trashCategory,
                             actions: [UNNotificationAction(identifier: Self.putBackAction, title: "放回")],
                             intentIdentifiers: []),
    ])
    center.requestAuthorization(options: [.alert]) { granted, error in
      if !granted { OrbitLog.write("notifications not authorized: \(error.map { "\($0)" } ?? "user declined or not asked")") }
      Task { @MainActor in self.refreshSettings() }
    }
  }

  func refreshSettings() {
    UNUserNotificationCenter.current().getNotificationSettings { settings in
      let ok = settings.authorizationStatus == .authorized && settings.alertSetting == .enabled
      Task { @MainActor in self.canShowAlerts = ok }
    }
  }

  func failure(_ file: URL, _ error: Error) {
    post(title: "转换失败", body: "\(file.lastPathComponent)：\(error.localizedDescription)", log: true)
  }

  func fallback(_ file: URL) {
    post(title: "已改用系统方式转换", body: "\(file.lastPathComponent)：未能用 Word 转换，排版可能有出入", log: true)
  }

  func copiedText(_ text: String) {
    let s = textSummary(text)
    post(title: "已复制识别出的文字", body: "\(s.characters) 个字 · \(s.preview)")
  }

  func copiedImages(_ count: Int) {
    post(title: "已复制 \(count) 张图片", body: "可以直接粘贴到聊天或文档里")
  }

  func savedToDownloads(_ urls: [URL]) {
    post(title: "已存到“下载”", body: Self.names(urls))
  }

  func trashed(_ items: [TrashedItem]) {
    guard !items.isEmpty, let data = try? JSONEncoder().encode(items) else { return }
    post(title: "已移到废纸篓", body: Self.names(items.map(\.original)), category: Self.trashCategory,
         userInfo: [Self.itemsKey: data])
  }

  func restoredRenamed(_ original: URL, as restored: URL) {
    post(title: "已放回为“\(restored.lastPathComponent)”", body: "原位置已经有同名的“\(original.lastPathComponent)”，没有覆盖它")
  }

  func actionFailed(_ title: String, _ url: URL, _ error: Error) {
    post(title: title, body: "\(url.lastPathComponent)：\(error.localizedDescription)", log: true)
  }

  private static func names(_ urls: [URL]) -> String {
    guard let first = urls.first?.lastPathComponent else { return "" }
    return urls.count == 1 ? first : "\(first) 等 \(urls.count) 个项目"
  }

  private func post(title: String, body: String, category: String? = nil, userInfo: [String: Any] = [:], log: Bool = false) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    if let category { content.categoryIdentifier = category }
    content.userInfo = userInfo
    if log { OrbitLog.write("notify: \(title) — \(body)") }
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)) { error in
      if let error { OrbitLog.write("notification failed: \(error)") }
    }
  }
}

extension Notifier: UNUserNotificationCenterDelegate {
  /// Show banners even while one of Orbit's windows (the merge window) is in front.
  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                          withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
    completionHandler([.banner, .list])
  }

  nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                          withCompletionHandler completionHandler: @escaping () -> Void) {
    defer { completionHandler() }
    guard response.actionIdentifier == Self.putBackAction,
          let data = response.notification.request.content.userInfo[Self.itemsKey] as? Data,
          let items = try? JSONDecoder().decode([TrashedItem].self, from: data) else { return }
    Task { @MainActor in self.onPutBack(items) }
  }
}
