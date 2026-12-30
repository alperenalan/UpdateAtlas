import Foundation

/// The name for a test's own settings. It is a path, so macOS writes the file into the project's scratch
/// folder. Under a plain name every test run left empty files in ~/Library/Preferences for good:
/// `removePersistentDomain` empties a settings file but does not delete it.
func testSettingsName(_ label: String) -> String {
    let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".temporary_files/tests/settings", isDirectory: true)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent("\(label)-\(UUID().uuidString)").path
}
