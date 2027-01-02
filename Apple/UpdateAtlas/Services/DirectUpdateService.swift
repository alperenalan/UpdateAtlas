import AppKit
import Security
import Sparkle

/// Explicit GUI actions use the verified installation owner. Scans never install updates.
@MainActor
final class DirectUpdateService: ObservableObject {
    static let shared = DirectUpdateService()
    @Published private(set) var activeApplicationID: String?
    @Published private(set) var managerStatus: String?
    @Published private(set) var managerOutput = ""
    @Published private(set) var managerApplicationID: String?
    private var session: DirectUpdateSession?
    private var outputSessionID = UUID()
    private var managerTask: Task<Void, Never>?
    /// Several updates at once: the question, the run and the result, shown in one window.
    @Published private(set) var batch: UpdateBatch?
    @Published private(set) var isStoppingBatch = false
    /// The window can be closed while the updates go on; it comes back with the result.
    @Published var isBatchPresented = false
    private var batchSource: (current: @MainActor (String) -> InstalledApplication?,
                              refresh: @MainActor (InstalledApplication) async -> Void)?

    /// Opens the question for all listed items. Nothing runs before `confirmBatch()`.
    func requestUpdates(_ applications: [InstalledApplication],
                        current: @escaping @MainActor (String) -> InstalledApplication?,
                        refresh: @escaping @MainActor (InstalledApplication) async -> Void) {
        guard activeApplicationID == nil, !applications.isEmpty else { return }
        batchSource = (current, refresh)
        batch = UpdateBatch(applications)
        isBatchPresented = true
    }

    func confirmBatch() {
        guard let batch, batch.phase == .confirming else { return }
        runBatch(batch.items.map(\.application))
    }

    /// The skipped or failed items whose confirmed version is still offered.
    var retryableBatchItems: [InstalledApplication] {
        guard let batch, batch.phase == .finished, let batchSource else { return [] }
        return batch.retryable(current: batchSource.current)
    }

    func retryBatch() { runBatch(retryableBatchItems) }

    /// The busy lock is held until the last item is finished.
    private func runBatch(_ applications: [InstalledApplication]) {
        guard activeApplicationID == nil, let first = applications.first, let source = batchSource else { return }
        activeApplicationID = first.id
        isStoppingBatch = false
        for application in applications { batch?.set(.waiting, for: application.id) }
        batch?.phase = .running
        managerTask = Task {
            await UpdateBatch.run(applications, current: source.current, shouldStop: { isStoppingBatch },
                                  report: { batch?.set($1, for: $0.id) }) { application in
                activeApplicationID = application.id
                return await perform(application, refresh: { await source.refresh(application) })
            }
            batch?.phase = .finished
            isStoppingBatch = false
            activeApplicationID = nil
            managerTask = nil
            isBatchPresented = true
        }
    }

    /// The installation that is running finishes; a half-replaced app would be worse than a late stop.
    func stopBatch() { if batch?.phase == .running { isStoppingBatch = true } }

    /// Runs an update that the user already confirmed. The caller holds and releases the busy lock.
    private func perform(_ application: InstalledApplication, refresh: @escaping @MainActor () async -> Void) async -> UpdateOutcome {
        let action = ManagerUpdatePolicy.action(for: application)
        switch action {
        case .homebrewConfirmation, .microsoftAutoUpdateConfirmation:
            guard let action, Self.validateManagerTarget(application, action: action) else { return .notUpdated(reason: Self.unverifiedTarget) }
            return await performManagerUpdate(application, action: action, refresh: refresh)
        case .cliUpdateConfirmation:
            guard let kind = PublisherCLIUpdatePolicy.kind(for: application) else { return .notUpdated(reason: Self.unverifiedTarget) }
            return await performPublisherCLIUpdate(application, kind: kind, refresh: refresh)
        case .publisherPackageConfirmation:
            guard let package = PackageUpdatePolicy.package(for: application) else { return .notUpdated(reason: Self.unverifiedTarget) }
            return await performPackageUpdate(application, package: package, refresh: refresh)
        default: return .notUpdated(reason: Self.unverifiedTarget)
        }
    }

    private static var unverifiedTarget: String {
        String(localized: "The app or package manager could not be verified, or the app is still running. Quit the app and try again.", bundle: AppL10n.bundle, locale: AppL10n.locale)
    }

