import Foundation

/// The publisher's own download for a release, with the checksum the publisher stated for it.
struct UpdatePackage: Hashable, Codable, Sendable {
    enum Checksum: Hashable, Codable, Sendable {
        case sha256(String) // lowercase hex
        case sha512(String) // base64, as Electron feeds write it
    }

    let version: String
    let url: URL
    let checksum: Checksum
    let byteCount: Int64?

    var isDiskImage: Bool { url.pathExtension.lowercased() == "dmg" }

    init?(version: String, url: URL, checksum: Checksum, byteCount: Int64?) {
        guard url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              url.user == nil, url.password == nil,
              ["zip", "dmg"].contains(url.pathExtension.lowercased()) else { return nil }
        switch checksum {
        case .sha256(let hex):
            guard hex.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil else { return nil }
        case .sha512(let base64):
            guard Data(base64Encoded: base64)?.count == 64 else { return nil }
        }
        self.version = version
        self.url = url
        self.checksum = checksum
        self.byteCount = byteCount
    }
}

/// `latest-mac.yml`, the file electron-updater reads. Only its fixed, flat shape is understood.
struct ElectronFeed: Equatable {
    struct File: Equatable {
        var url = ""
        var sha512: String?
        var size: Int64?
    }

    let version: String
    let files: [File]
    let publishedAt: Date?
    /// Below 100 the publisher offers the release to a growing share of installations.
    let stagingPercentage: Double?

    init?(_ text: String) {
        var fields: [String: String] = [:]
        var files: [File] = []
        var insideFiles = false
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            var body = line.trimmingCharacters(in: .whitespaces)
            guard !body.isEmpty, !body.hasPrefix("#") else { continue }
            let startsItem = body.hasPrefix("- ")
            if line.first?.isWhitespace != true, !startsItem { insideFiles = body == "files:" }
            if insideFiles, startsItem { files.append(File()); body = String(body.dropFirst(2)) }
            guard let colon = body.firstIndex(of: ":") else { continue }
            let key = body[..<colon].trimmingCharacters(in: .whitespaces)
            let value = body[body.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
            guard insideFiles else { fields[key] = value; continue }
            guard let index = files.indices.last else { continue }
            switch key {
            case "url": files[index].url = value
            case "sha512": files[index].sha512 = value
            case "size": files[index].size = Int64(value)
            default: break
            }
        }
        guard let version = fields["version"], UpdateCheckService.hasComparableVersion(version),
              !version.contains(where: \.isWhitespace) else { return nil }
        if files.isEmpty, let path = fields["path"] { files = [File(url: path, sha512: fields["sha512"])] }
        self.version = version
        self.files = files.filter { !$0.url.isEmpty }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        publishedAt = fields["releaseDate"].flatMap(formatter.date(from:))
        stagingPercentage = fields["stagingPercentage"].flatMap(Double.init)
    }

    /// Same choice as electron-updater: the Apple silicon build when there is one, ZIP before DMG.
    func package(relativeTo feedURL: URL) -> UpdatePackage? {
        let arm = files.filter { $0.url.lowercased().contains("arm64") }
        let usable = arm.isEmpty ? files : arm
        for type in ["zip", "dmg"] {
            for file in usable {
                let encoded = file.url.replacingOccurrences(of: " ", with: "%20")
                guard let url = URL(string: encoded, relativeTo: feedURL)?.absoluteURL,
                      url.pathExtension.lowercased() == type, let sha512 = file.sha512 else { continue }
                return UpdatePackage(version: version, url: url, checksum: .sha512(sha512), byteCount: file.size)
            }
        }
        return nil
    }
}

/// The update source an Electron app carries inside its own signed bundle.
enum ElectronUpdateConfiguration {
    static func provider(forApplicationAt path: String) -> CatalogVersionProvider? {
        let resources = URL(fileURLWithPath: path).appendingPathComponent("Contents/Resources")
        for name in ["app-update.yml", "app-update.yaml"] {
            let file = resources.appendingPathComponent(name)
            guard let data = try? Data(contentsOf: file), data.count < 16_384,
                  let text = String(data: data, encoding: .utf8) else { continue }
            return feedURL(in: text).map {
                CatalogVersionProvider(type: .electronYAML, url: $0, channel: "stable", releaseChannel: .stable)
            }
        }
        return nil
    }

    static func feedURL(in text: String) -> URL? {
        var fields: [String: String] = [:]
        for line in text.split(whereSeparator: \.isNewline) where line.first?.isWhitespace != true {
            guard let colon = line.firstIndex(of: ":") else { continue }
            fields[String(line[..<colon])] = line[line.index(after: colon)...]
                .trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
        }
        let channel = fields["channel"].flatMap { $0.isEmpty ? nil : $0 } ?? "latest"
        guard ["latest", "stable"].contains(channel) else { return nil }
        switch fields["provider"] {
        case "github":
            let name = #"^[A-Za-z0-9][A-Za-z0-9._-]*$"#
            guard let owner = fields["owner"], let repository = fields["repo"], fields["private"] != "true",
                  [nil, "", "github.com"].contains(fields["host"]),
                  owner.range(of: name, options: .regularExpression) != nil,
                  repository.range(of: name, options: .regularExpression) != nil else { return nil }
            return URL(string: "https://github.com/\(owner)/\(repository)/releases/latest/download/\(channel)-mac.yml")
        case "generic":
            guard let base = fields["url"].flatMap(CatalogSettings.validatedRemoteURL) else { return nil }
            return base.appendingPathComponent("\(channel)-mac.yml")
        default:
            return nil
        }
    }
}

