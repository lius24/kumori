import Foundation
import OrbitCore
import UserNotifications

/// System notifications. Only failures and Word fallbacks notify; success is silent.
@MainActor
final class Notifier {
  func requestAuthorization() {
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { granted, error in
      if !granted { OrbitLog.write("notifications not authorized: \(error.map { "\($0)" } ?? "user declined or not asked")") }
    }
  }

  func failure(_ file: URL, _ error: Error) {
    post(title: "转换失败", body: "\(file.lastPathComponent)：\(error.localizedDescription)")
  }

  func fallback(_ file: URL) {
    post(title: "已改用系统方式转换", body: "\(file.lastPathComponent)：未能用 Word 转换，排版可能有出入")
  }

  private func post(title: String, body: String) {
    let content = UNMutableNotificationContent()
    content.title = title
    content.body = body
    OrbitLog.write("notify: \(title) — \(body)")
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)) { error in
      if let error { OrbitLog.write("notification failed: \(error)") }
    }
  }
}
