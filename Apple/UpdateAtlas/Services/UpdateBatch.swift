import AppKit

/// How one installation ended, for its own alert or for the report after several updates.
enum UpdateOutcome: Equatable, Sendable {
    /// The installed version was read again afterwards and it changed.
    case updated
    case notUpdated(reason: String)
}

/// Several updates after one confirmation. They run one after another, and one failure does not stop the rest.
enum UpdateBatch {
    /// Only verified updates that need no second window. The App Store and Sparkle ask in windows of their own,
    /// and a new major version is the user's decision, so those are never part of it.
    static func items(from ready: [InstalledApplication],
                      action: (InstalledApplication) -> ManagerUpdatePolicy.Action? = { ManagerUpdatePolicy.action(for: $0) })
        -> [InstalledApplication] {
        ready.filter { item in
            guard item.isConfirmedUpdate else { return false }
            switch action(item) {
            case .homebrewConfirmation, .microsoftAutoUpdateConfirmation, .cliUpdateConfirmation, .publisherPackageConfirmation: return true
            default: return false
            }
        }
    }

    /// The list can change while earlier items are installed, so each item is looked up again before its turn.
    /// It runs only for the version that the user confirmed.
    @MainActor
    static func run(_ confirmed: [InstalledApplication], current: (String) -> InstalledApplication?,
                    shouldStop: () -> Bool = { false },
                    update: (InstalledApplication) async -> UpdateOutcome) async -> [(item: InstalledApplication, outcome: UpdateOutcome)] {
        var results: [(item: InstalledApplication, outcome: UpdateOutcome)] = []
        for item in confirmed {
            if shouldStop() {
                results.append((item, .notUpdated(reason: AppL10n.text("Stopped before this update."))))
                continue
            }
            guard let latest = current(item.id), latest.isConfirmedUpdate,
                  latest.displayVersion == item.displayVersion,
                  latest.updateCheck.latestVersion == item.updateCheck.latestVersion else {
                results.append((item, .notUpdated(reason: AppL10n.text("It changed after you confirmed. Check it again."))))
                continue
            }
            results.append((item, await update(latest)))
        }
        return results
    }

    static func line(for item: InstalledApplication) -> String {
        let source = item.packageProvenance?.manager.title ?? item.parentManagerName ?? AppL10n.text("Publisher")
        let (installed, latest) = VersionChange.withoutBuild(installed: item.displayVersion, latest: item.updateCheck.latestVersion ?? "")
        return "\(item.name)  \(installed) → \(latest)  ·  \(source)"
    }

    @MainActor
    static func confirm(_ items: [InstalledApplication]) -> Bool {
        let alert = NSAlert()
        alert.messageText = AppL10n.plural("Update %lld items?", singular: "Update %lld item?", count: items.count)
        alert.informativeText = AppL10n.text("They are installed one after another. Quit these apps first; an open app is left as it is. A package manager may run installer scripts or ask for your macOS password. When an app is replaced with its publisher’s package, the old version moves to the Trash.")
        alert.accessoryView = list(items.map(line))
        alert.addButton(withTitle: AppL10n.text("Update"))
        alert.addButton(withTitle: AppL10n.text("Cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    @MainActor
    static func report(_ results: [(item: InstalledApplication, outcome: UpdateOutcome)]) async {
        let updated = results.filter { $0.outcome == .updated }
        let alert = NSAlert()
        alert.messageText = String(format: AppL10n.text("%1$lld of %2$lld updates installed"), updated.count, results.count)
        let open = results.compactMap { result -> String? in
            guard case .notUpdated(let reason) = result.outcome else { return nil }
            return "\(result.item.name): \(reason)"
        }
        if !open.isEmpty { alert.accessoryView = list(open) }
        alert.addButton(withTitle: AppL10n.text("OK"))
        await alert.present()
    }

    /// Every name stays readable, however long the list is.
    @MainActor
    private static func list(_ lines: [String]) -> NSView {
        let scroll = NSTextView.scrollableTextView()
        scroll.frame = NSRect(x: 0, y: 0, width: 400, height: min(180, 24 + CGFloat(lines.count) * 18))
        scroll.borderType = .bezelBorder
        if let text = scroll.documentView as? NSTextView {
            text.isEditable = false
            text.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            text.textContainerInset = NSSize(width: 4, height: 6)
            text.string = lines.joined(separator: "\n")
        }
        return scroll
    }
}
