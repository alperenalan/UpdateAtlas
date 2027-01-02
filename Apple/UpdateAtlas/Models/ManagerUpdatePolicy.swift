import Foundation

/// Compiled manager actions; catalog data can never supply commands or flags.
enum ManagerUpdatePolicy {
    enum Action: String, Sendable {
        case sparkleConfirmation, homebrewConfirmation, microsoftAutoUpdateConfirmation, cliUpdateConfirmation, appStorePage
        /// The publisher's own package replaces the app after its checksum and signature are confirmed.
        case publisherPackageConfirmation
    }
    struct Command: Equatable, Sendable {
        let executable: String
        let arguments: [String]
        let environment: [String: String]
    }
    static let microsoftUpdaterPath = "/Library/Application Support/Microsoft/MAU2.0/Microsoft AutoUpdate.app/Contents/MacOS/msupdate"
    // Reviewed MAU identifiers. Teams and Edge are deliberately absent.
    static let microsoftApps: [String: (id: String, name: String)] = [
        "com.microsoft.Word": ("MSWD2019", "Microsoft Word"),
        "com.microsoft.Excel": ("XCEL2019", "Microsoft Excel"),
        "com.microsoft.Powerpoint": ("PPT32019", "Microsoft PowerPoint"),
        "com.microsoft.Outlook": ("OPIM2019", "Microsoft Outlook"),
        "com.microsoft.onenote.mac": ("ONMC2019", "Microsoft OneNote"),
        "com.microsoft.OneDrive": ("ONDR18", "OneDrive")
    ]

