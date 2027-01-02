import Foundation
import Testing
@testable import UpdateAtlas

@Suite("Facts, notes, lists and removal")
@MainActor
struct SoftwareAtlasTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func days(_ count: Double) -> Date { now.addingTimeInterval(-count * 86_400) }

    private func item(_ name: String, path: String? = nil, bundle: String? = nil, kind: InventoryItemKind = .application,
                      platform: GamePlatformKind? = nil, manager: (id: String, name: String)? = nil,
                      package: PackageProvenance? = nil, mechanism: UpdateMechanismKind = .sparkle, facts: LocalFacts = LocalFacts(),
                      version: String = "1.0") -> InstalledApplication {
        var application = InstalledApplication(
            inventoryID: "application:" + (path ?? "/Applications/\(name).app"), path: path ?? "/Applications/\(name).app",
            name: name, bundleIdentifier: bundle ?? "test.\(name)", displayVersion: version, buildVersion: "1",
            teamIdentifier: nil, status: .supported, mechanism: mechanism, mechanismName: "Sparkle", confidence: .high,
            evidence: [], parentManagerBundleIdentifier: manager?.id, parentManagerName: manager?.name, vendorURL: nil,
            catalogEntryID: nil, notes: "", kind: kind, gamePlatform: platform, packageProvenance: package)
        application.localFacts = facts
        return application
    }

    private func cask(_ token: String, summary: String? = nil) -> PackageProvenance {
        PackageProvenance(identifier: token, manager: .homebrewCask, managerExecutablePath: "/opt/homebrew/bin/brew",
                          installLocation: nil, explicitlyInstalled: true, homepage: nil, summary: summary, isOutdated: false)
    }

    /// A real bundle in the project's scratch folder, never in an Applications folder.
    private func makeApp(_ name: String, bundle: String) throws -> URL {
        let root = URL(fileURLWithPath: testSettingsName("app")), app = root.appendingPathComponent("\(name).app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": bundle, "LSApplicationCategoryType": "public.app-category.video"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        return app
    }

    // MARK: - Facts

    @Test("A publisher's category is read, a game genre counts as a game, anything else stays unknown")
    func categories() {
        #expect(SoftwareCategory(declared: "public.app-category.developer-tools") == .developerTools)
        #expect(SoftwareCategory(declared: "public.app-category.board-games") == .games)
        #expect(SoftwareCategory(declared: "public.app-category.games") == .games)
        for value in [nil, "", "video", "public.app-category.", "public.app-category.new-thing"] as [String?] {
            #expect(SoftwareCategory(declared: value) == nil)
        }
    }

    @Test("Only a known, old date makes an app look forgotten")
    func unopened() {
        #expect(!LocalFacts().isUnopened(at: now))
        #expect(!LocalFacts(lastOpenedAt: days(29.9)).isUnopened(at: now))
        #expect(LocalFacts(lastOpenedAt: days(30)).isUnopened(at: now))
        #expect(!LocalFacts(addedAt: days(3)).isUnopened(at: now))
        // Added long ago without a recorded opening: nobody knows when it was used.
        #expect(!LocalFacts(addedAt: days(40)).isUnopened(at: now))
        #expect(!LocalFacts(lastOpenedAt: days(1), addedAt: days(400)).isUnopened(at: now))
        #expect(LocalFacts(addedAt: days(3)).hasNoRecordedOpening)
        #expect(!LocalFacts().hasNoRecordedOpening)
    }

    @Test("A running app is in use, whatever date macOS recorded")
    func runningApp() throws {
        let app = try makeApp("Runner", bundle: "test.runner")
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        let path = app.resolvingSymlinksInPath().path
        #expect(LocalFactsReader.read(appAt: app.path, runningPaths: [path], now: now).lastOpenedAt == now)
        let closed = LocalFactsReader.read(appAt: app.path, runningPaths: [], now: now)
        #expect(closed.lastOpenedAt != now)
        #expect(closed.category == .video)
    }

    @Test("Unknown values stay at the end in both directions")
    func sorting() {
        let model = AppInventoryViewModel(initialApplications: [
            item("Package"), item("Old", facts: LocalFacts(lastOpenedAt: days(90), addedAt: days(100), sizeBytes: 10)),
            item("New", facts: LocalFacts(lastOpenedAt: days(1), addedAt: days(2), sizeBytes: 500)),
            item("Never", facts: LocalFacts(addedAt: days(50), sizeBytes: 90))
        ])
        model.selectedFilterID = InventoryScope.allInOne.id
        func order(_ column: InventoryColumn, _ ascending: Bool) -> [String] {
            model.sortColumn = column
            model.sortAscending = ascending
            return model.visibleApplications.map(\.name)
        }
        #expect(order(.lastOpened, true) == ["Never", "Old", "New", "Package"])
        #expect(order(.lastOpened, false) == ["New", "Old", "Never", "Package"])
        #expect(order(.size, false) == ["New", "Never", "Old", "Package"])
        #expect(order(.added, true) == ["Old", "Never", "New", "Package"])
    }

    // MARK: - Lists and search

    @Test("The two personal lists show exactly what they count and leave out what macOS brings and packages")
    func personalLists() {
        let old = LocalFacts(lastOpenedAt: Date().addingTimeInterval(-60 * 86_400), addedAt: .distantPast)
        let kept = item("Kept", facts: old)
        let model = AppInventoryViewModel(initialApplications: [
            kept, item("Chess", bundle: "com.apple.Chess", mechanism: .system, facts: old), item("tool", kind: .package, facts: old), item("Fresh")
        ])
        model.toggleFavorite(model.applications[3])
        #expect(model.personalFilters.map(\.count) == [1, 1])
        model.openFilter(PersonalList.unopened.id)
        #expect(model.visibleApplications.map(\.name) == ["Kept"])
        model.openFilter(PersonalList.favorites.id)
        #expect(model.visibleApplications.map(\.name) == ["Fresh"])
        #expect(!model.specialFilters.contains { $0.id.hasPrefix("personal.") })
        model.toggleFavorite(model.applications[3])
        #expect(model.visibleApplications.isEmpty)
    }

    @Test("Search finds an item by its note, its category and its package description")
    func search() {
        let noted = item("Handbrake"), model = AppInventoryViewModel(initialApplications: [
            noted, item("IINA", facts: LocalFacts(category: .weather)), item("ffmpeg", package: cask("ffmpeg", summary: "Record and convert audio"))
        ])
        model.selectedFilterID = InventoryScope.allInOne.id
        model.setNote("For the holiday films", for: noted)
        for (query, name) in [("holiday", "Handbrake"), (SoftwareCategory.weather.title, "IINA"), ("convert", "ffmpeg")] {
            model.searchText = query
            #expect(model.visibleApplications.map(\.name) == [name])
        }
    }

    // MARK: - Notes

    @Test("A note survives a restart, a move and an uninstall, and an empty entry is dropped")
    func notesPersist() throws {
        let file = URL(fileURLWithPath: testSettingsName("notes") + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        var store = LibraryNotesStore(fileURL: file)
        try store.update(item("App")) { $0.note = "  why  "; $0.isFavorite = true }
        let moved = item("App", path: "/Users/someone/Applications/App.app")
        #expect(LibraryNotesStore(fileURL: file).entry(for: moved)?.note == "why")
        #expect(LibraryNotesStore(fileURL: file).entry(for: moved)?.isFavorite == true)
        try store.update(moved) { $0.note = ""; $0.isFavorite = false }
        #expect(LibraryNotesStore(fileURL: file).entry(for: moved) == nil)
    }

    @Test("Notes that cannot be read are never overwritten")
    func unreadableNotes() throws {
        for content in ["not json", #"{"schemaVersion":2,"entries":{}}"#] {
            let file = URL(fileURLWithPath: testSettingsName("notes") + ".json")
            defer { try? FileManager.default.removeItem(at: file) }
            try Data(content.utf8).write(to: file)
            let model = AppInventoryViewModel(initialApplications: [item("App")], notesStore: LibraryNotesStore(fileURL: file))
            model.setNote("new", for: model.applications[0])
            #expect(model.notesError != nil)
            #expect(try String(contentsOf: file, encoding: .utf8) == content)
        }
    }

    // MARK: - Removal

    @Test("Only an app that nothing else keeps records of goes to the Trash")
    func removalPolicy() throws {
        let app = try makeApp("Real", bundle: "test.real")
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        let steam = (id: "com.valvesoftware.steam", name: "Steam")
        #expect(RemovalPolicy(for: item("Real", path: app.path)) == .moveToTrash)
        #expect(RemovalPolicy(for: item("Real", path: app.path, package: cask("real")))
                == .homebrew(command: "/opt/homebrew/bin/brew uninstall --cask real"))
        #expect(RemovalPolicy(for: item("Real", path: app.path, package: cask("real; rm -rf ~"))) == nil)
        #expect(RemovalPolicy(for: item("Real", path: app.path, kind: .game, manager: steam)) == .manager(name: "Steam"))
        #expect(RemovalPolicy(for: item("Real", path: app.path, bundle: "com.apple.Safari")) == nil)
        #expect(RemovalPolicy(for: item("Real", path: app.path, bundle: "com.alperenalan.updateatlas.dev")) == nil)
        #expect(RemovalPolicy(for: item("Real", path: app.path, kind: .extension)) == nil)
        #expect(RemovalPolicy(for: item("Missing", path: app.path + "x.app")) == nil)
        // An updater does not own an app that lies directly in an Applications folder.
        let updater = (id: "com.microsoft.autoupdate2", name: "Microsoft AutoUpdate")
        let home = app.deletingLastPathComponent().deletingLastPathComponent()
        #expect(RemovalPolicy(for: item("Real", path: app.path, manager: updater), home: home) == .manager(name: updater.name))
        let inApplications = home.appendingPathComponent("Applications/Real.app")
        try FileManager.default.createDirectory(at: inApplications, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: inApplications.deletingLastPathComponent()) }
        #expect(RemovalPolicy(for: item("Real", path: inApplications.path, manager: updater), home: home) == .moveToTrash)
    }

    @Test("Nothing moves without a yes, while the app runs, or after another app took its place")
    func removalStops() async throws {
        let app = try makeApp("Real", bundle: "test.Real")
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        let target = item("Real", path: app.path)
        var moves = 0
        let recycle: (URL) async throws -> Void = { _ in moves += 1 }
        #expect(await ApplicationRemovalService.remove(target, confirm: { _ in false }, isRunning: { _ in false }, recycle: recycle) == .cancelled)
        #expect(await ApplicationRemovalService.remove(target, confirm: { _ in true }, isRunning: { _ in true }, recycle: recycle) == .stillRunning)
        let replaced = item("Real", path: app.path, bundle: "test.other")
        #expect(await ApplicationRemovalService.remove(replaced, confirm: { _ in true }, isRunning: { _ in false }, recycle: recycle) == .failed)
        #expect(moves == 0)
        // The system call returns without an error but the app is still there: that is not a success.
        #expect(await ApplicationRemovalService.remove(target, confirm: { _ in true }, isRunning: { _ in false }, recycle: recycle) == .failed)
        #expect(moves == 1)
    }

    @Test("A removed app leaves the library with what was inside it, and its note stays")
    func removalSucceeds() async throws {
        let app = try makeApp("Real", bundle: "test.Real")
        defer { try? FileManager.default.removeItem(at: app.deletingLastPathComponent()) }
        let target = item("Real", path: app.path), other = item("Other")
        let model = AppInventoryViewModel(initialApplications: [target, item("Helper", path: app.path + "/Contents/Helper.app"), other])
        model.setNote("keep", for: target)
        model.forgetRemoved(target)
        #expect(model.applications.count == 3)
        #expect(await ApplicationRemovalService.remove(target, confirm: { _ in true }, isRunning: { _ in false },
                                                       recycle: { try FileManager.default.removeItem(at: $0) }) == .removed)
        model.forgetRemoved(target)
        #expect(model.applications.map(\.name) == ["Other"])
        #expect(model.note(for: target) == "keep")
    }

    // MARK: - Several updates

    private func ready(_ name: String, latest: String = "2.0") -> InstalledApplication {
        var application = item(name)
        application.updateCheck = UpdateCheckResult(availability: .updateAvailable, installedVersion: "1.0", latestVersion: latest,
                                                    checkedAt: Date(), source: .homebrewCaskCatalog, detail: "")
        return application
    }

    @Test("Only verified updates without a window of their own can run together")
    func batchItems() {
        let actions: [String: ManagerUpdatePolicy.Action] = [
            "Brew": .homebrewConfirmation, "Package": .publisherPackageConfirmation, "Tool": .cliUpdateConfirmation,
            "Office": .microsoftAutoUpdateConfirmation, "Store": .appStorePage, "Sparkle": .sparkleConfirmation, "Current": .homebrewConfirmation
        ]
        let items = ["Brew", "Package", "Tool", "Office", "Store", "Sparkle", "Unknown"].map { ready($0) } + [item("Current")]
        #expect(UpdateBatch.items(from: items) { actions[$0.name] }.map(\.name) == ["Brew", "Package", "Tool", "Office"])
    }

    /// Runs a batch and returns how each item ended, in order.
    private func run(_ confirmed: [InstalledApplication], current: (String) -> InstalledApplication?,
                     shouldStop: () -> Bool = { false }, isOpen: (InstalledApplication) -> Bool = { _ in false },
                     update: (InstalledApplication) async -> UpdateOutcome) async -> UpdateBatch {
        var batch = UpdateBatch(confirmed)
        await UpdateBatch.run(confirmed, current: current, shouldStop: shouldStop, isOpen: isOpen,
                              report: { batch.set($1, for: $0.id) }, update: update)
        return batch
    }

    @Test("A failure does not stop the rest, and only the confirmed version is installed")
    func batchRun() async {
        let confirmed = ["A", "B", "C", "D"].map { ready($0) }
        var ran: [String] = []
        let current: (String) -> InstalledApplication? = { id in
            switch id {
            case confirmed[1].id: self.ready("B", latest: "3.0")
            case confirmed[3].id: nil
            default: confirmed.first { $0.id == id }
            }
        }
        let batch = await run(confirmed, current: current) { application in
            ran.append(application.name)
            return application.name == "A" ? .notUpdated(reason: "x") : .updated
        }
        #expect(ran == ["A", "C"])
        #expect(batch.items.map { $0.step == .updated } == [false, false, true, false])
        #expect(batch.updatedCount == 1)
        // Only the item whose confirmed version is still offered can be tried again.
        #expect(batch.retryable(current: current).map(\.name) == ["A"])
    }

    @Test("Stopping lets the running update finish and starts no other")
    func batchStops() async {
        let confirmed = ["A", "B"].map { ready($0) }
        var ran: [String] = []
        let batch = await run(confirmed, current: { id in confirmed.first { $0.id == id } },
                              shouldStop: { !ran.isEmpty }) { ran.append($0.name); return .updated }
        #expect(ran == ["A"])
        #expect(batch.items.map { $0.step == .updated } == [true, false])
    }

    @Test("An open app is skipped with its reason and can be tried again after it was closed")
    func batchSkipsOpenApps() async {
        let confirmed = ["A", "B"].map { ready($0) }
        let current: (String) -> InstalledApplication? = { id in confirmed.first { $0.id == id } }
        var ran: [String] = []
        let batch = await run(confirmed, current: current, isOpen: { $0.name == "A" }) { ran.append($0.name); return .updated }
        #expect(ran == ["B"])
        #expect(batch.items[0].step == .notUpdated(reason: AppL10n.text("It was open, so it was left as it is. Quit it and try again.")))
        #expect(batch.retryable(current: current).map(\.name) == ["A"])
    }

    @Test("An item that an earlier update brought along counts as updated, whatever its own command said")
    func batchItemUpdatedByAnother() async {
        let confirmed = ["Tool", "Library", "Late"].map { ready($0) }
        func updated(_ item: InstalledApplication) -> InstalledApplication {
            var result = self.item(item.name, version: "2.0")
            result.updateCheck = UpdateCheckResult(availability: .upToDate, installedVersion: "2.0", latestVersion: "2.0",
                                                   checkedAt: Date(), source: .homebrewFormulaCatalog, detail: "")
            return result
        }
        var list = confirmed
        var ran: [String] = []
        let batch = await run(confirmed, current: { id in list.first { $0.id == id } }) { application in
            ran.append(application.name)
            if application.name == "Tool" { list[0] = updated(list[0]); list[1] = updated(list[1]) }
            if application.name == "Late" { list[2] = updated(list[2]) }
            return .notUpdated(reason: "x")
        }
        #expect(ran == ["Tool", "Late"])
        #expect(batch.updatedCount == 3)
    }

    @Test("The window follows the running item")
    func batchPosition() {
        var batch = UpdateBatch(["A", "B", "C"].map { ready($0) })
        #expect(batch.phase == .confirming && batch.items.allSatisfy { $0.step == .waiting })
        batch.set(.updated, for: batch.items[0].id)
        batch.set(.running, for: batch.items[1].id)
        #expect(batch.position == 2)
    }

    @Test("Asking for several updates installs nothing before the confirmation")
    func batchAsksFirst() {
        let service = DirectUpdateService.shared
        service.requestUpdates([ready("A"), ready("B")], current: { _ in nil }, refresh: { _ in })
        #expect(service.isBatchPresented && service.batch?.phase == .confirming)
        #expect(service.activeApplicationID == nil)
        service.isBatchPresented = false
        #expect(service.activeApplicationID == nil && service.batch?.updatedCount == 0)
    }

    @Test("Ready updates are split into what Update Atlas can do and what needs the user")
    func updateGroups() {
        var store = item("Store"), manual = item("Manual")
        store.updateCheck = ready("Store").updateCheck
        manual.updateCheck = ready("Manual").updateCheck
        let model = AppInventoryViewModel(initialApplications: [store, manual])
        #expect(model.installableUpdates.count + model.guidedUpdates.count == model.readyUpdates.count)
        #expect(model.guidedUpdates.allSatisfy { UpdateStep(for: $0, in: model) != .install })
        #expect(model.installableUpdates.allSatisfy { UpdateStep(for: $0, in: model) == .install })
        #expect(Set(model.batchUpdates.map(\.id)).isSubset(of: model.installableUpdates.map(\.id)))
    }

    @Test("The row names the tool of the command, not its path")
    func commandTool() {
        #expect(UpdateStep.toolName(in: "/opt/homebrew/bin/brew upgrade libgit2") == "brew")
        #expect(UpdateStep.toolName(in: "'/usr/local/bin/npm' install -g cf") == "npm")
    }

    // MARK: - What an app is for

    @Test("A known app is named by its identifier, never by its name")
    func purposes() {
        #expect(SoftwarePurpose.englishText(for: "com.colliderli.iina") == "Video player")
        #expect(SoftwarePurpose.englishText(for: "COM.COLLIDERLI.IINA") == "Video player")
        #expect(SoftwarePurpose.englishText(for: "test.IINA") == nil)
        let identifiers = SoftwarePurpose.table.flatMap(\.bundleIdentifiers).map { $0.lowercased() }
        #expect(Set(identifiers).count == identifiers.count)
        #expect(Set(SoftwarePurpose.table.map(\.text)).count == SoftwarePurpose.table.count)
        #expect(item("X", bundle: "com.colliderli.iina", facts: LocalFacts(category: .utilities)).purposeText
                == AppL10n.bundle.localizedString(forKey: "Video player", value: nil, table: nil))
        #expect(item("X", facts: LocalFacts(category: .utilities)).purposeText == nil)
        #expect(item("X", kind: .package, package: cask("x", summary: "Does x")).purposeText == "Does x")
        #expect(item("X").purposeText == nil)
    }

    @Test("A category says more than the word application, and nothing is better than that word")
    @MainActor func descriptionLines() {
        let sorted = item("X", facts: LocalFacts(category: .utilities)), plain = item("Y")
        let model = AppInventoryViewModel(initialApplications: [sorted, plain])
        #expect(model.descriptionLine(for: sorted) == SoftwareCategory.utilities.title)
        #expect(model.descriptionLine(for: sorted, includesCategory: false) == nil)
        #expect(model.descriptionLine(for: plain) == nil)
    }

    @Test("Emulators and App Store games are listed with the games")
    func gamesByPurposeAndCategory() {
        #expect(LibraryCategory(item("RPCS3", bundle: "net.rpcs3.rpcs3")) == .games)
        #expect(LibraryCategory(item("Village", facts: LocalFacts(category: .games))) == .games)
        #expect(item("RPCS3", bundle: "net.rpcs3.rpcs3").typeTitle == InventoryItemKind.game.title)
        #expect(item("Notes", facts: LocalFacts(category: .utilities)).typeTitle == InventoryItemKind.application.title)
        #expect(LibraryCategory(item("Notes", facts: LocalFacts(category: .utilities))) == .applications)
    }

    @Test("Only an item with an owner is managed by another app")
    func ownerlessItemsAreUpdatedElsewhere() {
        func status(_ availability: UpdateAvailability, manager: (id: String, name: String)? = nil) -> ItemStatus {
            var application = item("X", manager: manager)
            application.updateCheck = UpdateCheckResult(availability: availability, installedVersion: "1.0", latestVersion: nil,
                                                        checkedAt: nil, source: nil, detail: "")
            return ItemStatus(application)
        }
        #expect(status(.managedExternally) == .updatedElsewhere)
        #expect(status(.managedExternally, manager: (id: "m", name: "M")) == .managed)
        #expect(status(.managedBySystem) == .managedBySystem)
    }

    @Test("Every purpose is translated", arguments: ["tr", "ru", "de", "fr", "zh-Hans", "ja"])
    func purposeTranslations(code: String) {
        let bundle = AppL10n.bundle(for: code)
        for row in SoftwarePurpose.table {
            #expect(bundle.localizedString(forKey: row.text, value: "∅", table: nil) != "∅", "\(row.text)")
        }
    }

    // MARK: - Keep

    @Test("Keep takes an app off the list until it is opened and left again")
    func keeping() {
        let old = Date().addingTimeInterval(-60 * 86_400)
        let small = item("Small", facts: LocalFacts(lastOpenedAt: old, sizeBytes: 5)), big = item("Big", facts: LocalFacts(lastOpenedAt: old, sizeBytes: 50))
        let unknown = item("Unknown", facts: LocalFacts(lastOpenedAt: old)), never = item("Never", facts: LocalFacts(addedAt: old))
        let model = AppInventoryViewModel(initialApplications: [small, unknown, never, big])
        model.openFilter(PersonalList.unopened.id)
        #expect(model.unopenedApplications.map(\.name) == ["Big", "Small", "Unknown"])
        #expect(model.unrecordedApplications.map(\.name) == ["Never"])
        model.setKept(true, for: big)
        #expect(model.unopenedApplications.map(\.name) == ["Small", "Unknown"])
        #expect(model.keptApplications.map(\.name) == ["Big"])
        #expect(model.personalFilters.map(\.count) == [0, 2])
        model.setKept(false, for: big)
        #expect(model.unopenedApplications.map(\.name) == ["Big", "Small", "Unknown"])
        model.recordOpening(of: small)
        #expect(model.unopenedApplications.map(\.name) == ["Big", "Unknown"])

        let entry = LibraryNotesStore.Entry(name: "A", updatedAt: old, keptAt: days(100))
        #expect(entry.keeps(LocalFacts(lastOpenedAt: days(150))))
        #expect(!entry.keeps(LocalFacts(lastOpenedAt: days(40))))
    }

    @Test("A notes file from before Keep still opens, and Keep is saved beside the note")
    func keepOverOlderFile() throws {
        let file = URL(fileURLWithPath: testSettingsName("notes") + ".json")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"{"schemaVersion":1,"entries":{"bundle:test.app":{"name":"App","note":"why","isFavorite":true,"updatedAt":700000000}}}"#.utf8)
            .write(to: file)
        var store = LibraryNotesStore(fileURL: file)
        #expect(store.loadError == nil && store.entry(for: item("App"))?.note == "why")
        #expect(store.entry(for: item("App"))?.keptAt == nil)
        try store.update(item("App")) { $0.keptAt = self.now }
        let saved = LibraryNotesStore(fileURL: file).entry(for: item("App"))
        #expect(saved?.keptAt == now && saved?.note == "why" && saved?.isFavorite == true)
        // Keep alone is worth an entry; without anything the entry goes.
        try store.update(item("App")) { $0.note = ""; $0.isFavorite = false }
        #expect(LibraryNotesStore(fileURL: file).entry(for: item("App"))?.keptAt == now)
        try store.update(item("App")) { $0.keptAt = nil }
        #expect(LibraryNotesStore(fileURL: file).entry(for: item("App")) == nil)
    }
}