/// Google's update service, asked the way Google's updater asks it.
enum GoogleUpdateService {
    static let endpoint = URL(string: "https://update.googleapis.com/service/update2/json")!
    static let teamIdentifier = "EQHXZ8M8AV"

    /// The installed version is not sent. "No update" is also Google's answer for an unknown channel,
    /// so only a release it names counts as an answer.
    static func requestBody(productID: String, channel: String?) -> Data? {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        return try? JSONSerialization.data(withJSONObject: ["request": [
            "protocol": "3.1", "arch": "arm64",
            "os": ["platform": "mac", "version": "\(system.majorVersion).\(system.minorVersion)", "arch": "arm64"],
            "app": [["appid": productID, "version": "0.0.0.0", "ap": channel ?? "", "updatecheck": [String: String]()]]
        ] as [String: Any]])
    }

    static func release(in data: Data, productID: String) -> (version: String, package: UpdatePackage?)? {
        guard let text = String(data: data, encoding: .utf8), let start = text.firstIndex(of: "{"),
              let root = try? JSONSerialization.jsonObject(with: Data(text[start...].utf8)) as? [String: Any],
              let apps = (root["response"] as? [String: Any])?["app"] as? [[String: Any]],
              let check = apps.first(where: { $0["appid"] as? String == productID })?["updatecheck"] as? [String: Any],
              check["status"] as? String == "ok", let manifest = check["manifest"] as? [String: Any],
              let version = manifest["version"] as? String, UpdateCheckService.hasComparableVersion(version)
        else { return nil }
        let bases = ((check["urls"] as? [String: Any])?["url"] as? [[String: Any]] ?? [])
            .compactMap { $0["codebase"] as? String }
        let files = (manifest["packages"] as? [String: Any])?["package"] as? [[String: Any]] ?? []
        guard files.count == 1, let name = files[0]["name"] as? String, let hash = files[0]["hash_sha256"] as? String,
              let base = bases.first(where: { $0.hasPrefix("https://dl.google.com/") }),
              let url = URL(string: base + name) else { return (version, nil) }
        return (version, UpdatePackage(version: version, url: url, checksum: .sha256(hash),
                                       byteCount: (files[0]["size"] as? NSNumber)?.int64Value))
    }
}

/// Picks a GitHub release file only when there is exactly one that can be meant.
enum GitHubPackageSelection {
    struct Asset: Equatable {
        let name: String
        let url: URL
        let digest: String?
        let size: Int64?
    }

    static func package(version: String, assets: [Asset]) -> UpdatePackage? {
        let foreign = #"android|[-_.]web[-_.]|windows|win32|win64|[-_.]win[-_.]|linux|x64|x86|intel|amd64|[-_.]ios[-_.]|dsym|symbols|debug"#
        let usable = assets.filter {
            ["zip", "dmg"].contains($0.url.pathExtension.lowercased())
                && $0.name.lowercased().range(of: foreign, options: .regularExpression) == nil
        }
        func named(_ pattern: String) -> [Asset] {
            usable.filter { $0.name.lowercased().range(of: pattern, options: .regularExpression) != nil }
        }
        let groups = [named("arm64|aarch64|silicon"), named("universal"), named("mac|darwin|osx"),
                      usable.filter { $0.url.pathExtension.lowercased() == "dmg" }]
        guard let group = groups.first(where: { !$0.isEmpty }) else { return nil }
        for type in ["dmg", "zip"] {
            let matches = group.filter { $0.url.pathExtension.lowercased() == type }
            guard !matches.isEmpty else { continue }
            guard matches.count == 1, let digest = matches[0].digest, digest.hasPrefix("sha256:") else { return nil }
            return UpdatePackage(version: version, url: matches[0].url,
                                 checksum: .sha256(String(digest.dropFirst("sha256:".count))), byteCount: matches[0].size)
        }
        return nil
    }
}

/// Which apps may be replaced with the publisher's own package.
enum PackageUpdatePolicy {
    static func package(for item: InstalledApplication) -> UpdatePackage? {
        guard item.updateCheck.availability == .updateAvailable, let package = item.updateCheck.package,
              item.updateCheck.latestVersion == package.version,
              // A beta installation may take the next beta, never a stable one a beta.
              item.releaseChannel.kind == .stable || item.releaseChannel == item.updateCheck.releaseChannel,
              item.updateCheck.releaseChannel?.isPrerelease != true || item.releaseChannel.isPrerelease,
              // A new major version may need a new license; that stays with the publisher's own updater.
              item.updateCheck.isMajorUpgrade != true,
              [.application, .gameClient].contains(item.kind), item.packageProvenance == nil, !item.isManagedChild,
              item.bundleIdentifier != AppIdentity.bundleIdentifier, item.mechanism != .appStore,
              // Microsoft's own updater keeps its apps.
              item.parentManagerBundleIdentifier == nil,
              item.teamIdentifier?.isEmpty == false,
              item.path.hasSuffix(".app"), !item.path.hasPrefix("/System/"),
              !ManagerUpdatePolicy.hasStoreReceipt(at: item.path),
              FileManager.default.isWritableFile(atPath: (item.path as NSString).deletingLastPathComponent) else { return nil }
        return package
    }
}
