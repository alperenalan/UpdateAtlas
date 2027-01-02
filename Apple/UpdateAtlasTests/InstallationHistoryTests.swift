import Foundation
import Testing
@testable import UpdateAtlas

@Suite("Local installation and update history")
struct InstallationHistoryTests {
    private func item(_ id: String, version: String, kind: InventoryItemKind = .application) -> InstalledApplication {
        InstalledApplication(inventoryID: id, path: "/Applications/\(id).app", name: id,
            bundleIdentifier: "test.\(id)", displayVersion: version, buildVersion: version,
            teamIdentifier: nil, status: .supported, mechanism: .unknown, mechanismName: "Fixture",
            confidence: .verified, evidence: [], parentManagerBundleIdentifier: nil,
            parentManagerName: nil, vendorURL: nil, catalogEntryID: nil, notes: "", kind: kind,
            packageProvenance: nil)
    }

    private func file() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(".temporary_files/tests/history-tests/\(UUID().uuidString)/history.json")
    }

    @Test("First complete scan establishes a baseline; later scans persist new and changed versions")
    func recordsAndReloads() throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var store = InstallationHistoryStore(fileURL: url)
        try store.recordScan([item("old", version: "1")], at: start)
        #expect(store.events.isEmpty)
        try store.recordScan([item("old", version: "1"), item("new", version: "2")],
                             at: start.addingTimeInterval(60))
        try store.recordScan([item("old", version: "3"), item("new", version: "2")],
                             at: start.addingTimeInterval(120))
        let events = InstallationHistoryStore(fileURL: url).events
        #expect(events.count == 2)
        #expect(events[0].kind == .versionChanged)
        #expect(events[0].previousVersion == "1")
        #expect(events[0].version == "3")
        #expect(events[1].kind == .newlyDetected)
        #expect(events[1].observedAt == start.addingTimeInterval(60))
    }

    @Test("Absence and reappearance need scans that read every source")
    func absenceAndReappearance() throws {
        var store = InstallationHistoryStore(fileURL: nil)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try store.recordScan([item("first", version: "1")], at: date)
        try store.recordScan([], at: date)
        try store.recordScan([item("first", version: "2")], at: date)
        #expect(store.events.map(\.kind) == [.versionChanged])
        try store.recordScan([item("other", version: "1")], at: date)
        try store.recordScan([item("first", version: "2")], at: date)
        #expect(store.events.contains { $0.itemID == "first" && $0.kind == .reappeared })
    }

    @Test("A source that can never be read does not stop the history")
    func permanentlyUnreadSource() throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let unread: Set = ["UTM"]
        var store = InstallationHistoryStore(fileURL: url)
        try store.recordScan([item("a", version: "1"), item("b", version: "1")], at: date, unreadSources: unread)
        #expect(store.events.isEmpty)
        store = InstallationHistoryStore(fileURL: url)
        try store.recordScan([item("a", version: "2"), item("new", version: "1")], at: date, unreadSources: unread)
        #expect(Set(store.events.map(\.kind)) == [.versionChanged, .newlyDetected])
        // "b" was missing from an incomplete scan, so it never left.
        try store.recordScan([item("a", version: "2"), item("b", version: "1"), item("new", version: "1")],
                             at: date, unreadSources: unread)
        #expect(store.events.count == 2)
        // The first successful read shows software that was there all along.
        try store.recordScan([item("a", version: "2"), item("b", version: "1"), item("new", version: "1"),
                              item("machine", version: "1")], at: date)
        #expect(store.events.count == 2)
        try store.recordScan([item("a", version: "2"), item("b", version: "1"), item("new", version: "1"),
                              item("machine", version: "1"), item("later", version: "1")], at: date)
        #expect(store.events.count == 3)
    }

    @Test("A passing failure neither invents nor loses an installation")
    func passingFailure() throws {
        var store = InstallationHistoryStore(fileURL: nil)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try store.recordScan([item("package", version: "1")], at: date)
        // Without its manager the same tool is listed under another identity.
        try store.recordScan([item("standalone", version: "1"), item("new", version: "1")],
                             at: date, unreadSources: ["Homebrew"])
        #expect(store.events.isEmpty)
        try store.recordScan([item("package", version: "1"), item("new", version: "1")], at: date)
        #expect(store.events.map(\.itemID) == ["new"])
        #expect(store.events.map(\.kind) == [.newlyDetected])
    }

    @Test("A source that starts failing for good is accepted at the second failure")
    func lastingFailure() throws {
        var store = InstallationHistoryStore(fileURL: nil)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try store.recordScan([item("package", version: "1")], at: date)
        for _ in 0..<2 {
            try store.recordScan([item("standalone", version: "1")], at: date, unreadSources: ["Homebrew"])
        }
        #expect(store.events.isEmpty)
        try store.recordScan([item("standalone", version: "1"), item("new", version: "1")],
                             at: date, unreadSources: ["Homebrew"])
        #expect(store.events.map(\.itemID) == ["new"])
        try store.recordScan([item("package", version: "1"), item("new", version: "1")], at: date)
        #expect(store.events.count == 1)
    }

    @Test("A file written before unread sources were stored keeps its events and continues")
    func upgradesOlderFile() throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("""
        {"schemaVersion":1,"hasBaseline":false,
         "observations":{"known":{"name":"known","version":"1","isPresent":true}},
         "events":[{"id":"6F1B1B0E-3C0B-4B52-9D37-0A4C7E1F2A11","itemID":"known","name":"known",
                    "kind":"versionChanged","observedAt":700000000,"previousVersion":"0","version":"1"}]}
        """.utf8).write(to: url)
        var store = InstallationHistoryStore(fileURL: url)
        #expect(store.loadError == nil)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        try store.recordScan([item("known", version: "2"), item("old", version: "1")], at: date, unreadSources: ["UTM"])
        let events = InstallationHistoryStore(fileURL: url).events
        #expect(events.map(\.previousVersion) == ["1", "0"])
    }

    @Test("The word for an unknown version is no version, whatever language wrote it")
    func unknownVersionInAnotherLanguage() throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("""
        {"schemaVersion":1,"hasBaseline":true,
         "observations":{"skill":{"name":"skill","version":"Неизвестно","isPresent":true}},
         "events":[{"id":"6F1B1B0E-3C0B-4B52-9D37-0A4C7E1F2A11","itemID":"skill","name":"skill",
                    "kind":"versionChanged","observedAt":700000000,"previousVersion":"Unbekannt","version":"Неизвестно"}]}
        """.utf8).write(to: url)
        var store = InstallationHistoryStore(fileURL: url)
        #expect(store.events.isEmpty)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        try store.recordScan([item("skill", version: "Bilinmiyor")], at: date)
        try store.recordScan([item("skill", version: "1.0")], at: date.addingTimeInterval(60))
        #expect(store.events.isEmpty)
        try store.recordScan([item("skill", version: "Bilinmiyor")], at: date.addingTimeInterval(120))
        try store.recordScan([item("skill", version: "1.1")], at: date.addingTimeInterval(180))
        #expect(store.events.map(\.previousVersion) == ["1.0"])
        #expect(try String(contentsOf: url, encoding: .utf8).contains("Unbekannt"))
    }

    @Test("One-item reread records the installed version and repeated values do not duplicate it")
    func oneItemRefresh() throws {
        var store = InstallationHistoryStore(fileURL: nil)
        let before = item("app", version: "1")
        let after = item("app", version: "2")
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try store.recordScan([before], at: date)
        try store.recordRefresh(after, previous: before, at: date.addingTimeInterval(30))
        try store.recordScan([after], at: date.addingTimeInterval(60))
        #expect(store.events.count == 1)
        #expect(store.events[0].previousVersion == "1")
        #expect(store.events[0].version == "2")
    }

    @Test("An unreadable existing file is preserved")
    func unreadableFile() throws {
        let url = file()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let original = Data("corrupt".utf8)
        try original.write(to: url)
        var store = InstallationHistoryStore(fileURL: url)
        #expect(store.loadError != nil)
        #expect(throws: (any Error).self) {
            try store.recordScan([item("new", version: "1")], at: Date())
        }
        #expect(try Data(contentsOf: url) == original)
    }
}
