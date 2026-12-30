import Foundation
import Testing
@testable import UpdateAtlas

struct AgentSkillScannerTests {
    @Test func lockAndRealSkillFileProduceOneReadOnlyInventoryItem() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/AgentSkillScannerTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let lock = root.appendingPathComponent(".agents/.skill-lock.json")
        let file = root.appendingPathComponent(".agents/skills/example-skill/SKILL.md")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let document = ["skills": ["example-skill": ["source": "owner/repository", "sourceType": "github"],
                                   "missing-skill": ["source": "owner/repository", "sourceType": "github"]]]
        try JSONSerialization.data(withJSONObject: document).write(to: lock)
        try Data("---\nname: example-skill\n---\n".utf8).write(to: file)

        let candidates = AgentSkillScanner(homeDirectory: root).scan()
        let candidate = try #require(candidates.first { $0.bundleIdentifier == "agent-skill:example-skill" })
        #expect(candidates.count == 2)
        #expect(candidates.first { $0.bundleIdentifier == "agent-skills:manager" }?.name == "skills")
        #expect(candidate.parentInventoryID == candidates.first?.inventoryID)
        #expect(candidate.name == "example-skill")
        #expect(candidate.kind == .extension)
        #expect(candidate.info["AgentSkillSource"] == "owner/repository")
        let catalog = RemoteCatalog(schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [])
        let classified = try #require(UpdateDetectionEngine().classify(candidates, catalog: catalog)
            .first { $0.bundleIdentifier == "agent-skill:example-skill" })
        #expect(classified.mechanism == .externalManager)
        #expect(classified.updateCheck.availability == .managedExternally)
    }
}
