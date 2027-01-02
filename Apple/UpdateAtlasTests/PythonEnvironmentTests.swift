import Foundation
import Testing
@testable import UpdateAtlas

struct PythonEnvironmentTests {
    @Test func pyenvRuntimeOwnsAllItsPipPackagesIncludingDependencies() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/PythonEnvironmentTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let python = root.appendingPathComponent(".pyenv/versions/3.15.0/bin/python3")
        try FileManager.default.createDirectory(at: python.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("fixture".utf8).write(to: python)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: python.path)
        let runtime = try #require(PackageInventoryScanner.pythonRuntimeCandidate(
            environmentPath: root.appendingPathComponent(".pyenv/versions/3.15.0").path,
            executablePath: python.path, versionOutput: Data("Python 3.15.0\n".utf8),
            managerCandidates: [], homeDirectory: root))
        #expect(runtime.displayVersion == "3.15.0")
        #expect(runtime.info["PythonRuntimeOwner"] == "pyenv")
        let packages = PackageInventoryScanner.parsePythonPip(
            data: Data(#"[{"name":"requests","version":"2.33.0"},{"name":"urllib3","version":"2.6.0"},{"name":"pip","version":"26.2.1"}]"#.utf8),
            executablePath: python.path, environmentPath: runtime.path,
            parentInventoryID: runtime.inventoryID)
        #expect(packages.map(\.name) == ["requests", "urllib3"])
        #expect(packages.allSatisfy { $0.parentInventoryID == runtime.inventoryID })
    }

    @Test func appleToolchainIsNamedByItsFolder() {
        #expect(PackageProvenance.appleToolchainName(for: "/Applications/Xcode.app/Contents/Developer/Library/Frameworks/x") == "Xcode")
        #expect(PackageProvenance.appleToolchainName(for: "/Library/Developer/CommandLineTools/usr/bin/python3") == "Command Line Tools")
        #expect(PackageProvenance.appleToolchainName(for: "/opt/homebrew/bin/python3") == nil)
    }

    @Test func condaReceiptsAndPipOnlyPackagesKeepSeparateOwners() throws {
        let home = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/CondaEnvironmentTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let environment = home.appendingPathComponent("miniconda3/envs/data")
        let metadata = environment.appendingPathComponent("conda-meta")
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        try Data(#"{"name":"python","version":"3.15.0"}"#.utf8).write(to: metadata.appendingPathComponent("python-3.15.0.json"))
        try Data(#"{"name":"numpy","version":"2.3.0"}"#.utf8).write(to: metadata.appendingPathComponent("numpy-2.3.0.json"))

        let snapshot = CondaEnvironmentScanner(homeDirectory: home).scan()
        let environmentID = try #require(snapshot.environmentIDs[environment.path])
        #expect(snapshot.candidates.count == 3)
        #expect(snapshot.packageNamesByEnvironment[environment.path] == Set(["python", "numpy"]))
        let pipOnly = PackageInventoryScanner.parsePythonPip(
            data: Data(#"[{"name":"numpy","version":"2.3.0"},{"name":"requests","version":"2.33.0"}]"#.utf8),
            executablePath: environment.appendingPathComponent("bin/python3").path,
            environmentPath: environment.path, parentInventoryID: environmentID,
            excludedNames: snapshot.packageNamesByEnvironment[environment.path] ?? [])
        #expect(pipOnly.map(\.name) == ["requests"])
        #expect(pipOnly.first?.parentInventoryID == environmentID)
    }

    @Test func pyenvInstalledAnacondaKeepsBothOwnershipLayers() throws {
        let home = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/PyenvCondaTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let metadata = home.appendingPathComponent(".pyenv/versions/anaconda3-2026.10/conda-meta")
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        try Data(#"{"name":"python","version":"3.15.0"}"#.utf8)
            .write(to: metadata.appendingPathComponent("python-3.15.0.json"))
        let snapshot = CondaEnvironmentScanner(homeDirectory: home,
            pyenvInventoryID: "homebrew:pyenv").scan()
        let environment = try #require(snapshot.candidates.first { $0.kind == .runtime })
        #expect(environment.parentInventoryID == "homebrew:pyenv")
        #expect(snapshot.candidates.first { $0.kind == .package }?.parentInventoryID
            == environment.inventoryID)
    }

    @Test func offlinePyenvCondaKeepsParentAndCLIDescendants() throws {
        let home = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/OfflinePyenvCondaTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let formula = home.appendingPathComponent("Cellar/pyenv/2.6.0")
        let metadata = home.appendingPathComponent(".pyenv/versions/anaconda3-2026.10/conda-meta")
        for directory in [formula, metadata] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try Data(#"{"installed_on_request":true}"#.utf8)
            .write(to: formula.appendingPathComponent("INSTALL_RECEIPT.json"))
        try Data(#"{"name":"python","version":"3.15.0"}"#.utf8)
            .write(to: metadata.appendingPathComponent("python.json"))
        let offline = OfflinePackageInventory.scan(home: home, prefixes: [home])
        let pyenv = try #require(offline.candidates.first {
            $0.packageProvenance?.manager == .homebrewFormula && $0.packageProvenance?.identifier == "pyenv"
        })
        let environment = try #require(offline.candidates.first {
            $0.inventoryID == "conda-environment:\(metadata.deletingLastPathComponent().path)"
        })
        let package = try #require(offline.candidates.first {
            $0.inventoryID == "conda-package:\(environment.path):python"
        })
        #expect(environment.parentInventoryID == pyenv.inventoryID)
        #expect(package.parentInventoryID == environment.inventoryID)
        let onlineHierarchy = CondaEnvironmentScanner(homeDirectory: home,
            pyenvInventoryID: pyenv.inventoryID).scan()
        #expect(onlineHierarchy.candidates.first { $0.inventoryID == environment.inventoryID }?.parentInventoryID
            == environment.parentInventoryID)
        let catalog = RemoteCatalog(schemaVersion: 1, catalogID: "fixture", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [])
        let inventory = UpdateDetectionEngine().classify(offline.candidates, catalog: catalog)
        for (flag, expected) in [
            ("--children-of", Set([environment.inventoryID, package.inventoryID])),
            ("--manager", Set([pyenv.inventoryID, environment.inventoryID, package.inventoryID]))
        ] {
            let query = try CLIInventoryQuery(arguments: ["scan", flag, CLIInventoryQuery.opaqueID(pyenv.inventoryID)])
            #expect(Set(try query.selectedItems(in: inventory).map(\.id)) == expected)
        }
    }

    @Test func stoppedCondaScanReturnsNoPartialEnvironmentOrPackages() throws {
        let home = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/CondaControlTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let metadata = home.appendingPathComponent("miniconda3/conda-meta")
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: true)
        try Data(#"{"name":"python","version":"3.15.0"}"#.utf8)
            .write(to: metadata.appendingPathComponent("python.json"))
        let cancelled = ScanControl()
        cancelled.cancel()
        for control in [cancelled, ScanControl(timeout: 0)] {
            let snapshot = CondaEnvironmentScanner(homeDirectory: home).scan(control: control)
            #expect(snapshot.candidates.isEmpty)
            #expect(snapshot.environmentIDs.isEmpty)
            #expect(snapshot.packageNamesByEnvironment.isEmpty)
        }
    }

}
