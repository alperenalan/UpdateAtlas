import Foundation
import Testing
@testable import UpdateAtlas

struct NodeRuntimeScannerTests {
    @Test func hermesNodeVersionComesFromMatchingLocalHeader() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/NodeRuntimeScannerTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let binary = root.appendingPathComponent(".hermes/node/bin/node")
        let launcher = root.appendingPathComponent(".local/bin/node")
        let header = root.appendingPathComponent(".hermes/node/include/node/node_version.h")
        for file in [binary, launcher, header] {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data("fixture".utf8).write(to: binary)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        try FileManager.default.createSymbolicLink(at: launcher, withDestinationURL: binary)
        try Data("#define NODE_MAJOR_VERSION 26\n#define NODE_MINOR_VERSION 8\n#define NODE_PATCH_VERSION 1\n".utf8).write(to: header)

        let candidate = try #require(NodeRuntimeScanner(homeDirectory: root).scan())
        #expect(candidate.displayVersion == "26.8.1")
        #expect(candidate.kind == .runtime)
        #expect(candidate.info["ManagedNodeRuntime"] == "hermes")
        try FileManager.default.removeItem(at: launcher)
        #expect(NodeRuntimeScanner(homeDirectory: root).scan() == nil)
    }
}
