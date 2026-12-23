import Foundation

/// Why a higher version number was found but is not an update for this installation.
enum UpdateHoldReason: String, Codable, Sendable {
    /// The app replaced its own payload; the bundle's Info.plist still shows the old number.
    case alreadyRunning
    /// Only a packaging suffix differs ("5.0.9" and "5.0.9-2").
    case repackaged
    /// The storefront answered with the iPhone and iPad version.
    case otherPlatform
    /// Homebrew lists the release and nothing from the vendor confirms it for a self-updating app.
    case homebrewOnly
    /// The vendor's own updater was asked and does not offer the release.
    case vendorNotOffering
    /// The vendor's feed marks the release as unsuitable for this Mac.
    case incompatibleSystem
}

/// Facts the update source stated about the release. Shown to the user, never used to compare.
struct ReleaseFacts: Hashable, Codable, Sendable {
    var build: String?
    var minimumSystem: String?
    var downloadBytes: Int64?
    var publishedAt: Date?

    var isEmpty: Bool { build == nil && minimumSystem == nil && downloadBytes == nil && publishedAt == nil }
}

struct UpdateEvidenceSettings: Equatable, Sendable {
    static let separateMajorUpgradesKey = "evidence.separate-major-upgrades-v1"
    static let showHomebrewOnlyKey = "evidence.show-homebrew-only-v1"

    var separateMajorUpgrades = true
    var showHomebrewOnlyReleases = false

    static func current(from defaults: UserDefaults = .standard) -> UpdateEvidenceSettings {
        UpdateEvidenceSettings(
            separateMajorUpgrades: defaults.object(forKey: separateMajorUpgradesKey) as? Bool ?? true,
            showHomebrewOnlyReleases: defaults.object(forKey: showHomebrewOnlyKey) as? Bool ?? false
        )
    }
}

enum UpdateEvidencePolicy {
    /// Applied to every finished check, so a new source cannot bypass these rules.
    static func review(_ result: UpdateCheckResult, for application: InstalledApplication) -> UpdateCheckResult {
        guard let latest = result.latestVersion else { return result }
        if result.availability == .upToDate, result.holdReason == nil,
           application.componentInfo[RunningVersionMetadata.evidenceKey] != nil,
           let bundled = application.componentInfo[RunningVersionMetadata.bundleVersionKey],
           VersionComparator.isNewer(latest, than: bundled) {
            return result.held(candidate: latest, reason: .alreadyRunning)
        }
        guard result.availability == .updateAvailable else { return result }
        // A package manager's own revision is a real reinstall that it will perform.
        if application.packageProvenance == nil, isRepackaging(latest, of: application.displayVersion) {
            return result.held(candidate: latest, reason: .repackaged, availability: .upToDate,
                               latestVersion: application.displayVersion)
        }
        guard isMajorUpgrade(from: application.displayVersion, to: latest, application: application,
                             source: result.source) else { return result }
        var flagged = result
        flagged.isMajorUpgrade = true
        return flagged
    }

