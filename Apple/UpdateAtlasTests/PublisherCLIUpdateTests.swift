import Foundation
import XCTest
@testable import UpdateAtlas

final class PublisherCLIUpdateTests: XCTestCase {
    private func item(_ kind: PublisherCLIUpdatePolicy.Kind, version: String) -> InstalledApplication {
        InstalledApplication(inventoryID: "direct-cli:\(kind.rawValue):/fixture/\(kind.executableName)",
            path: "/fixture/\(kind.executableName)", name: kind.executableName,
            bundleIdentifier: "direct-cli:\(kind.rawValue)", displayVersion: version,
            buildVersion: "", teamIdentifier: nil, status: .needsCatalog,
            mechanism: .publisherCLIInstaller, mechanismName: "CLI", confidence: .verified,
            evidence: [], parentManagerBundleIdentifier: nil, parentManagerName: nil,
            vendorURL: nil, catalogEntryID: nil, notes: "", kind: .commandLineTool,
            packageProvenance: nil)
    }

    func testVersionOutputParsersAcceptOnlyMatchingProducts() {
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.antigravityCLI.version(from: Data("1.4.9\n".utf8)), "1.4.9")
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.claudeCode.version(from: Data("2.1.312 (Claude Code)\n".utf8)), "2.1.312")
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.codexCLI.version(from: Data("codex-cli 0.163.0\n".utf8)), "0.163.0")
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.museCode.version(from: Data("Muse Code 1.4.10 (1.4.10-R6427.1)\n".utf8)), "1.4.10-R6427.1")
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.openCode.version(from: Data("opencode v2.0.29\n".utf8)), "2.0.29")
        XCTAssertNil(PublisherCLIUpdatePolicy.Kind.openCode.version(from: Data("codex-cli 2.0.29\n".utf8)))
    }

    func testOnlyFixedCommandsAreBuilt() {
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.antigravityCLI.updateCommand(at: "/fixture/agy").arguments, ["update"])
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.antigravityCLI.versionCommand(at: "/fixture/agy").environment["AGY_CLI_DISABLE_AUTO_UPDATE"], "true")
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.claudeCode.updateCommand(at: "/fixture/claude").arguments, ["update"])
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.codexCLI.updateCommand(at: "/fixture/codex").arguments, ["update"])
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.openCode.updateCommand(at: "/fixture/opencode").arguments, ["upgrade"])
        let muse = PublisherCLIUpdatePolicy.Kind.museCode.updateCommand(at: "/fixture/muse")
        XCTAssertEqual(muse.arguments, ["--version"])
        XCTAssertEqual(muse.environment["MUSE_SYNC_UPDATE"], "1")
        XCTAssertEqual(PublisherCLIUpdatePolicy.Kind.museCode.versionCommand(at: "/fixture/muse").environment["MUSE_NO_AUTO_UPDATE"], "1")
    }

    func testChangedInstalledVersionIsVerifiedAfterCommand() throws {
        let application = item(.codexCLI, version: "0.163.0")
        var arguments: [[String]] = []
        let output = ["codex-cli 0.163.0\n", "Update completed\n", "codex-cli 0.164.0\n"]
        let result = try PublisherCLIUpdateExecutor.execute(application, kind: .codexCLI,
            run: { command, _ in
                arguments.append(command.arguments)
                return PackageCommandResult(output: Data(output[arguments.count - 1].utf8), terminationStatus: 0)
            }, validate: { true })
        XCTAssertEqual(arguments, [["--version"], ["update"], ["--version"]])
        XCTAssertEqual(result, .verified(from: "0.163.0", to: "0.164.0"))
    }

    func testAntigravityCLIUpdateVerifiesNewBinaryVersion() throws {
        let application = item(.antigravityCLI, version: "Unknown")
        var arguments: [[String]] = []
        let output = ["1.4.9\n", "Updated Antigravity CLI\n", "1.4.10\n"]
        let result = try PublisherCLIUpdateExecutor.execute(application, kind: .antigravityCLI,
            run: { command, _ in
                arguments.append(command.arguments)
                return PackageCommandResult(output: Data(output[arguments.count - 1].utf8), terminationStatus: 0)
            }, validate: { true })
        XCTAssertEqual(arguments, [["--version"], ["update"], ["--version"]])
        XCTAssertEqual(result, .verified(from: "1.4.9", to: "1.4.10"))
    }

    func testUnchangedExitZeroDoesNotClaimAnUpdate() throws {
        let application = item(.openCode, version: "Unknown")
        var calls = 0
        let result = try PublisherCLIUpdateExecutor.execute(application, kind: .openCode,
            run: { _, _ in
                calls += 1
                return PackageCommandResult(output: Data((calls == 2 ? "Done\n" : "opencode v2.0.29\n").utf8), terminationStatus: 0)
            }, validate: { true })
        XCTAssertEqual(result, .unverified(version: "2.0.29"))
    }

    func testClaudeExplicitNoUpdateMessageIsRecordedWithoutVersionChange() throws {
        let application = item(.claudeCode, version: "2.1.312")
        var calls = 0
        let result = try PublisherCLIUpdateExecutor.execute(application, kind: .claudeCode,
            run: { _, _ in
                calls += 1
                let output = calls == 2 ? "Claude Code is up to date (2.1.312)\n" : "2.1.312 (Claude Code)\n"
                return PackageCommandResult(output: Data(output.utf8), terminationStatus: 0)
            }, validate: { true })
        XCTAssertEqual(result, .noUpdateReported(version: "2.1.312"))
    }

    func testChangedScanVersionStopsBeforeUpdateCommand() {
        let application = item(.codexCLI, version: "0.163.0")
        var calls = 0
        XCTAssertThrowsError(try PublisherCLIUpdateExecutor.execute(application, kind: .codexCLI,
            run: { _, _ in
                calls += 1
                return PackageCommandResult(output: Data("codex-cli 0.164.0\n".utf8), terminationStatus: 0)
            }, validate: { true }))
        XCTAssertEqual(calls, 1)
    }
}
