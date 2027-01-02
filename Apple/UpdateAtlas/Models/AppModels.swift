import Foundation

enum GroupingMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case mechanismStatus = "status"
    case updateMechanism = "updateSource"

    static let defaultsKey = "inventory.grouping-mode"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mechanismStatus: String(localized: "Mechanism Status", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .updateMechanism: String(localized: "Update Mechanism", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var explanation: String {
        switch self {
        case .mechanismStatus:
            String(localized: "Mechanism Status groups apps by whether their update owner is supported, external, or unresolved.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .updateMechanism:
            String(localized: "Update Mechanism groups apps by who delivers their updates, such as App Store, Sparkle, or a manager.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }
}

enum DefaultInventoryView: String, CaseIterable, Identifiable, Sendable {
    case updateAvailable = "update.updateAvailable"
    case upToDate = "update.upToDate"
    case allInOne = "scope.allInOne"
    case applications = "scope.applications"
    case directUpdateCapable = "scope.directUpdateCapable"
    case commandLineTools = "scope.commandLineTools"
    case virtualMachinesAndBottles = "scope.virtualMachinesAndBottles"
    case games = "scope.games"
    case packageManagers = "scope.packageManagers"
    case containers = "scope.containers"

    var id: String { rawValue }
    var filterID: String { rawValue }

    var title: String {
        switch self {
        case .updateAvailable: String(localized: "Update Available", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .upToDate: String(localized: "Up to Date", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .allInOne: String(localized: "All Software", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .applications: String(localized: "Applications", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .directUpdateCapable: String(localized: "Auto-Update & Direct", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .commandLineTools: String(localized: "Command-line Tools", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .virtualMachinesAndBottles: String(localized: "VMs & Windows Bottles", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .games: String(localized: "Games & Game Clients", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .packageManagers: String(localized: "Package Managers", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .containers: String(localized: "Containers", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }
}

enum InventoryItemKind: String, Codable, Sendable {
    case application
    case gameClient
    case game
    case managedComponent
    case `extension`
    case module
    case runtime
    case modLoader
    case mod
    case shaderPack
    case resourcePack
    case helper
    case commandLineTool
    case package
    case containerContext, composeProject, container, containerImage, containerVolume, wineBottle, virtualMachine

    var title: String {
        switch self {
        case .application: String(localized: "Application", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .gameClient: String(localized: "Game Client", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .game: String(localized: "Game", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .managedComponent: String(localized: "Managed Component", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .extension: String(localized: "Extension", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .module: String(localized: "Extra Module", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .runtime: String(localized: "Runtime", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .modLoader: String(localized: "Mod Loader", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .mod: String(localized: "Mod", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .shaderPack: String(localized: "Shader Pack", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .resourcePack: String(localized: "Resource Pack", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .helper: String(localized: "Application Helper", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .commandLineTool: String(localized: "Command-line Tool", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .package: String(localized: "Package", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .containerContext: String(localized: "Container Connection", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .composeProject: String(localized: "Compose Project", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .container: String(localized: "Container", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .containerImage: String(localized: "Container Image", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .containerVolume: String(localized: "Container Volume", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .wineBottle: String(localized: "Wine Bottle", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .virtualMachine: String(localized: "Virtual Machine", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var symbolName: String {
        switch self {
        case .application: "app.fill"
        case .gameClient: "gamecontroller.fill"
        case .game: "gamecontroller.fill"
        case .managedComponent: "shippingbox.and.arrow.backward.fill"
        case .extension: "puzzlepiece.extension.fill"
        case .module: "square.stack.3d.up.fill"
        case .runtime: "memorychip.fill"
        case .modLoader: "gearshape.2.fill"
        case .mod: "puzzlepiece.fill"
        case .shaderPack: "sun.max.fill"
        case .resourcePack: "square.stack.3d.up.fill"
        case .helper: "link.badge.plus"
        case .commandLineTool: "terminal.fill"
        case .package: "shippingbox.fill"
        case .containerContext: "network"
        case .composeProject: "square.stack.3d.up.fill"
        case .container: "shippingbox.fill"
        case .containerImage: "cube.fill"
        case .containerVolume: "externaldrive.fill"
        case .wineBottle: "wineglass.fill"
        case .virtualMachine: "desktopcomputer"
        }
    }
}

enum InventoryColumn: String, CaseIterable, Identifiable, Sendable {
    case name
    case company
    case installedVersion
    case type
    case parent
    case updateMechanism
    case mechanismStatus
    case openSource
    case updateStatus
    case latestVersion
    case checkSource
    case lastOpened
    case category
    case size
    case added

    static let defaultsKey = "inventory.visible-columns"
    static let widthDefaultsKey = "inventory.column-widths"
    static let required: Set<InventoryColumn> = [.name, .updateStatus]
    static let defaults: Set<InventoryColumn> = [.name, .updateStatus, .lastOpened, .size]
    /// Order in the table; the case order is history.
    static let displayOrder: [InventoryColumn] = [
        .name, .updateStatus, .lastOpened, .size, .installedVersion, .latestVersion, .checkSource,
        .category, .added, .company, .type, .parent, .updateMechanism, .mechanismStatus, .openSource
    ]
    private static let formerDefaults: [Set<InventoryColumn>] = [
        // 0.1.0, the first public release.
        [.name, .installedVersion, .updateMechanism, .mechanismStatus, .updateStatus],
        [.name, .company, .installedVersion, .updateMechanism, .mechanismStatus, .updateStatus],
        [.name, .installedVersion, .latestVersion, .checkSource, .updateStatus],
        [.name, .installedVersion, .latestVersion, .updateStatus, .lastOpened]
    ]

    /// Saved columns, unless they are only the former defaults, which nobody chose.
    static func restored(from saved: [String]) -> Set<InventoryColumn> {
        let columns = Set(saved.compactMap(InventoryColumn.init(rawValue:)))
        return columns.isEmpty || formerDefaults.contains(columns) ? defaults : columns.union(required)
    }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .name: String(localized: "Name", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .company: String(localized: "Company", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .installedVersion: AppL10n.text("Installed")
        case .latestVersion: AppL10n.text("Latest version")
        case .checkSource: AppL10n.text("Checked source")
        case .type: String(localized: "Type", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .parent: String(localized: "Managed By", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .updateMechanism: String(localized: "Update Mechanism", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .mechanismStatus: String(localized: "Mechanism Status", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .openSource: String(localized: "Open Source", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .updateStatus: AppL10n.text("Status")
        case .lastOpened: AppL10n.text("Last opened")
        case .category: AppL10n.text("Category")
        case .size: AppL10n.text("Size")
        case .added: AppL10n.text("Added")
        }
    }
    /// The first click on the header shows the largest or newest item first.
    var startsDescending: Bool { self == .size || self == .added }
    var isRequired: Bool { Self.required.contains(self) }

    var defaultWidth: CGFloat {
        switch self {
        case .name: 280
        case .company: 155
        case .installedVersion, .latestVersion: 140
        case .checkSource: 180
        case .type: 120
        case .parent: 135
        case .updateMechanism: 145
        case .mechanismStatus: 140
        case .openSource: 105
        case .updateStatus: 155
        case .lastOpened, .added: 130
        case .category: 150
        case .size: 90
        }
    }

    var minimumWidth: CGFloat {
        switch self {
        case .name: 240
        case .company: 105
        case .installedVersion, .latestVersion, .type, .openSource, .lastOpened, .added, .category: 90
        case .size: 70
        case .parent, .checkSource, .updateMechanism, .mechanismStatus, .updateStatus: 110
        }
    }
}

/// The library's chips. Every item belongs to exactly one, so the counts add up to the total.
enum LibraryCategory: String, CaseIterable, Identifiable, Sendable {
    case applications, games, commandLine, packages, extensions, other

    var id: String { "library.\(rawValue)" }

    var title: String {
        switch self {
        case .applications: AppL10n.text("Applications")
        case .games: AppL10n.text("Games")
        case .commandLine: AppL10n.text("Command line")
        case .packages: AppL10n.text("Packages")
        case .extensions: AppL10n.text("Extensions and mods")
        case .other: AppL10n.text("Other")
        }
    }

    var symbolName: String {
        switch self {
        case .applications: "macwindow"
        case .games: "gamecontroller"
        case .commandLine: "terminal"
        case .packages: "shippingbox"
        case .extensions: "puzzlepiece.extension"
        case .other: "ellipsis.circle"
        }
    }

    init(_ application: InstalledApplication) {
        switch application.kind {
        case .extension, .module, .modLoader, .mod, .shaderPack, .resourcePack: self = .extensions
        case .package: self = .packages
        case .commandLineTool: self = .commandLine
        case .game, .gameClient: self = .games
        case .application:
            // The App Store says "games" for some games, and an emulator is known by its purpose.
            self = application.isGameRelated || application.localFacts.category == .games
                || SoftwarePurpose.isAboutGames(application.bundleIdentifier) ? .games : .applications
        case .managedComponent, .runtime, .helper, .containerContext, .composeProject, .container,
             .containerImage, .containerVolume, .wineBottle, .virtualMachine: self = .other
        }
    }
}

enum InventoryScope: String, CaseIterable, Identifiable, Sendable {
    case allInOne
    case applications
    case directUpdateCapable
    case commandLineTools
    case virtualMachinesAndBottles
    case games
    case packageManagers
    case homebrewInstallations
    case homebrewDependencies
    case containers

    var id: String { "scope.\(rawValue)" }

    var title: String {
        switch self {
        case .allInOne: String(localized: "All Software", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .applications: String(localized: "Applications", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .directUpdateCapable: String(localized: "Auto-Update & Direct", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .commandLineTools: String(localized: "Command-line Tools", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .virtualMachinesAndBottles: String(localized: "VMs & Windows Bottles", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .games: String(localized: "Games & Game Clients", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .packageManagers: String(localized: "Package Managers", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .homebrewInstallations: String(localized: "Homebrew Installations", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .homebrewDependencies: String(localized: "Homebrew Dependencies", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .containers: String(localized: "Containers", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var symbolName: String {
        switch self {
        case .allInOne: "square.grid.3x3.fill"
        case .applications: "macwindow"
        case .directUpdateCapable: "bolt.badge.checkmark.fill"
        case .commandLineTools: "terminal.fill"
        case .virtualMachinesAndBottles: "desktopcomputer.and.arrow.down"
        case .games: "gamecontroller.fill"
        case .packageManagers: "shippingbox.fill"
        case .homebrewInstallations, .homebrewDependencies: "mug.fill"
        case .containers: "cube.transparent.fill"
        }
    }

    func includes(_ application: InstalledApplication) -> Bool {
        switch self {
        case .allInOne:
            true
        case .applications:
            (application.kind == .application
                || application.kind == .managedComponent
                || application.kind == .extension
                || application.kind == .module
                || application.kind == .runtime
                || application.kind == .wineBottle
                || application.kind == .virtualMachine
                || application.kind == .modLoader
                || application.kind == .mod
                || application.kind == .shaderPack
                || application.kind == .resourcePack
                || application.kind == .helper)
                && application.packageProvenance == nil
                && !application.isGameRelated
        case .directUpdateCapable:
            application.supportsAutoOrDirectUpdate && !application.isSystemPythonPackage
        case .commandLineTools:
            application.kind == .commandLineTool && application.packageProvenance == nil
                && application.bundleIdentifier != HomebrewIdentity.bundleIdentifier
                && application.bundleIdentifier != NPMIdentity.bundleIdentifier
        case .virtualMachinesAndBottles:
            application.isVirtualMachineOrBottleRelated
        case .games:
            application.isGameRelated
                && (application.packageProvenance == nil || application.kind == .gameClient)
        case .packageManagers:
            application.isPackageManagerItem
        case .homebrewInstallations:
            application.packageProvenance.map {
                [.homebrewCask, .homebrewFormula].contains($0.manager) && $0.explicitlyInstalled
            } ?? false
        case .homebrewDependencies:
            application.packageProvenance.map {
                $0.manager == .homebrewFormula && !$0.explicitlyInstalled
            } ?? false
        case .containers:
            application.discovery?.source == "Docker"
        }
    }
}

enum HomebrewIdentity {
    static let bundleIdentifier = "org.homebrew.brew"
}

enum NPMIdentity {
    static let bundleIdentifier = "org.npmjs.npm"
}

enum GamePlatformKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case steam
    case gog
    case epic
    case heroic
    case battleNet
    case eaApp
    case riot
    case itch
    case modrinth
    case curseForge
    case retroArch
    case standalone

    var id: String { rawValue }

    var title: String {
        switch self {
        case .steam: "Steam"
        case .gog: "GOG"
        case .epic: "Epic Games"
        case .heroic: "Heroic"
        case .battleNet: "Battle.net"
        case .eaApp: "EA App"
        case .riot: "Riot Client"
        case .itch: "itch.io"
        case .modrinth: "Modrinth"
        case .curseForge: "CurseForge"
        case .retroArch: String(localized: "Emulators & RetroArch", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .standalone: String(localized: "Standalone / App Store", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var symbolName: String {
        switch self {
        case .steam: "gamecontroller.fill"
        case .gog: "sparkles"
        case .epic: "bolt.fill"
        case .heroic: "gamecontroller.fill"
        case .battleNet: "shield.Lefthalf.filled"
        case .eaApp: "sportscourt.fill"
        case .riot: "flame.fill"
        case .itch: "bag.fill"
        case .modrinth: "cube.box.fill"
        case .curseForge: "hammer.fill"
        case .retroArch: "arcade.stick.console.fill"
        case .standalone: "macwindow"
        }
    }

    var managerBundleIdentifier: String? {
        switch self {
        case .steam: "com.valvesoftware.steam"
        case .gog: "com.gog.galaxy"
        case .epic: "com.epicgames.EpicGamesLauncher"
        case .heroic: "com.heroicgameslauncher.hgl"
        case .battleNet: "net.battle.app"
        case .eaApp: "com.ea.mac.eaapp"
        case .riot: "com.riotgames.RiotGames.RiotClient"
        case .itch: "io.itch.mac"
        case .modrinth: "com.modrinth.theseus"
        case .curseForge: "com.overwolf.curseforge"
        case .retroArch: "com.libretro.RetroArch"
        case .standalone: nil
        }
    }

    func includes(_ application: InstalledApplication) -> Bool {
        if application.gamePlatform == self { return true }
        if let managerBundleIdentifier, application.parentManagerBundleIdentifier == managerBundleIdentifier {
            return true
        }
        return false
    }
}

enum PackageManagerKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case homebrewCask
    case homebrewFormula
    case npm
    case pythonPip
    case pipx
    case uvTool
    case cargo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .homebrewCask: String(localized: "Homebrew Cask", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .homebrewFormula: String(localized: "Homebrew Formula", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .npm: String(localized: "npm (global)", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .pythonPip: String(localized: "Python / pip", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .pipx: "pipx"
        case .uvTool: String(localized: "uv tool", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .cargo: "Cargo"
        }
    }

    var mechanism: UpdateMechanismKind {
        switch self {
        case .homebrewCask, .homebrewFormula: .homebrew
        case .npm: .npm
        case .pythonPip: .python
        case .pipx: .pipx
        case .uvTool: .uvTool
        case .cargo: .cargo
        }
    }

    var symbolName: String {
        switch self {
        case .homebrewCask: "mug.fill"
        case .homebrewFormula: "mug.fill"
        case .npm: "shippingbox.fill"
        case .pythonPip: "curlybraces.square.fill"
        case .pipx, .uvTool: "curlybraces.square.fill"
        case .cargo: "shippingbox.fill"
        }
    }

    func includes(_ application: InstalledApplication) -> Bool {
        application.packageProvenance?.manager == self
    }
}

struct PackageProvenance: Hashable, Codable, Sendable {
    let identifier: String
    let manager: PackageManagerKind
    let managerExecutablePath: String
    let installLocation: String?
    let explicitlyInstalled: Bool
    let homepage: URL?
    let summary: String?
    let isOutdated: Bool?
    let latestVersion: String?
    let installedVersion: String?
    let sourceTap: String?
    let isPinned: Bool
    /// Where this one package lives, when that differs from its environment. Not part of its identity.
    var packageLocation: String?

    init(
        identifier: String,
        manager: PackageManagerKind,
        managerExecutablePath: String,
        installLocation: String?,
        explicitlyInstalled: Bool,
        homepage: URL?,
        summary: String?,
        isOutdated: Bool?,
        latestVersion: String? = nil,
        installedVersion: String? = nil,
        sourceTap: String? = nil,
        isPinned: Bool = false
    ) {
        self.identifier = identifier
        self.manager = manager
        self.managerExecutablePath = managerExecutablePath
        self.installLocation = installLocation
        self.explicitlyInstalled = explicitlyInstalled
        self.homepage = homepage
        self.summary = summary
        self.isOutdated = isOutdated
        self.latestVersion = latestVersion
        self.installedVersion = installedVersion
        self.sourceTap = sourceTap
        self.isPinned = isPinned
    }

    private enum CodingKeys: String, CodingKey {
        case identifier, manager, managerExecutablePath, installLocation, explicitlyInstalled
        case homepage, summary, isOutdated, latestVersion, installedVersion, sourceTap, isPinned, packageLocation
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            identifier: values.decode(String.self, forKey: .identifier),
            manager: values.decode(PackageManagerKind.self, forKey: .manager),
            managerExecutablePath: values.decode(String.self, forKey: .managerExecutablePath),
            installLocation: values.decodeIfPresent(String.self, forKey: .installLocation),
            explicitlyInstalled: values.decode(Bool.self, forKey: .explicitlyInstalled),
            homepage: values.decodeIfPresent(URL.self, forKey: .homepage),
            summary: values.decodeIfPresent(String.self, forKey: .summary),
            isOutdated: values.decodeIfPresent(Bool.self, forKey: .isOutdated),
            latestVersion: values.decodeIfPresent(String.self, forKey: .latestVersion),
            installedVersion: values.decodeIfPresent(String.self, forKey: .installedVersion),
            sourceTap: values.decodeIfPresent(String.self, forKey: .sourceTap),
            isPinned: values.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        )
        packageLocation = try values.decodeIfPresent(String.self, forKey: .packageLocation)
    }

    static func isAppleToolchainPath(_ path: String) -> Bool {
        path.hasPrefix("/usr/bin/") || path.hasPrefix("/Library/Developer/") || path.hasPrefix("/System/")
            || path.contains("Xcode.app") || path.contains("Xcode-beta.app")
    }

    /// The product that replaces Apple's own Python, by the folder it lies in.
    static func appleToolchainName(for path: String) -> String? {
        if path.contains("/Xcode.app/") || path.contains("/Xcode-beta.app/") { return "Xcode" }
        return path.hasPrefix("/Library/Developer/CommandLineTools/") ? "Command Line Tools" : nil
    }

    /// Xcode and the Command Line Tools ship these packages and replace them as a whole. Packages the
    /// user installed with the same Python live in the home folder and are not included.
    var isPartOfAppleToolchain: Bool {
        manager == .pythonPip && packageLocation.map(Self.isAppleToolchainPath) == true
    }

    var environmentLabel: String? {
        let path = managerExecutablePath
        switch manager {
        case .pythonPip, .pipx, .uvTool:
            if path.contains("/.pyenv/") { return "pyenv" }
            if path.contains("miniconda") || path.contains("anaconda") || path.contains("miniforge") { return String(localized: "Conda Python", bundle: AppL10n.bundle, locale: AppL10n.locale) }
            if path.hasPrefix("/opt/homebrew/") { return String(localized: "Homebrew Python", bundle: AppL10n.bundle, locale: AppL10n.locale) }
            if path.hasPrefix("/usr/local/") { return String(localized: "Local Python", bundle: AppL10n.bundle, locale: AppL10n.locale) }
            if Self.isAppleToolchainPath(path) {
                return String(localized: "System Python", bundle: AppL10n.bundle, locale: AppL10n.locale)
            }
            return URL(fileURLWithPath: path).deletingLastPathComponent().lastPathComponent
        case .npm:
            if path.contains("/.nvm/") { return "nvm" }
            if path.contains("/.local/") { return String(localized: "User npm", bundle: AppL10n.bundle, locale: AppL10n.locale) }
            return nil
        case .cargo, .homebrewCask, .homebrewFormula:
            return nil
        }
    }
}

enum UpdateSupportStatus: String, CaseIterable, Codable, Sendable {
    case supported
    case managedExternally
    case needsCatalog
    case unsupported
    case checkFailed

    var title: String {
        switch self {
        case .supported: String(localized: "Supported", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .managedExternally: String(localized: "Managed Externally", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .needsCatalog: String(localized: "Needs Catalog", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .unsupported: String(localized: "Unsupported", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .checkFailed: String(localized: "Check Failed", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var symbolName: String {
        switch self {
        case .supported: "checkmark.circle.fill"
        case .managedExternally: "briefcase.fill"
        case .needsCatalog: "exclamationmark.circle.fill"
        case .unsupported: "questionmark.circle.fill"
        case .checkFailed: "exclamationmark.triangle.fill"
        }
    }
}

enum UpdateAvailability: String, CaseIterable, Codable, Sendable {
    case notChecked
    case checking
    case upToDate
    case updateAvailable
    case checkFailed
    case sourcePending
    case managedExternally
    case managedBySystem

    var title: String {
        switch self {
        case .notChecked: String(localized: "Not Checked", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .checking: String(localized: "Checking…", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .upToDate: String(localized: "Up to Date", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .updateAvailable: String(localized: "Update Available", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .checkFailed: String(localized: "Check Failed", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .sourcePending: String(localized: "Source Resolution Pending", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .managedExternally: String(localized: "Managed Externally", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .managedBySystem: String(localized: "Managed by macOS", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var symbolName: String {
        switch self {
        case .notChecked: "minus.circle"
        case .checking: "arrow.triangle.2.circlepath"
        case .upToDate: "checkmark.circle.fill"
        case .updateAvailable: "arrow.down.circle.fill"
        case .checkFailed: "exclamationmark.triangle.fill"
        case .sourcePending: "books.vertical.fill"
        case .managedExternally: "briefcase.fill"
        case .managedBySystem: "apple.logo"
        }
    }
}

/// The raw values are part of the CLI contract.
enum UpdateDecision: String, Sendable {
    case confirmed, awaitingDecision, skipped, excluded
}

enum UpdateCheckSource: String, Codable, Sendable {
    case packageManager
    case sparkleAppcast
    case chromeVersionHistory
    case githubReleases
    case platformDownloads
    case steamManifest
    case githubCompare
    case electronManifest
    case visualStudioCode
    case blenderDownloads
    case homebrewFormulaCatalog
    case homebrewCaskCatalog
    case androidStudioOfficial
    case canonSupport
    case appStore
    case jsonDocument
    case ideMarketplace
    case minecraftVersionManifest
    case vendorUpdater

    var title: String {
        switch self {
        case .packageManager: String(localized: "Package Manager", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .sparkleAppcast: String(localized: "Sparkle Appcast", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .chromeVersionHistory: String(localized: "Chrome Version History", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .githubReleases: String(localized: "GitHub Releases", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .platformDownloads: String(localized: "Official Platform Downloads", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .steamManifest: String(localized: "Steam Local Manifest", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .githubCompare: String(localized: "GitHub Commit Compare", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .electronManifest: String(localized: "Electron Release Manifest", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .visualStudioCode: String(localized: "Visual Studio Code Update Service", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .blenderDownloads: String(localized: "Blender Downloads", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .homebrewFormulaCatalog: String(localized: "Homebrew Formula Catalog", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .homebrewCaskCatalog: String(localized: "Homebrew Cask Catalog", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .androidStudioOfficial: String(localized: "Android Studio Official Releases", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .canonSupport: String(localized: "Canon Support", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .appStore: String(localized: "Mac App Store", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .jsonDocument: String(localized: "Vendor Release Document", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .ideMarketplace: String(localized: "IDE Extension Marketplace", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .minecraftVersionManifest: String(localized: "Minecraft Version Manifest", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .vendorUpdater: String(localized: "The app’s own updater", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    /// Who says so, without the name of the file format. The details keep the exact title.
    var plainTitle: String {
        switch self {
        case .sparkleAppcast, .electronManifest, .jsonDocument, .platformDownloads, .vendorUpdater, .chromeVersionHistory,
             .visualStudioCode, .blenderDownloads, .androidStudioOfficial, .canonSupport, .minecraftVersionManifest:
            AppL10n.text("Publisher")
        case .githubReleases, .githubCompare: "GitHub"
        case .homebrewFormulaCatalog, .homebrewCaskCatalog: "Homebrew"
        case .steamManifest: "Steam"
        case .appStore: "App Store"
        case .packageManager, .ideMarketplace: title
        }
    }
}

struct UpdateCheckResult: Hashable, Codable, Sendable {
    private(set) var availability: UpdateAvailability
    let installedVersion: String
    private(set) var latestVersion: String?
    let checkedAt: Date?
    let source: UpdateCheckSource?
    private(set) var detail: String
    let releaseNotesURL: URL?
    let releaseNotesSummary: String?
    let releaseChannel: ReleaseChannel?
    /// A higher number that was found and deliberately not reported, with the reason.
    private(set) var candidateVersion: String?
    private(set) var holdReason: UpdateHoldReason?
    var isMajorUpgrade: Bool?
    var facts: ReleaseFacts?
    /// Present only when the source named the publisher's file and its checksum.
    var package: UpdatePackage?

    init(
        availability: UpdateAvailability,
        installedVersion: String,
        latestVersion: String?,
        checkedAt: Date?,
        source: UpdateCheckSource?,
        detail: String,
        releaseNotesURL: URL? = nil,
        releaseNotesSummary: String? = nil,
        releaseChannel: ReleaseChannel? = nil
    ) {
        self.availability = availability
        self.installedVersion = installedVersion
        self.latestVersion = latestVersion
        self.checkedAt = checkedAt
        self.source = source
        self.detail = detail
        self.releaseNotesURL = releaseNotesURL
        self.releaseNotesSummary = releaseNotesSummary
        self.releaseChannel = releaseChannel
    }

    static func pending(installedVersion: String) -> UpdateCheckResult {
        UpdateCheckResult(
            availability: .notChecked,
            installedVersion: installedVersion,
            latestVersion: nil,
            checkedAt: nil,
            source: nil,
            detail: String(localized: "Waiting for an update provider check.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        )
    }

    static func sourcePending(installedVersion: String, detail: String) -> UpdateCheckResult {
        UpdateCheckResult(
            availability: .sourcePending,
            installedVersion: installedVersion,
            latestVersion: nil,
            checkedAt: nil,
            source: nil,
            detail: detail
        )
    }

    static func managedExternally(installedVersion: String, detail: String) -> UpdateCheckResult {
        UpdateCheckResult(
            availability: .managedExternally,
            installedVersion: installedVersion,
            latestVersion: nil,
            checkedAt: Date(),
            source: nil,
            detail: detail
        )
    }

    func withDetail(_ detail: String) -> UpdateCheckResult {
        var copy = self
        copy.detail = detail
        return copy
    }

    func held(candidate: String, reason: UpdateHoldReason, availability: UpdateAvailability? = nil,
              latestVersion: String? = nil) -> UpdateCheckResult {
        var copy = self
        copy.candidateVersion = candidate
        copy.holdReason = reason
        copy.isMajorUpgrade = nil
        copy.package = nil
        if let availability { copy.availability = availability }
        if let latestVersion { copy.latestVersion = latestVersion }
        copy.detail = copy.holdExplanation ?? copy.detail
        return copy
    }

    /// Plain words for the list of rejected candidates.
    var holdExplanation: String? {
        switch holdReason {
        case nil: nil
        case .alreadyRunning:
            String(localized: "Already running. The app updated itself from within, so its package still shows the old number.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .repackaged:
            String(localized: "Only the packaging number changed. The app itself is the version you have.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .otherPlatform:
            if let latestVersion {
                String(format: String(localized: "This is the iPhone and iPad version. The latest Mac version is %@.", bundle: AppL10n.bundle, locale: AppL10n.locale), latestVersion)
            } else {
                String(localized: "This may be the iPhone and iPad version. The App Store did not confirm a Mac version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            }
        case .homebrewOnly:
            String(localized: "Listed by Homebrew, but the app’s own updater has not confirmed it.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .vendorNotOffering:
            String(localized: "Listed by Homebrew, but the app’s own updater does not offer it yet.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .incompatibleSystem:
            String(localized: "The publisher does not offer this release for this Mac or this macOS version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }
}

enum UpdateMechanismKind: String, CaseIterable, Codable, Sendable {
    case sparkle
    case appStore
    case homebrew
    case npm
    case python
    case pipx
    case uvTool
    case cargo
    case googleUpdater
    case squirrel
    case githubReleases
    case ideExtension
    case externalManager
    case system
    case website
    case publisherCLIInstaller
    case unknown

    var title: String {
        switch self {
        case .sparkle: "Sparkle"
        case .appStore: "App Store"
        case .homebrew: "Homebrew"
        case .npm: "npm"
        case .python: String(localized: "Python / pip", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .pipx: "pipx"
        case .uvTool: String(localized: "uv tool", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .cargo: "Cargo"
        case .googleUpdater: String(localized: "Google Updater", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .squirrel: String(localized: "Squirrel / Electron", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .githubReleases: String(localized: "GitHub Releases", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .ideExtension: String(localized: "IDE Extensions", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .externalManager: String(localized: "External Managers", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .system: "macOS"
        case .website: String(localized: "Vendor Website", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .publisherCLIInstaller: String(localized: "Publisher CLI Installer", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .unknown: String(localized: "Unknown", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var explanation: String {
        switch self {
        case .sparkle: String(localized: "Sparkle checks a publisher’s appcast feed.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .appStore: String(localized: "The Mac App Store owns this app’s updates.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .homebrew: String(localized: "Homebrew tracks the installed formula or cask.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .npm: String(localized: "npm tracks this globally installed package.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .python: String(localized: "pip tracks this Python package.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .pipx: String(localized: "pipx owns this isolated Python tool.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .uvTool: String(localized: "uv owns this persistent Python tool.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .cargo: String(localized: "Cargo owns this installed Rust binary crate.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .googleUpdater: String(localized: "Google Updater delivers this app’s updates.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .squirrel: String(localized: "The app uses its built-in Electron updater.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .githubReleases: String(localized: "Published GitHub releases provide version information.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .ideExtension: String(localized: "The IDE manages this extension through its marketplace.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .externalManager: String(localized: "Another app or launcher owns this software’s updates.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .system: String(localized: "macOS Software Update manages this app.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .website: String(localized: "The publisher’s website provides the latest version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .publisherCLIInstaller: String(localized: "The publisher documents this standalone CLI path. Its update method may vary.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .unknown: String(localized: "No reliable update owner has been identified yet.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var symbolName: String {
        switch self {
        case .sparkle: "sparkles"
        case .appStore: "storefront.fill"
        case .homebrew: "mug.fill"
        case .npm: "shippingbox.fill"
        case .python: "chevron.left.forwardslash.chevron.right"
        case .pipx, .uvTool: "chevron.left.forwardslash.chevron.right"
        case .cargo: "shippingbox.fill"
        case .googleUpdater: "arrow.triangle.2.circlepath.circle.fill"
        case .squirrel: "bolt.horizontal.circle.fill"
        case .githubReleases: "arrow.triangle.branch"
        case .ideExtension: "puzzlepiece.extension.fill"
        case .externalManager: "briefcase.fill"
        case .system: "apple.logo"
        case .website: "globe"
        case .publisherCLIInstaller: "terminal.fill"
        case .unknown: "questionmark.circle.fill"
        }
    }
}

enum EvidenceLevel: String, Codable, Sendable {
    case confirmed
    case informational
    case warning
}

struct DetectionEvidence: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let title: String
    let detail: String
    let level: EvidenceLevel

    init(id: String = UUID().uuidString, title: String, detail: String, level: EvidenceLevel) {
        self.id = id
        self.title = title
        self.detail = detail
        self.level = level
    }
}

enum DetectionConfidence: Int, Codable, Comparable, Sendable {
    case low = 1
    case medium = 3
    case high = 4
    case verified = 5

    static func < (lhs: DetectionConfidence, rhs: DetectionConfidence) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var title: String {
        switch self {
        case .low: String(localized: "Low", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .medium: String(localized: "Medium", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .high: String(localized: "High", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .verified: String(localized: "Verified", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }
}

struct ApplicationCandidate: Hashable, Sendable {
    let inventoryID: String
    let path: String
    let name: String
    let bundleIdentifier: String
    let displayVersion: String
    let buildVersion: String
    let teamIdentifier: String?
    let parentInventoryID: String?
    let parentManagerBundleIdentifier: String?
    let isSystemApplication: Bool
    let info: [String: String]
    let kind: InventoryItemKind
    let gamePlatform: GamePlatformKind?
    let packageProvenance: PackageProvenance?

    init(
        inventoryID: String? = nil,
        path: String,
        name: String,
        bundleIdentifier: String,
        displayVersion: String,
        buildVersion: String,
        teamIdentifier: String?,
        parentInventoryID: String? = nil,
        parentManagerBundleIdentifier: String?,
        isSystemApplication: Bool,
        info: [String: String],
        kind: InventoryItemKind = .application,
        gamePlatform: GamePlatformKind? = nil,
        packageProvenance: PackageProvenance? = nil
    ) {
        self.inventoryID = inventoryID ?? "application:\(path)"
        self.path = path
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.displayVersion = displayVersion
        self.buildVersion = buildVersion
        self.teamIdentifier = teamIdentifier
        self.parentInventoryID = parentInventoryID
        self.parentManagerBundleIdentifier = parentManagerBundleIdentifier
        self.isSystemApplication = isSystemApplication
        self.info = info
        self.kind = kind
        self.gamePlatform = gamePlatform
        self.packageProvenance = packageProvenance
    }
}

struct InstalledApplication: Identifiable, Hashable, Sendable {
    var id: String { inventoryID }

    let inventoryID: String
    let path: String
    let name: String
    let bundleIdentifier: String
    let displayVersion: String
    let buildVersion: String
    let teamIdentifier: String?
    let status: UpdateSupportStatus
    let mechanism: UpdateMechanismKind
    let mechanismName: String
    let confidence: DetectionConfidence
    let evidence: [DetectionEvidence]
    let parentInventoryID: String?
    let parentManagerBundleIdentifier: String?
    let parentManagerName: String?
    let vendorURL: URL?
    let updateFeedURL: URL?
    let versionProviders: [CatalogVersionProvider]
    var versionProvider: CatalogVersionProvider? { versionProviders.first }
    let catalogEntryID: String?
    let isOpenSource: Bool?
    let sourceCodeURL: URL?
    let releaseNotesURL: URL?
    let iconPath: String?
    let discovery: DiscoveryFacts?
    let componentInfo: [String: String]
    let notes: String
    let kind: InventoryItemKind
    let gamePlatform: GamePlatformKind?
    let packageProvenance: PackageProvenance?
    let releaseChannel: ReleaseChannel
    var updateCheck: UpdateCheckResult
    var localFacts = LocalFacts()

    init(
        inventoryID: String,
        path: String,
        name: String,
        bundleIdentifier: String,
        displayVersion: String,
        buildVersion: String,
        teamIdentifier: String?,
        status: UpdateSupportStatus,
        mechanism: UpdateMechanismKind,
        mechanismName: String,
        confidence: DetectionConfidence,
        evidence: [DetectionEvidence],
        parentInventoryID: String? = nil,
        parentManagerBundleIdentifier: String?,
        parentManagerName: String?,
        vendorURL: URL?,
        updateFeedURL: URL? = nil,
        versionProvider: CatalogVersionProvider? = nil,
        versionProviders: [CatalogVersionProvider] = [],
        catalogEntryID: String?,
        isOpenSource: Bool? = nil,
        sourceCodeURL: URL? = nil,
        releaseNotesURL: URL? = nil,
        iconPath: String? = nil,
        notes: String,
        kind: InventoryItemKind,
        gamePlatform: GamePlatformKind? = nil,
        packageProvenance: PackageProvenance?,
        releaseChannel: ReleaseChannel? = nil,
        updateCheck: UpdateCheckResult? = nil,
        discovery: DiscoveryFacts? = nil,
        componentInfo: [String: String] = [:]
    ) {
        self.inventoryID = inventoryID
        self.path = path
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.displayVersion = displayVersion
        self.buildVersion = buildVersion
        self.teamIdentifier = teamIdentifier
        self.status = status
        self.mechanism = mechanism
        self.mechanismName = mechanismName
        self.confidence = confidence
        self.evidence = evidence
        self.parentInventoryID = parentInventoryID
        self.parentManagerBundleIdentifier = parentManagerBundleIdentifier
        self.parentManagerName = parentManagerName
        self.vendorURL = vendorURL
        self.updateFeedURL = updateFeedURL
        self.versionProviders = versionProviders.isEmpty
            ? versionProvider.map { [$0] } ?? []
            : versionProviders
        self.catalogEntryID = catalogEntryID
        self.isOpenSource = isOpenSource
        self.sourceCodeURL = sourceCodeURL
        self.releaseNotesURL = releaseNotesURL
        self.iconPath = iconPath
        self.notes = notes
        self.discovery = discovery
        self.componentInfo = componentInfo
        self.kind = kind
        self.gamePlatform = gamePlatform
        self.packageProvenance = packageProvenance
        self.releaseChannel = releaseChannel ?? ReleaseChannel.detect(
            version: displayVersion,
            explicitName: self.versionProviders.first?.releaseChannel?.rawValue,
            bundleIdentifier: bundleIdentifier
        )
        self.updateCheck = updateCheck ?? Self.initialUpdateCheck(
            status: status,
            installedVersion: displayVersion,
            mechanismName: mechanismName
        )
    }

    private static func initialUpdateCheck(
        status: UpdateSupportStatus,
        installedVersion: String,
        mechanismName: String
    ) -> UpdateCheckResult {
        switch status {
        case .supported:
            return .pending(installedVersion: installedVersion)
        case .managedExternally:
            return .managedExternally(
                installedVersion: installedVersion,
                detail: String(localized: "Update ownership belongs to", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(mechanismName)."
            )
        case .needsCatalog, .unsupported:
            return .sourcePending(
                installedVersion: installedVersion,
                detail: String(localized: "Update Atlas has queued this identity for catalog source resolution.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        case .checkFailed:
            return UpdateCheckResult(
                availability: .checkFailed,
                installedVersion: installedVersion,
                latestVersion: nil,
                checkedAt: Date(),
                source: nil,
                detail: String(localized: "The update-source check failed and should be retried.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
    }

    var inventoryReleaseChannel: String {
        discovery?.source == "Docker" || discovery?.role == "bottle" || discovery?.role == "vm" ? "notApplicable" : releaseChannel.rawValue
    }

    var isManagedChild: Bool { parentInventoryID != nil || parentManagerBundleIdentifier != nil }
    var isPackageManagerItem: Bool {
        packageProvenance != nil || bundleIdentifier == HomebrewIdentity.bundleIdentifier
            || bundleIdentifier == NPMIdentity.bundleIdentifier
    }
    var isSystemPythonPackage: Bool { packageProvenance?.manager == .pythonPip }
    var isExcludedFromMainUpdateList: Bool {
        isSystemPythonPackage && InventorySettings.hideSystemPythonUpdates()
    }
    /// Where an available update is listed, by the saved settings. The app and the CLI both ask here.
    func updateDecision(in defaults: UserDefaults = .standard) -> UpdateDecision? {
        guard updateCheck.availability == .updateAvailable else { return nil }
        if isSystemPythonPackage, InventorySettings.hideSystemPythonUpdates(in: defaults) { return .excluded }
        if SkippedVersions.contains(self, in: defaults) { return .skipped }
        if updateCheck.isMajorUpgrade == true,
           UpdateEvidenceSettings.current(from: defaults).separateMajorUpgrades { return .awaitingDecision }
        return .confirmed
    }
    /// The one definition of "you have an update", shared by the list, counts, menu bar and notifications.
    var isConfirmedUpdate: Bool { updateDecision() == .confirmed }
    /// A new major version that may cost money; shown apart and never counted.
    var isAwaitingDecision: Bool { updateDecision() == .awaitingDecision }
    var supportsAutoOrDirectUpdate: Bool {
        if bundleIdentifier == HomebrewIdentity.bundleIdentifier
            || bundleIdentifier == NPMIdentity.bundleIdentifier { return false }
        if let provenance = packageProvenance,
           provenance.manager == .homebrewFormula, !provenance.explicitlyInstalled { return false }
        if ManagerUpdatePolicy.action(for: self) != nil { return true }
        return [.sparkle, .googleUpdater, .squirrel, .appStore, .homebrew].contains(mechanism)
    }
    var isVirtualMachineOrBottleRelated: Bool {
        if kind == .virtualMachine || kind == .wineBottle { return true }
        if ["bottle", "vm", "bottle-app"].contains(discovery?.role ?? "") { return true }
        let managers: Set<String> = [
            "com.utmapp.UTM", "com.vmware.fusion", "com.parallels.desktop.console",
            "org.virtualbox.app.VirtualBox", "com.codeweavers.CrossOver",
            "com.isaacmarovitz.Whisky", "com.paulthetall.portingkit",
            "io.github.kegworks-app.kegworks", "app.getmythic.Mythic",
            "dev.kdrag0n.OrbStack"
        ]
        return managers.contains(bundleIdentifier)
            || (parentManagerBundleIdentifier.map { managers.contains($0) } ?? false)
    }
    var isGame: Bool { kind == .game }
    /// A game stays a game in words too when only its store category or purpose says so.
    var typeTitle: String {
        (kind == .application && LibraryCategory(self) == .games ? InventoryItemKind.game : kind).title
    }

    var isGameRelated: Bool { kind == .game || kind == .gameClient || gamePlatform != nil }
    var contributesToGameCount: Bool {
        kind == .game || kind == .gameClient || (kind == .application && gamePlatform != nil)
    }
    var isAppleSoftware: Bool {
        mechanism == .system || bundleIdentifier.hasPrefix("com.apple.")
    }
    var participatesInPrimaryApplicationViews: Bool { !isPackageManagerItem && !isGameRelated && discovery?.source != "Docker" }

    var versionLabel: String {
        guard !buildVersion.isEmpty, buildVersion != displayVersion else { return displayVersion }
        return "\(displayVersion) (\(buildVersion))"
    }

    /// Apps that come with macOS say nothing about what the user forgot; an Apple app that was added later does.
    var canBeForgotten: Bool { [.application, .gameClient, .game].contains(kind) && mechanism != .system }

    var isUnopened: Bool { canBeForgotten && localFacts.isUnopened() }

    var existsOnDisk: Bool {
        FileManager.default.fileExists(atPath: path)
    }
}

struct InventoryFilter: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case scope(InventoryScope)
        case status(UpdateSupportStatus)
        case updateAvailability(UpdateAvailability)
        case gamePlatform(GamePlatformKind)
        case packageManager(PackageManagerKind)
        case mechanism(UpdateMechanismKind)
        case updateStat(UpdateStatKind)
        case brand(String)
        case category(LibraryCategory)
        case personal(PersonalList)
    }

    let id: String
    let title: String
    let symbolName: String
    let count: Int
    let kind: Kind
}

/// Two short lists beside the categories, for software that is easy to lose sight of.
enum PersonalList: String, CaseIterable, Identifiable, Sendable {
    case favorites, unopened

    var id: String { "personal.\(rawValue)" }

    var title: String {
        switch self {
        case .favorites: AppL10n.text("Favorites")
        case .unopened: AppL10n.text("Not opened lately")
        }
    }

    var symbolName: String {
        switch self {
        case .favorites: "star"
        case .unopened: "moon.zzz"
        }
    }

    var explanation: String {
        switch self {
        case .favorites: AppL10n.text("Software you marked with a star.")
        case .unopened: AppL10n.text("Apps that macOS has not seen opened for 30 days.")
        }
    }
}

/// Brand is presentation metadata. It never changes catalog matching or update ownership.
enum InventoryBrand {
    static func id(for name: String) -> String { "brand." + name.lowercased() }

    static func name(for application: InstalledApplication, catalog: RemoteCatalog?) -> String? {
        let bundle = application.bundleIdentifier.lowercased()
        if bundle.hasPrefix("com.apple.") { return "Apple" }
        if bundle.hasPrefix("com.google.") || bundle == "direct-cli:antigravity-cli" { return "Google" }
        if bundle.hasPrefix("com.microsoft.") || bundle.hasPrefix("com.mojang.")
            || bundle.hasPrefix("prism-instance:")
            || bundle == "com.skype.skype" { return "Microsoft" }
        if bundle.hasPrefix("com.canva.") || bundle.hasPrefix("com.seriflabs.affinity") { return "Canva" }
        if bundle == "direct-cli:claude-code" || bundle.hasPrefix("com.anthropic.") { return "Anthropic" }
        if bundle == "direct-cli:codex-cli" || bundle.hasPrefix("com.openai.") { return "OpenAI" }
        if bundle == "direct-cli:muse-code" || bundle.hasPrefix("com.meta.") { return "Meta" }
        if bundle.hasPrefix("com.nvidia.") { return "NVIDIA" }
        if bundle == "org.blenderfoundation.blender" { return "Blender Foundation" }
        if ["managed-component:hermes-agent", "managed-component:hermes-cli"].contains(bundle) {
            return "Nous Research"
        }

        if let identifier = application.packageProvenance?.identifier.lowercased() {
            if identifier.hasPrefix("@google/") || identifier == "gemini-cli" { return "Google" }
            if identifier.hasPrefix("@microsoft/") { return "Microsoft" }
            if identifier.hasPrefix("@canva/") { return "Canva" }
            if identifier == "@anthropic-ai/claude-code" { return "Anthropic" }
            if identifier == "@openai/codex" { return "OpenAI" }
            if identifier.hasPrefix("@meta/") { return "Meta" }
            if identifier == "wrangler" || identifier == "cloudflared"
                || (identifier == "cf" && application.name == "Cloudflare CLI (cf)") { return "Cloudflare" }
            if application.packageProvenance?.manager == .homebrewCask {
                if identifier == "nvidia-geforce-now" { return "NVIDIA" }
                if identifier == "blender" { return "Blender Foundation" }
            }
        }

        if let catalog, let entryID = application.catalogEntryID,
           let publisher = catalog.entries.first(where: { $0.id == entryID })?.publisher {
            return publisher
        }
        if let catalog, let publisher = catalog.entries.first(where: { entry in
            entry.match.bundleIdentifiers?.contains(where: { $0.caseInsensitiveCompare(application.bundleIdentifier) == .orderedSame }) == true
                && (entry.match.teamIdentifiers?.isEmpty != false
                    || entry.match.teamIdentifiers?.contains(application.teamIdentifier ?? "") == true)
        })?.publisher { return publisher }

        switch application.teamIdentifier {
        case "EQHXZ8M8AV": return "Google"
        case "UBF8T346G9": return "Microsoft"
        case "5HD2ARTBFS": return "Canva"
        default: return nil
        }
    }

    static func symbolName(for name: String) -> String? {
        name == "Apple" ? "apple.logo" : nil
    }
}

enum UpdateStatKind: String, CaseIterable, Hashable, Sendable {
    case applications
    case autoUpdateReady
    case packageManagers

    var title: String {
        switch self {
        case .applications: String(localized: "Apps — Updates", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .autoUpdateReady: String(localized: "Direct / Auto-Update — Updates", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .packageManagers: String(localized: "Package Managers — Updates", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }

    var symbolName: String {
        switch self {
        case .applications: "app.badge"
        case .autoUpdateReady: "bolt.badge.checkmark.fill"
        case .packageManagers: "shippingbox.fill"
        }
    }

    func includes(_ application: InstalledApplication) -> Bool {
        guard application.isConfirmedUpdate else { return false }
        return switch self {
        case .applications: application.participatesInPrimaryApplicationViews
        case .autoUpdateReady: application.supportsAutoOrDirectUpdate
        case .packageManagers: application.isPackageManagerItem
        }
    }
}
