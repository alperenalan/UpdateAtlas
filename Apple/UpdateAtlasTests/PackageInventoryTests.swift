import Foundation
import XCTest
@testable import UpdateAtlas

final class PackageInventoryTests: XCTestCase {
    func testHomebrewCachedNotOutdatedDoesNotClaimCurrent() async throws {
        let json = #"{"formulae":[{"name":"node","installed":[{"version":"26.0.0","installed_on_request":true}],"versions":{"stable":"26.0.0"},"outdated":false}],"casks":[]}"#
        let candidates = PackageInventoryScanner.parseHomebrew(data: Data(json.utf8),
            executablePath: "/opt/homebrew/bin/brew").candidates
        let catalog = RemoteCatalog(schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [])
        let classified = UpdateDetectionEngine().classify(candidates, catalog: catalog)
        let checked = await UpdateCheckService().check(classified)
        XCTAssertEqual(checked.first?.updateCheck.availability, .sourcePending)
    }

    func testHomebrewOfficialFormulaSourceOverridesStaleLocalMetadataAndIncludesRevision() async throws {
        let local = #"{"formulae":[{"name":"node","tap":"homebrew/core","installed":[{"version":"26.12.1_1","installed_on_request":true}],"versions":{"stable":"26.12.1"},"revision":1,"outdated":false}],"casks":[]}"#
        let generated = String(ISO8601DateFormatter().string(from: Date()).prefix(10))
        let official = """
        {"name":"node","tap":"homebrew/core","versions":{"stable":"26.13.0"},"revision":1,"generated_date":"\(generated)"}
        """
        HomebrewSourceProtocol.responses = [
            "https://formulae.brew.sh/api/formula/node.json": Data(official.utf8)
        ]
        defer { HomebrewSourceProtocol.responses = [:] }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HomebrewSourceProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let candidate = try XCTUnwrap(PackageInventoryScanner.parseHomebrew(data: Data(local.utf8),
            executablePath: "/opt/homebrew/bin/brew").candidates.first)
        let catalog = RemoteCatalog(schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [])
        let item = try XCTUnwrap(UpdateDetectionEngine().classify([candidate], catalog: catalog).first)
        let checkedItems = await UpdateCheckService(session: session).check([item])
        let checked = try XCTUnwrap(checkedItems.first)
        XCTAssertEqual(checked.updateCheck.availability, .updateAvailable)
        XCTAssertEqual(checked.updateCheck.latestVersion, "26.13.0_1")
        XCTAssertEqual(checked.updateCheck.source, .homebrewFormulaCatalog)
    }

    func testHomebrewDoesNotMapThirdPartyTapToOfficialPackage() async throws {
        let local = #"{"formulae":[{"name":"node","full_name":"example/tools/node","tap":"example/tools","installed":[{"version":"1.0.0","installed_on_request":true}],"outdated":false}],"casks":[]}"#
        let candidate = try XCTUnwrap(PackageInventoryScanner.parseHomebrew(data: Data(local.utf8),
            executablePath: "/opt/homebrew/bin/brew").candidates.first)
        XCTAssertEqual(candidate.packageProvenance?.identifier, "node")
        XCTAssertEqual(candidate.packageProvenance?.sourceTap, "example/tools")
        let item = try XCTUnwrap(UpdateDetectionEngine().classify([candidate], catalog: RemoteCatalog(
            schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [])).first)
        let checkedItems = await UpdateCheckService().check([item])
        let checked = try XCTUnwrap(checkedItems.first)
        XCTAssertEqual(checked.updateCheck.availability, .sourcePending)
    }

