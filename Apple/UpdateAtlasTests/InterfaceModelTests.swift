import Foundation
import Testing
@testable import UpdateAtlas

@Suite("Interface models", .serialized)
@MainActor
struct InterfaceModelTests {
    private func item(_ id: String, version: String = "1.0", latest: String? = nil, kind: InventoryItemKind = .application,
                      major: Bool = false, package: PackageProvenance? = nil) -> InstalledApplication {
        var application = InstalledApplication(
            inventoryID: id, path: "/Applications/\(id).app", name: id, bundleIdentifier: "test.\(id)",
            displayVersion: version, buildVersion: "1", teamIdentifier: nil, status: .supported, mechanism: .sparkle,
            mechanismName: "Sparkle", confidence: .high, evidence: [], parentManagerBundleIdentifier: nil,
            parentManagerName: nil, vendorURL: nil, catalogEntryID: nil, notes: "", kind: kind, packageProvenance: package)
        application.updateCheck = UpdateCheckResult(
            availability: latest == nil ? .upToDate : .updateAvailable, installedVersion: version,
            latestVersion: latest ?? version, checkedAt: Date(), source: .sparkleAppcast, detail: "")
        application.updateCheck.isMajorUpgrade = major ? true : nil
        return application
    }

    private func preservingSkips(_ body: () throws -> Void) rethrows {
        let saved = UserDefaults.standard.object(forKey: SkippedVersions.defaultsKey)
        defer { UserDefaults.standard.set(saved, forKey: SkippedVersions.defaultsKey) }
        try body()
    }

    @Test("Category chips add up to the whole library and show exactly what they count")
    func categories() {
        let model = AppInventoryViewModel(initialApplications: [
            item("app"), item("game", kind: .game), item("tool", kind: .commandLineTool),
            item("package", kind: .package), item("mod", kind: .mod), item("bottle", kind: .wineBottle)
        ])
        #expect(model.categoryFilters.map(\.count).reduce(0, +) == model.applications.count)
        for filter in model.categoryFilters {
            model.openFilter(filter.id)
            #expect(model.visibleTableApplicationIDs.count == filter.count, "\(filter.id)")
        }
    }

    @Test("Skipping moves an update out of the count, restoring brings it back")
    func skipping() throws {
        try preservingSkips {
            let ready = item("ready", latest: "1.1"), major = item("major", version: "25.0", latest: "26.3", major: true)
            let model = AppInventoryViewModel(initialApplications: [ready, major])
            #expect(model.readyUpdates.map(\.id) == ["ready"])
            #expect(model.awaitingDecision.map(\.id) == ["major"])
            #expect(model.menuBarUpdateSummary.total == 1)
            model.skipVersion(of: ready)
            model.skipVersion(of: major)
            #expect(model.readyUpdates.isEmpty && model.awaitingDecision.isEmpty)
            #expect(model.menuBarUpdateSummary.total == 0)
            #expect(model.skippedUpdates.map(\.id) == ["major", "ready"])
            #expect(ItemStatus(ready) == .skipped)
            model.restoreSkippedVersion(of: major)
            #expect(model.awaitingDecision.map(\.id) == ["major"])
        }
    }

    @Test("Live results ignore older scans and list only confirmed updates")
    func liveScan() {
        let live = LiveScan()
        let old = live.begin([item("a"), item("b")])
        let current = live.begin([item("a"), item("b"), item("c")])
        live.finished("a", item("a", latest: "2").updateCheck, generation: old)
        #expect(live.completedCount == 0)
        live.finished("a", item("a", latest: "1.2").updateCheck, generation: current)
        live.finished("b", item("b").updateCheck, generation: current)
        live.finished("b", item("b").updateCheck, generation: current)
        #expect(live.completedCount == 2)
        #expect(live.confirmed.map(\.id) == ["a"])
        #expect(live.inProgress.map(\.id) == ["c"])
        live.end()
        live.finished("c", item("c", latest: "3").updateCheck, generation: current)
        #expect(live.completedCount == 2 && !live.isChecking)
    }

    @Test("Only the changed part of a version is emphasised", arguments: [
        ("26.1218.42203", "26.1218.51550", "26.1218.", "51550"), ("1.2.0", "1.3.0", "1.", "3.0"),
        ("25.0", "26.3.0", "", "26.3.0"), ("1.2", "1.2.1", "1.2.", "1"), ("1.2.1", "1.2", "", "1.2"),
        ("26.15.1_1", "26.15.1_2", "26.15.1_", "2"), ("1.2", "1.20", "1.", "20"), ("1.5.1-R1", "1.5.4-R2", "1.5.", "4-R2")
    ])
    func versionSplit(installed: String, latest: String, shared: String, changed: String) {
        let split = VersionChange.split(installed: installed, latest: latest)
        #expect(split.shared == shared && split.changed == changed)
    }

