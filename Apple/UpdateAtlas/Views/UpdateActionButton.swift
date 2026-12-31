import AppKit
import SwiftUI

/// The one recommended step for an available update, shared by the list and the inspector.
enum UpdateStep: Equatable {
    case install
    case appStore
    case openApplication
    case openManager
    case releasePage(URL)
    case website(URL)
    case copyCommand(String)

    @MainActor
    init?(for application: InstalledApplication, in viewModel: AppInventoryViewModel) {
        guard application.updateCheck.availability == .updateAvailable else { return nil }
        if ManagerUpdatePolicy.offersInlineUpdate(for: application) { self = .install; return }
        if ManagerUpdatePolicy.offersInlineAppStore(for: application) { self = .appStore; return }
        if let command = ManagerUpdatePolicy.copyableCommand(for: application) { self = .copyCommand(command); return }
        switch viewModel.inlineOpenAction(for: application) {
        case .openManager: self = .openManager
        case .openApplication: self = .openApplication
        case .openReleasePage:
            guard let url = MenuBarUpdateAction.releasePageURL(for: application) else { return nil }
            self = .releasePage(url)
        case .openWebsite:
            guard let url = MenuBarUpdateAction.safeWebURL(application.vendorURL) else { return nil }
            self = .website(url)
        default: return nil
        }
    }

    func title(for application: InstalledApplication) -> String {
        switch self {
        case .install: AppL10n.text("Update…")
        case .appStore: AppL10n.text("Open App Store")
        case .openApplication: String(format: AppL10n.text("Open %@"), application.name)
        case .openManager: String(format: AppL10n.text("Open %@"), application.parentManagerName ?? application.name)
        case .releasePage: AppL10n.text("Release notes")
        case .website: AppL10n.text("Open Website")
        case .copyCommand: AppL10n.text("Copy command")
        }
    }

    /// The step in a few words, for the row of an update that Update Atlas cannot install itself.
    func shortExplanation(for application: InstalledApplication) -> String {
        switch self {
        case .install: explanation(for: application)
        case .appStore: AppL10n.text("Updated from the App Store")
        case .openApplication: AppL10n.text("The app updates itself when you open it")
        case .openManager:
            String(format: AppL10n.text("Updated in %@"), application.parentManagerName ?? application.name)
        case .releasePage, .website: AppL10n.text("Offered on the publisher’s website")
        case .copyCommand(let command):
            String(format: AppL10n.text("You run the %@ command in Terminal"), Self.toolName(in: command))
        }
    }

    /// "brew" from "/opt/homebrew/bin/brew upgrade …", because the full command is on the button already.
    static func toolName(in command: String) -> String {
        let tool = command.split(separator: " ").first.map(String.init) ?? command
        return URL(fileURLWithPath: tool.trimmingCharacters(in: CharacterSet(charactersIn: "'\""))).lastPathComponent
    }

    /// What happens after the click, in the order it happens.
    func consequences(for application: InstalledApplication) -> [String] {
        guard self == .install else { return [explanation(for: application)] }
        let quit = application.path.hasSuffix(".app") ? [AppL10n.text("Quit the app first. An open app is left as it is.")] : []
        let check = AppL10n.text("The installed version is read again afterwards.")
        switch ManagerUpdatePolicy.action(for: application) {
        case .publisherPackageConfirmation:
            return quit + [AppL10n.text("It is downloaded from the publisher’s address."),
                           AppL10n.text("Its checksum and signature are checked."),
                           AppL10n.text("The old version moves to the Trash.")]
        case .sparkleConfirmation:
            return quit + [AppL10n.text("The app’s own updater opens."),
                           AppL10n.text("It checks the signature and asks before it installs.")]
        case .homebrewConfirmation:
            return quit + [AppL10n.text("Homebrew updates this item and what it depends on."),
                           AppL10n.text("It may run installer scripts or ask for your macOS password."), check]
        case .microsoftAutoUpdateConfirmation:
            return quit + [AppL10n.text("Microsoft AutoUpdate installs the update."),
                           AppL10n.text("It may ask for your macOS password."), check]
        default:
            return quit + [AppL10n.text("The tool’s own update command runs."), check]
        }
    }