    func testHomebrewCaskUsesOfficialSourceAndPinnedFormulaStaysPending() async throws {
        let local = #"{"formulae":[{"name":"locked","tap":"homebrew/core","pinned":true,"installed":[{"version":"1.0","installed_on_request":true}],"outdated":false}],"casks":[{"token":"sample","tap":"homebrew/cask","installed":"2.0","version":"2.0","outdated":false}]}"#
        let generated = String(ISO8601DateFormatter().string(from: Date()).prefix(10))
        HomebrewSourceProtocol.responses = [
            "https://formulae.brew.sh/api/cask/sample.json": Data(
                "{\"token\":\"sample\",\"tap\":\"homebrew/cask\",\"version\":\"2.1\",\"generated_date\":\"\(generated)\"}".utf8)
        ]
        defer { HomebrewSourceProtocol.responses = [:] }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [HomebrewSourceProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let candidates = PackageInventoryScanner.parseHomebrew(data: Data(local.utf8),
            executablePath: "/opt/homebrew/bin/brew").candidates
        let items = UpdateDetectionEngine().classify(candidates, catalog: RemoteCatalog(
            schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: []))
        let checked = await UpdateCheckService(session: session).check(items)
        XCTAssertEqual(checked.first(where: { $0.name == "sample" })?.updateCheck.availability, .updateAvailable)
        XCTAssertEqual(checked.first(where: { $0.name == "sample" })?.updateCheck.latestVersion, "2.1")
        XCTAssertEqual(checked.first(where: { $0.name == "sample" })?.updateCheck.source, .homebrewCaskCatalog)
        XCTAssertEqual(checked.first(where: { $0.name == "locked" })?.updateCheck.availability, .sourcePending)
    }

    func testOlderPackageProvenanceDecodesWithoutTapOrPinFields() throws {
        let json = #"{"identifier":"node","manager":"homebrewFormula","managerExecutablePath":"/opt/homebrew/bin/brew","explicitlyInstalled":true}"#
        let provenance = try JSONDecoder().decode(PackageProvenance.self, from: Data(json.utf8))
        XCTAssertEqual(provenance.identifier, "node")
        XCTAssertNil(provenance.sourceTap)
        XCTAssertFalse(provenance.isPinned)
    }

    func testNPMAndNPXShareOneManagerWithGlobalPackageChildren() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/npm-manager-tests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let package = root.appendingPathComponent("lib/node_modules/npm")
        let bin = root.appendingPathComponent("bin")
        let nodeBin = root.appendingPathComponent("Cellar/node/26.12.1/bin")
        try FileManager.default.createDirectory(at: package.appendingPathComponent("bin"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: nodeBin, withIntermediateDirectories: true)
        try Data(#"{"name":"npm","version":"11.20.0"}"#.utf8).write(to: package.appendingPathComponent("package.json"))
        for name in ["npm-cli.js", "npx-cli.js"] {
            let file = package.appendingPathComponent("bin/" + name)
            try Data("#!/usr/bin/env node\n".utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        try FileManager.default.createSymbolicLink(at: nodeBin.appendingPathComponent("npm"),
            withDestinationURL: package.appendingPathComponent("bin/npm-cli.js"))
        try FileManager.default.createSymbolicLink(atPath: bin.appendingPathComponent("npm").path,
            withDestinationPath: "../Cellar/node/26.12.1/bin/npm")
        try FileManager.default.createSymbolicLink(at: bin.appendingPathComponent("npx"),
            withDestinationURL: package.appendingPathComponent("bin/npx-cli.js"))

        let brew = #"{"formulae":[{"name":"node","installed":[{"version":"26.12.1","installed_on_request":true}],"outdated":false}],"casks":[]}"#
        let node = try XCTUnwrap(PackageInventoryScanner.parseHomebrew(data: Data(brew.utf8),
            executablePath: bin.appendingPathComponent("brew").path).candidates.first)

        let manager = try XCTUnwrap(PackageInventoryScanner.npmManagerCandidate(
            executablePath: bin.appendingPathComponent("npm").path,
            globalRoot: root.appendingPathComponent("lib/node_modules").path,
            homebrewCandidates: [node]))
        XCTAssertEqual(manager.displayVersion, "11.20.0")
        XCTAssertEqual(manager.parentInventoryID, node.inventoryID)
        XCTAssertEqual(manager.info["NPXExecutable"], bin.appendingPathComponent("npx").path)
        let packages = PackageInventoryScanner.parseNPM(
            data: Data(#"{"dependencies":{"cf":{"version":"1.0.0-beta.12"}}}"#.utf8),
            executablePath: manager.path, globalRoot: root.appendingPathComponent("lib/node_modules").path,
            managerInventoryID: manager.inventoryID)
        XCTAssertEqual(packages.first?.parentInventoryID, manager.inventoryID)
        XCTAssertEqual(packages.first?.packageProvenance?.identifier, "cf")
    }

    func testCloudflareCLIKeepsNPMIdentityAndOutdatedEvidence() throws {
        let installed = #"{"dependencies":{"cf":{"version":"1.0.0-beta.12"}}}"#
        let outdated = #"{"cf":{"current":"1.0.0-beta.12","latest":"1.0.0-beta.13"}}"#
        let candidate = try XCTUnwrap(PackageInventoryScanner.parseNPM(
            data: Data(installed.utf8), executablePath: "/Users/example/.local/bin/npm",
            globalRoot: "/Users/example/.local/lib/node_modules",
            outdatedData: Data(outdated.utf8)).first)
        XCTAssertEqual(candidate.name, "Cloudflare CLI (cf)")
        XCTAssertEqual(candidate.inventoryID, "package:npm:/Users/example/.local/bin/npm:cf")
        XCTAssertEqual(candidate.packageProvenance?.identifier, "cf")
        XCTAssertEqual(candidate.packageProvenance?.manager, .npm)
        XCTAssertEqual(candidate.packageProvenance?.latestVersion, "1.0.0-beta.13")
    }

    func testHomebrewSeparatesRequestedFormulaFromDependencyAndMapsCaskTarget() throws {
        let json = #"""
        {
          "formulae": [
            {
              "name": "wanted-tool",
              "tap": "homebrew/core",
              "desc": "A requested CLI",
              "homepage": "https://example.com/wanted",
              "installed": [{"version": "2.4.0", "installed_on_request": true}],
              "outdated": false
            },
            {
              "name": "dependency-only",
              "tap": "homebrew/core",
              "installed": [{"version": "1.0.0", "installed_on_request": false}],
              "outdated": false
            }
          ],
          "casks": [
            {
              "token": "sample-app",
              "tap": "homebrew/cask",
              "name": ["Sample App"],
              "desc": "A sample app",
              "homepage": "https://example.com/sample",
              "installed": "3.1.0",
              "outdated": true,
              "artifacts": [{"app": ["Sample App.app"], "target": "/Applications/Sample App.app"}]
            }
          ]
        }
        """#

        let snapshot = PackageInventoryScanner.parseHomebrew(
            data: Data(json.utf8),
            executablePath: "/opt/homebrew/bin/brew"
        )

        XCTAssertEqual(snapshot.candidates.map(\.name), ["wanted-tool", "dependency-only"])
        XCTAssertEqual(snapshot.candidates.map(\.packageProvenance?.explicitlyInstalled), [true, false])
        XCTAssertEqual(snapshot.candidates.map(\.kind), [.commandLineTool, .package])
        XCTAssertEqual(snapshot.candidates.map(\.parentInventoryID),
            Array(repeating: "package-manager:homebrew:/opt/homebrew/bin/brew", count: 2))
        let classified = UpdateDetectionEngine().classify(snapshot.candidates, catalog: RemoteCatalog(
            schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: []))
        XCTAssertEqual(classified.filter(InventoryScope.homebrewInstallations.includes).map(\.name), ["wanted-tool"])
        XCTAssertEqual(classified.filter(InventoryScope.homebrewDependencies.includes).map(\.name), ["dependency-only"])
        XCTAssertTrue(classified.allSatisfy { $0.mechanism == .homebrew && $0.parentManagerName == "Homebrew" })
        XCTAssertEqual(
            snapshot.caskApplicationsByPath["/Applications/Sample App.app"]?.identifier,
            "sample-app"
        )
        XCTAssertEqual(
            snapshot.caskApplicationsByPath["/Applications/Sample App.app"]?.isOutdated,
            true
        )
    }

    func testVerifiedHomebrewManagerHasItsOwnInventoryRow() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/homebrew-manager-tests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let brew = root.appendingPathComponent("bin/brew")
        let source = root.appendingPathComponent("Library/Homebrew/brew.rb")
        try FileManager.default.createDirectory(at: brew.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: source.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: brew)
        try Data().write(to: source)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: brew.path)
        let candidate = try XCTUnwrap(PackageInventoryScanner.homebrewManagerCandidate(
            executablePath: brew.path, versionOutput: Data("Homebrew 7.0.11\n".utf8)))
        XCTAssertEqual(candidate.displayVersion, "7.0.11")
        XCTAssertNil(candidate.packageProvenance)
        let classified = try XCTUnwrap(UpdateDetectionEngine().classify([candidate], catalog: RemoteCatalog(
            schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [])).first)
        XCTAssertTrue(InventoryScope.packageManagers.includes(classified))
        XCTAssertFalse(InventoryScope.homebrewInstallations.includes(classified))
        XCTAssertFalse(classified.supportsAutoOrDirectUpdate)
        XCTAssertEqual(classified.updateCheck.availability, .notChecked)
        XCTAssertEqual(classified.status, .supported)
        XCTAssertEqual(classified.versionProviders.first?.type, .githubLatestRelease)
    }

    func testHomebrewManagerAcceptsIntelRepositorySymlink() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/homebrew-symlink-tests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let link = root.appendingPathComponent("bin/brew")
        let target = root.appendingPathComponent("Homebrew/bin/brew")
        let source = root.appendingPathComponent("Homebrew/Library/Homebrew/brew.rb")
        for file in [link, target, source] {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data("#!/bin/sh\n".utf8).write(to: target)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
        try Data().write(to: source)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        XCTAssertNotNil(PackageInventoryScanner.homebrewManagerCandidate(
            executablePath: link.path, versionOutput: Data("Homebrew 4.0.0\n".utf8)))
    }

    func testOfflineHomebrewReadsDependencyReceiptWithoutRunningBrew() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/homebrew-offline-tests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let brew = root.appendingPathComponent("bin/brew")
        let source = root.appendingPathComponent("Library/Homebrew/brew.rb")
        let receipt = root.appendingPathComponent("Cellar/library/2.0/INSTALL_RECEIPT.json")
        let retainedReceipt = root.appendingPathComponent("Cellar/library/3.0/INSTALL_RECEIPT.json")
        for file in [brew, source, receipt, retainedReceipt] {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data("#!/bin/sh\nexit 91\n".utf8).write(to: brew)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: brew.path)
        try Data().write(to: source)
        try Data(#"{"installed_on_request":false}"#.utf8).write(to: receipt)
        try Data(#"{"installed_on_request":true}"#.utf8).write(to: retainedReceipt)
        let opt = root.appendingPathComponent("opt/library")
        try FileManager.default.createDirectory(at: opt.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: opt, withDestinationURL: receipt.deletingLastPathComponent())
        let candidates = OfflinePackageInventory.scan(home: root, prefixes: [root]).candidates
        XCTAssertEqual(candidates.map(\.name), ["Homebrew", "library"])
        XCTAssertEqual(candidates.first?.displayVersion, "Unknown")
        XCTAssertEqual(candidates.last?.displayVersion, "2.0")
        XCTAssertEqual(candidates.last?.packageProvenance?.explicitlyInstalled, false)
        XCTAssertNil(candidates.last?.packageProvenance?.latestVersion)
    }

    func testNPMParsesOnlyGlobalTopLevelDependenciesAndSkipsNPMItself() {
        let json = #"""
        {
          "dependencies": {
            "npm": {"version": "11.0.0"},
            "@scope/tool": {"version": "1.2.3"}
          }
        }
        """#

        let candidates = PackageInventoryScanner.parseNPM(
            data: Data(json.utf8),
            executablePath: "/opt/homebrew/bin/npm",
            globalRoot: "/opt/homebrew/lib/node_modules"
        )

        XCTAssertEqual(candidates.count, 1)
        XCTAssertEqual(candidates.first?.name, "@scope/tool")
        XCTAssertEqual(candidates.first?.displayVersion, "1.2.3")
        XCTAssertEqual(candidates.first?.packageProvenance?.manager, .npm)
    }

    func testGeminiCLIIsItsOwnNPMPackageWithManagerVersionEvidence() {
        let installed = Data(#"{"dependencies":{"@google/gemini-cli":{"version":"0.65.0"}}}"#.utf8)
        let outdated = Data(#"{"@google/gemini-cli":{"current":"0.65.0","wanted":"0.65.0","latest":"0.66.0"}}"#.utf8)
        let candidates = PackageInventoryScanner.parseNPM(
            data: installed, executablePath: "/opt/homebrew/bin/npm",
            globalRoot: "/opt/homebrew/lib/node_modules", outdatedData: outdated
        )
        XCTAssertEqual(candidates.count, 1)
        XCTAssertEqual(candidates.first?.name, "@google/gemini-cli")
        XCTAssertEqual(candidates.first?.kind, .commandLineTool)
        XCTAssertEqual(candidates.first?.packageProvenance?.identifier, "@google/gemini-cli")
        XCTAssertEqual(candidates.first?.packageProvenance?.latestVersion, "0.66.0")
        XCTAssertEqual(candidates.first?.packageProvenance?.manager, .npm)
    }

    func testNPMOutdatedMetadataIncludesLatestVersion() {
        let installed = #"{"dependencies":{"sample":{"version":"2.0.9"}}}"#
        let outdated = #"{"sample":{"current":"2.0.9","wanted":"2.1.0","latest":"2.1.0"}}"#

        let candidate = PackageInventoryScanner.parseNPM(
            data: Data(installed.utf8),
            executablePath: "/opt/homebrew/bin/npm",
            globalRoot: nil,
            outdatedData: Data(outdated.utf8)
        ).first

        XCTAssertEqual(candidate?.packageProvenance?.isOutdated, true)
        XCTAssertEqual(candidate?.packageProvenance?.latestVersion, "2.1.0")
    }

    func testPythonParserExcludesBootstrapPackagingTools() {
        let json = #"""
        [
          {"name": "pip", "version": "25.0"},
          {"name": "wheel", "version": "0.45"},
          {"name": "requests", "version": "2.32.5"}
        ]
        """#

        let candidates = PackageInventoryScanner.parsePythonPip(
            data: Data(json.utf8),
            executablePath: "/Users/example/.pyenv/shims/python3"
        )

        XCTAssertEqual(candidates.map(\.name), ["requests"])
        XCTAssertEqual(candidates.first?.packageProvenance?.manager, .pythonPip)
    }

    func testPipOutdatedMetadataIncludesLatestVersion() {
        let installed = #"[{"name":"requests","version":"2.32.5"}]"#
        let outdated = #"[{"name":"requests","version":"2.32.5","latest_version":"2.33.0"}]"#

        let candidate = PackageInventoryScanner.parsePythonPip(
            data: Data(installed.utf8),
            executablePath: "/opt/homebrew/bin/python3",
            outdatedData: Data(outdated.utf8)
        ).first

        XCTAssertEqual(candidate?.packageProvenance?.isOutdated, true)
        XCTAssertEqual(candidate?.packageProvenance?.latestVersion, "2.33.0")
    }

    func testSelectionNavigatorClampsAtListEdges() {
        let ids = ["one", "two", "three"]

        XCTAssertEqual(SelectionNavigator.adjacentID(in: ids, current: "two", offset: 1), "three")
        XCTAssertEqual(SelectionNavigator.adjacentID(in: ids, current: "three", offset: 1), "three")
        XCTAssertEqual(SelectionNavigator.adjacentID(in: ids, current: "one", offset: -1), "one")
        XCTAssertEqual(SelectionNavigator.adjacentID(in: ids, current: nil, offset: 1), "one")
    }

    func testVerifiedCaskProvenanceIsShownAsHomebrewCask() {
        let provenance = PackageProvenance(
            identifier: "sample-app",
            manager: .homebrewCask,
            managerExecutablePath: "/opt/homebrew/bin/brew",
            installLocation: "/Applications/Sample App.app",
            explicitlyInstalled: true,
            homepage: nil,
            summary: nil,
            isOutdated: false
        )
        let candidate = ApplicationCandidate(
            path: "/Applications/Sample App.app",
            name: "Sample App",
            bundleIdentifier: "com.example.sample",
            displayVersion: "3.1.0",
            buildVersion: "3.1.0",
            teamIdentifier: nil,
            parentManagerBundleIdentifier: nil,
            isSystemApplication: false,
            info: [:],
            packageProvenance: provenance
        )
        let catalog = RemoteCatalog(
            schemaVersion: 1,
            catalogID: "test",
            revision: 0,
            generatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            expiresAt: nil,
            entries: []
        )

        let result = UpdateDetectionEngine().classify([candidate], catalog: catalog).first

        XCTAssertEqual(result?.mechanism, .homebrew)
        XCTAssertEqual(result?.mechanismName, "Homebrew")
        XCTAssertEqual(result?.confidence, .verified)
    }

    func testLibraryScopesSeparateRegularAppsFromPackageManagerItems() {
        let normalApplication = installedItem(id: "normal", kind: .application, provenance: nil)
        let steamGame = installedItem(
            id: "steam-game",
            kind: .game,
            provenance: nil,
            gamePlatform: .steam
        )
        let gogLauncher = installedItem(
            id: "gog-launcher",
            kind: .application,
            provenance: nil,
            gamePlatform: .gog
        )
        let caskProvenance = PackageProvenance(
            identifier: "managed-app",
            manager: .homebrewCask,
            managerExecutablePath: "/opt/homebrew/bin/brew",
            installLocation: "/Applications/Managed.app",
            explicitlyInstalled: true,
            homepage: nil,
            summary: nil,
            isOutdated: false
        )
        let formulaProvenance = PackageProvenance(
            identifier: "managed-cli",
            manager: .homebrewFormula,
            managerExecutablePath: "/opt/homebrew/bin/brew",
            installLocation: "/opt/homebrew/Cellar/managed-cli/1.0",
            explicitlyInstalled: true,
            homepage: nil,
            summary: nil,
            isOutdated: false
        )
        let managedApplication = installedItem(
            id: "cask",
            kind: .application,
            provenance: caskProvenance
        )
        let managedTool = installedItem(
            id: "formula",
            kind: .commandLineTool,
            provenance: formulaProvenance
        )

        XCTAssertTrue(InventoryScope.allInOne.includes(normalApplication))
        XCTAssertTrue(InventoryScope.allInOne.includes(managedApplication))
        XCTAssertTrue(InventoryScope.allInOne.includes(managedTool))
        XCTAssertTrue(InventoryScope.allInOne.includes(steamGame))
        XCTAssertTrue(InventoryScope.games.includes(gogLauncher))
        XCTAssertFalse(InventoryScope.applications.includes(gogLauncher))
        XCTAssertFalse(gogLauncher.participatesInPrimaryApplicationViews)

        XCTAssertTrue(InventoryScope.applications.includes(normalApplication))
        XCTAssertFalse(InventoryScope.applications.includes(steamGame))
        XCTAssertFalse(InventoryScope.applications.includes(managedApplication))
        XCTAssertFalse(InventoryScope.applications.includes(managedTool))

        XCTAssertFalse(InventoryScope.packageManagers.includes(normalApplication))
        XCTAssertFalse(InventoryScope.packageManagers.includes(steamGame))
        XCTAssertTrue(InventoryScope.packageManagers.includes(managedApplication))
        XCTAssertTrue(InventoryScope.packageManagers.includes(managedTool))

        XCTAssertFalse(normalApplication.isPackageManagerItem)
        XCTAssertTrue(managedApplication.isPackageManagerItem)
        XCTAssertTrue(managedTool.isPackageManagerItem)

        XCTAssertTrue(PackageManagerKind.homebrewCask.includes(managedApplication))
        XCTAssertFalse(PackageManagerKind.homebrewCask.includes(managedTool))
        XCTAssertTrue(PackageManagerKind.homebrewFormula.includes(managedTool))

        XCTAssertTrue(InventoryScope.games.includes(steamGame))
        XCTAssertFalse(InventoryScope.games.includes(normalApplication))
        XCTAssertTrue(GamePlatformKind.steam.includes(steamGame))
        XCTAssertFalse(steamGame.participatesInPrimaryApplicationViews)
        XCTAssertTrue(normalApplication.participatesInPrimaryApplicationViews)
    }

    func testSteamLibraryParserFindsConfiguredLibraryPaths() {
        let vdf = ##"""
        "libraryfolders"
        {
            "0" { "path" "/Users/example/Library/Application Support/Steam" }
            "1" { "path" "/Volumes/Games/SteamLibrary" }
        }
        """##

        XCTAssertEqual(
            SteamLibraryParser.libraryPaths(in: vdf),
            [
                "/Users/example/Library/Application Support/Steam",
                "/Volumes/Games/SteamLibrary"
            ]
        )
        XCTAssertTrue(SteamLibraryParser.libraryPaths(in: #"\"path\" \"relative/SteamLibrary\""#).isEmpty)
    }

    func testSteamManifestParserUsesManagerRegistryAsInstallationTruth() throws {
        let manifest = ##"""
        "AppState"
        {
            "appid" "1332010"
            "name" "Stray"
            "StateFlags" "4"
            "installdir" "Stray"
            "buildid" "12863654"
            "TargetBuildID" "12863655"
        }
        """##

        let parsed = try XCTUnwrap(SteamLibraryParser.manifest(in: manifest))
        XCTAssertEqual(parsed.appID, "1332010")
        XCTAssertEqual(parsed.name, "Stray")
        XCTAssertEqual(parsed.installDirectory, "Stray")
        XCTAssertEqual(parsed.buildID, "12863654")
        XCTAssertEqual(parsed.targetBuildID, "12863655")
        XCTAssertEqual(parsed.stateFlags, "4")
    }

    func testSteamManifestRejectsInvalidInstallIdentityAndDirectory() throws {
        let template = ##"""
        "AppState"
        {
            "appid" "1332010"
            "name" "Stray"
            "StateFlags" "4"
            "installdir" "Stray"
            "buildid" "12863654"
        }
        """##
        let valid = try XCTUnwrap(SteamLibraryParser.manifest(in: template))
        let library = URL(fileURLWithPath: "/Volumes/Games/steamapps", isDirectory: true)
        XCTAssertEqual(
            SteamLibraryParser.installRoot(
                for: valid,
                manifestURL: library.appendingPathComponent("appmanifest_1332010.acf"),
                steamAppsRoot: library
            )?.path,
            "/Volumes/Games/steamapps/common/Stray"
        )
        XCTAssertNil(SteamLibraryParser.installRoot(
            for: valid,
            manifestURL: library.appendingPathComponent("appmanifest_268910.acf"),
            steamAppsRoot: library
        ))
        XCTAssertNil(SteamLibraryParser.manifest(in: template.replacingOccurrences(
            of: "\"installdir\" \"Stray\"", with: "\"installdir\" \"../Other\""
        )))
        XCTAssertNil(SteamLibraryParser.manifest(in: template.replacingOccurrences(of: "\"4\"", with: "\"0\"")))
        XCTAssertNil(SteamLibraryParser.manifest(in: template.replacingOccurrences(of: "\"1332010\"", with: "\"not-an-id\"")))
    }

    func testSteamScannerCountsOnlyLiveManifestWithGameFiles() throws {
        let projectRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let fixtureRoot = projectRoot.appendingPathComponent(".temporary_files/tests/SteamScannerTests/\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: fixtureRoot) }
        let steamApps = fixtureRoot.appendingPathComponent("steamapps")
        let gameRoot = steamApps.appendingPathComponent("common/Stray")
        try FileManager.default.createDirectory(at: gameRoot, withIntermediateDirectories: true)
        let manifest = steamApps.appendingPathComponent("appmanifest_1332010.acf")
        let document = ##"""
        "AppState"
        {
            "appid" "1332010"
            "name" "Stray"
            "StateFlags" "4"
            "installdir" "Stray"
            "buildid" "12863654"
            "TargetBuildID" "12863655"
        }
        """##
        try Data(document.utf8).write(to: manifest)
        let scanner = ApplicationScanner()
        XCTAssertTrue(scanner.discoverSteamGames(
            steamAppsRoot: steamApps, parentInventoryID: "steam-client", caskApplicationsByPath: [:]
        ).isEmpty)

        try Data("installed".utf8).write(to: gameRoot.appendingPathComponent("game.dat"))
        let games = scanner.discoverSteamGames(
            steamAppsRoot: steamApps, parentInventoryID: "steam-client", caskApplicationsByPath: [:]
        )
        XCTAssertEqual(games.map(\.inventoryID), ["game:steam:1332010"])
        XCTAssertEqual(games.first?.parentInventoryID, "steam-client")
        XCTAssertEqual(games.first?.info["SteamBuildID"], "12863654")
        XCTAssertEqual(games.first?.info["SteamManifestPath"], manifest.path)

        try FileManager.default.moveItem(at: manifest, to: steamApps.appendingPathComponent("appmanifest_268910.acf"))
        XCTAssertTrue(scanner.discoverSteamGames(
            steamAppsRoot: steamApps, parentInventoryID: "steam-client", caskApplicationsByPath: [:]
        ).isEmpty)
    }

    func testGenericGamesFolderIsNotAttributedToGOGGalaxy() {
        let home = URL(fileURLWithPath: "/Users/example", isDirectory: true)
        let gog = ApplicationScanner.gameLibraryRoots(home: home, platform: .gog).map(\.path)
        let standalone = ApplicationScanner.gameLibraryRoots(home: home, platform: .standalone).map(\.path)
        XCTAssertTrue(gog.contains("/Users/example/GOG Games"))
        XCTAssertFalse(gog.contains("/Applications/Games"))
        XCTAssertTrue(standalone.contains("/Applications/Games"))
        XCTAssertTrue(standalone.contains("/Users/example/Applications/Games"))
    }

    func testSteamTargetBuildRequiresStrictlyNewerNumericBuild() {
        XCTAssertEqual(SteamLocalUpdateEvidence.newerTarget(installed: "12863654", target: "12863655"), "12863655")
        XCTAssertNil(SteamLocalUpdateEvidence.newerTarget(installed: "12863654", target: "12863654"))
        XCTAssertNil(SteamLocalUpdateEvidence.newerTarget(installed: "12863654", target: "0"))
        XCTAssertNil(SteamLocalUpdateEvidence.newerTarget(installed: "12863654", target: "unknown"))
    }

    func testSteamShortcutParserUsesStableAppIDInsteadOfLocalizedName() {
        XCTAssertEqual(
            SteamShortcutParser.appID(in: "open steam://run/268910"),
            "268910"
        )
        XCTAssertEqual(
            SteamShortcutParser.appID(in: "open STEAM://RUNGAMEID/1332010"),
            "1332010"
        )
    }

    func testSteamShortcutDoesNotCountAsAnInstalledGameWithoutManifest() {
        let installedManifestAppIDs: Set<String> = ["1332010"]

        XCTAssertFalse(
            SteamInventoryReconciler.isInstalled(
                shortcutAppID: "268910",
                manifestAppIDs: installedManifestAppIDs
            )
        )
        XCTAssertTrue(
            SteamInventoryReconciler.isInstalled(
                shortcutAppID: "1332010",
                manifestAppIDs: installedManifestAppIDs
            )
        )
    }

    private func installedItem(
        id: String,
        kind: InventoryItemKind,
        provenance: PackageProvenance?,
        gamePlatform: GamePlatformKind? = nil
    ) -> InstalledApplication {
        InstalledApplication(
            inventoryID: id,
            path: "/tmp/\(id)",
            name: id,
            bundleIdentifier: id,
            displayVersion: "1.0",
            buildVersion: "1.0",
            teamIdentifier: nil,
            status: .supported,
            mechanism: provenance?.manager.mechanism ?? .sparkle,
            mechanismName: provenance?.manager.title ?? "Sparkle",
            confidence: .verified,
            evidence: [],
            parentManagerBundleIdentifier: nil,
            parentManagerName: nil,
            vendorURL: nil,
            catalogEntryID: nil,
            notes: "",
            kind: kind,
            gamePlatform: gamePlatform,
            packageProvenance: provenance
        )
    }
}

private final class HomebrewSourceProtocol: URLProtocol {
    static var responses: [String: Data] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let data = Self.responses[url.absoluteString],
              let response = HTTPURLResponse(url: url, statusCode: 200,
                                             httpVersion: "HTTP/1.1", headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
