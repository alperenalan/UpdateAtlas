import Foundation

/// An updater's exit status or prose is not proof that the installed executable changed.
/// Compare the exact executable before and after the user-confirmed vendor command.
struct PublisherCLIUpdateExecutor {
    enum Outcome: Equatable {
        case verified(from: String, to: String)
        case noUpdateReported(version: String)
        case unverified(version: String)
    }

    enum Failure: LocalizedError {
        case installationChanged, versionUnreadable, commandFailed

        var errorDescription: String? {
            switch self {
            case .installationChanged:
                String(localized: "This item changed after it was last checked, so nothing was installed. It has now been read again.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            case .versionUnreadable:
                String(localized: "The installed version of this command-line tool could not be confirmed. The command output shows what happened.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            case .commandFailed:
                String(localized: "The update command failed. The command output shows why.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            }
        }
    }

    typealias Run = (ManagerUpdatePolicy.Command, TimeInterval) throws -> PackageCommandResult

    static func execute(
        _ item: InstalledApplication,
        kind: PublisherCLIUpdatePolicy.Kind,
        run: Run,
        validate: () -> Bool,
        report: (String) -> Void = { _ in }
    ) throws -> Outcome {
        guard validate() else { throw Failure.installationChanged }
        let versionCommand = kind.versionCommand(at: item.path)
        report("$ \(kind.executableName) --version\n")
        let beforeResult = try run(versionCommand, 15)
        guard beforeResult.terminationStatus == 0,
              let before = kind.version(from: beforeResult.output) else { throw Failure.versionUnreadable }
        report(String(localized: "Installed before", bundle: AppL10n.bundle, locale: AppL10n.locale) + ": \(before)\n")
        if item.displayVersion != "Unknown",
           item.displayVersion != String(localized: "Unknown", bundle: AppL10n.bundle, locale: AppL10n.locale),
           item.displayVersion != before { throw Failure.installationChanged }

        guard validate() else { throw Failure.installationChanged }
        let command = kind.updateCommand(at: item.path)
        report("$ \(kind.executableName) \(command.arguments.joined(separator: " "))\n")
        let update = try run(command, 1_200)
        guard update.terminationStatus == 0 else { throw Failure.commandFailed }

        // Some vendors replace the target of a launcher symlink. Validate its new
        // resolved location before executing it for the final version check.
        guard validate() else { return .unverified(version: before) }
        report("$ \(kind.executableName) --version\n")
        let afterResult = try run(versionCommand, 15)
        guard afterResult.terminationStatus == 0,
              let after = kind.version(from: afterResult.output) else { return .unverified(version: before) }
        report(String(localized: "Installed after", bundle: AppL10n.bundle, locale: AppL10n.locale) + ": \(after)\n")
        if VersionComparator.isNewer(after, than: before) { return .verified(from: before, to: after) }
        if kind == .claudeCode,
           let text = String(data: update.output, encoding: .utf8),
           text.contains("Claude Code is up to date (\(after))") { return .noUpdateReported(version: after) }
        return .unverified(version: after)
    }
}
