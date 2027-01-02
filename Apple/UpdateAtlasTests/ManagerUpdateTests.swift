import XCTest
@testable import UpdateAtlas

final class ManagerUpdateTests: XCTestCase {
    private func item(manager: PackageManagerKind = .homebrewFormula, token: String = "fixture",
                      executable: String = "/opt/homebrew/bin/brew", availability: UpdateAvailability = .updateAvailable,
                      channel: ReleaseChannel = .init(kind: .stable), bundleID: String = "fixture",
                      path: String = "/opt/homebrew/Cellar/fixture/1.0", microsoft: Bool = false,
                      kind: InventoryItemKind = .commandLineTool, displayVersion: String = "1.0",
                      explicitlyInstalled: Bool = true, offered: String = "2.0") -> InstalledApplication {
        InstalledApplication(inventoryID: "fixture", path: path, name: "Fixture", bundleIdentifier: bundleID,
            displayVersion: displayVersion, buildVersion: "1", teamIdentifier: microsoft ? "UBF8T346G9" : nil,
            status: microsoft ? .managedExternally : .supported,
            mechanism: microsoft ? .externalManager : manager.mechanism, mechanismName: "Manager", confidence: .verified,
            evidence: [], parentManagerBundleIdentifier: microsoft ? "com.microsoft.autoupdate2" : nil,
            parentManagerName: nil, vendorURL: nil, catalogEntryID: nil, notes: "",
            kind: microsoft ? .application : kind,
            packageProvenance: microsoft ? nil : PackageProvenance(identifier: token, manager: manager,
                managerExecutablePath: executable, installLocation: path, explicitlyInstalled: explicitlyInstalled,
                homepage: nil, summary: nil, isOutdated: true, installedVersion: "1.0"), releaseChannel: channel,
            updateCheck: UpdateCheckResult(availability: availability, installedVersion: "1.0", latestVersion: offered,
                                          checkedAt: nil, source: nil, detail: ""))
    }
    private func formula(version: String = "1.0", outdated: Bool = true, pinned: Bool = false, latest: String = "2.0",
                         revision: Int = 0, olderKegs: [String] = [], requested: Bool = true) -> Data {
        let kegs = (olderKegs + [version]).map { #"{"version":"\#($0)","installed_on_request":\#(requested)}"# }
        return Data("""
        {"formulae":[{"name":"fixture","linked_keg":"\(version)","revision":\(revision),"installed":[\(kegs.joined(separator: ","))],
        "versions":{"stable":"\(latest)"},"outdated":\(outdated),"pinned":\(pinned)}],"casks":[]}
        """.utf8)
    }
    func testOnlyVerifiedBrewOwnerAndSupportedMicrosoftItemsOfferActions() {
        XCTAssertEqual(ManagerUpdatePolicy.action(for: item(), executableExists: { _ in true }), .homebrewConfirmation)
        XCTAssertNil(ManagerUpdatePolicy.action(for: item(executable: "/some/other/brew"), executableExists: { _ in true }))
        XCTAssertNil(ManagerUpdatePolicy.action(for: item(), executableExists: { _ in false }))
        XCTAssertNil(ManagerUpdatePolicy.action(for: item(availability: .upToDate), executableExists: { _ in true }))
        XCTAssertNil(ManagerUpdatePolicy.action(for: item(channel: .init(kind: .beta)), executableExists: { _ in true }))
        for manager in [PackageManagerKind.pythonPip, .pipx, .uvTool, .npm, .cargo] {
            XCTAssertNil(ManagerUpdatePolicy.action(for: item(manager: manager), executableExists: { _ in true }))
        }
        let word = item(bundleID: "com.microsoft.Word", path: "/Applications/Microsoft Word.app", microsoft: true)
        XCTAssertEqual(ManagerUpdatePolicy.action(for: word, executableExists: { _ in true }), .microsoftAutoUpdateConfirmation)
        XCTAssertNil(ManagerUpdatePolicy.action(for: word, executableExists: { _ in false }))
        for id in ["com.microsoft.teams2", "com.microsoft.edgemac", "com.microsoft.VSCode"] {
            XCTAssertNil(ManagerUpdatePolicy.action(for: item(bundleID: id, microsoft: true), executableExists: { _ in true }))
        }
        XCTAssertNil(ManagerUpdatePolicy.action(for: item(bundleID: "com.microsoft.Word", path: "/Other/Word.app", microsoft: true), executableExists: { _ in true }))
    }
    func testDependencyFormulaIsUpdatedLikeEveryOtherFormula() throws {
        let dependency = item(kind: .package, explicitlyInstalled: false)
        XCTAssertEqual(ManagerUpdatePolicy.action(for: dependency, executableExists: { _ in true }), .homebrewConfirmation)
        let command = try XCTUnwrap(ManagerUpdatePolicy.installCommand(for: dependency, action: .homebrewConfirmation))
        XCTAssertEqual(command.arguments, ["upgrade", "--formula", "fixture"])
        var count = 0
        let outcome = try ManagerUpdateExecutor.execute(dependency, action: .homebrewConfirmation, run: { _, _ in
            count += 1
            let data = count == 3 ? formula(version: "2.0", outdated: false, olderKegs: ["1.0"], requested: false) : formula(requested: false)
            return PackageCommandResult(output: data, terminationStatus: 0)
        }, validate: { true }, installedVersion: { nil })
        XCTAssertEqual(outcome, .verified)
    }

    /// Homebrew leaves the old version on disk, and this was once reported as a changed installation.
    func testKeptOlderVersionDoesNotHideASuccessfulUpgrade() throws {
        for (version, latest, revision) in [("2.0", "2.0", 0), ("1.0_1", "1.0", 1)] {
            var count = 0
            let outcome = try ManagerUpdateExecutor.execute(item(offered: version), action: .homebrewConfirmation, run: { _, _ in
                count += 1
                let data = count < 3 ? formula(latest: "2.0", olderKegs: ["0.9"])
                    : formula(version: version, outdated: false, latest: latest, revision: revision, olderKegs: ["0.9", "1.0"])
                return PackageCommandResult(output: data, terminationStatus: 0)
            }, validate: { true }, installedVersion: { nil })
            XCTAssertEqual(outcome, .verified, version)
        }
    }

    /// The offer comes from Homebrew's website, so an older list on this Mac is refreshed first.
    func testOutdatedLocalListIsRefreshedBeforeTheUpgrade() throws {
        for stale in [formula(outdated: false, latest: "1.0"), formula(latest: "1.5")] {
            var commands: [[String]] = []
            let outcome = try ManagerUpdateExecutor.execute(item(), action: .homebrewConfirmation, run: { command, _ in
                commands.append(command.arguments)
                let data = switch commands.count {
                case 1: stale
                case 5: formula(version: "2.0", outdated: false, olderKegs: ["1.0"])
                default: formula()
                }
                return PackageCommandResult(output: data, terminationStatus: 0)
            }, validate: { true }, installedVersion: { nil })
            XCTAssertEqual(outcome, .verified)
            XCTAssertEqual(commands.map { $0.first! }, ["info", "update", "info", "upgrade", "info"])
        }
    }

    /// Without a connection the local list stays old. What it installs is then not the confirmed version.
    func testInstallingLessThanTheOfferIsNotCalledUpdated() throws {
        var commands: [String] = []
        let outcome = try ManagerUpdateExecutor.execute(item(), action: .homebrewConfirmation, run: { command, _ in
            commands.append(command.arguments.first!)
            if commands.last == "update" { throw ManagerUpdateExecutor.Failure.commandFailed }
            let data = commands.count < 5 ? formula(latest: "1.5") : formula(version: "1.5", outdated: false, latest: "1.5", olderKegs: ["1.0"])
            return PackageCommandResult(output: data, terminationStatus: 0)
        }, validate: { true }, installedVersion: { nil })
        XCTAssertEqual(outcome, .submitted)
        XCTAssertEqual(commands, ["info", "update", "info", "upgrade", "info"])
    }

    /// Seen with Antigravity CLI: 1.6.7 was offered, the old list installed 1.6.6, and that was called updated.
    func testCaskFromAnOldListIsNotCalledUpdated() throws {
        func cask(_ installed: String, _ version: String) -> Data {
            Data("""
            {"casks":[{"token":"fixture","installed":"\(installed)","version":"\(version)","outdated":\(installed != version),
              "sha256":"\(String(repeating: "a", count: 64))"}]}
            """.utf8)
        }
        let old = "1.0", between = "1.6.6,5246849309868032", offered = "1.6.7,4620199824064512"
        for refreshes in [true, false] {
            var count = 0
            let latest = refreshes ? offered : between
            let outcome = try ManagerUpdateExecutor.execute(
                item(manager: .homebrewCask, path: "/opt/homebrew/Caskroom/fixture/1.0", offered: offered),
                action: .homebrewConfirmation, run: { _, _ in
                    count += 1
                    let data = count == 1 ? cask(old, between) : count < 5 ? cask(old, latest) : cask(latest, latest)
                    return PackageCommandResult(output: data, terminationStatus: 0)
                }, validate: { true }, installedVersion: { nil })
            XCTAssertEqual(outcome, refreshes ? .verified : .submitted)
            XCTAssertEqual(count, 5)
        }
    }

    func testLinkedFormulaVersionIsReadFromDisk() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/linked-keg-tests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let opt = root.appendingPathComponent("opt")
        try FileManager.default.createDirectory(at: opt, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: opt.appendingPathComponent("fixture").path,
                                                   withDestinationPath: "../Cellar/fixture/2.0")
        let brew = root.appendingPathComponent("bin/brew").path
        XCTAssertEqual(PackageInventoryScanner.linkedFormulaVersion(try XCTUnwrap(item(executable: brew).packageProvenance)), "2.0")
        XCTAssertNil(PackageInventoryScanner.linkedFormulaVersion(
            try XCTUnwrap(item(token: "missing", executable: brew).packageProvenance)))
        XCTAssertNil(PackageInventoryScanner.linkedFormulaVersion(
            try XCTUnwrap(item(manager: .homebrewCask, executable: brew).packageProvenance)))
    }