    static func action(for item: InstalledApplication,
                       executableExists: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)) -> Action? {
        if item.mechanism == .appStore { return .appStorePage }
        if DirectUpdatePolicy.configuration(for: item) != nil { return .sparkleConfirmation }
        if PublisherCLIUpdatePolicy.kind(for: item) != nil { return .cliUpdateConfirmation }
        if PackageUpdatePolicy.package(for: item) != nil { return .publisherPackageConfirmation }
        guard item.bundleIdentifier != AppIdentity.bundleIdentifier, item.releaseChannel.kind == .stable,
              !hasStoreReceipt(at: item.path) else { return nil }
        if let provenance = item.packageProvenance,
           [.homebrewCask, .homebrewFormula].contains(provenance.manager),
           item.updateCheck.availability == .updateAvailable,
           validToken(provenance.identifier), validBrewPath(provenance.managerExecutablePath),
           executableExists(provenance.managerExecutablePath) { return .homebrewConfirmation }
        if item.kind == .application, item.mechanism == .externalManager,
           item.parentManagerBundleIdentifier == "com.microsoft.autoupdate2", item.parentInventoryID == nil,
           item.packageProvenance == nil, item.teamIdentifier == "UBF8T346G9",
           let app = microsoftApps[item.bundleIdentifier], item.path == "/Applications/" + app.name + ".app",
           executableExists(microsoftUpdaterPath) { return .microsoftAutoUpdateConfirmation }
        return nil
    }

    static func offersInlineUpdate(for item: InstalledApplication,
                                   executableExists: (String) -> Bool = FileManager.default.isExecutableFile(atPath:)) -> Bool {
        if action(for: item, executableExists: executableExists) == .cliUpdateConfirmation { return true }
        guard item.updateCheck.availability == .updateAvailable,
              let action = action(for: item, executableExists: executableExists) else { return false }
        return action != .appStorePage
    }

    static func offersInlineAppStore(for item: InstalledApplication) -> Bool {
        item.mechanism == .appStore && item.updateCheck.availability == .updateAvailable
    }

    static func hasStoreReceipt(at path: String) -> Bool {
        ["/Contents/_MASReceipt/receipt", "/WrappedBundle/_MASReceipt/receipt", "/Wrapper/iTunesMetadata.plist"]
            .contains { FileManager.default.fileExists(atPath: path + $0) }
    }

    static func validToken(_ value: String) -> Bool {
        // Tokens, including fully qualified taps, are operands, never paths/URLs/options.
        // "@" separates versioned names such as python@3.14 and claude-code@latest.
        value.range(of: "^[a-z0-9][a-z0-9+._@-]*(/[a-z0-9][a-z0-9+._@-]*){0,2}$", options: .regularExpression) != nil
            && !value.split(separator: "/").contains(where: { $0 == "." || $0 == ".." })
    }
    static func validBrewPath(_ value: String) -> Bool {
        ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].contains(value)
    }
    /// Homebrew's own check of the packages that depend on an upgraded one stays on: without it, a new major
    /// version of a library would leave the tools that use it broken.
    static let brewEnvironment = [
        "HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_INSTALL_CLEANUP": "1", "HOMEBREW_NO_ANALYTICS": "1"
    ]
    /// Refreshes Homebrew's own list of versions on this Mac. It installs no package.
    static func brewRefresh(_ provenance: PackageProvenance) -> Command {
        Command(executable: provenance.managerExecutablePath, arguments: ["update", "--auto-update"],
                environment: brewEnvironment)
    }
    static func brewInfo(_ provenance: PackageProvenance) -> Command {
        Command(executable: provenance.managerExecutablePath,
                arguments: ["info", "--json=v2", provenance.manager == .homebrewCask ? "--cask" : "--formula", provenance.identifier],
                environment: brewEnvironment)
    }
    /// A command the user can run in Terminal for managers the app never runs itself. The manager's own
    /// path is included, because a Mac often has several Node or Python installations.
    static func copyableCommand(for item: InstalledApplication) -> String? {
        guard item.updateCheck.availability == .updateAvailable, let package = item.packageProvenance else { return nil }
        if [.homebrewCask, .homebrewFormula].contains(package.manager) {
            // Only what the app does not upgrade itself reaches this point, such as a prerelease.
            guard validToken(package.identifier), validBrewPath(package.managerExecutablePath),
                  !hasStoreReceipt(at: item.path) else { return nil }
            return "\(package.managerExecutablePath) upgrade \(package.manager == .homebrewCask ? "--cask" : "--formula") \(package.identifier)"
        }
        guard package.identifier.range(of: #"^(@[a-z0-9][a-z0-9._-]*/)?[A-Za-z0-9][A-Za-z0-9._-]*$"#, options: .regularExpression) != nil,
              package.managerExecutablePath.range(of: #"^/[A-Za-z0-9._+@/ -]+$"#, options: .regularExpression) != nil
        else { return nil }
        let arguments: String
        switch package.manager {
        case .npm: arguments = "install --global \(package.identifier)@latest"
        case .pythonPip: arguments = "-m pip install --upgrade \(package.identifier)"
        case .pipx: arguments = "upgrade \(package.identifier)"
        case .uvTool: arguments = "tool upgrade \(package.identifier)"
        case .cargo: arguments = "install \(package.identifier)"
        case .homebrewCask, .homebrewFormula: return nil
        }
        let path = package.managerExecutablePath
        return (path.contains(" ") ? "\"\(path)\"" : path) + " " + arguments
    }

    static func installCommand(for item: InstalledApplication, action: Action) -> Command? {
        switch action {
        case .homebrewConfirmation:
            guard let p = item.packageProvenance, [.homebrewCask, .homebrewFormula].contains(p.manager),
                  validToken(p.identifier), validBrewPath(p.managerExecutablePath) else { return nil }
            var arguments = ["upgrade", p.manager == .homebrewCask ? "--cask" : "--formula"]
            if p.manager == .homebrewCask { arguments += ["--no-quit", "--require-sha", "--greedy-auto-updates"] }
            arguments.append(p.identifier)
            // The app's explicit confirmation replaces brew's interactive stdin prompt.
            return Command(executable: p.managerExecutablePath, arguments: arguments,
                           environment: brewEnvironment.merging(["HOMEBREW_NO_ASK": "1"]) { _, new in new })
        case .microsoftAutoUpdateConfirmation:
            guard let app = microsoftApps[item.bundleIdentifier] else { return nil }
            // No --terminate: the manager must never force-close user work.
            return Command(executable: microsoftUpdaterPath,
                           arguments: ["--install", "--apps", app.id, "--wait", "600"], environment: [:])
        case .cliUpdateConfirmation:
            return PublisherCLIUpdatePolicy.kind(for: item)?.updateCommand(at: item.path)
        default: return nil
        }
    }
}

/// Fixed vendor commands for reviewed standalone installations. Never accept a catalog-supplied command.
enum PublisherCLIUpdatePolicy {
    enum Kind: String, Sendable {
        case antigravityCLI = "antigravity-cli"
        case claudeCode = "claude-code"
        case codexCLI = "codex-cli"
        case museCode = "muse-code"
        case openCode = "opencode"

        var executableName: String {
            switch self {
            case .antigravityCLI: "agy"
            case .claudeCode: "claude"
            case .codexCLI: "codex"
            case .museCode: "muse"
            case .openCode: "opencode"
            }
        }

        func versionCommand(at path: String) -> ManagerUpdatePolicy.Command {
            let environment: [String: String] = switch self {
            case .antigravityCLI: ["AGY_CLI_DISABLE_AUTO_UPDATE": "true"]
            case .claudeCode: ["DISABLE_AUTOUPDATER": "1"]
            case .codexCLI: [:]
            case .museCode: ["MUSE_NO_AUTO_UPDATE": "1"]
            case .openCode: ["OPENCODE_DISABLE_AUTOUPDATE": "1"]
            }
            return .init(executable: path, arguments: ["--version"], environment: environment)
        }

        func updateCommand(at path: String) -> ManagerUpdatePolicy.Command {
            let arguments: [String]
            let environment: [String: String]
            switch self {
            case .antigravityCLI:
                arguments = ["update"]
                environment = [:]
            case .claudeCode:
                arguments = ["update"]
                environment = ["DISABLE_AUTOUPDATER": "1"]
            case .codexCLI:
                arguments = ["update"]
                environment = [:]
            case .museCode:
                // This reviewed launcher checks its stable channel synchronously on startup.
                arguments = ["--version"]
                environment = ["MUSE_SYNC_UPDATE": "1", "MUSE_NO_AUTO_UPDATE": "0"]
            case .openCode:
                arguments = ["upgrade"]
                environment = ["OPENCODE_DISABLE_AUTOUPDATE": "1"]
            }
            return .init(executable: path, arguments: arguments, environment: environment)
        }

        func version(from output: Data) -> String? {
            guard let text = String(data: output, encoding: .utf8),
                  let line = text.split(whereSeparator: \.isNewline).first.map(String.init), line.count < 120 else { return nil }
            let pattern: String = switch self {
            case .antigravityCLI: #"^([0-9]+(?:\.[0-9]+){2,3})$"#
            case .claudeCode: #"^([0-9]+(?:\.[0-9]+){2,3}) \(Claude Code\)$"#
            case .codexCLI: #"^codex-cli ([0-9]+(?:\.[0-9]+){2,3})$"#
            case .museCode: #"^Muse Code [0-9]+(?:\.[0-9]+){2,3} \(([0-9]+(?:\.[0-9]+){2,3}-R[0-9]+(?:\.[0-9]+)?)\)$"#
            case .openCode: #"^opencode v([0-9]+(?:\.[0-9]+){2,3})$"#
            }
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(match.range(at: 1), in: line) else { return nil }
            return String(line[range])
        }
    }

    static func kind(for item: InstalledApplication) -> Kind? {
        guard item.kind == .commandLineTool, item.packageProvenance == nil,
              let kind = Kind(rawValue: String(item.bundleIdentifier.dropFirst("direct-cli:".count))),
              item.bundleIdentifier == "direct-cli:\(kind.rawValue)" else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let relative = kind == .openCode ? ".opencode/bin/opencode" : ".local/bin/\(kind.executableName)"
        let expected = home.appendingPathComponent(relative).path
        guard item.path == expected,
              item.id == "direct-cli:\(kind.rawValue):\(expected)",
              FileManager.default.isExecutableFile(atPath: expected) else { return nil }
        let resolved = URL(fileURLWithPath: expected).resolvingSymlinksInPath().standardizedFileURL.path
        switch kind {
        case .antigravityCLI:
            guard resolved == expected else { return nil }
        case .claudeCode:
            guard resolved.hasPrefix(home.appendingPathComponent(".local/share/claude/versions").path + "/") else { return nil }
        case .codexCLI:
            guard resolved.hasPrefix(home.appendingPathComponent(".codex/packages/standalone/releases").path + "/"),
                  resolved.hasSuffix("/bin/codex") else { return nil }
        case .museCode:
            guard (ProcessInfo.processInfo.environment["MUSE_CHANNEL"] ?? "muse-stable") == "muse-stable",
                  resolved == expected,
                  let attributes = try? FileManager.default.attributesOfItem(atPath: expected),
                  let size = attributes[.size] as? NSNumber, size.intValue < 128 * 1_024,
                  let launcher = try? String(contentsOfFile: expected, encoding: .utf8),
                  launcher.contains("MUSE_SYNC_UPDATE"), launcher.contains("MUSE_NO_AUTO_UPDATE"),
                  FileManager.default.fileExists(atPath: home.appendingPathComponent(".local/bin/.muse-version").path)
            else { return nil }
        case .openCode:
            guard resolved == expected else { return nil }
        }
        return kind
    }
}

/// An app is looked up in one country's App Store at a time, and not every app is sold in every country.
enum AppStoreCountry {
    /// The country that the purchase names, else this Mac's region. Mac apps do not name one.
    static func preferred(purchase: String?, region: String? = Locale.current.region?.identifier) -> String {
        [purchase, region].compactMap { $0?.lowercased() }
            .first { $0.range(of: "^[a-z]{2}$", options: .regularExpression) != nil } ?? "us"
    }

    /// Large stores that are asked only when the first one does not know the app.
    static let others = ["us", "de", "jp", "cn", "tr"]

    /// The same lookup, first as given and then for the other countries.
    static func lookups(from url: URL) -> [URL] {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let first = components.queryItems?.first(where: { $0.name == "country" })?.value else { return [url] }
        let query = components.queryItems?.filter { $0.name != "country" } ?? []
        return [url] + others.filter { $0 != first }.compactMap {
            components.queryItems = query + [URLQueryItem(name: "country", value: $0)]
            return components.url
        }
    }
}

enum AppStoreDestination {
    static func validatedPage(_ url: URL?) -> URL? {
        guard let url, let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "https", components.host == "apps.apple.com",
              components.user == nil, components.password == nil, components.port == nil,
              components.path.split(separator: "/").contains(where: {
                  $0.range(of: "^id[0-9]+$", options: .regularExpression) != nil
              }) else { return nil }
        return url
    }
}
