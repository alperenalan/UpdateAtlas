import Foundation

/// Progress of the running scan. Kept apart from the inventory model so that hundreds of
/// finished checks redraw one page and not the whole window.
@MainActor
final class LiveScan: ObservableObject {
    /// Matches the number of checks `UpdateCheckService` runs at the same time.
    private static let concurrentChecks = 8

    @Published private(set) var isChecking = false
    @Published private(set) var completedCount = 0
    @Published private(set) var totalCount = 0
    @Published private(set) var confirmed: [InstalledApplication] = []
    @Published private(set) var inProgress: [InstalledApplication] = []
    private var pending: [InstalledApplication] = []
    private var generation = 0

    /// Returns the token later results must carry; a result from an older scan is ignored.
    func begin(_ applications: [InstalledApplication]) -> Int {
        generation += 1
        pending = applications
        completedCount = 0
        totalCount = applications.count
        confirmed = []
        inProgress = Array(pending.prefix(Self.concurrentChecks))
        isChecking = true
        return generation
    }

    func finished(_ id: String, _ result: UpdateCheckResult, generation: Int) {
        guard isChecking, generation == self.generation,
              let index = pending.firstIndex(where: { $0.id == id }) else { return }
        var application = pending.remove(at: index)
        application.updateCheck = result
        completedCount += 1
        inProgress = Array(pending.prefix(Self.concurrentChecks))
        if application.isConfirmedUpdate { confirmed.append(application) }
    }

    func end() {
        isChecking = false
        pending = []
        inProgress = []
    }
}
