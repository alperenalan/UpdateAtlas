import Foundation

struct CondaEnvironmentSnapshot: Sendable {
    let candidates: [ApplicationCandidate]
    let packageNamesByEnvironment: [String: Set<String>]
    let environmentIDs: [String: String]
}

/// Conda's conda-meta receipts prove installed packages and their owning prefix.
/// No conda process, channel query, or update command is run during discovery.
struct CondaEnvironmentScanner: Sendable {
    let homeDirectory: URL
    let pyenvInventoryID: String?

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
         pyenvInventoryID: String? = nil) {
        self.homeDirectory = homeDirectory
        self.pyenvInventoryID = pyenvInventoryID
    }

    func scan(control: ScanControl = ScanControl()) -> CondaEnvironmentSnapshot {
        guard !control.shouldStop else {
            return CondaEnvironmentSnapshot(candidates: [], packageNamesByEnvironment: [:], environmentIDs: [:])
        }
        let manager = FileManager.default
        let roots = ["miniconda3", "anaconda3", "miniforge3", "mambaforge", ".conda",
                     "opt/anaconda3", "opt/miniconda3"]
            .map { homeDirectory.appendingPathComponent($0) }
            + [URL(fileURLWithPath: "/opt/anaconda3"), URL(fileURLWithPath: "/opt/miniconda3")]
        let pyenvVersions = homeDirectory.appendingPathComponent(".pyenv/versions")
        func children(_ url: URL, limit: Int, fileExtension: String? = nil) -> [URL] {
            guard !control.shouldStop else { return [] }
            let entries = (try? manager.contentsOfDirectory(at: url,
                includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            guard !control.shouldStop else { return [] }
            let matching = entries.filter { fileExtension == nil || $0.pathExtension == fileExtension }
            guard !control.shouldStop else { return [] }
            return Array(matching.sorted { $0.path < $1.path }.prefix(limit))
        }
        let allRoots = roots + children(pyenvVersions, limit: 100)
        var paths = allRoots
        for root in allRoots {
            if control.shouldStop { break }
            paths += children(root.appendingPathComponent("envs"), limit: 100)
        }
        if !control.shouldStop,
           let value = ProcessInfo.processInfo.environment["CONDA_PREFIX"], value.hasPrefix("/") {
            paths.append(URL(fileURLWithPath: value))
        }
        let registry = homeDirectory.appendingPathComponent(".conda/environments.txt")
        if !control.shouldStop,
           let size = (try? manager.attributesOfItem(atPath: registry.path)[.size]) as? NSNumber,
           size.intValue < 256 * 1_024,
           let text = try? String(contentsOf: registry, encoding: .utf8) {
            paths += text.split(whereSeparator: \.isNewline).prefix(100)
                .filter { $0.hasPrefix("/") }.map { URL(fileURLWithPath: String($0)) }
        }
        var candidates: [ApplicationCandidate] = []
        var names: [String: Set<String>] = [:]
        var environmentIDs: [String: String] = [:]
        var seen = Set<String>()
        for path in paths.prefix(300) {
            if control.shouldStop { break }
            let environment = path.resolvingSymlinksInPath().standardizedFileURL
            guard seen.insert(environment.path).inserted else { continue }
            let metadata = environment.appendingPathComponent("conda-meta")
            guard (try? metadata.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { continue }
            let files = children(metadata, limit: 5_000, fileExtension: "json")
            let environmentID = "conda-environment:\(environment.path)"
            var environmentCandidates: [ApplicationCandidate] = []
            var installedNames = Set<String>()
            var pythonVersion: String?
            for file in files {
                if control.shouldStop { break }
                guard let size = (try? manager.attributesOfItem(atPath: file.path)[.size]) as? NSNumber,
                      size.intValue <= 256 * 1_024,
                      let data = try? Data(contentsOf: file),
                      let receipt = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let name = receipt["name"] as? String, !name.isEmpty, name.count <= 200,
                      let version = receipt["version"] as? String, !version.isEmpty, version.count <= 100
                else { continue }
                let normalized = name.lowercased().replacingOccurrences(of: "_", with: "-")
                guard installedNames.insert(normalized).inserted else { continue }
                if normalized == "python" { pythonVersion = version }
                environmentCandidates.append(ApplicationCandidate(inventoryID: "conda-package:\(environment.path):\(normalized)",
                    path: file.path, name: name, bundleIdentifier: "conda-package:\(normalized)",
                    displayVersion: version, buildVersion: version, teamIdentifier: nil,
                    parentInventoryID: environmentID, parentManagerBundleIdentifier: nil,
                    isSystemApplication: false,
                    info: ["CondaReceipt": file.path, "CondaEnvironment": environment.path], kind: .package))
            }
            // Publish only complete environments, keeping package rows and their parent atomic.
            if control.shouldStop { break }
            guard !installedNames.isEmpty else { continue }
            candidates += environmentCandidates
            let label = environment.lastPathComponent
            candidates.append(ApplicationCandidate(inventoryID: environmentID, path: environment.path,
                name: "Conda: \(label)", bundleIdentifier: environmentID,
                displayVersion: pythonVersion ?? String(localized: "Unknown", bundle: AppL10n.bundle, locale: AppL10n.locale),
                buildVersion: pythonVersion ?? "", teamIdentifier: nil,
                parentInventoryID: environment.path.hasPrefix(pyenvVersions.path + "/")
                    ? pyenvInventoryID : nil,
                parentManagerBundleIdentifier: nil, isSystemApplication: false,
                info: ["CondaEnvironment": environment.path, "CondaMetadata": metadata.path], kind: .runtime))
            names[environment.path] = installedNames
            environmentIDs[environment.path] = environmentID
        }
        return CondaEnvironmentSnapshot(candidates: candidates,
            packageNamesByEnvironment: names, environmentIDs: environmentIDs)
    }
}