    /// "5.0.9-2" repackages "5.0.9". "7.1.1-47" against "7.1.1-46" stays a normal comparison,
    /// because there the installed app itself reports the suffix.
    static func isRepackaging(_ candidate: String, of installed: String) -> Bool {
        guard let suffix = candidate.range(of: #"[-+][0-9]{1,3}$"#, options: .regularExpression) else { return false }
        let base = String(candidate[..<suffix.lowerBound])
        return installed.range(of: #"[-+]"#, options: .regularExpression) == nil
            && VersionComparator.isSame(base, installed)
    }

    /// Paid upgrades hide behind a new major number, so the user decides about those. Sources that
    /// never charge for a version, and products that number releases by date, are left alone.
    static func isMajorUpgrade(from installed: String, to latest: String,
                               application: InstalledApplication, source: UpdateCheckSource?) -> Bool {
        guard application.kind == .application, application.packageProvenance == nil,
              application.isOpenSource != true, application.mechanism != .appStore,
              ![.appStore, .packageManager, .chromeVersionHistory, .githubReleases, .githubCompare]
                .contains(source) else { return false }
        let old = leadingNumbers(installed), new = leadingNumbers(latest)
        guard let from = old.first, let to = new.first, to > from, from > 0, from < 50 else { return false }
        // 26.1218.51550 is a date, and so is 2026.3.
        return !(old.dropFirst().first ?? 0 >= 100 || new.dropFirst().first ?? 0 >= 100)
    }

    static func leadingNumbers(_ version: String) -> [Int] {
        let text = version.first.map { "vV".contains($0) } == true ? String(version.dropFirst()) : version
        return text.split(separator: ".", omittingEmptySubsequences: false)
            .prefix { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
            .compactMap { Int($0) }
    }
}

/// Versions the user chose not to be offered. Stored per installation; a newer release appears again.
enum SkippedVersions {
    static let defaultsKey = "updates.skipped-versions-v1"

    static func rule(for application: InstalledApplication) -> String? {
        guard let latest = application.updateCheck.latestVersion else { return nil }
        if application.updateCheck.isMajorUpgrade == true,
           let major = UpdateEvidencePolicy.leadingNumbers(latest).first { return "\(major).*" }
        return latest
    }

    static func all(in defaults: UserDefaults = .standard) -> [String: String] {
        defaults.dictionary(forKey: defaultsKey) as? [String: String] ?? [:]
    }

    static func skip(_ application: InstalledApplication, in defaults: UserDefaults = .standard) {
        guard let rule = rule(for: application) else { return }
        var stored = all(in: defaults)
        stored[application.id] = rule
        defaults.set(stored, forKey: defaultsKey)
    }

    static func restore(_ applicationID: String, in defaults: UserDefaults = .standard) {
        var stored = all(in: defaults)
        stored[applicationID] = nil
        defaults.set(stored, forKey: defaultsKey)
    }

    static func contains(_ application: InstalledApplication, in defaults: UserDefaults = .standard) -> Bool {
        guard let rule = all(in: defaults)[application.id],
              let latest = application.updateCheck.latestVersion else { return false }
        if rule.hasSuffix(".*") {
            return UpdateEvidencePolicy.leadingNumbers(latest).first.map { "\($0).*" } == rule
        }
        return VersionComparator.isSame(rule, latest)
    }
}

/// Apps that download a new payload next to their bundle and run that instead.
enum RunningVersionMetadata {
    static let bundleVersionKey = "BundlePackageVersion"
    static let evidenceKey = "RunningVersionEvidence"

    static func payload(bundleIdentifier: String, bundleVersion: String,
                        applicationSupport: URL = FileManager.default.homeDirectoryForCurrentUser
                            .appendingPathComponent("Library/Application Support")) -> (version: String, file: String)? {
        guard bundleIdentifier == "md.obsidian" else { return nil }
        let folder = applicationSupport.appendingPathComponent("obsidian")
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return files.compactMap { file -> (version: String, file: String)? in
            guard file.range(of: #"^obsidian-[0-9]+(\.[0-9]+){1,3}\.asar$"#, options: .regularExpression) != nil else { return nil }
            return (String(file.dropFirst("obsidian-".count).dropLast(".asar".count)), file)
        }
        .filter { VersionComparator.isNewer($0.version, than: bundleVersion) }
        .max { VersionComparator.compare($0.version, $1.version) == .orderedAscending }
    }
}

/// What a vendor's installed updater last recorded on this Mac.
enum VendorUpdaterStatus {
    static func offeredVersion(bundleIdentifier: String,
                               applicationSupport: URL = FileManager.default.homeDirectoryForCurrentUser
                                   .appendingPathComponent("Library/Application Support")) -> String? {
        guard bundleIdentifier == "com.nvidia.gfnpc.mall" else { return nil }
        let file = applicationSupport.appendingPathComponent("NVIDIA/GeForceNOW/updatestatus.json")
        guard let data = try? Data(contentsOf: file), data.count < 65_536,
              let document = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let status = document["updateCheckStatus"] as? [String: Any],
              let version = status["availableVersion"] as? String,
              UpdateCheckService.hasComparableVersion(version) else { return nil }
        return version
    }
}

/// The Mac tab of an App Store product page. Apple's lookup service has no Mac version for
/// universal purchases; it answers with the iPhone and iPad one.
enum AppStoreMacPage {
    static func url(for productPage: URL?) -> URL? {
        guard let productPage, var parts = URLComponents(url: productPage, resolvingAgainstBaseURL: false) else { return nil }
        parts.queryItems = [URLQueryItem(name: "platform", value: "mac")]
        parts.fragment = nil
        return parts.url
    }

    static func release(in data: Data) -> (version: String, notes: String?)? {
        guard let html = String(data: data, encoding: .utf8),
              let tag = html.range(of: #"<script[^>]*id="serialized-server-data"[^>]*>"#, options: .regularExpression),
              let end = html.range(of: "</script>", range: tag.upperBound..<html.endIndex),
              let root = try? JSONSerialization.jsonObject(with: Data(html[tag.upperBound..<end.lowerBound].utf8)) as? [String: Any],
              let page = (root["data"] as? [[String: Any]])?.first,
              (page["intent"] as? [String: Any])?["platform"] as? String == "mac",
              let shelves = (page["data"] as? [String: Any])?["shelfMapping"] as? [String: Any],
              let recent = ((shelves["mostRecentVersion"] as? [String: Any])?["items"] as? [[String: Any]])?.first,
              let label = recent["primarySubtitle"] as? String,
              let version = label.range(of: #"[0-9][0-9A-Za-z.\-+]*$"#, options: .regularExpression) else { return nil }
        return (String(label[version]), recent["text"] as? String)
    }
}
