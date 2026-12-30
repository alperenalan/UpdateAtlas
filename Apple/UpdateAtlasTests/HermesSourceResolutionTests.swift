import CryptoKit
import Foundation
import XCTest
@testable import UpdateAtlas

final class HermesSourceResolutionTests: XCTestCase {
    func testDetachedStableTagResolvesAgentAndCLIFromOfficialCheckout() throws {
        let home = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/hermes-source-tests/\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let checkout = home.appendingPathComponent(".hermes/hermes-agent")
        let binary = checkout.appendingPathComponent(".hermes/bin/hermes")
        let launcher = home.appendingPathComponent(".local/bin/hermes")
        try FileManager.default.createDirectory(at: binary.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: launcher.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("#!/bin/sh\n".utf8).write(to: binary)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        try Data("#!/bin/sh\nexec \(binary.path) \"$@\"\n".utf8).write(to: launcher)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: launcher.path)

        func git(_ arguments: [String]) throws {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = ["-C", checkout.path] + arguments
            process.environment = ProcessInfo.processInfo.environment.merging([
                "GIT_AUTHOR_NAME": "Test", "GIT_AUTHOR_EMAIL": "test@example.invalid",
                "GIT_COMMITTER_NAME": "Test", "GIT_COMMITTER_EMAIL": "test@example.invalid",
                "GIT_OPTIONAL_LOCKS": "0"
            ]) { _, new in new }
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, 0, arguments.joined(separator: " "))
        }
        try git(["init", "-q"])
        try git(["remote", "add", "origin", "https://github.com/NousResearch/hermes-agent.git"])
        try git(["add", ".hermes/bin/hermes"])
        try git(["commit", "-qm", "fixture"])
        try git(["tag", "-am", "stable fixture", "v0.22.1"])
        try git(["checkout", "-q", "--detach", "HEAD"])

        let agent = try XCTUnwrap(HermesRuntimeMetadata.sourceCandidate(parentInventoryID: nil, homeDirectory: home))
        XCTAssertEqual(agent.displayVersion, "0.22.1")
        XCTAssertEqual(agent.info["SourceBranch"], "detached")
        XCTAssertEqual(agent.info["SourceChannel"], "stable")
        XCTAssertEqual(agent.info["SourceTag"], "v0.22.1")
        let cli = try XCTUnwrap(HermesRuntimeMetadata.cliCandidate(for: agent, homeDirectory: home))
        XCTAssertEqual(cli.parentInventoryID, agent.inventoryID)
        XCTAssertEqual(cli.displayVersion, agent.displayVersion)
        let catalog = RemoteCatalog(schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [])
        let classified = UpdateDetectionEngine().classify([agent, cli], catalog: catalog)
        XCTAssertEqual(classified.first { $0.name == "Hermes Agent" }?.versionProvider?.type, .githubLatestRelease)
        XCTAssertEqual(classified.first { $0.name == "Hermes CLI" }?.status, .managedExternally)

        try git(["remote", "set-url", "origin", "https://github.com/example/hermes-agent.git"])
        let fork = try XCTUnwrap(HermesRuntimeMetadata.sourceCandidate(parentInventoryID: nil, homeDirectory: home))
        XCTAssertEqual(fork.info["SourceOriginVerified"], "false")
        XCTAssertEqual(UpdateDetectionEngine().classify([fork], catalog: catalog).first?.status, .needsCatalog)
        try git(["remote", "set-url", "origin", "https://github.com/NousResearch/hermes-agent.git"])

        let canonical = checkout.resolvingSymlinksInPath().path
        let key = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined().prefix(16)
        let config = home.appendingPathComponent(".hermes/config.yaml")
        try Data("update:\n  installs:\n    \(key):\n      path: \(canonical)\n      channel: main\n".utf8).write(to: config)
        let mainAgent = try XCTUnwrap(HermesRuntimeMetadata.sourceCandidate(parentInventoryID: nil, homeDirectory: home))
        XCTAssertEqual(mainAgent.info["SourceChannel"], "main")
        XCTAssertEqual(UpdateDetectionEngine().classify([mainAgent], catalog: catalog).first?.versionProvider?.type,
                       .githubCommitCompare)

        try Data("update:\n  installs:\n    \(key):\n      path: \(canonical)\n      channel: stable\n".utf8).write(to: config)
        let stableAgent = try XCTUnwrap(HermesRuntimeMetadata.sourceCandidate(parentInventoryID: nil, homeDirectory: home))
        XCTAssertEqual(stableAgent.info["SourceChannel"], "stable")
        XCTAssertEqual(stableAgent.info["SourceTag"], "v0.22.1")

        // These valid or incomplete configurations must never invent a stable verdict.
        let flowMapping = try JSONSerialization.data(withJSONObject: [
            "update": ["installs": [String(key): ["path": canonical, "channel": "main"]]]
        ])
        let unresolved = [
            "update:\n    installs:\n        \(key):\n            path: \(canonical)\n            channel: main\n",
            "\"update\":\n  \"installs\":\n    \"\(key)\":\n      path: \(canonical)\n      channel: main\n",
            String(decoding: flowMapping, as: UTF8.self),
            "update:\n  installs:\n    \(key):\n      path: /other/install\n      channel: stable\n",
            "update:\n  installs:\n    \(key):\n      path: \(canonical)\n      channel: unsupported\n",
            "update:\n  installs:\n    \(key):\n      path: \(canonical)\n",
            "update:\n  installs:\n    \(key):\n      channel: main\n",
            "model:\n  provider: example\n"
        ]
        for yaml in unresolved {
            try Data(yaml.utf8).write(to: config)
            let unresolvedAgent = try XCTUnwrap(HermesRuntimeMetadata.sourceCandidate(
                parentInventoryID: nil, homeDirectory: home))
            XCTAssertEqual(unresolvedAgent.info["SourceChannel"], "unknown")
            XCTAssertEqual(unresolvedAgent.info["SourceTag"], "")
            let unresolvedResult = try XCTUnwrap(UpdateDetectionEngine().classify(
                [unresolvedAgent], catalog: catalog).first)
            XCTAssertNil(unresolvedResult.versionProvider)
            XCTAssertEqual(unresolvedResult.status, .needsCatalog)
        }
    }
}
