import AppKit

/// Moves one app to the Trash after the user confirms it. Nothing is deleted, and no other file is touched.
@MainActor
enum ApplicationRemovalService {
    enum Outcome: Equatable { case removed, cancelled, stillRunning, failed }

    static func confirm(_ application: InstalledApplication) async -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(format: AppL10n.text("Move %@ to the Trash?"), application.name)
        alert.informativeText = [
            AppL10n.text("Its settings and documents stay on this Mac. You can put the app back from the Trash."),
            SelfUninstallService.shared.displayPath(URL(fileURLWithPath: application.path))
        ].joined(separator: "\n\n")
        // Return must not remove anything.
        alert.addButton(withTitle: AppL10n.text("Cancel"))
        alert.addButton(withTitle: AppL10n.text("Move to Trash")).hasDestructiveAction = true
        return await alert.present() == .alertSecondButtonReturn
    }

    /// Success is what is on disk afterwards, not what the system call reported.
    static func remove(
        _ application: InstalledApplication,
        confirm: (InstalledApplication) async -> Bool = ApplicationRemovalService.confirm,
        isRunning: (URL) -> Bool = PackageUpdateInstaller.isRunning,
        recycle: (URL) async throws -> Void = ApplicationRemovalService.recycle
    ) async -> Outcome {
        let url = URL(fileURLWithPath: application.path)
        guard RemovalPolicy(for: application) == .moveToTrash else { return .failed }
        guard !isRunning(url) else { return .stillRunning }
        guard await confirm(application) else { return .cancelled }
        // The question can stay open for a while: the same app must still be there, and still be closed.
        guard ApplicationBundleMetadataReader.infoDictionary(at: url)?["CFBundleIdentifier"] as? String
                == application.bundleIdentifier else { return .failed }
        guard !isRunning(url) else { return .stillRunning }
        do { try await recycle(url) } catch { return .failed }
        return application.existsOnDisk ? .failed : .removed
    }

    static func recycle(_ url: URL) async throws {
        _ = try await NSWorkspace.shared.recycle([url])
    }

    static func report(_ outcome: Outcome, for application: InstalledApplication) async {
        let message: String
        switch outcome {
        case .removed, .cancelled: return
        case .stillRunning: message = String(format: AppL10n.text("Quit %@ first, then try again."), application.name)
        case .failed: message = String(format: AppL10n.text("%@ could not be moved to the Trash. You can remove it in Finder."), application.name)
        }
        let alert = NSAlert()
        alert.messageText = message
        alert.addButton(withTitle: AppL10n.text("OK"))
        await alert.present()
    }
}

extension NSAlert {
    /// Shows the alert from the run loop. `runModal()` inside a task holds the main queue until the alert
    /// closes, and an alert that waits for that queue to draw its text stays empty.
    @MainActor @discardableResult
    func present() async -> NSApplication.ModalResponse {
        await withCheckedContinuation { continuation in
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { continuation.resume(returning: self.runModal()) }
            }
        }
    }
}