    /// Who installs the update, in one sentence.
    func explanation(for application: InstalledApplication) -> String {
        switch self {
        case .install:
            switch ManagerUpdatePolicy.action(for: application) {
            case .sparkleConfirmation:
                AppL10n.text("The app’s signed Sparkle updater will ask before downloading and installing. Quit the app first.")
            case .publisherPackageConfirmation:
                AppL10n.text("After you confirm, Update Atlas downloads the publisher’s package, checks its signature and replaces the app. Quit the app first.")
            case .microsoftAutoUpdateConfirmation:
                AppL10n.text("Microsoft AutoUpdate checks availability itself. You will confirm before an update is requested.")
            default:
                AppL10n.text("Update Atlas shows the command and runs it only after you confirm.")
            }
        case .appStore: AppL10n.text("The App Store installs this update.")
        case .openApplication:
            String(format: AppL10n.text("%@ updates itself. Update Atlas opens the app and the app installs the update."), application.name)
        case .openManager:
            String(format: AppL10n.text("%@ installs this update."), application.parentManagerName ?? application.name)
        case .releasePage, .website: AppL10n.text("The publisher offers this update on its website.")
        case .copyCommand: AppL10n.text("Run the command in Terminal. Update Atlas does not run it for you.")
        }
    }
}

struct UpdateActionButton: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel
    var fillsWidth = false
    @ObservedObject private var directUpdater = DirectUpdateService.shared
    @State private var didCopy = false

    var body: some View {
        if let step = UpdateStep(for: application, in: viewModel) {
            let button = Button { perform(step) } label: {
                Group {
                    if directUpdater.activeApplicationID == application.id {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(didCopy ? AppL10n.text("Copied") : step.title(for: application))
                    }
                }
                .frame(maxWidth: fillsWidth ? .infinity : nil)
            }
            // A list of updates has no single recommended row; the inspector shows one item and its one step.
            Group {
                if fillsWidth, isPrimary(step) { button.buttonStyle(.borderedProminent) } else { button.buttonStyle(.bordered) }
            }
            .disabled(needsIdleModel(step) && (viewModel.isScanning || directUpdater.activeApplicationID != nil))
            .help(helpText(step))
            .accessibilityLabel(step.title(for: application) + ", " + application.name)
        }
    }

    private func isPrimary(_ step: UpdateStep) -> Bool {
        switch step {
        case .install, .appStore, .openApplication, .openManager: true
        case .releasePage, .website, .copyCommand: false
        }
    }

    private func needsIdleModel(_ step: UpdateStep) -> Bool { step == .install }

    private func helpText(_ step: UpdateStep) -> String {
        if case .copyCommand(let command) = step { return command }
        return step.explanation(for: application)
    }

    private func perform(_ step: UpdateStep) {
        switch step {
        case .install: viewModel.requestUpdate(application)
        case .appStore: viewModel.openAppStore(for: application)
        case .openApplication: viewModel.openApplication(application)
        case .openManager: viewModel.openManager(for: application)
        case .releasePage(let url), .website(let url): viewModel.openURL(url)
        case .copyCommand(let command):
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(command, forType: .string)
            didCopy = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                didCopy = false
            }
        }
    }
}

/// Opens the public issue form with one item's facts filled in; the user reads and posts it.
enum FalseUpdateReport {
    static func url(for application: InstalledApplication) -> URL? {
        let check = application.updateCheck
        let info = Bundle.main.infoDictionary
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let evidence = [
            "Bundle identifier: \(application.bundleIdentifier)",
            "Installed: \(application.versionLabel)",
            "Reported: \(check.latestVersion ?? "—")",
            "Source: \(check.source?.rawValue ?? "—")",
            "Mechanism: \(application.mechanism.rawValue)"
        ].joined(separator: "\n")
        var parts = URLComponents(string: AboutLinks.repositoryURL.absoluteString + "/issues/new")
        parts?.queryItems = [
            URLQueryItem(name: "template", value: "bug_report.yml"),
            URLQueryItem(name: "title", value: "[False update]: \(application.name) \(check.latestVersion ?? "")"),
            URLQueryItem(name: "macos", value: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"),
            URLQueryItem(name: "app-version", value: info?["CFBundleShortVersionString"] as? String ?? "—"),
            URLQueryItem(name: "evidence", value: evidence)
        ]
        return parts?.url
    }
}