    func testNewStoreReceiptPreventsManagerTakeover() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/manager-receipt-tests/" + UUID().uuidString)
        let app = root.appendingPathComponent("Fixture.app")
        defer { try? FileManager.default.removeItem(at: root) }
        let brewItem = item(manager: .homebrewCask, path: app.path, kind: .application)
        XCTAssertEqual(ManagerUpdatePolicy.action(for: brewItem, executableExists: { _ in true }), .homebrewConfirmation)
        let receipt = app.appendingPathComponent("Contents/_MASReceipt/receipt")
        try FileManager.default.createDirectory(at: receipt.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: receipt)
        XCTAssertTrue(ManagerUpdatePolicy.hasStoreReceipt(at: app.path))
        XCTAssertNil(ManagerUpdatePolicy.action(for: brewItem, executableExists: { _ in true }))
    }

    func testUnsafeOperandsCannotBecomeCommands() {
        for token in ["", "--all", "../fixture", "/tmp/install.rb", "https://example.com/foo", "a;echo", "a b", "a\nb", "a/../b", "@latest"] {
            XCTAssertFalse(ManagerUpdatePolicy.validToken(token), token)
            XCTAssertNil(ManagerUpdatePolicy.installCommand(for: item(token: token), action: .homebrewConfirmation))
        }
        for token in ["owner/tap/fixture", "claude-code@latest", "python@3.14"] {
            XCTAssertTrue(ManagerUpdatePolicy.validToken(token), token)
        }
    }
    func testCommandsTargetOneItemWithoutForcedQuitOrGlobalUpgrade() throws {
        let brew = try XCTUnwrap(ManagerUpdatePolicy.installCommand(for: item(), action: .homebrewConfirmation))
        XCTAssertEqual(brew.arguments, ["upgrade", "--formula", "fixture"])
        // Packages that use an upgraded library must be checked and repaired by Homebrew.
        XCTAssertNil(brew.environment["HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK"])
        let cask = try XCTUnwrap(ManagerUpdatePolicy.installCommand(for: item(manager: .homebrewCask), action: .homebrewConfirmation))
        XCTAssertEqual(cask.arguments, ["upgrade", "--cask", "--no-quit", "--require-sha", "--greedy-auto-updates", "fixture"])
        let word = try XCTUnwrap(ManagerUpdatePolicy.installCommand(for: item(bundleID: "com.microsoft.Word", microsoft: true), action: .microsoftAutoUpdateConfirmation))
        XCTAssertEqual(word.arguments, ["--install", "--apps", "MSWD2019", "--wait", "600"])
    }
    func testPinnedMalformedAndChangedOwnershipNeverReachInstall() throws {
        for data in [formula(pinned: true), formula(latest: "2.0-beta.1"), formula(version: "0.9"), Data("{}".utf8)] {
            var commands: [ManagerUpdatePolicy.Command] = []
            XCTAssertThrowsError(try ManagerUpdateExecutor.execute(item(), action: .homebrewConfirmation, run: { command, _ in
                commands.append(command); return PackageCommandResult(output: data, terminationStatus: 0)
            }, validate: { true }, installedVersion: { nil }))
            XCTAssertEqual(commands.first?.arguments.first, "info")
            XCTAssertFalse(commands.contains { $0.arguments.first == "upgrade" })
        }
    }
    func testNoUpdateAfterARefreshDoesNotInstall() throws {
        var count = 0
        let outcome = try ManagerUpdateExecutor.execute(item(), action: .homebrewConfirmation, run: { _, _ in
            count += 1; return PackageCommandResult(output: formula(outdated: false), terminationStatus: 0)
        }, validate: { true }, installedVersion: { nil })
        XCTAssertEqual(outcome, .unchanged); XCTAssertEqual(count, 3)
    }
    func testBrewSuccessRequiresNewInstalledVersionAndNoRemainingUpdate() throws {
        for updated in [true, false] {
            var commands: [[String]] = []
            let outcome = try ManagerUpdateExecutor.execute(item(), action: .homebrewConfirmation, run: { command, _ in
                commands.append(command.arguments)
                let data = commands.count == 3 && updated ? formula(version: "2.0", outdated: false) : formula()
                return PackageCommandResult(output: data, terminationStatus: 0)
            }, validate: { true }, installedVersion: { nil })
            XCTAssertEqual(outcome, updated ? .verified : .submitted)
            XCTAssertEqual(commands.map { $0.first! }, ["info", "upgrade", "info"])
        }
    }
    func testReplacedTargetOrFailedCommandDoesNotClaimSuccess() throws {
        var checks = 0; var commands = 0
        XCTAssertThrowsError(try ManagerUpdateExecutor.execute(item(), action: .homebrewConfirmation, run: { _, _ in
            commands += 1; return PackageCommandResult(output: formula(), terminationStatus: 0)
        }, validate: { checks += 1; return checks == 1 }, installedVersion: { nil }))
        XCTAssertEqual(commands, 1)
        XCTAssertThrowsError(try ManagerUpdateExecutor.execute(item(), action: .homebrewConfirmation, run: { command, _ in
            PackageCommandResult(output: formula(), terminationStatus: command.arguments.first == "upgrade" ? 1 : 0)
        }, validate: { true }, installedVersion: { nil }))
    }
    func testCaskChecksumAndVersionBuildPairs() throws {
        let data = Data("""
        {"casks":[{"token":"fixture","installed":"1.0,10","version":"2.0,20","outdated":true,"sha256":"no_check"}]}
        """.utf8)
        let p = try XCTUnwrap(item(manager: .homebrewCask).packageProvenance)
        let record = try ManagerUpdateExecutor.brewRecord(data, provenance: p)
        XCTAssertEqual(record.installedVersion, "1.0,10"); XCTAssertFalse(record.hasChecksum)
        let snapshot = PackageInventoryScanner.parseHomebrew(data: data, executablePath: "/opt/homebrew/bin/brew")
        XCTAssertEqual(snapshot.candidates.first?.packageProvenance?.installedVersion, "1.0,10")
    }
    func testCaskInstallGuardsAndVerifiedResultThroughFakeManager() throws {
        let cask = item(manager: .homebrewCask, path: "/opt/homebrew/Caskroom/fixture/1.0")
        for checksum in ["no_check", String(repeating: "a", count: 64)] {
            var commands: [String] = []
            func run(_ command: ManagerUpdatePolicy.Command, _: TimeInterval) -> PackageCommandResult {
                commands.append(command.arguments.first!)
                let post = commands.count == 3
                let data = Data("""
                {"casks":[{"token":"fixture","installed":"\(post ? "2.0" : "1.0")","version":"2.0", "outdated":\(!post),"sha256":"\(checksum)"}]}
                """.utf8)
                return PackageCommandResult(output: data, terminationStatus: 0)
            }
            if checksum == "no_check" {
                XCTAssertThrowsError(try ManagerUpdateExecutor.execute(cask, action: .homebrewConfirmation,
                    run: run, validate: { true }, installedVersion: { nil }))
                XCTAssertEqual(commands, ["info"])
            } else {
                let outcome = try ManagerUpdateExecutor.execute(cask, action: .homebrewConfirmation,
                    run: run, validate: { true }, installedVersion: { nil })
                XCTAssertEqual(outcome, .verified)
                XCTAssertEqual(commands, ["info", "upgrade", "info"])
            }
        }
    }

    func testCaskReceiptAloneCannotProveGUIAppWasReplaced() throws {
        let app = item(manager: .homebrewCask, path: "/Applications/Fixture.app", kind: .application)
        for replaced in [true, false] {
            var count = 0
            let outcome = try ManagerUpdateExecutor.execute(app, action: .homebrewConfirmation, run: { _, _ in
                count += 1
                let post = count == 3
                let data = Data("""
                {"casks":[{"token":"fixture","installed":"\(post ? "2.0" : "1.0")","version":"2.0", "outdated":\(!post),
                  "sha256":"\(String(repeating: "a", count: 64))","artifacts":[{"app":["Fixture.app"]}]}]}
                """.utf8)
                return PackageCommandResult(output: data, terminationStatus: 0)
            }, validate: { true }, installedVersion: { count == 3 && replaced ? "2.0" : "1.0" }, installedBuild: { "1" })
            XCTAssertEqual(outcome, replaced ? .verified : .submitted)
        }
    }

    func testNormalizedDisplayVersionCannotProveCaskBundleChanged() throws {
        let app = item(manager: .homebrewCask, path: "/Applications/Fixture.app", kind: .application, displayVersion: "1.0.1")
        var count = 0
        let outcome = try ManagerUpdateExecutor.execute(app, action: .homebrewConfirmation, run: { _, _ in
            count += 1
            let post = count == 3
            let data = Data("""
            {"casks":[{"token":"fixture","installed":"\(post ? "2.0" : "1.0")","version":"2.0", "outdated":\(!post),
              "sha256":"\(String(repeating: "a", count: 64))","artifacts":[{"app":["Fixture.app"]}]}]}
            """.utf8)
            return PackageCommandResult(output: data, terminationStatus: 0)
        }, validate: { true }, installedVersion: { "1.0" }, installedBuild: { "1" })
        XCTAssertEqual(outcome, .submitted)
    }

    func testMicrosoftDaemonReturnIsPendingUntilActualVersionChanges() throws {
        let word = item(bundleID: "com.microsoft.Word", microsoft: true)
        for changed in [true, false] {
            var reads = 0
            let outcome = try ManagerUpdateExecutor.execute(word, action: .microsoftAutoUpdateConfirmation, run: { command, _ in
                XCTAssertEqual(command.arguments[2], "MSWD2019")
                return PackageCommandResult(output: Data(), terminationStatus: 0)
            }, validate: { true }, installedVersion: { reads += 1; return reads == 2 && changed ? "2.0" : "1.0" })
            XCTAssertEqual(outcome, changed ? .verified : .submitted)
        }
    }
    func testStoreDestinationRejectsNonProductAndUntrustedURLs() {
        XCTAssertNotNil(AppStoreDestination.validatedPage(URL(string: "https://apps.apple.com/tr/app/fixture/id1234?mt=12")))
        for value in ["https://apps.apple.com/tr/search", "http://apps.apple.com/app/id123", "https://apps.apple.com.evil/app/id123", "https://user:pass@apps.apple.com/app/id123", "file:///app/id123"] {
            XCTAssertNil(AppStoreDestination.validatedPage(URL(string: value)))
        }
    }
}
