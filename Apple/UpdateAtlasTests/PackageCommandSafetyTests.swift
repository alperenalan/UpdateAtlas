import Foundation
import Testing
@testable import UpdateAtlas

@Suite("Package-manager command safety")
struct PackageCommandSafetyTests {
    @Test("Relative and empty PATH entries never resolve an executable")
    func relativePathEntriesAreIgnored() {
        let found = ExecutableLocator.all(named: "ls", additionalPaths: [], searchPath: ".:bin::usr/bin:/bin")
        #expect(found == ["/bin/ls"])
    }

    @Test("Only relative entries yield nothing")
    func onlyRelativeEntries() {
        #expect(ExecutableLocator.all(named: "ls", additionalPaths: [], searchPath: ".:bin:./tools").isEmpty)
    }

    @Test("A tool finds its neighbours when the app was opened from Finder")
    func searchPathStartsWithTheToolsFolder() {
        let system = "/usr/bin:/bin:/usr/sbin:/sbin"
        #expect(PackageCommandRunner.searchPath(for: "/opt/homebrew/bin/npm", inherited: nil) == "/opt/homebrew/bin:" + system)
        #expect(PackageCommandRunner.searchPath(for: "/opt/homebrew/bin/npm", inherited: "/opt/homebrew/bin:" + system)
                == "/opt/homebrew/bin:" + system)
        #expect(PackageCommandRunner.searchPath(for: "npm", inherited: system) == system)
        #expect(PackageCommandRunner.searchPath(for: "/tmp/a:b/npm", inherited: system) == system)
    }

    @Test("A script runs with the interpreter beside it")
    func scriptFindsTheInterpreterBesideIt() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/PackageCommandSafetyTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        for (name, text) in [("atlas-fixture-node", "#!/bin/sh\necho found\n"), ("tool", "#!/usr/bin/env atlas-fixture-node\n")] {
            let file = root.appendingPathComponent(name)
            try Data(text.utf8).write(to: file)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
        }
        let result = try PackageCommandRunner.run(executable: root.appendingPathComponent("tool").path, arguments: [], control: ScanControl())
        #expect(String(decoding: result.output, as: UTF8.self).contains("found"))
    }

    @Test("Duplicate pip package names keep the first latest version")
    func duplicatePipNamesKeepFirst() throws {
        let json = #"[{"name":"Requests","version":"2.0","latest_version":"2.32.0"},{"name":"requests","version":"2.0","latest_version":"9.9.9"},{"name":"rich","version":"13.0","latest_version":"13.7.1"}]"#
        let outdated = try #require(PackageInventoryScanner.parsePipOutdated(Data(json.utf8)))
        #expect(outdated == ["requests": "2.32.0", "rich": "13.7.1"])
    }
}
