import Foundation

/// How an installed app can be removed. Only an app that nothing else keeps records of goes to the Trash here.
enum RemovalPolicy: Equatable {
    case moveToTrash
    /// Homebrew keeps records of what it installed; the user runs the command.
    case homebrew(command: String)
    case manager(name: String)

    init?(for application: InstalledApplication, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        guard application.path.hasSuffix(".app"), application.existsOnDisk,
              [.application, .gameClient, .game].contains(application.kind),
              // Update Atlas has its own uninstaller, which also covers its command line tool.
              !application.bundleIdentifier.lowercased().hasPrefix("com.alperenalan.updateatlas") else { return nil }
        let folder = URL(fileURLWithPath: application.path).standardizedFileURL.deletingLastPathComponent().path
        guard !folder.hasPrefix("/System/"), !(folder + "/").contains(".app/"),
              !application.isAppleSoftware || ManagerUpdatePolicy.hasStoreReceipt(at: application.path) else { return nil }

        if let package = application.packageProvenance {
            guard package.manager == .homebrewCask, ManagerUpdatePolicy.validToken(package.identifier),
                  ManagerUpdatePolicy.validBrewPath(package.managerExecutablePath) else { return nil }
            self = .homebrew(command: "\(package.managerExecutablePath) uninstall --cask \(package.identifier)")
            return
        }
        // An updater such as Microsoft AutoUpdate also counts as a manager, but it does not own the
        // installation of an app that lies directly in an Applications folder. A launcher owns its games.
        let isInApplications = ["/Applications", home.appendingPathComponent("Applications").path].contains(folder)
        let isLauncherItem = application.kind == .game || (application.kind == .application && application.gamePlatform != nil)
        if application.isManagedChild, isLauncherItem || !isInApplications {
            guard let name = application.parentManagerName else { return nil }
            self = .manager(name: name)
            return
        }
        self = .moveToTrash
    }
}