    /// One confirmed update with its own result alert.
    private func start(_ application: InstalledApplication, _ work: @escaping @MainActor () async -> UpdateOutcome) {
        activeApplicationID = application.id
        managerTask = Task {
            let outcome = await work()
            activeApplicationID = nil
            managerTask = nil
            switch outcome {
            case .updated: showError(String(localized: "The installed version changed successfully.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            case .notUpdated(let reason): showError(reason)
            }
        }
    }

    func requestUpdate(_ application: InstalledApplication, refresh: @escaping @MainActor () async -> Void) {
        guard activeApplicationID == nil else { return }
        guard let action = ManagerUpdatePolicy.action(for: application) else { return }
        if action == .appStorePage {
            activeApplicationID = application.id
            managerTask = Task {
                defer { activeApplicationID = nil; managerTask = nil }
                do {
                    let page = try await UpdateCheckService().appStorePage(for: application)
                    if let store = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.AppStore") {
                        _ = try await NSWorkspace.shared.open([page], withApplicationAt: store, configuration: .init())
                    } else { NSWorkspace.shared.open(page) }
                }
                catch { showError(String(localized: "The App Store product page could not be found. Try scanning again.", bundle: AppL10n.bundle, locale: AppL10n.locale)) }
            }
            return
        }
        if action == .homebrewConfirmation || action == .microsoftAutoUpdateConfirmation {
            requestManagerUpdate(application, action: action, refresh: refresh)
            return
        }
        if action == .cliUpdateConfirmation {
            requestPublisherCLIUpdate(application, refresh: refresh)
            return
        }
        if action == .publisherPackageConfirmation {
            requestPackageUpdate(application, refresh: refresh)
            return
        }
        guard let configuration = DirectUpdatePolicy.configuration(for: application),
              let bundle = Bundle(url: configuration.bundleURL),
              Self.hasValidSignature(configuration.bundleURL, bundleIdentifier: application.bundleIdentifier,
                                     teamIdentifier: application.teamIdentifier) else {
            showError(String(localized: "This app’s signed update configuration could not be verified. Open the app to use its own updater.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            return
        }
        // Don't compete with a running target's built-in updater or terminate user work.
        guard !NSWorkspace.shared.runningApplications.contains(where: {
            $0.bundleURL?.resolvingSymlinksInPath() == configuration.bundleURL.resolvingSymlinksInPath()
        }) else {
            showError(String(localized: "Quit the app before updating it here, then try again. You can also use its own updater.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            return
        }
        let newSession = DirectUpdateSession(bundle: bundle, configuration: configuration)
        newSession.finished = { [weak self] in
            guard let self else { return }
            self.session = nil
            // Keep the busy lock until the installation and its source have been rechecked.
            Task { @MainActor in
                await refresh()
                self.activeApplicationID = nil
            }
        }
        session = newSession
        activeApplicationID = application.id
        do {
            try newSession.updater.start()
            newSession.updater.checkForUpdates()
        } catch {
            session = nil
            activeApplicationID = nil
            showError(error.localizedDescription)
        }
    }

    private func requestPackageUpdate(_ application: InstalledApplication, refresh: @escaping @MainActor () async -> Void) {
        guard let package = PackageUpdatePolicy.package(for: application) else { return }
        let confirmation = NSAlert()
        confirmation.messageText = "\(application.name) \(package.version)"
        confirmation.informativeText = String(format: AppL10n.text("Update Atlas will download this version from %@, check the publisher’s checksum and signature, and replace the app. The current version moves to the Trash. Continue?"),
                                              package.url.host ?? "")
        confirmation.addButton(withTitle: AppL10n.text("Update"))
        confirmation.addButton(withTitle: AppL10n.text("Cancel"))
        guard !PackageUpdateInstaller.isRunning(URL(fileURLWithPath: application.path)) else {
            showError(PackageUpdateInstaller.Failure.stillRunning.localizedDescription)
            return
        }
        guard confirmation.runModal() == .alertFirstButtonReturn else { return }
        start(application) { await self.performPackageUpdate(application, package: package, refresh: refresh) }
    }

    private func performPackageUpdate(_ application: InstalledApplication, package: UpdatePackage,
                                      refresh: @MainActor () async -> Void) async -> UpdateOutcome {
        managerStatus = AppL10n.text("Preparing update…")
        let owner = self
        let result = await Task.detached(priority: .userInitiated) { [owner] () -> Result<Void, Error> in
            do {
                try await PackageUpdateInstaller.install(application, package: package) { stage in
                    Task { @MainActor in owner.show(stage) }
                }
                return .success(())
            } catch { return .failure(error) }
        }.value
        managerStatus = nil
        await refresh()
        switch result {
        case .success: return .updated
        case .failure(let error): return .notUpdated(reason: error.localizedDescription)
        }
    }

    private func show(_ stage: PackageUpdateInstaller.Stage) {
        guard managerStatus != nil else { return }
        managerStatus = switch stage {
        case .downloading(let part): AppL10n.text("Downloading update…") + " " + part.formatted(.percent.precision(.fractionLength(0)))
        case .checking: AppL10n.text("Checking the download…")
        case .installing: AppL10n.text("Installing update…")
        }
    }

    private func requestManagerUpdate(_ application: InstalledApplication, action: ManagerUpdatePolicy.Action,
                                      refresh: @escaping @MainActor () async -> Void) {
        let confirmation = NSAlert()
        confirmation.messageText = application.name
        confirmation.informativeText = action == .homebrewConfirmation
            ? UpdateStep.install.consequences(for: application).joined(separator: " ")
            : String(localized: "Microsoft AutoUpdate will check and install updates for this app using its configured channel. It may request macOS authorization. Quit the app first; it will not be force-closed. Continue?", bundle: AppL10n.bundle, locale: AppL10n.locale)
        confirmation.addButton(withTitle: String(localized: "Update", bundle: AppL10n.bundle, locale: AppL10n.locale))
        confirmation.addButton(withTitle: String(localized: "Cancel", bundle: AppL10n.bundle, locale: AppL10n.locale))
        guard confirmation.runModal() == .alertFirstButtonReturn else { return }
        guard Self.validateManagerTarget(application, action: action) else {
            showError(Self.unverifiedTarget)
            return
        }
        start(application) { await self.performManagerUpdate(application, action: action, refresh: refresh) }
    }

    private func performManagerUpdate(_ application: InstalledApplication, action: ManagerUpdatePolicy.Action,
                                      refresh: @MainActor () async -> Void) async -> UpdateOutcome {
        let outputSession = UUID()
        outputSessionID = outputSession
        managerOutput = ""
        managerApplicationID = application.id
        managerStatus = String(localized: "Updating with the package manager…", bundle: AppL10n.bundle, locale: AppL10n.locale)
        let owner = self
        let result = await Task.detached(priority: .userInitiated) { [owner] in
            Result {
                try ManagerUpdateExecutor.execute(application, action: action, run: { command, timeout in
                    try PackageCommandRunner.run(executable: command.executable, arguments: command.arguments,
                        timeout: timeout, control: ScanControl(timeout: timeout), maximumOutputBytes: 16 * 1024 * 1024,
                        environmentOverrides: command.environment, mergeStandardError: command.arguments.first != "info", outputReceived: { data in
                            let output = String(decoding: data, as: UTF8.self)
                            Task { @MainActor [owner] in
                                guard owner.outputSessionID == outputSession else { return }
                                owner.appendManagerOutput(output)
                            }
                        })
                }, validate: { Self.validateManagerTarget(application, action: action) }, installedVersion: {
                    Self.bundleVersion(at: application.path)
                }, installedBuild: { Self.bundleBuild(at: application.path) })
            }
        }.value
        managerStatus = nil
        // The installer has returned. Retain the busy lock during the one-item refresh.
        await refresh()
        switch result {
        case .success(.verified): return .updated
        case .success(.unchanged): return .notUpdated(reason: String(localized: "The manager reports no update for this item.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        case .success(.submitted): return .notUpdated(reason: String(localized: "The package manager finished, but the new version could not be confirmed. The installation may still be pending there. The package manager’s output shows what happened.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        // These stop before anything is installed.
        case .failure(let error as ManagerUpdateExecutor.Failure) where error != .commandFailed:
            return .notUpdated(reason: error.localizedDescription)
        case .failure(let error): return .notUpdated(reason: error.localizedDescription + "\n\n" + String(localized: "The installation may be incomplete or still running in the package manager. The package manager’s output shows what happened.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
    }

    private func requestPublisherCLIUpdate(_ application: InstalledApplication,
                                           refresh: @escaping @MainActor () async -> Void) {
        guard let kind = PublisherCLIUpdatePolicy.kind(for: application) else { return }
        let confirmation = NSAlert()
        confirmation.messageText = application.name
        confirmation.informativeText = String(localized: "The CLI may download and replace its executable. Update Atlas will show the command output below the inventory and verify the installed version afterward. Continue?", bundle: AppL10n.bundle, locale: AppL10n.locale)
        confirmation.addButton(withTitle: String(localized: "Update", bundle: AppL10n.bundle, locale: AppL10n.locale))
        confirmation.addButton(withTitle: String(localized: "Cancel", bundle: AppL10n.bundle, locale: AppL10n.locale))
        guard confirmation.runModal() == .alertFirstButtonReturn,
              PublisherCLIUpdatePolicy.kind(for: application) == kind else { return }
        start(application) { await self.performPublisherCLIUpdate(application, kind: kind, refresh: refresh) }
    }

    private func performPublisherCLIUpdate(_ application: InstalledApplication, kind: PublisherCLIUpdatePolicy.Kind,
                                           refresh: @MainActor () async -> Void) async -> UpdateOutcome {
        managerApplicationID = application.id
        managerOutput = ""
        let outputSession = UUID()
        outputSessionID = outputSession
        managerStatus = String(localized: "Running CLI update…", bundle: AppL10n.bundle, locale: AppL10n.locale)
        let owner = self
        let result = await Task.detached(priority: .userInitiated) { [owner] in
            Result {
                try PublisherCLIUpdateExecutor.execute(application, kind: kind, run: { command, timeout in
                    try PackageCommandRunner.run(executable: command.executable, arguments: command.arguments,
                        timeout: timeout, control: ScanControl(timeout: timeout), maximumOutputBytes: 4 * 1_024 * 1_024,
                        environmentOverrides: command.environment,
                        mergeStandardError: command.arguments != ["--version"], outputReceived: { data in
                            let output = String(decoding: data, as: UTF8.self)
                            Task { @MainActor [owner] in
                                guard owner.outputSessionID == outputSession else { return }
                                owner.appendManagerOutput(output)
                            }
                        })
                }, validate: { PublisherCLIUpdatePolicy.kind(for: application) == kind }, report: { event in
                    Task { @MainActor [owner] in
                        guard owner.outputSessionID == outputSession else { return }
                        owner.appendManagerOutput(event)
                    }
                })
            }
        }.value
        managerStatus = nil
        await refresh()
        switch result {
        case .success(.verified): return .updated
        case .success(.noUpdateReported):
            return .notUpdated(reason: String(localized: "The manager reports no update for this item.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        case .success(.unverified):
            return .notUpdated(reason: String(localized: "The package manager finished, but the new version could not be confirmed. The installation may still be pending there. The package manager’s output shows what happened.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        case .failure(let error): return .notUpdated(reason: error.localizedDescription)
        }
    }

    private func appendManagerOutput(_ value: String) {
        let withoutANSI = value.replacingOccurrences(of: #"\x1B\[[0-9;]*[A-Za-z]"#, with: "", options: .regularExpression)
        managerOutput = String((managerOutput + withoutANSI).suffix(12_000))
    }

    nonisolated private static func bundleVersion(at path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path).appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { return nil }
        return info["CFBundleShortVersionString"] as? String ?? info["CFBundleVersion"] as? String
    }

    nonisolated private static func bundleBuild(at path: String) -> String? {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path).appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else { return nil }
        return info["CFBundleVersion"] as? String
    }

    nonisolated private static func validateManagerTarget(_ application: InstalledApplication,
                                                          action: ManagerUpdatePolicy.Action) -> Bool {
        guard ManagerUpdatePolicy.action(for: application) == action else { return false }
        if application.path.hasSuffix(".app") {
            let url = URL(fileURLWithPath: application.path)
            guard Bundle(url: url)?.bundleIdentifier == application.bundleIdentifier,
                  Self.bundleBuild(at: application.path) == application.buildVersion,
                  !NSWorkspace.shared.runningApplications.contains(where: {
                      $0.bundleURL?.resolvingSymlinksInPath() == url.resolvingSymlinksInPath()
                  }) else { return false }
        }
        if action == .microsoftAutoUpdateConfirmation {
            let updater = URL(fileURLWithPath: ManagerUpdatePolicy.microsoftUpdaterPath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            return hasValidSignature(updater, bundleIdentifier: "com.microsoft.autoupdate2", teamIdentifier: "UBF8T346G9")
                && hasValidSignature(URL(fileURLWithPath: application.path),
                                     bundleIdentifier: application.bundleIdentifier, teamIdentifier: "UBF8T346G9")
                && URL(fileURLWithPath: ManagerUpdatePolicy.microsoftUpdaterPath).resolvingSymlinksInPath().path
                    .hasPrefix(updater.resolvingSymlinksInPath().path + "/Contents/MacOS/")
        }
        return action == .homebrewConfirmation
    }

    nonisolated static func hasValidSignature(_ url: URL, bundleIdentifier: String, teamIdentifier: String?) -> Bool {
        guard let teamIdentifier, !teamIdentifier.isEmpty else { return false }
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess,
              let code,
              SecRequirementCreateWithString("anchor apple generic" as CFString, [], &requirement) == errSecSuccess,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate), requirement) == errSecSuccess
        else { return false }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let info = information as? [String: Any] else { return false }
        // Fail closed if the installation was replaced/re-signed since its inventory scan.
        return info[kSecCodeInfoIdentifier as String] as? String == bundleIdentifier
            && info[kSecCodeInfoTeamIdentifier as String] as? String == teamIdentifier
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = String(localized: "Update Application", bundle: AppL10n.bundle, locale: AppL10n.locale)
        alert.informativeText = message
        alert.addButton(withTitle: String(localized: "OK", bundle: AppL10n.bundle, locale: AppL10n.locale))
        // Most results arrive inside a task, where a direct runModal() would leave the alert empty.
        Task { await alert.present() }
    }
}

/// Override runtime getters instead of changing another app's persisted Sparkle settings.
@MainActor
final class ManualSparkleUpdater: SPUUpdater {
    override var automaticallyChecksForUpdates: Bool { get { false } set {} }
    override var automaticallyDownloadsUpdates: Bool { get { false } set {} }
    override var allowsAutomaticUpdates: Bool { false }
    override var sendsSystemProfile: Bool { get { false } set {} }
}

@MainActor
private final class DirectUpdateSession: NSObject, SPUUpdaterDelegate {
    let configuration: DirectUpdatePolicy.Configuration
    private let bundle: Bundle
    private let driver: SPUStandardUserDriver
    private(set) var updater: ManualSparkleUpdater!
    var finished: (() -> Void)?

    init(bundle: Bundle, configuration: DirectUpdatePolicy.Configuration) {
        self.bundle = bundle
        self.configuration = configuration
        driver = SPUStandardUserDriver(hostBundle: bundle, delegate: nil)
        super.init()
        // The target, not Update Atlas, is the application Sparkle may relaunch.
        updater = ManualSparkleUpdater(hostBundle: bundle, applicationBundle: bundle,
                                       userDriver: driver, delegate: self)
    }

    func feedURLString(for updater: SPUUpdater) -> String? { configuration.feedURL.absoluteString }
    func updaterShouldPromptForPermissionToCheck(forUpdates updater: SPUUpdater) -> Bool { false }
    func allowedChannels(for updater: SPUUpdater) -> Set<String> { [] }
    func allowedSystemProfileKeys(for updater: SPUUpdater) -> [String]? { [] }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        guard updateCheck == .updates else {
            throw NSError(domain: "UpdateAtlas.DirectUpdate", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: String(localized: "Updates must be started by you.", bundle: AppL10n.bundle, locale: AppL10n.locale)])
        }
    }

    func updater(_ updater: SPUUpdater, shouldProceedWithUpdate item: SUAppcastItem,
                 updateCheck: SPUUpdateCheck) throws {
        guard DirectUpdatePolicy.allowsRelease(downloadURL: item.fileURL, installationType: item.installationType,
            version: item.displayVersionString, channel: item.channel, informationOnly: item.isInformationOnlyUpdate) else {
            throw NSError(domain: "UpdateAtlas.DirectUpdate", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: String(localized: "This release cannot be installed here. Use the app’s own updater.", bundle: AppL10n.bundle, locale: AppL10n.locale)])
        }
        // Sparkle validates the archive against the target's embedded EdDSA key and
        // performs its own version/compatibility/code-signing checks before installation.
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
                 error: Error?) {
        // Leave Sparkle's callback stack before releasing its updater and driver.
        Task { @MainActor [weak self] in self?.finished?() }
    }
}
