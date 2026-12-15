import Foundation
import Testing

/// Runs `body` with a throwaway UserDefaults suite that lives in the temporary directory,
/// not in ~/Library/Preferences.
///
/// A plain suite name (`UserDefaults(suiteName: "kumori-test-…")`) left an empty
/// `kumori-test-….plist` in ~/Library/Preferences on every run: even after
/// `removePersistentDomain` and deleting the file, cfprefsd writes it back once the test
/// process exits. An absolute path as the suite name keeps that leftover in $TMPDIR,
/// which macOS clears on its own.
func withTempDefaults(_ body: (UserDefaults, String) throws -> Void) throws {
  let dir = FileManager.default.temporaryDirectory
    .appending(path: "kumori-tests", directoryHint: .isDirectory)
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  let name = dir.appending(path: UUID().uuidString).path
  let defaults = try #require(UserDefaults(suiteName: name))
  defer { defaults.removePersistentDomain(forName: name) }
  try body(defaults, name)
}
