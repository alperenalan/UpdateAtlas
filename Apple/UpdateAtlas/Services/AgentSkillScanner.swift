import Foundation

/// The skills CLI installs files, not global npm packages. Read its local lock
/// and require a real SKILL.md before creating a row; never run npx during scans.
struct AgentSkillScanner: Sendable {
    let homeDirectory: URL

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
    }

    func scan() -> [ApplicationCandidate] {
        let lock = homeDirectory.appendingPathComponent(".agents/.skill-lock.json")
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: lock.path),
              let size = attributes[.size] as? NSNumber, size.intValue <= 2 * 1_024 * 1_024,
              let data = try? Data(contentsOf: lock),
              let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let skills = document["skills"] as? [String: [String: Any]],
              skills.count <= 2_000 else { return [] }

        let root = homeDirectory.appendingPathComponent(".agents/skills")
        let managerID = "agent-skills:\(root.path)"
        let installed: [ApplicationCandidate] = skills.keys.sorted().compactMap { name in
            guard name.range(of: #"^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$"#, options: .regularExpression) != nil,
                  let record = skills[name],
                  let source = record["source"] as? String, !source.isEmpty, source.count <= 1_024,
                  let sourceType = record["sourceType"] as? String, !sourceType.isEmpty,
                  sourceType.count <= 80 else { return nil }
            let directory = root.appendingPathComponent(name, isDirectory: true)
            let file = directory.appendingPathComponent("SKILL.md")
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return nil }
            return ApplicationCandidate(
                inventoryID: "agent-skill:\(lock.path):\(name)", path: directory.path,
                name: name, bundleIdentifier: "agent-skill:\(name)",
                displayVersion: String(localized: "Unknown", bundle: AppL10n.bundle, locale: AppL10n.locale),
                buildVersion: "", teamIdentifier: nil, parentInventoryID: managerID,
                parentManagerBundleIdentifier: "agent-skills:manager",
                isSystemApplication: false,
                info: ["AgentSkillLockPath": lock.path, "AgentSkillSource": source,
                       "AgentSkillSourceType": sourceType], kind: .extension)
        }
        guard !installed.isEmpty else { return [] }
        let manager = ApplicationCandidate(
            inventoryID: managerID, path: root.path, name: "skills", bundleIdentifier: "agent-skills:manager",
            displayVersion: String(localized: "Unknown", bundle: AppL10n.bundle, locale: AppL10n.locale),
            buildVersion: "", teamIdentifier: nil, parentManagerBundleIdentifier: nil,
            isSystemApplication: false, info: ["AgentSkillsManager": "verified", "AgentSkillLockPath": lock.path],
            kind: .commandLineTool)
        return [manager] + installed
    }
}
