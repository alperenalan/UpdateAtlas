import Foundation

/// How one installation ended, for its own alert or for its row after several updates.
enum UpdateOutcome: Equatable, Sendable {
    /// The installed version was read again afterwards and it changed.
    case updated
    case notUpdated(reason: String)
}

/// Several updates after one confirmation, with a state of its own for every item.
/// They run one after another, and one failure does not stop the rest.
struct UpdateBatch: Equatable {
    enum Phase { case confirming, running, finished }

    enum Step: Equatable {
        case waiting, running, updated
        case notUpdated(reason: String)

        init(_ outcome: UpdateOutcome) {
            switch outcome {
            case .updated: self = .updated
            case .notUpdated(let reason): self = .notUpdated(reason: reason)
            }
        }
    }

    struct Item: Identifiable, Equatable {
        let application: InstalledApplication
        var step = Step.waiting
        var id: String { application.id }
    }

    var phase = Phase.confirming
    var items: [Item]

    init(_ applications: [InstalledApplication]) { items = applications.map { Item(application: $0) } }

    var updatedCount: Int { items.filter { $0.step == .updated }.count }
    var runningItem: Item? { items.first { $0.step == .running } }
    /// The place of the running item in the list, counted from one.
    var position: Int { (items.firstIndex { $0.step == .running } ?? 0) + 1 }

    mutating func set(_ step: Step, for id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].step = step
    }

    /// What can be tried once more: the confirmed version is still the one that is offered.
    func retryable(current: (String) -> InstalledApplication?) -> [InstalledApplication] {
        items.compactMap { item in
            guard case .notUpdated = item.step, Self.isStillConfirmed(item.application, current(item.id)) else { return nil }
            return item.application
        }
    }

    // MARK: - Rules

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

    /// An open app is never replaced or closed, whoever would install its update.
    static func isOpen(_ application: InstalledApplication) -> Bool {
        application.path.hasSuffix(".app") && PackageUpdateInstaller.isRunning(URL(fileURLWithPath: application.path))
    }

    private static func isStillConfirmed(_ item: InstalledApplication, _ latest: InstalledApplication?) -> Bool {
        guard let latest else { return false }
        return latest.isConfirmedUpdate && latest.displayVersion == item.displayVersion
            && latest.updateCheck.latestVersion == item.updateCheck.latestVersion
    }

    /// An earlier item can bring this one along, as Homebrew does with dependencies.
    private static func isAlreadyUpdated(_ item: InstalledApplication, _ latest: InstalledApplication?) -> Bool {
        guard let latest else { return false }
        return latest.updateCheck.availability == .upToDate
            && VersionComparator.isNewer(latest.displayVersion, than: item.displayVersion)
    }

    /// The list can change while earlier items are installed, so each item is looked up again before its turn.
    /// It runs only for the version that the user confirmed.
    @MainActor
    static func run(_ confirmed: [InstalledApplication], current: (String) -> InstalledApplication?,
                    shouldStop: () -> Bool = { false },
                    isOpen: (InstalledApplication) -> Bool = UpdateBatch.isOpen,
                    report: (InstalledApplication, Step) -> Void = { _, _ in },
                    update: (InstalledApplication) async -> UpdateOutcome) async {
        for item in confirmed {
            if shouldStop() {
                report(item, .notUpdated(reason: AppL10n.text("Stopped before this update.")))
            } else if let latest = current(item.id), isStillConfirmed(item, latest) {
                if isOpen(latest) {
                    report(item, .notUpdated(reason: AppL10n.text("It was open, so it was left as it is. Quit it and try again.")))
                } else {
                    report(item, .running)
                    let outcome = await update(latest)
                    // The row was read again afterwards, so it knows more than a failed command.
                    report(item, isAlreadyUpdated(item, current(item.id)) ? .updated : Step(outcome))
                }
            } else if isAlreadyUpdated(item, current(item.id)) {
                report(item, .updated)
            } else {
                report(item, .notUpdated(reason: AppL10n.text("It changed after you confirmed. Check it again.")))
            }
        }
    }
}