    @Test("A Homebrew build number is shown only when it is the difference")
    func versionBuild() {
        #expect(VersionChange.withoutBuild(installed: "1.6.1,58", latest: "1.6.3,64") == ("1.6.1", "1.6.3"))
        #expect(VersionChange.withoutBuild(installed: "1.6.1,58", latest: "1.6.1,64") == ("1.6.1,58", "1.6.1,64"))
        #expect(VersionChange.withoutBuild(installed: "1.0", latest: "1.1") == ("1.0", "1.1"))
        #expect(VersionChange.withoutBuild("1.6.4,4620199824064512") == "1.6.4")
    }

    @Test("Copied commands use the owning manager and refuse unexpected names")
    func commands() {
        func command(_ name: String, _ manager: PackageManagerKind, _ path: String) -> String? {
            ManagerUpdatePolicy.copyableCommand(for: item(name, latest: "2", kind: .package, package: PackageProvenance(
                identifier: name, manager: manager, managerExecutablePath: path, installLocation: nil,
                explicitlyInstalled: true, homepage: nil, summary: nil, isOutdated: true, latestVersion: "2")))
        }
        #expect(command("@scope/cf", .npm, "/opt/homebrew/bin/npm") == "/opt/homebrew/bin/npm install --global @scope/cf@latest")
        #expect(command("PyJWT", .pythonPip, "/usr/bin/python3") == "/usr/bin/python3 -m pip install --upgrade PyJWT")
        #expect(command("x", .npm, "/Users/a b/npm") == "\"/Users/a b/npm\" install --global x@latest")
        #expect(command("x; rm -rf ~", .npm, "/opt/homebrew/bin/npm") == nil)
        #expect(command("--registry=evil", .npm, "/opt/homebrew/bin/npm") == nil)
        #expect(command("x", .npm, "/tmp/$(id)/npm") == nil)
        #expect(command("simdjson", .homebrewFormula, "/opt/homebrew/bin/brew") == "/opt/homebrew/bin/brew upgrade --formula simdjson")
        #expect(command("simdjson", .homebrewFormula, "/tmp/brew") == nil)
        #expect(command("--all", .homebrewFormula, "/opt/homebrew/bin/brew") == nil)
    }

    @Test("History shows today's events apart and older ones by month")
    func historyGroups() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-23T19:00:00Z"))
        func event(_ days: Double) -> InstallationHistoryEvent {
            InstallationHistoryEvent(id: UUID(), itemID: "a", name: "A", kind: .versionChanged,
                                     observedAt: now.addingTimeInterval(-days * 86_400), previousVersion: "1", version: "2")
        }
        let groups = HistoryDay.groups(of: [event(40), event(0), event(2), event(3)], now: now, calendar: calendar)
        #expect(groups.map(\.id) == ["today", "2026-12", "2026-11"])
        #expect(groups.map(\.events.count) == [1, 2, 1])
    }

    @Test("Former default columns move to the new defaults; chosen columns stay")
    func columns() {
        let former = ["name", "company", "installedVersion", "updateMechanism", "mechanismStatus", "updateStatus"]
        #expect(InventoryColumn.restored(from: former) == InventoryColumn.defaults)
        #expect(InventoryColumn.restored(from: []) == InventoryColumn.defaults)
        #expect(InventoryColumn.restored(from: ["name", "installedVersion", "latestVersion", "checkSource", "updateStatus"]) == InventoryColumn.defaults)
        #expect(InventoryColumn.restored(from: ["installedVersion", "mechanismStatus", "name", "updateMechanism", "updateStatus"]) == InventoryColumn.defaults)
        #expect(InventoryColumn.restored(from: ["name", "installedVersion", "latestVersion", "updateStatus", "lastOpened"]) == InventoryColumn.defaults)
        #expect(InventoryColumn.restored(from: ["name", "installedVersion", "updateStatus", "company"]) == [.name, .installedVersion, .updateStatus, .company])
        #expect(InventoryColumn.restored(from: former + ["type"]).contains(.company))
        #expect(Set(InventoryColumn.displayOrder) == Set(InventoryColumn.allCases))
    }

    @Test("A held candidate is explained, not offered")
    func evidence() throws {
        var held = item("held")
        held.updateCheck = UpdateEvidencePolicy.review(item("held", version: "5.0.9", latest: "5.0.9-2").updateCheck,
                                                       for: item("held", version: "5.0.9"))
        let model = AppInventoryViewModel(initialApplications: [held])
        #expect(model.rejectedCandidates.map(\.id) == ["held"])
        #expect(UpdateStep(for: held, in: model) == nil)
        #expect(try #require(EvidenceStep.steps(for: held).last).detail == held.updateCheck.holdExplanation)
    }

    @Test("A report carries one item's public facts and no local path")
    func report() throws {
        let url = try #require(FalseUpdateReport.url(for: item("Sample", latest: "2.0")))
        let query = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(url.host == "github.com")
        let evidence = try #require(query.first { $0.name == "evidence" }?.value)
        #expect(evidence.contains("test.Sample") && evidence.contains("2.0"))
        // The repository address itself names the maintainer, so only the filled-in fields are checked.
        let filled = query.compactMap(\.value).joined(separator: "\n")
        #expect(!filled.contains("/Applications") && !filled.contains(NSHomeDirectory()) && !filled.contains(NSUserName()))
    }
}
