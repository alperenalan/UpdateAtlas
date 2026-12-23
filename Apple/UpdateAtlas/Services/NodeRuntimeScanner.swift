import Foundation

/// Hermes ships a separate Node runtime behind ~/.local/bin/node. Its header
/// records the installed version without launching Node or contacting a registry.
struct NodeRuntimeScanner: Sendable {
    let homeDirectory: URL

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
    }

    func scan() -> ApplicationCandidate? {
        let launcher = homeDirectory.appendingPathComponent(".local/bin/node")
        let root = homeDirectory.appendingPathComponent(".hermes/node")
        let binary = root.appendingPathComponent("bin/node")
        guard FileManager.default.isExecutableFile(atPath: launcher.path),
              launcher.resolvingSymlinksInPath().path == binary.path,
              (try? binary.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return nil }
        let header = root.appendingPathComponent("include/node/node_version.h")
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: header.path),
              let size = attributes[.size] as? NSNumber, size.intValue < 16 * 1_024,
              let text = try? String(contentsOf: header, encoding: .utf8) else { return nil }
        func component(_ name: String) -> String? {
            let pattern = #"(?m)^#define NODE_"# + name + #"_VERSION ([0-9]+)$"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let range = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[range])
        }
        guard let major = component("MAJOR"), let minor = component("MINOR"),
              let patch = component("PATCH") else { return nil }
        let version = "\(major).\(minor).\(patch)"
        return ApplicationCandidate(inventoryID: "runtime:hermes-node:\(launcher.path)",
            path: launcher.path, name: "Node.js (Hermes)", bundleIdentifier: "runtime:hermes-node",
            displayVersion: version, buildVersion: version, teamIdentifier: nil,
            parentManagerBundleIdentifier: nil, isSystemApplication: false,
            info: ["ManagedNodeRuntime": "hermes", "NodeVersionHeader": header.path], kind: .runtime)
    }
}
