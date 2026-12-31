import AppKit
import CoreServices
import Foundation

/// What macOS itself knows about an installed app. Everything here is read on this Mac and stays on it.
struct LocalFacts: Hashable, Sendable {
    /// How long an app has to stay closed before it is listed under "Not opened lately".
    static let unopenedDays = 30

    var category: SoftwareCategory?
    /// The last time macOS saw the app opened, or the scan itself when the app was running then.
    var lastOpenedAt: Date?
    /// When this copy was put in its folder. An update that replaces the app can reset it.
    var addedAt: Date?
    /// Space on disk, which can be less than the sum of the file sizes.
    var sizeBytes: Int64?

    /// No recorded opening is a fact only when macOS keeps records for this app at all.
    var hasNoRecordedOpening: Bool { lastOpenedAt == nil && addedAt != nil }

    /// Only a recorded opening counts. An app without one is named apart, because nobody knows when it was used.
    func isUnopened(at now: Date = Date()) -> Bool {
        guard let last = lastOpenedAt else { return false }
        return now.timeIntervalSince(last) >= Double(Self.unopenedDays) * 86_400
    }
}

/// The category a publisher declares in its own app. Unknown values stay unknown.
enum SoftwareCategory: String, CaseIterable, Sendable {
    case business, developerTools = "developer-tools", education, entertainment, finance, games
    case graphicsDesign = "graphics-design", healthcareFitness = "healthcare-fitness", lifestyle, medical, music
    case news, photography, productivity, reference, socialNetworking = "social-networking", sports, travel
    case utilities, video, weather

    init?(declared value: String?) {
        let prefix = "public.app-category."
        guard let value = value?.lowercased(), value.hasPrefix(prefix) else { return nil }
        let name = String(value.dropFirst(prefix.count))
        // Games declare a genre, such as "board-games".
        if name.hasSuffix("-games") { self = .games } else { self.init(rawValue: name) }
    }

    var title: String {
        switch self {
        case .business: AppL10n.text("Business")
        case .developerTools: AppL10n.text("Developer Tools")
        case .education: AppL10n.text("Education")
        case .entertainment: AppL10n.text("Entertainment")
        case .finance: AppL10n.text("Finance")
        case .games: AppL10n.text("Games")
        case .graphicsDesign: AppL10n.text("Graphics & Design")
        case .healthcareFitness: AppL10n.text("Health & Fitness")
        case .lifestyle: AppL10n.text("Lifestyle")
        case .medical: AppL10n.text("Medical")
        case .music: AppL10n.text("Music")
        case .news: AppL10n.text("News")
        case .photography: AppL10n.text("Photography")
        case .productivity: AppL10n.text("Productivity")
        case .reference: AppL10n.text("Reference")
        case .socialNetworking: AppL10n.text("Social Networking")
        case .sports: AppL10n.text("Sports")
        case .travel: AppL10n.text("Travel")
        case .utilities: AppL10n.text("Utilities")
        case .video: AppL10n.text("Video")
        case .weather: AppL10n.text("Weather")
        }
    }
}

/// Reads the facts from Spotlight and the app's own Info.plist. It opens nothing and changes nothing.
enum LocalFactsReader {
    static func read(appAt path: String, runningPaths: Set<String>, now: Date = Date()) -> LocalFacts {
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let info = ApplicationBundleMetadataReader.infoDictionary(at: url)
        var facts = LocalFacts(category: SoftwareCategory(declared: info?["LSApplicationCategoryType"] as? String))
        if let item = MDItemCreate(kCFAllocatorDefault, url.path as CFString) {
            facts.lastOpenedAt = MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
            facts.addedAt = MDItemCopyAttribute(item, kMDItemDateAdded) as? Date
            let size = MDItemCopyAttribute(item, "kMDItemPhysicalSize" as CFString) ?? MDItemCopyAttribute(item, kMDItemFSSize)
            facts.sizeBytes = (size as? NSNumber)?.int64Value
        }
        // A menu bar app can run for weeks after its last opening; it is in use, not forgotten.
        if runningPaths.contains(url.path) { facts.lastOpenedAt = now }
        return facts
    }

    /// Only app bundles have these records; other items keep empty facts.
    static func adding(to applications: [InstalledApplication]) async -> [InstalledApplication] {
        let running = runningApplicationPaths()
        return await Task.detached(priority: .userInitiated) {
            applications.map { application in
                guard application.path.hasSuffix(".app") else { return application }
                var application = application
                application.localFacts = read(appAt: application.path, runningPaths: running)
                return application
            }
        }.value
    }

    static func runningApplicationPaths() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.resolvingSymlinksInPath().path })
    }
}
