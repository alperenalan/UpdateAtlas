import Foundation

struct UpdateCheckService: Sendable {
    private static let maximumResponseSize = 2 * 1_024 * 1_024
    private let session: URLSession

    private let releasePolicyOverride: Bool?
    private let evidenceOverride: UpdateEvidenceSettings?
    private let vendorOffer: @Sendable (String) -> String?
    init(session: URLSession? = nil, allowPrereleaseForStable: Bool? = nil, evidence: UpdateEvidenceSettings? = nil,
         vendorOffer: @escaping @Sendable (String) -> String? = { VendorUpdaterStatus.offeredVersion(bundleIdentifier: $0) }) {
        self.session = session ?? Self.makeSession()
        self.releasePolicyOverride = allowPrereleaseForStable
        self.evidenceOverride = evidence
        self.vendorOffer = vendorOffer
    }

    func check(_ applications: [InstalledApplication], control: ScanControl = ScanControl(),
               progress: @escaping @Sendable (Int, Int) -> Void = { _, _ in },
               checked: @escaping @Sendable (String, UpdateCheckResult) -> Void = { _, _ in }) async -> [InstalledApplication] {
        // Snapshot policy once for the whole scan; the CLI supplies the GUI suite value.
        let checker = UpdateCheckService(session: session, allowPrereleaseForStable: allowPrereleaseForStable,
                                         evidence: evidence, vendorOffer: vendorOffer)
        progress(0, applications.count)
        let task = Task {
            await withTaskGroup(of: (String, UpdateCheckResult).self) { group in
                var next = 0
                func enqueue(_ application: InstalledApplication) {
                    group.addTask {
                        guard !Task.isCancelled, !control.shouldStop else {
                            return (application.id, checker.failure(application, source: nil,
                                detail: String(localized: "The update check did not complete. Scan again to retry.", bundle: AppL10n.bundle, locale: AppL10n.locale)))
                        }
                        return (application.id, await checker.check(application))
                    }
                }
                while next < min(8, applications.count) { enqueue(applications[next]); next += 1 }
                var completed = 0
                var results: [String: UpdateCheckResult] = [:]
                for await (id, result) in group {
                    results[id] = result
                    completed += 1
                    checked(id, result)
                    progress(completed, applications.count)
                    if next < applications.count { enqueue(applications[next]); next += 1 }
                }
                return applications.map { application in
                    var checked = application
                    if let result = results[application.id] { checked.updateCheck = result }
                    return checked
                }
            }
        }
        let timeout = Task {
            do { try await Task.sleep(until: control.deadline, clock: .continuous) }
            catch { return }
            task.cancel()
        }
        defer { timeout.cancel() }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func check(_ application: InstalledApplication) async -> UpdateCheckResult {
        UpdateEvidencePolicy.review(await findLatest(application), for: application)
    }

    private func findLatest(_ application: InstalledApplication) async -> UpdateCheckResult {
        if application.bundleIdentifier.hasPrefix("android-plugin:") {
            return await checkAndroidPlugin(application)
        }
        if application.bundleIdentifier.hasPrefix("android-sdk:") {
            return checkAndroidSDK(application)
        }
        if application.updateCheck.source == .steamManifest,
           application.updateCheck.availability == .updateAvailable {
            return application.updateCheck
        }
        if let provenance = application.packageProvenance,
           !["com.google.android.studio", "Qisda.DDPM"].contains(application.bundleIdentifier) {
            if [.homebrewFormula, .homebrewCask].contains(provenance.manager) {
                return await checkHomebrewPackage(application, provenance: provenance)
            }
            return packageManagerResult(application: application, provenance: provenance)
        }

        if application.mechanism == .system {
            return UpdateCheckResult(
                availability: .managedBySystem,
                installedVersion: application.displayVersion,
                latestVersion: nil,
                checkedAt: Date(),
                source: nil,
                detail: String(localized: "Apple delivers this application as part of macOS. Its version follows Software Update.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }

        switch application.status {
        case .supported:
            break
        case .managedExternally:
            return .managedExternally(
                installedVersion: application.displayVersion,
                detail: String(localized: "Update ownership belongs to", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(application.mechanismName). "
                    + String(localized: "Open its manager to inspect or install updates.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        case .needsCatalog, .unsupported:
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "No supported update source was found. No freshness claim is made.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        case .checkFailed:
            return failure(
                application,
                source: nil,
                detail: String(localized: "The update-source check failed during detection and should be retried.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }

        // A cached revision-11 catalog can still select qBittorrent's old cross-platform
        // GitHub tag. Never surface that tag as a Mac update while a newer DMG is absent.
        if application.bundleIdentifier == "org.qbittorrent.qBittorrent",
           application.catalogEntryID == "qbittorrent-macos-stable",
           application.versionProviders.contains(where: { $0.type == .githubLatestRelease }),
           let url = URL(string: "https://www.qbittorrent.org/download") {
            return await checkPlatformDownloadPage(
                application,
                provider: CatalogVersionProvider(
                    type: .platformDownloadPage,
                    url: url,
                    channel: "stable",
                    targetPlatform: "macOS",
                    versionRegex: #"Download\s+qBittorrent\s+v([0-9]+(?:\.[0-9]+){1,3})(?![A-Za-z0-9._-])"#,
                    releaseChannel: .stable
                )
            )
        }

        if let result = await checkGoogleUpdateService(application) { return result }

        if !application.versionProviders.isEmpty {
            var failures: [UpdateCheckResult] = []
            var unconfirmed: UpdateCheckResult?
            for (index, provider) in application.versionProviders.enumerated() {
                let result = await check(application, with: provider)
                if result.holdReason == .homebrewOnly {
                    unconfirmed = unconfirmed ?? result
                    continue
                }
                if result.availability != .checkFailed {
                    guard index > 0 else { return result }
                    return result.withDetail(
                        String(localized: "A fallback update source succeeded.", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(result.detail)"
                    )
                }
                failures.append(result)
            }

            if let unconfirmed { return unconfirmed }
            let summary = failures.map(\.detail).joined(separator: " ")
            return failure(
                application,
                source: failures.last?.source,
                detail: String(localized: "All configured update sources failed.", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(summary)"
            )
        }

        switch application.mechanism {
        case .appStore:
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "The App Store identity is awaiting catalog source resolution.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )

        case .homebrew, .npm, .python, .pipx, .uvTool, .cargo:
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "Package-manager provenance must be resolved before a safe version query can run.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )

        case .sparkle, .googleUpdater, .squirrel, .githubReleases, .ideExtension, .publisherCLIInstaller,
             .website, .externalManager, .system, .unknown:
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "The detected mechanism is awaiting a verified catalog source chain.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
    }

    private func checkAndroidSDK(_ application: InstalledApplication) -> UpdateCheckResult {
        guard application.componentInfo["AndroidSDKCheck"] == "verified" else {
            return .sourcePending(installedVersion: application.displayVersion,
                detail: String(localized: "Android CLI did not return a verified installed-package listing for this SDK root.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        let latest = application.componentInfo["AndroidSDKLatestVersion"]
        return UpdateCheckResult(availability: latest == nil ? .upToDate : .updateAvailable,
            installedVersion: application.displayVersion, latestVersion: latest ?? application.displayVersion,
            checkedAt: Date(), source: .packageManager,
            detail: latest == nil ? "Android CLI reported no update for this installed SDK package."
                : "Android CLI reported a newer SDK package; Android Studio SDK Manager owns installation.")
    }

    private func checkAndroidPlugin(_ application: InstalledApplication) async -> UpdateCheckResult {
        let metadata = application.componentInfo
        guard let id = metadata["AndroidPluginID"],
              id.range(of: #"^[A-Za-z0-9._-]{1,160}$"#, options: .regularExpression) != nil,
              let build = metadata["AndroidStudioBuild"], !build.isEmpty,
              build.range(of: #"^[A-Za-z0-9._-]{1,100}$"#, options: .regularExpression) != nil,
              let url = URL(string: "https://plugins.jetbrains.com/api/search/updates?build=\(build.hasPrefix("AI-") ? build : "AI-" + build)&pluginXMLId=\(id)") else {
            return .sourcePending(installedVersion: application.displayVersion,
                detail: String(localized: "The installed plugin ID or Android Studio build could not be verified.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        do {
            let data = try await fetch(url)
            guard let entries = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                return .sourcePending(installedVersion: application.displayVersion,
                    detail: String(localized: "JetBrains Marketplace returned an unrecognized response.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            let versions = entries.compactMap { entry -> String? in
                guard entry["pluginXmlId"] as? String == id,
                      [nil, "", "stable"].contains(entry["channel"] as? String) else { return nil }
                return entry["version"] as? String
            }
            guard let latest = versions.first, !latest.isEmpty else {
                return .sourcePending(installedVersion: application.displayVersion,
                    detail: String(localized: "No compatible stable Marketplace version was confirmed for this Android Studio build.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            let current = application.displayVersion
            let availability: UpdateAvailability
            if latest == current { availability = .upToDate }
            else if Self.hasComparableVersion(latest), Self.hasComparableVersion(current),
                    VersionComparator.isNewer(latest, than: current) { availability = .updateAvailable }
            else { availability = .sourcePending }
            return UpdateCheckResult(availability: availability, installedVersion: current,
                latestVersion: latest, checkedAt: Date(), source: .ideMarketplace,
                detail: availability == .updateAvailable
                    ? "A compatible plugin version is listed by JetBrains Marketplace. Update it in Android Studio's Plugins panel."
                    : "JetBrains Marketplace's compatible version was compared with the installed plugin; the IDE owns installation.")
        } catch {
            return .sourcePending(installedVersion: application.displayVersion,
                detail: String(localized: "JetBrains Marketplace could not be checked for this plugin.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
    }

    private func check(
        _ application: InstalledApplication,
        with provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        switch provider.type {
        case .sparkleAppcast:
            return await checkSparkle(application, feedURL: provider.url)
        case .chromeVersionHistory:
            let channel = provider.channel
                ?? Self.chromeChannel(bundleIdentifier: application.bundleIdentifier)
                ?? "stable"
            return await checkChrome(application, channel: channel)
        case .githubLatestRelease:
            return await checkGitHubRelease(application, provider: provider)
        case .claudeNativeChannel:
            return await checkClaudeNativeChannel(application, provider: provider)
        case .platformDownloadPage:
            return await checkPlatformDownloadPage(application, provider: provider)
        case .githubCommitCompare:
            return await checkGitHubCommitCompare(application, provider: provider)
        case .electronYAML:
            return await checkElectronManifest(application, provider: provider)
        case .visualStudioCode:
            return await checkVisualStudioCode(application, provider: provider)
        case .blenderDownloadPage:
            return await checkBlender(application, provider: provider)
        case .homebrewCask:
            return await checkHomebrewCask(application, provider: provider)
        case .androidStudioReleasePage:
            return await checkAndroidStudioReleasePage(application, provider: provider)
        case .canonSupportRelease:
            return await checkCanonSupportRelease(application, provider: provider)
        case .appleAppStoreLookup:
            return await checkAppStore(application, provider: provider)
        case .jsonVersion:
            return await checkJSONVersion(application, provider: provider)
        case .visualStudioMarketplace:
            return await checkVisualStudioMarketplace(application, provider: provider)
        case .minecraftVersionManifest:
            return await checkMinecraftVersion(application, provider: provider)
        }
    }

    private func checkGitHubCommitCompare(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        guard provider.url.host == "api.github.com",
              provider.url.path.hasPrefix("/repos/NousResearch/hermes-agent/compare/") else {
            return failure(application, source: .githubCompare,
                           detail: String(localized: "The GitHub comparison source is not the verified Hermes repository.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        do {
            let data = try await fetch(provider.url)
            guard let response = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let status = response["status"] as? String,
                  let aheadBy = response["ahead_by"] as? Int else {
                return failure(application, source: .githubCompare,
                               detail: String(localized: "The GitHub comparison response was incomplete.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            switch status {
            case "identical":
                return UpdateCheckResult(
                    availability: .upToDate,
                    installedVersion: application.displayVersion,
                    latestVersion: application.displayVersion,
                    checkedAt: Date(), source: .githubCompare,
                    detail: String(localized: "The installed Hermes Agent commit matches the official main branch.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            case "ahead" where aheadBy > 0:
                return UpdateCheckResult(
                    availability: .updateAvailable,
                    installedVersion: application.displayVersion,
                    latestVersion: "main (+\(aheadBy))",
                    checkedAt: Date(), source: .githubCompare,
                    detail: String(localized: "The official Hermes Agent main branch has newer commits. Hermes owns the update.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            case "behind", "diverged":
                return .sourcePending(
                    installedVersion: application.displayVersion,
                    detail: String(localized: "This Hermes Agent checkout is ahead of or diverged from main; Update Atlas cannot recommend replacing it.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            default:
                return failure(application, source: .githubCompare,
                               detail: String(localized: "The GitHub comparison returned an unknown revision state.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
        } catch {
            return failure(application, source: .githubCompare,
                           detail: String(localized: "Hermes Agent GitHub comparison failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)")
        }
    }

    private func packageManagerResult(
        application: InstalledApplication,
        provenance: PackageProvenance
    ) -> UpdateCheckResult {
        let now = Date()
        if provenance.isPartOfAppleToolchain {
            return .managedExternally(
                installedVersion: application.displayVersion,
                detail: String(localized: "This package ships inside Apple’s developer tools and changes only when Xcode is updated.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
        guard let isOutdated = provenance.isOutdated else {
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: provenance.manager.title + " "
                    + String(localized: "records this installation, but no verified latest version is available yet.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }

        if isOutdated,
           let latestVersion = provenance.latestVersion,
           VersionComparator.isSame(latestVersion, application.displayVersion) {
            if [.homebrewFormula, .homebrewCask].contains(provenance.manager) {
                return .sourcePending(installedVersion: application.displayVersion,
                    detail: String(localized: "Homebrew's outdated flag conflicts with the recorded installed and latest versions.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            return UpdateCheckResult(
                availability: .upToDate,
                installedVersion: application.displayVersion,
                latestVersion: latestVersion,
                checkedAt: now,
                source: .packageManager,
                detail: String(localized: "The provider reported the same installed and latest version; no update is shown.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }

        // `npm outdated` also lists a package whose `latest` dist-tag is older than the installed
        // prerelease; offering that would be a downgrade.
        if isOutdated, provenance.manager == .npm,
           let latestVersion = provenance.latestVersion,
           Self.hasComparableVersion(latestVersion), Self.hasComparableVersion(application.displayVersion),
           !VersionComparator.isNewer(latestVersion, than: application.displayVersion) {
            return UpdateCheckResult(
                availability: .upToDate,
                installedVersion: application.displayVersion,
                latestVersion: latestVersion,
                checkedAt: now,
                source: .packageManager,
                detail: String(localized: "The installed version is newer than the latest release the package manager offers; no update is shown.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }

        return UpdateCheckResult(
            availability: isOutdated ? .updateAvailable : .upToDate,
            installedVersion: application.displayVersion,
            latestVersion: provenance.latestVersion ?? (isOutdated ? nil : application.displayVersion),
            checkedAt: now,
            source: .packageManager,
            detail: isOutdated
                ? provenance.manager.title + " " + String(localized: "reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                : provenance.manager.title + " " + String(localized: "reports this item as current.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        )
    }

    private func checkHomebrewPackage(_ application: InstalledApplication,
                                      provenance: PackageProvenance) async -> UpdateCheckResult {
        let installed = provenance.installedVersion ?? application.displayVersion
        let isFormula = provenance.manager == .homebrewFormula
        let source: UpdateCheckSource = isFormula ? .homebrewFormulaCatalog : .homebrewCaskCatalog
        let token = provenance.identifier
        // The public API covers only the two official taps. Never resolve a third-party
        // formula or cask by an unqualified token that happens to have the same name.
        guard provenance.sourceTap == (isFormula ? "homebrew/core" : "homebrew/cask") else {
            return .sourcePending(installedVersion: installed,
                detail: String(localized: "This Homebrew package belongs to a third-party or unresolved tap; its source must be checked separately.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        guard !provenance.isPinned else {
            return .sourcePending(installedVersion: installed,
                detail: String(localized: "This Homebrew package is pinned; Update Atlas does not offer an upgrade.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        guard
              token.range(of: #"^[a-z0-9][a-z0-9+._@-]*$"#, options: .regularExpression) != nil,
              let url = URL(string: "https://formulae.brew.sh/api/\(isFormula ? "formula" : "cask")/\(token).json") else {
            return .sourcePending(installedVersion: installed,
                detail: String(localized: "The installed Homebrew item has an unresolved catalog token.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        do {
            let data = try await fetch(url)
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  root["tap"] as? String == (isFormula ? "homebrew/core" : "homebrew/cask"),
                  root[isFormula ? "name" : "token"] as? String == token,
                  root["disabled"] as? Bool != true,
                  let generated = root["generated_date"] as? String,
                  let generatedDate = Self.homebrewGenerationDate(generated),
                  abs(generatedDate.timeIntervalSinceNow) < 72 * 3_600 else {
                return .sourcePending(installedVersion: installed,
                    detail: String(localized: "Homebrew did not return recent, matching official metadata for this item.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            let base = isFormula
                ? (root["versions"] as? [String: Any])?["stable"] as? String
                : root["version"] as? String
            // "1.6.1,5833254750781440" has no safe ordering, but the same text is the same release.
            if let base, base == installed, (root["revision"] as? Int ?? 0) == 0 {
                return UpdateCheckResult(availability: .upToDate, installedVersion: installed,
                    latestVersion: base, checkedAt: Date(), source: source,
                    detail: String(localized: "The installed package matches Homebrew's official catalog release.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            // With the same suffix style, a higher release number still decides; the suffix alone never does.
            if !isFormula, let base, let new = Self.suffixedCaskRelease(base), let old = Self.suffixedCaskRelease(installed),
               new.separator == old.separator, VersionComparator.isNewer(new.release, than: old.release) {
                return UpdateCheckResult(availability: .updateAvailable, installedVersion: installed,
                    latestVersion: base, checkedAt: Date(), source: source,
                    detail: String(localized: "Homebrew's official catalog lists a newer package release.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            guard let base,
                  base.range(of: #"^[0-9]+(?:\.[0-9]+)*(?:_[0-9]+)?$"#, options: .regularExpression) != nil,
                  installed.range(of: #"^[0-9]+(?:\.[0-9]+)*(?:_[0-9]+)?$"#, options: .regularExpression) != nil else {
                return .sourcePending(installedVersion: installed,
                    detail: String(localized: "The Homebrew package versions cannot be compared safely.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            let revision = isFormula ? (root["revision"] as? Int ?? 0) : 0
            guard revision >= 0 else {
                return .sourcePending(installedVersion: installed,
                    detail: String(localized: "The Homebrew formula revision is invalid.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            let latest = revision > 0 ? "\(base)_\(revision)" : base
            let comparison = VersionComparator.compare(latest, installed)
            guard comparison != .orderedAscending else {
                return .sourcePending(installedVersion: installed,
                    detail: String(localized: "The installed Homebrew package is newer than the official catalog record.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            let availability: UpdateAvailability = comparison == .orderedDescending
                ? .updateAvailable : .upToDate
            return UpdateCheckResult(availability: availability, installedVersion: installed,
                latestVersion: latest, checkedAt: Date(), source: source,
                detail: availability == .updateAvailable
                    ? String(localized: "Homebrew's official catalog lists a newer package release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                    : String(localized: "The installed package matches Homebrew's official catalog release.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        } catch {
            return failure(application, source: source,
                detail: String(localized: "The official Homebrew package catalog could not be checked:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)")
        }
    }

    /// Splits "1.6.1,5833254750781440" and "1.5.1-R11278.1" into the release and its separator.
    private static func suffixedCaskRelease(_ version: String) -> (release: String, separator: Character)? {
        guard let range = version.range(of: #"^[0-9]+(?:\.[0-9]+)+(?=[,-])"#, options: .regularExpression) else { return nil }
        return (String(version[range]), version[range.upperBound])
    }

    private static func homebrewGenerationDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }

    private func checkSparkle(
        _ application: InstalledApplication,
        feedURL: URL
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(feedURL)
            let appcast = SparkleAppcastParser.parse(
                in: data,
                desiredChannel: application.releaseChannel,
                allowPrereleaseForStable: allowPrereleaseForStable
            )
            if appcast?.itemCount == 0 {
                return UpdateCheckResult(
                    availability: .sourcePending,
                    installedVersion: application.displayVersion,
                    latestVersion: nil,
                    checkedAt: Date(),
                    source: .sparkleAppcast,
                    detail: String(localized: "The appcast did not contain a release compatible with the installed channel.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            guard let release = appcast?.latestRelease else {
                if let incompatible = appcast?.incompatibleRelease {
                    return UpdateCheckResult(availability: .sourcePending, installedVersion: application.displayVersion,
                        latestVersion: nil, checkedAt: Date(), source: .sparkleAppcast, detail: "")
                        .held(candidate: incompatible.displayVersion, reason: .incompatibleSystem)
                }
                return failure(
                    application,
                    source: .sparkleAppcast,
                    detail: String(localized: "The appcast did not contain a release compatible with the installed channel.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }

            guard Self.hasComparableVersion(application.buildVersion) else {
                return unreadableInstalledVersion(application, source: .sparkleAppcast)
            }
            if application.bundleIdentifier == "com.canva.affinity",
               VersionComparator.isNewer(application.buildVersion, than: release.buildVersion) {
                return .sourcePending(
                    installedVersion: application.displayVersion,
                    detail: String(localized: "The installed build matches or exceeds the latest Sparkle release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            let available = VersionComparator.isNewer(
                release.buildVersion,
                than: application.buildVersion
            )
            var result = UpdateCheckResult(
                availability: available ? .updateAvailable : .upToDate,
                installedVersion: application.displayVersion,
                latestVersion: release.displayVersion,
                checkedAt: Date(),
                source: .sparkleAppcast,
                detail: available
                    ? String(localized: "The Sparkle appcast contains a newer build.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                    : String(localized: "The installed build matches or exceeds the latest Sparkle release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseNotesURL: release.releaseNotesURL ?? application.releaseNotesURL,
                releaseChannel: release.channel
            )
            var facts = release.facts ?? ReleaseFacts()
            facts.build = release.buildVersion
            result.facts = facts
            if !available, let incompatible = appcast?.incompatibleRelease,
               VersionComparator.isNewer(incompatible.buildVersion, than: application.buildVersion) {
                return result.held(candidate: incompatible.displayVersion, reason: .incompatibleSystem)
            }
            return result
        } catch {
            return failure(
                application,
                source: .sparkleAppcast,
                detail: String(localized: "Sparkle feed check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func checkChrome(
        _ application: InstalledApplication,
        channel: String
    ) async -> UpdateCheckResult {
        #if arch(arm64)
        let platform = "mac_arm64"
        #else
        let platform = "mac"
        #endif

        guard let url = Self.chromeReleaseURL(platform: platform, channel: channel) else {
            return failure(
                application,
                source: .chromeVersionHistory,
                detail: String(localized: "The Chrome version endpoint could not be constructed.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }

        do {
            let data = try await fetch(url)
            guard let latest = try Self.fullyRolledOutChromeVersion(from: data) else {
                return failure(
                    application,
                    source: .chromeVersionHistory,
                    detail: String(localized: "Google Version History returned no fully rolled-out release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            guard Self.hasComparableVersion(application.displayVersion) else {
                return unreadableInstalledVersion(application, source: .chromeVersionHistory)
            }
            let available = VersionComparator.isNewer(latest, than: application.displayVersion)
            return UpdateCheckResult(
                availability: available ? .updateAvailable : .upToDate,
                installedVersion: application.displayVersion,
                latestVersion: latest,
                checkedAt: Date(),
                source: .chromeVersionHistory,
                detail: available
                    ? String(localized: "Google Version History reports a newer fully rolled-out release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                    : String(localized: "The installed version matches or exceeds Google's latest fully rolled-out release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: ReleaseChannel(rawValue: channel)
            )
        } catch {
            return failure(
                application,
                source: .chromeVersionHistory,
                detail: String(localized: "Chrome version check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    static func chromeReleaseURL(platform: String, channel: String) -> URL? {
        var components = URLComponents(
            string: "https://versionhistory.googleapis.com/v1/chrome/platforms/\(platform)/channels/\(channel)/versions/all/releases"
        )
        components?.queryItems = [
            URLQueryItem(name: "filter", value: "fraction=1,endtime=none"),
            URLQueryItem(name: "order_by", value: "version desc"),
            URLQueryItem(name: "page_size", value: "1")
        ]
        return components?.url
    }

    static func fullyRolledOutChromeVersion(from data: Data) throws -> String? {
        let response = try JSONDecoder().decode(ChromeReleaseResponse.self, from: data)
        return response.releases.first(where: { $0.fraction >= 1 })?.version
    }

    private func checkPlatformDownloadPage(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        guard let platform = provider.targetPlatform,
              let pattern = provider.versionRegex else {
            return failure(application, source: .platformDownloads,
                           detail: String(localized: "The platform download rule is incomplete.", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        do {
            let data = try await fetch(provider.url)
            guard let html = String(data: data, encoding: .utf8),
                  let version = Self.platformDownloadVersion(in: html, platform: platform, versionPattern: pattern) else {
                return failure(application, source: .platformDownloads,
                               detail: String(localized: "The official download page did not confirm a version for this platform.", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            return versionResult(
                application,
                latestVersion: version,
                source: .platformDownloads,
                newerDetail: String(localized: "The official macOS download page offers a newer compatible build.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds the official macOS download.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseNotesURL: application.releaseNotesURL,
                releaseChannel: provider.releaseChannel
            )
        } catch {
            return failure(application, source: .platformDownloads,
                           detail: String(localized: "The official platform download check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)")
        }
    }

    static func platformDownloadVersion(in html: String, platform: String, versionPattern: String) -> String? {
        // Scope a version match to one platform heading. A global latest-version banner or
        // another OS section must never be interpreted as a compatible macOS binary.
        guard let headings = try? NSRegularExpression(
            pattern: #"<h[2-4]\b[^>]*>[\s\S]*?</h[2-4]>"#,
            options: [.caseInsensitive]
        ) else { return nil }
        let fullRange = NSRange(html.startIndex..<html.endIndex, in: html)
        let matches = headings.matches(in: html, range: fullRange)
        guard let index = matches.firstIndex(where: { match in
            guard let range = Range(match.range, in: html) else { return false }
            let heading = String(html[range]).replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
            return heading.localizedCaseInsensitiveContains(platform)
        }), let start = Range(matches[index].range, in: html)?.upperBound else { return nil }
        let end = index + 1 < matches.count
            ? Range(matches[index + 1].range, in: html)?.lowerBound ?? html.endIndex
            : html.endIndex
        guard start <= end else { return nil }
        let section = String(html[start..<end]).replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        return firstVersionMatch(in: section, pattern: versionPattern)
    }

    private static func firstVersionMatch(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              regex.numberOfCaptureGroups >= 1,
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        let value = String(text[range])
        return value.range(of: #"^[0-9]+(?:\.[0-9]+){1,3}$"#, options: .regularExpression) != nil ? value : nil
    }

    private func checkGitHubRelease(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            let releases: [GitHubLatestRelease]
            if let response = try? JSONDecoder().decode(GitHubLatestRelease.self, from: data) {
                releases = [response]
            } else {
                releases = try JSONDecoder().decode([GitHubLatestRelease].self, from: data)
            }
            let compatible = releases.filter { release in
                guard release.draft != true else { return false }
                guard provider.includePrerelease == true || release.prerelease != true else { return false }
                guard githubVersion(for: release, provider: provider) != nil else { return false }
                let channel = releaseChannel(for: release, provider: provider)
                return ReleaseChannelPolicy.allows(
                    candidate: channel,
                    for: application.releaseChannel,
                    allowPrereleaseForStable: allowPrereleaseForStable
                )
            }
            guard let response = compatible.max(by: {
                guard let lhs = githubVersion(for: $0, provider: provider),
                      let rhs = githubVersion(for: $1, provider: provider) else { return false }
                return VersionComparator.compare(lhs, rhs) == .orderedAscending
            }) else {
                return failure(
                    application,
                    source: .githubReleases,
                    detail: String(localized: "GitHub returned no release compatible with the installed channel.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            guard let latestVersion = githubVersion(for: response, provider: provider) else {
                return failure(
                    application,
                    source: .githubReleases,
                    detail: String(localized: "GitHub returned releases, but none exposed a comparable product version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            var result = versionResult(
                application,
                latestVersion: latestVersion,
                source: .githubReleases,
                newerDetail: String(localized: "GitHub Releases reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds the latest GitHub release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseNotesURL: response.htmlURL ?? application.releaseNotesURL,
                releaseNotesSummary: response.body,
                releaseChannel: releaseChannel(for: response, provider: provider)
            )
            if result.availability == .updateAvailable {
                result.package = GitHubPackageSelection.package(version: latestVersion, assets: (response.assets ?? []).map {
                    .init(name: $0.name, url: $0.url, digest: $0.digest, size: $0.size)
                })
            }
            return result
        } catch {
            return failure(
                application,
                source: .githubReleases,
                detail: String(localized: "GitHub release check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func checkClaudeNativeChannel(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        guard application.bundleIdentifier == "direct-cli:claude-code",
              let channel = provider.channel, ["latest", "stable"].contains(channel),
              provider.url.absoluteString == "https://downloads.claude.ai/claude-code-releases/\(channel)" else {
            return failure(application, source: .jsonDocument,
                detail: String(localized: "Vendor release document check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale))
        }
        do {
            let data = try await fetch(provider.url)
            guard data.count <= 64,
                  let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  value.range(of: #"^[0-9]+(?:\.[0-9]+){2}$"#, options: .regularExpression) != nil else {
                return failure(application, source: .jsonDocument,
                    detail: String(localized: "Vendor release document check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale))
            }
            return versionResult(application, latestVersion: value, source: .jsonDocument,
                newerDetail: String(localized: "The vendor release document reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds the vendor release document.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: .stable)
        } catch {
            return failure(application, source: .jsonDocument,
                detail: String(localized: "Vendor release document check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)")
        }
    }

    private func checkElectronManifest(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            guard let feed = String(data: data, encoding: .utf8).flatMap(ElectronFeed.init) else {
                return failure(
                    application,
                    source: .electronManifest,
                    detail: String(localized: "The Electron manifest has no version field.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            let detected = ReleaseChannel.detect(version: feed.version)
            var newerDetail = String(localized: "The Electron release manifest reports a newer build.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            if let share = feed.stagingPercentage, share < 100 {
                newerDetail += " " + String(localized: "The publisher is releasing it gradually, so the app itself may not offer it yet.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            }
            var result = versionResult(
                application,
                latestVersion: feed.version,
                source: .electronManifest,
                newerDetail: newerDetail,
                currentDetail: String(localized: "The installed version matches or exceeds the Electron release manifest.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                // A feed can call itself stable and still carry a beta.
                releaseChannel: detected.isPrerelease ? detected : provider.releaseChannel ?? .stable
            )
            if result.availability == .updateAvailable {
                result.package = feed.package(relativeTo: provider.url)
                result.facts = ReleaseFacts(downloadBytes: result.package?.byteCount, publishedAt: feed.publishedAt)
            }
            return result
        } catch {
            return failure(
                application,
                source: .electronManifest,
                detail: String(localized: "Electron manifest check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    /// Google's Mac apps name their update channel in their own bundle. Returns nil when Google names
    /// no release, so the catalog source still gets its turn.
    private func checkGoogleUpdateService(_ application: InstalledApplication) async -> UpdateCheckResult? {
        guard application.teamIdentifier == GoogleUpdateService.teamIdentifier,
              application.versionProviders.first?.type == .homebrewCask,
              let info = ApplicationBundleMetadataReader.infoDictionary(at: URL(fileURLWithPath: application.path)),
              let channel = info["KSChannelID"] as? String else { return nil }
        let productID = info["KSProductID"] as? String ?? application.bundleIdentifier
        var request = URLRequest(url: GoogleUpdateService.endpoint)
        request.httpMethod = "POST"
        request.httpBody = GoogleUpdateService.requestBody(productID: productID, channel: channel)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("UpdateAtlas/0.1", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15
        guard let data = try? await fetchBounded(request: request, maximumBytes: Self.maximumResponseSize),
              let release = GoogleUpdateService.release(in: data, productID: productID) else { return nil }
        let vendorDetail = String(localized: "The app’s own updater offers this version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        var result = versionResult(application, latestVersion: release.version, source: .vendorUpdater,
                                   newerDetail: vendorDetail, currentDetail: vendorDetail, releaseChannel: .stable)
        if result.availability == .updateAvailable {
            result.package = release.package
            result.facts = ReleaseFacts(downloadBytes: release.package?.byteCount)
        }
        return result
    }

    private func checkVisualStudioCode(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            let response = try JSONDecoder().decode(VisualStudioCodeRelease.self, from: data)
            guard let latest = response.productVersion ?? response.name else {
                return failure(
                    application,
                    source: .visualStudioCode,
                    detail: String(localized: "The VS Code update service returned no product version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            return versionResult(
                application,
                latestVersion: latest,
                source: .visualStudioCode,
                newerDetail: String(localized: "Microsoft's VS Code update service reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds Microsoft's latest VS Code release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: provider.releaseChannel ?? ReleaseChannel(rawValue: provider.channel ?? "stable")
            )
        } catch {
            return failure(
                application,
                source: .visualStudioCode,
                detail: String(localized: "VS Code update check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func checkBlender(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            guard let html = String(data: data, encoding: .utf8),
                  let latest = firstMatch(
                    in: html,
                    pattern: #"blender-([0-9]+\.[0-9]+\.[0-9]+)-macos-(?:arm64|x64)\.dmg"#
                  ) else {
                return failure(
                    application,
                    source: .blenderDownloads,
                    detail: String(localized: "Blender's download page did not expose a macOS release version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            return versionResult(
                application,
                latestVersion: latest,
                source: .blenderDownloads,
                newerDetail: String(localized: "Blender's official download page reports a newer macOS release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds Blender's current macOS release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: provider.releaseChannel ?? .stable
            )
        } catch {
            return failure(
                application,
                source: .blenderDownloads,
                detail: String(localized: "Blender update check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func checkHomebrewCask(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        if application.bundleIdentifier == "Qisda.DDPM",
           provider.url.absoluteString != "https://formulae.brew.sh/api/cask/ddpm.json" {
            return failure(
                application, source: .homebrewCaskCatalog,
                detail: String(localized: "Dell's catalog source does not match the reviewed DDPM package.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
        do {
            let data = try await fetch(provider.url)
            let response = try JSONDecoder().decode(HomebrewCaskRelease.self, from: data)
            // Homebrew stops following a withdrawn cask, so its frozen version proves nothing.
            guard response.isWithdrawn != true else {
                return .sourcePending(
                    installedVersion: application.displayVersion,
                    detail: String(localized: "Homebrew did not return recent, matching official metadata for this item.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            let latest = response.version.split(separator: ",", maxSplits: 1).first.map(String.init)
            guard let latest, !latest.isEmpty, latest != "latest" else {
                return failure(
                    application,
                    source: .homebrewCaskCatalog,
                    detail: String(localized: "The Homebrew cask catalog returned no comparable version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            if application.bundleIdentifier == "com.google.android.studio" {
                return androidStudioCaskResult(application, latestVersion: latest)
            }
            if application.bundleIdentifier == "Qisda.DDPM" {
                return dellDDPMCaskResult(application, latestVersion: latest)
            }
            if ["com.google.GeminiMacOS", "com.google.antigravity", "com.google.antigravity-ide",
                "com.canva.affinity", "com.canva.CanvaDesktop"]
                .contains(application.bundleIdentifier),
               VersionComparator.isNewer(application.displayVersion, than: latest) {
                return .sourcePending(
                    installedVersion: application.displayVersion,
                    detail: String(localized: "The installed version is newer than the latest release the package manager offers; no update is shown.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            if response.updatesItself == true || application.componentInfo["SUFeedURL"] != nil
                || ElectronUpdateConfiguration.provider(forApplicationAt: application.path) != nil,
               let confirmed = await vendorAnswer(application, homebrewVersion: latest) {
                return confirmed
            }
            return versionResult(
                application,
                latestVersion: latest,
                source: .homebrewCaskCatalog,
                newerDetail: String(localized: "The Homebrew cask catalog reports a newer vendor release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds the version tracked by Homebrew Cask.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: provider.releaseChannel ?? .stable
            )
        } catch {
            return failure(
                application,
                source: .homebrewCaskCatalog,
                detail: String(localized: "Homebrew cask catalog check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    /// Homebrew follows a vendor's download page. For an app that updates itself, its own updater knows
    /// whether this Mac is offered the release, so Homebrew alone is a candidate and not an update.
    /// Returns nil when Homebrew's answer may be used as it is.
    private func vendorAnswer(_ application: InstalledApplication, homebrewVersion: String) async -> UpdateCheckResult? {
        guard Self.hasComparableVersion(application.displayVersion) else { return nil }
        let homebrewIsNewer = VersionComparator.isNewer(homebrewVersion, than: application.displayVersion)
        if let feed = application.componentInfo["SUFeedURL"].flatMap(URL.init(string:)), feed.scheme?.lowercased() == "https" {
            let result = await checkSparkle(application, feedURL: feed)
            if [.updateAvailable, .upToDate].contains(result.availability) {
                return result.availability == .upToDate && result.holdReason == nil && homebrewIsNewer
                    ? result.held(candidate: homebrewVersion, reason: .vendorNotOffering) : result
            }
        }
        if let provider = ElectronUpdateConfiguration.provider(forApplicationAt: application.path) {
            let result = await checkElectronManifest(application, provider: provider)
            if [.updateAvailable, .upToDate].contains(result.availability), result.latestVersion != nil {
                return result.availability == .upToDate && homebrewIsNewer
                    ? result.held(candidate: homebrewVersion, reason: .vendorNotOffering) : result
            }
        }
        guard homebrewIsNewer else { return nil }
        if let offered = vendorOffer(application.bundleIdentifier) {
            let available = VersionComparator.isNewer(offered, than: application.displayVersion)
            let result = UpdateCheckResult(
                availability: available ? .updateAvailable : .upToDate,
                installedVersion: application.displayVersion,
                latestVersion: available ? offered : application.displayVersion,
                checkedAt: Date(), source: .vendorUpdater,
                detail: String(localized: "The app’s own updater offers this version.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseNotesURL: application.releaseNotesURL)
            return available ? result : result.held(candidate: homebrewVersion, reason: .vendorNotOffering)
        }
        guard !evidence.showHomebrewOnlyReleases else { return nil }
        return UpdateCheckResult(availability: .sourcePending, installedVersion: application.displayVersion,
            latestVersion: nil, checkedAt: Date(), source: .homebrewCaskCatalog, detail: "",
            releaseNotesURL: application.releaseNotesURL)
            .held(candidate: homebrewVersion, reason: .homebrewOnly)
    }

    private func checkAndroidStudioReleasePage(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            guard let release = AndroidStudioOfficialReleaseParser.latestStable(from: data) else {
                return failure(
                    application, source: .androidStudioOfficial,
                    detail: String(localized: "Google's Android Studio stable release page did not contain a comparable version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            if release.patch != nil,
               VersionComparator.isSame(release.version, application.displayVersion) {
                return .sourcePending(
                    installedVersion: application.displayVersion,
                    detail: String(localized: "Google lists a patch within the installed Android Studio release family, but the bundle does not expose a comparable patch number.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            return versionResult(
                application,
                latestVersion: release.version,
                source: .androidStudioOfficial,
                newerDetail: String(localized: "Google's Android Studio stable release page reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed Android Studio release matches or exceeds Google's stable release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: .stable
            )
        } catch {
            return failure(
                application, source: .androidStudioOfficial,
                detail: String(localized: "Android Studio official release check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func androidStudioCaskResult(
        _ application: InstalledApplication,
        latestVersion: String
    ) -> UpdateCheckResult {
        guard let cask = AndroidStudioCaskVersion(latestVersion),
              let installed = AndroidStudioCaskVersion(application.displayVersion) else {
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "The Homebrew Android Studio version could not be compared with the installed release family.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
        switch VersionComparator.compare(cask.releaseFamily, installed.releaseFamily) {
        case .orderedAscending:
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "Homebrew is tracking an older Android Studio release; it cannot confirm the installed release is current.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        case .orderedSame where cask.packageRevision != nil:
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "Homebrew's extra Android Studio package revision is not comparable with the installed IDE release version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        case .orderedSame, .orderedDescending:
            return versionResult(
                application,
                latestVersion: cask.releaseFamily,
                source: .homebrewCaskCatalog,
                newerDetail: String(localized: "Homebrew tracks a newer Android Studio release family.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed Android Studio release matches Homebrew's tracked release family.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: .stable
            )
        }
    }

    private func dellDDPMCaskResult(
        _ application: InstalledApplication,
        latestVersion: String
    ) -> UpdateCheckResult {
        // Dell's app reports e.g. 2.3.0.0023 while the cask may report
        // 2.3.0.2004. Those fourth components are not interchangeable.
        guard let tracked = DellDDPMVersion(latestVersion),
              let installed = DellDDPMVersion(application.displayVersion) else {
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "Dell's installed and catalog versions could not be safely compared.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
        guard VersionComparator.isNewer(tracked.releaseFamily, than: installed.releaseFamily) else {
            return .sourcePending(
                installedVersion: application.displayVersion,
                detail: String(localized: "Dell's catalog uses a different package revision; only a newer software release family proves an update.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
        return versionResult(
            application,
            latestVersion: tracked.releaseFamily,
            source: .homebrewCaskCatalog,
            newerDetail: String(localized: "Homebrew tracks a newer Dell software release family.", bundle: AppL10n.bundle, locale: AppL10n.locale),
            currentDetail: String(localized: "Dell's installed software matches the tracked release family.", bundle: AppL10n.bundle, locale: AppL10n.locale),
            releaseChannel: .stable
        )
    }

    private func checkCanonSupportRelease(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        // Canon assigns a new issue URL per release; this page proves a release
        // exists, but matching it cannot prove that no newer issue exists.
        guard application.bundleIdentifier == "jp.co.canon.ij.scanutility2",
              provider.url.absoluteString == "https://asia.canon/en/support/0200660310/" else {
            return failure(
                application, source: .canonSupport,
                detail: String(localized: "Canon's update source does not match the verified utility page.", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
        }
        do {
            let data = try await fetch(provider.url)
            guard let html = String(data: data, encoding: .utf8),
                  let published = firstMatch(
                    in: html,
                    pattern: #"IJ\s+Scan\s+Utility\s*2\s+Ver\.?\s*([0-9]+(?:\.[0-9]+){1,3})\s*\(Mac\)"#
                  ) else {
                return failure(
                    application, source: .canonSupport,
                    detail: String(localized: "Canon's utility page did not contain a comparable macOS software version.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            guard VersionComparator.isNewer(published, than: application.displayVersion) else {
                return .sourcePending(
                    installedVersion: application.displayVersion,
                    detail: String(localized: "The installed Canon utility is not older than this published release, but this fixed page cannot prove it is the latest release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            return versionResult(
                application,
                latestVersion: published,
                source: .canonSupport,
                newerDetail: String(localized: "Canon's official support page confirms a newer IJ Scan Utility2 release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed Canon utility matches this published release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: .stable
            )
        } catch {
            return failure(
                application, source: .canonSupport,
                detail: String(localized: "Canon support page check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    /// Resolves a real product page, matching bundle identity rather than the first search result.
    func appStorePage(for application: InstalledApplication) async throws -> URL {
        guard application.mechanism == .appStore else { throw URLError(.unsupportedURL) }
        if let page = AppStoreDestination.validatedPage(application.updateCheck.releaseNotesURL) { return page }
        guard let provider = application.versionProviders.first(where: { $0.type == .appleAppStoreLookup }),
              provider.url.scheme == "https", provider.url.host == "itunes.apple.com", provider.url.path == "/lookup" else {
            throw URLError(.unsupportedURL)
        }
        guard let release = try await appStoreRelease(of: application, at: provider.url),
              let page = AppStoreDestination.validatedPage(release.trackViewURL) else { throw URLError(.resourceUnavailable) }
        return page
    }

    /// Asks the other countries only when a store answered and does not sell the app, or has no such country.
    private func appStoreRelease(of application: InstalledApplication, at url: URL) async throws -> AppStoreLookupResponse.Release? {
        var refusals = 0
        for lookup in AppStoreCountry.lookups(from: url) {
            do {
                let response = try JSONDecoder().decode(AppStoreLookupResponse.self, from: await fetch(lookup))
                if let release = response.results.first(where: {
                    $0.bundleIdentifier == application.bundleIdentifier && $0.version?.isEmpty == false
                }) { return release }
            } catch let error as URLError where error.code == .badServerResponse {
                // One refusal can be an unknown country; a second one means that the service refuses this Mac.
                refusals += 1
                if refusals > 1 { throw error }
            }
        }
        return nil
    }

    private func checkAppStore(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let release = try await appStoreRelease(of: application, at: provider.url)
            guard let latest = release?.version else {
                return failure(
                    application,
                    source: .appStore,
                    detail: String(localized: "The App Store lookup returned no matching application release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            // Only a Mac-only product, or an iPad app running on this Mac, is described by the lookup.
            if release?.kind != "mac-software", !Self.isWrappedMobileApplication(at: application.path) {
                return await checkAppStoreMacPage(application, productPage: release?.trackViewURL,
                                                  mobileVersion: latest, provider: provider)
            }
            return versionResult(
                application,
                latestVersion: latest,
                source: .appStore,
                newerDetail: String(localized: "The App Store storefront reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds the App Store storefront release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseNotesURL: AppStoreDestination.validatedPage(release?.trackViewURL),
                releaseNotesSummary: release?.releaseNotes,
                releaseChannel: provider.releaseChannel ?? .stable
            )
        } catch {
            return failure(
                application,
                source: .appStore,
                detail: String(localized: "App Store version check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func checkAppStoreMacPage(_ application: InstalledApplication, productPage: URL?, mobileVersion: String,
                                      provider: CatalogVersionProvider) async -> UpdateCheckResult {
        let page = AppStoreDestination.validatedPage(productPage)
        let mobileIsNewer = VersionComparator.isNewer(mobileVersion, than: application.displayVersion)
        guard let url = AppStoreMacPage.url(for: page), let data = try? await fetch(url),
              let release = AppStoreMacPage.release(in: data) else {
            let result = UpdateCheckResult(availability: .sourcePending, installedVersion: application.displayVersion,
                latestVersion: nil, checkedAt: Date(), source: .appStore,
                detail: String(localized: "The App Store did not confirm a Mac version, so no comparison was made.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseNotesURL: page)
            return mobileIsNewer ? result.held(candidate: mobileVersion, reason: .otherPlatform) : result
        }
        let result = versionResult(
            application, latestVersion: release.version, source: .appStore,
            newerDetail: String(localized: "The App Store storefront reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
            currentDetail: String(localized: "The installed version matches or exceeds the App Store storefront release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
            releaseNotesURL: page, releaseNotesSummary: release.notes, releaseChannel: provider.releaseChannel ?? .stable)
        return result.availability == .upToDate && mobileIsNewer
            ? result.held(candidate: mobileVersion, reason: .otherPlatform) : result
    }

    private static func isWrappedMobileApplication(at path: String) -> Bool {
        ["/Wrapper", "/WrappedBundle"].contains { FileManager.default.fileExists(atPath: path + $0) }
    }

    private func checkJSONVersion(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            let document = try JSONSerialization.jsonObject(with: data)
            let keyPath = provider.channel ?? "version"
            guard let latest = jsonValue(at: keyPath, in: document) else {
                return failure(
                    application,
                    source: .jsonDocument,
                    detail: String(localized: "The vendor JSON document has no comparable value at", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(keyPath)."
                )
            }
            return versionResult(
                application,
                latestVersion: latest,
                source: .jsonDocument,
                newerDetail: String(localized: "The vendor release document reports a newer release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed version matches or exceeds the vendor release document.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: provider.releaseChannel
            )
        } catch {
            return failure(
                application,
                source: .jsonDocument,
                detail: String(localized: "Vendor release document check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func checkVisualStudioMarketplace(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            let response = try JSONDecoder().decode(VisualStudioMarketplaceExtension.self, from: data)
            let target = provider.targetPlatform.flatMap {
                $0 == "universal" || $0 == "undefined" ? nil : $0
            }
            let allowPrerelease = provider.includePrerelease == true
            let compatible = response.versions.filter { version in
                (allowPrerelease || !version.isPrerelease)
                    && isCompatible(engine: version.engine, withHostVersion: provider.hostVersion)
            }
            let platformSpecific = target.map { wanted in
                compatible.filter { $0.targetPlatform == wanted }
            } ?? []
            let universal = compatible.filter { $0.targetPlatform == nil }
            let candidates = platformSpecific.isEmpty ? universal : platformSpecific
            guard let latest = candidates.max(by: {
                VersionComparator.compare($0.version, $1.version) == .orderedAscending
            })?.version else {
                return failure(
                    application,
                    source: .ideMarketplace,
                    detail: String(localized: "The Marketplace returned no release compatible with this IDE, platform, and channel.", bundle: AppL10n.bundle, locale: AppL10n.locale)
                )
            }
            return versionResult(
                application,
                latestVersion: latest,
                source: .ideMarketplace,
                newerDetail: String(localized: "VS Code Marketplace reports a compatible extension update.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "The installed extension matches the latest compatible Marketplace release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: provider.releaseChannel ?? application.releaseChannel
            )
        } catch {
            return failure(
                application,
                source: .ideMarketplace,
                detail: String(localized: "VS Code extension check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func checkMinecraftVersion(
        _ application: InstalledApplication,
        provider: CatalogVersionProvider
    ) async -> UpdateCheckResult {
        do {
            let data = try await fetch(provider.url)
            let manifest = try JSONDecoder().decode(MinecraftVersionManifest.self, from: data)
            let latest = provider.channel == "snapshot"
                ? manifest.latest.snapshot
                : manifest.latest.release
            return versionResult(
                application,
                latestVersion: latest,
                source: .minecraftVersionManifest,
                newerDetail: String(localized: "Mojang reports a newer Minecraft release, but Prism owns instance migration and mod compatibility is not verified.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                currentDetail: String(localized: "This instance matches or exceeds Mojang's latest release.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseChannel: provider.channel == "snapshot" ? .nightly : .stable
            )
        } catch {
            return failure(
                application,
                source: .minecraftVersionManifest,
                detail: String(localized: "Minecraft version check failed:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " \(error.localizedDescription)"
            )
        }
    }

    private func versionResult(
        _ application: InstalledApplication,
        latestVersion: String,
        source: UpdateCheckSource,
        newerDetail: String,
        currentDetail: String,
        releaseNotesURL: URL? = nil,
        releaseNotesSummary: String? = nil,
        releaseChannel: ReleaseChannel? = nil
    ) -> UpdateCheckResult {
        guard Self.hasComparableVersion(application.displayVersion) else {
            return unreadableInstalledVersion(application, source: source)
        }
        let candidateChannel = releaseChannel
            ?? ReleaseChannel.detect(version: latestVersion)
        let channelAllowed = ReleaseChannelPolicy.allows(
            candidate: candidateChannel,
            for: application.releaseChannel,
            allowPrereleaseForStable: allowPrereleaseForStable
        )
        let available = VersionComparator.isNewer(latestVersion, than: application.displayVersion)
        if available && !channelAllowed {
            return UpdateCheckResult(
                availability: .upToDate,
                installedVersion: application.displayVersion,
                latestVersion: nil,
                checkedAt: Date(),
                source: source,
                detail: String(localized: "A newer release exists on another channel, but this installation does not accept that channel.", bundle: AppL10n.bundle, locale: AppL10n.locale),
                releaseNotesURL: releaseNotesURL ?? application.releaseNotesURL,
                releaseNotesSummary: nil,
                releaseChannel: application.releaseChannel
            )
        }
        return UpdateCheckResult(
            availability: available ? .updateAvailable : .upToDate,
            installedVersion: application.displayVersion,
            latestVersion: latestVersion,
            checkedAt: Date(),
            source: source,
            detail: available ? newerDetail : currentDetail,
            releaseNotesURL: releaseNotesURL ?? application.releaseNotesURL,
            releaseNotesSummary: releaseNotesSummary,
            releaseChannel: candidateChannel
        )
    }

    /// A version without any digit ("", "Unknown" or its translation) cannot be compared;
    /// such an installation is never reported as current or outdated.
    static func hasComparableVersion(_ version: String) -> Bool {
        version.contains { $0.isASCII && $0.isNumber }
    }

    private func unreadableInstalledVersion(
        _ application: InstalledApplication,
        source: UpdateCheckSource
    ) -> UpdateCheckResult {
        UpdateCheckResult(
            availability: .sourcePending,
            installedVersion: application.displayVersion,
            latestVersion: nil,
            checkedAt: Date(),
            source: source,
            detail: String(localized: "The installed version could not be read, so it cannot be compared with the latest release.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        )
    }

    private var allowPrereleaseForStable: Bool {
        releasePolicyOverride ?? ReleaseChannelSettings.current(from: .standard)
    }

    private var evidence: UpdateEvidenceSettings { evidenceOverride ?? .current() }

    private func releaseChannel(
        for release: GitHubLatestRelease,
        provider: CatalogVersionProvider
    ) -> ReleaseChannel {
        if let explicit = provider.releaseChannel { return explicit }
        if release.prerelease == true {
            let detected = ReleaseChannel.detect(version: release.tagName)
            return detected.isPrerelease ? detected : .beta
        }
        return ReleaseChannel.detect(version: release.tagName)
    }

    private func githubVersion(
        for release: GitHubLatestRelease,
        provider: CatalogVersionProvider
    ) -> String? {
        if let prefix = provider.versionPrefix, !release.tagName.hasPrefix(prefix) {
            // Projects drop the "v" from their tags now and then; the number is still the version.
            guard prefix == "v", provider.versionRegex == nil,
                  release.tagName.first?.isNumber == true else { return nil }
            return release.tagName
        }
        if let pattern = provider.versionRegex {
            let source = [release.tagName, release.name].compactMap { $0 }.joined(separator: "\n")
            return firstMatch(in: source, pattern: pattern)
        }
        if let prefix = provider.versionPrefix {
            return String(release.tagName.dropFirst(prefix.count))
        }
        return release.tagName
    }

    private func firstMatch(in value: String, pattern: String) -> String? {
        guard let expression = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive]
        ) else { return nil }
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        guard let match = expression.firstMatch(in: value, range: range),
              match.numberOfRanges > 1,
              let capture = Range(match.range(at: 1), in: value) else { return nil }
        return String(value[capture])
    }

    private func jsonValue(at keyPath: String, in document: Any) -> String? {
        var current: Any = document
        for key in keyPath.split(separator: ".").map(String.init) {
            guard let dictionary = current as? [String: Any],
                  let next = dictionary[key] else { return nil }
            current = next
        }
        if let value = current as? String { return value }
        if let value = current as? NSNumber { return value.stringValue }
        return nil
    }

    private func isCompatible(engine: String?, withHostVersion hostVersion: String?) -> Bool {
        guard let engine, let hostVersion,
              let minimum = firstMatch(in: engine, pattern: #"([0-9]+(?:\.[0-9]+)+)"#) else {
            return true
        }
        return VersionComparator.compare(hostVersion, minimum) != .orderedAscending
    }

    private func fetch(_ url: URL) async throws -> Data {
        guard url.scheme?.lowercased() == "https" else {
            throw URLError(.appTransportSecurityRequiresSecureConnection)
        }

        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 15
        request.setValue("UpdateAtlas/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        do {
            return try await fetchBounded(request: request, maximumBytes: Self.maximumResponseSize)
        } catch let error as URLError where [
            .timedOut, .networkConnectionLost, .cannotConnectToHost
        ].contains(error.code) {
            return try await fetchBounded(request: request, maximumBytes: Self.maximumResponseSize)
        }
    }

    private func fetchBounded(request: URLRequest, maximumBytes: Int) async throws -> Data {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse,
              http.url?.scheme?.lowercased() == "https",
              (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        if http.expectedContentLength > Int64(maximumBytes) {
            throw URLError(.dataLengthExceedsMaximum)
        }
        var data = Data()
        if http.expectedContentLength > 0 {
            data.reserveCapacity(min(Int(http.expectedContentLength), maximumBytes))
        }
        for try await byte in bytes {
            data.append(byte)
            if data.count > maximumBytes {
                throw URLError(.dataLengthExceedsMaximum)
            }
        }
        return data
    }

    private static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 20
        return URLSession(configuration: configuration)
    }

    private func failure(
        _ application: InstalledApplication,
        source: UpdateCheckSource?,
        detail: String
    ) -> UpdateCheckResult {
        UpdateCheckResult(
            availability: .checkFailed,
            installedVersion: application.displayVersion,
            latestVersion: nil,
            checkedAt: Date(),
            source: source,
            detail: detail
        )
    }

    private static func chromeChannel(bundleIdentifier: String) -> String? {
        switch bundleIdentifier {
        case "com.google.Chrome": "stable"
        case "com.google.Chrome.beta": "beta"
        case "com.google.Chrome.dev": "dev"
        case "com.google.Chrome.canary": "canary"
        default: nil
        }
    }
}

enum VersionComparator {
    static func isNewer(_ candidate: String, than installed: String) -> Bool {
        compare(candidate, installed) == .orderedDescending
    }

    static func isSame(_ lhs: String, _ rhs: String) -> Bool {
        compare(lhs, rhs) == .orderedSame
    }

    /// Release numbers compare component by component, padding the shorter one with zeros,
    /// so "2.0" equals "2.0.0". A prerelease suffix ("-beta.1", "rc1", "b2") sorts below the
    /// same release; any other suffix, such as a build number, keeps numeric text ordering.
    static func compare(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = normalized(lhs)
        let right = normalized(rhs)
        guard let leftVersion = ParsedVersion(left), let rightVersion = ParsedVersion(right) else {
            return left.compare(right, options: [.numeric, .caseInsensitive])
        }
        let maxCount = max(leftVersion.components.count, rightVersion.components.count)
        for index in 0..<maxCount {
            let result = compareNumber(
                index < leftVersion.components.count ? leftVersion.components[index] : "0",
                index < rightVersion.components.count ? rightVersion.components[index] : "0"
            )
            if result != .orderedSame { return result }
        }
        return compareSuffix(leftVersion.suffix, rightVersion.suffix)
    }

    private struct ParsedVersion {
        let components: [Substring]
        let suffix: Substring

        init?(_ text: String) {
            var components: [Substring] = []
            var index = text.startIndex
            while index < text.endIndex, text[index].isASCIIDigit {
                let start = index
                while index < text.endIndex, text[index].isASCIIDigit { index = text.index(after: index) }
                components.append(text[start..<index])
                let next = index < text.endIndex ? text.index(after: index) : index
                guard index < text.endIndex, text[index] == ".",
                      next < text.endIndex, text[next].isASCIIDigit else { break }
                index = next
            }
            guard !components.isEmpty else { return nil }
            self.components = components
            suffix = text[index...]
        }
    }

    private static func compareNumber(_ lhs: Substring, _ rhs: Substring) -> ComparisonResult {
        let left = lhs.drop { $0 == "0" }
        let right = rhs.drop { $0 == "0" }
        if left.count != right.count { return left.count < right.count ? .orderedAscending : .orderedDescending }
        if left == right { return .orderedSame }
        return left < right ? .orderedAscending : .orderedDescending
    }

    private static func compareSuffix(_ lhs: Substring, _ rhs: Substring) -> ComparisonResult {
        switch (prerelease(lhs), prerelease(rhs)) {
        case (nil, nil):
            return String(lhs).compare(String(rhs), options: [.numeric, .caseInsensitive])
        case (.some, nil):
            return .orderedAscending
        case (nil, .some):
            return .orderedDescending
        case let (.some(left), .some(right)):
            if left.rank != right.rank { return left.rank < right.rank ? .orderedAscending : .orderedDescending }
            return left.rest.compare(right.rest, options: [.numeric, .caseInsensitive])
        }
    }

    /// Recognises "-beta.1", ".rc2", "b3" or " Alpha" and ranks dev < alpha < beta < preview < rc.
    private static func prerelease(_ suffix: Substring) -> (rank: Int, rest: String)? {
        let tag = suffix.drop { "-._~ ".contains($0) }.lowercased()
        let words = [("dev", 0), ("alpha", 1), ("beta", 2), ("preview", 3), ("pre", 3), ("rc", 4)]
        for (word, rank) in words where tag.hasPrefix(word) {
            return (rank, String(tag.dropFirst(word.count)).trimmingCharacters(in: CharacterSet(charactersIn: "-._~ ")))
        }
        let rest = tag.dropFirst()
        if let letter = tag.first, letter == "a" || letter == "b", rest.first?.isASCIIDigit == true {
            return (letter == "a" ? 1 : 2, String(rest))
        }
        return nil
    }

    private static func normalized(_ version: String) -> String {
        var normalized = version.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["release-", "version-", "ver-"] where normalized.lowercased().hasPrefix(prefix) {
            normalized.removeFirst(prefix.count)
            break
        }
        if normalized.count > 1,
           normalized.first?.lowercased() == "v",
           normalized.dropFirst().first?.isNumber == true {
            return String(normalized.dropFirst())
        }
        return normalized
    }
}

private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}

struct AndroidStudioCaskVersion {
    let releaseFamily: String
    let packageRevision: String?

    init?(_ rawVersion: String) {
        let version = rawVersion.split(separator: ",", maxSplits: 1).first.map(String.init) ?? ""
        let components = version.split(separator: ".")
        guard (3...4).contains(components.count),
              components.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }),
              components[0].count == 4 else { return nil }
        releaseFamily = components.prefix(3).joined(separator: ".")
        packageRevision = components.count == 4 ? String(components[3]) : nil
    }
}

struct DellDDPMVersion {
    let releaseFamily: String

    init?(_ rawVersion: String) {
        let components = rawVersion.split(separator: ".")
        guard (3...4).contains(components.count),
              components.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        releaseFamily = components.prefix(3).joined(separator: ".")
    }
}

enum AndroidStudioOfficialReleaseParser {
    static func latestStable(from data: Data) -> (version: String, patch: Int?)? {
        guard let html = String(data: data, encoding: .utf8),
              let expression = try? NSRegularExpression(
                pattern: #"<h2\b[^>]*>\s*Download Android Studio[^<]{1,120}\|\s*([0-9]{4}\.[0-9]+\.[0-9]+)(?:\s+Patch\s+([0-9]+))?\s*</h2>"#,
                options: [.caseInsensitive]
              ),
              let match = expression.firstMatch(
                in: html, range: NSRange(html.startIndex..<html.endIndex, in: html)
              ),
              let versionRange = Range(match.range(at: 1), in: html) else { return nil }
        let patch = Range(match.range(at: 2), in: html).flatMap { Int(html[$0]) }
        return (String(html[versionRange]), patch)
    }
}

private struct MinecraftVersionManifest: Decodable {
    struct Latest: Decodable {
        let release: String
        let snapshot: String
    }

    let latest: Latest
}

struct SparkleRelease: Equatable, Sendable {
    let buildVersion: String
    let displayVersion: String
    let channel: ReleaseChannel
    let requirements: SparkleRequirements
    let releaseNotesURL: URL?
    let facts: ReleaseFacts?

    init(
        buildVersion: String,
        displayVersion: String,
        channel: ReleaseChannel = .stable,
        requirements: SparkleRequirements = SparkleRequirements(),
        releaseNotesURL: URL? = nil,
        facts: ReleaseFacts? = nil
    ) {
        self.buildVersion = buildVersion
        self.displayVersion = displayVersion
        self.channel = channel
        self.requirements = requirements
        self.releaseNotesURL = releaseNotesURL
        self.facts = facts
    }
}

/// What the publisher states a release needs. Sparkle hides unsuitable releases, so we do too.
struct SparkleRequirements: Equatable, Sendable {
    var minimumSystem: String?
    var maximumSystem: String?
    var hardware: String?
    var platform: String?

    func allow(_ mac: MacEnvironment) -> Bool {
        if let platform, !["macos", "osx", "mac"].contains(platform.lowercased()) { return false }
        if let minimumSystem, VersionComparator.compare(mac.system, minimumSystem) == .orderedAscending { return false }
        if let maximumSystem, VersionComparator.compare(mac.system, maximumSystem) == .orderedDescending { return false }
        if let hardware, hardware.lowercased().contains("arm64"), !mac.isAppleSilicon { return false }
        return true
    }
}

struct MacEnvironment: Equatable, Sendable {
    let system: String
    let isAppleSilicon: Bool

    static var current: MacEnvironment {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let silicon = true
        #else
        let silicon = false
        #endif
        return MacEnvironment(system: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)",
                              isAppleSilicon: silicon)
    }
}

final class SparkleAppcastParser: NSObject, XMLParserDelegate {
    struct ParsedAppcast {
        let itemCount: Int
        let latestRelease: SparkleRelease?
        /// A release in the accepted channel that is newer than `latestRelease` but not for this Mac.
        let incompatibleRelease: SparkleRelease?
    }

    private var releases: [SparkleRelease] = []
    private var itemCount = 0
    private var sawRSS = false
    private var sawChannel = false
    private var insideItem = false
    private var currentElement = ""
    private var currentText = ""
    private var buildVersion: String?
    private var displayVersion: String?
    private var channel: String?
    private var requirements = SparkleRequirements()
    private var facts = ReleaseFacts()
    private var notesURL: URL?
    private var insideDeltas = false

    static func latestRelease(
        in data: Data,
        desiredChannel: ReleaseChannel = .stable,
        allowPrereleaseForStable: Bool = false
    ) -> SparkleRelease? {
        parse(
            in: data,
            desiredChannel: desiredChannel,
            allowPrereleaseForStable: allowPrereleaseForStable
        )?.latestRelease
    }

    static func parse(
        in data: Data,
        desiredChannel: ReleaseChannel = .stable,
        allowPrereleaseForStable: Bool = false,
        mac: MacEnvironment = .current
    ) -> ParsedAppcast? {
        let delegate = SparkleAppcastParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), delegate.sawRSS, delegate.sawChannel else { return nil }
        let accepted = delegate.releases.filter {
            ReleaseChannelPolicy.allows(
                candidate: $0.channel,
                for: desiredChannel,
                allowPrereleaseForStable: allowPrereleaseForStable
            )
        }
        let isOlder: (SparkleRelease, SparkleRelease) -> Bool = {
            VersionComparator.compare($0.buildVersion, $1.buildVersion) == .orderedAscending
        }
        let latestRelease = accepted.filter { $0.requirements.allow(mac) }.max(by: isOlder)
        let blocked = accepted.filter { !$0.requirements.allow(mac) }.max(by: isOlder)
        let isBlockedNewer = blocked.map { blocked in latestRelease.map { isOlder($0, blocked) } ?? true } ?? false
        return ParsedAppcast(itemCount: delegate.itemCount, latestRelease: latestRelease,
                             incompatibleRelease: isBlockedNewer ? blocked : nil)
    }

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        currentElement = elementName
        currentText = ""

        if localName(elementName) == "rss" { sawRSS = true }
        if localName(elementName) == "channel" { sawChannel = true }
        if localName(elementName) == "item" {
            itemCount += 1
            insideItem = true
            buildVersion = nil
            displayVersion = nil
            channel = nil
            requirements = SparkleRequirements()
            facts = ReleaseFacts()
            notesURL = nil
            insideDeltas = false
        } else if insideItem, localName(elementName) == "deltas" {
            insideDeltas = true
        } else if insideItem, !insideDeltas, localName(elementName) == "enclosure" {
            requirements.platform = attributeDict["sparkle:os"] ?? requirements.platform
            facts.downloadBytes = attributeDict["length"].flatMap { Int64($0) }.flatMap { $0 > 0 ? $0 : nil }
            buildVersion = attributeDict["sparkle:version"]
                ?? attributeDict.first(where: { localName($0.key) == "version" })?.value
                ?? buildVersion
            displayVersion = attributeDict["sparkle:shortVersionString"]
                ?? attributeDict.first(where: { localName($0.key) == "shortVersionString" })?.value
                ?? displayVersion
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        guard insideItem else { return }
        let value = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch localName(elementName) {
        case "version" where !value.isEmpty:
            buildVersion = value
        case "shortVersionString" where !value.isEmpty:
            displayVersion = value
        case "channel" where !value.isEmpty:
            channel = value
        case "deltas":
            insideDeltas = false
        case "minimumSystemVersion" where !value.isEmpty:
            requirements.minimumSystem = value
            facts.minimumSystem = value
        case "maximumSystemVersion" where !value.isEmpty:
            requirements.maximumSystem = value
        case "hardwareRequirements" where !value.isEmpty:
            requirements.hardware = value
        case "releaseNotesLink" where value.hasPrefix("https://"):
            notesURL = URL(string: value)
        case "pubDate" where !value.isEmpty:
            facts.publishedAt = Self.publicationDate(value)
        case "item":
            if let buildVersion,
               !buildVersion.isEmpty {
                releases.append(
                    SparkleRelease(
                        buildVersion: buildVersion,
                        displayVersion: displayVersion ?? buildVersion,
                        channel: ReleaseChannel(rawValue: channel ?? "stable"),
                        requirements: requirements,
                        releaseNotesURL: notesURL,
                        facts: facts.isEmpty ? nil : facts
                    )
                )
            }
            insideItem = false
        default:
            break
        }
        currentText = ""
    }

    private static func publicationDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz", "dd MMM yyyy HH:mm:ss Z"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }

    private func localName(_ value: String) -> String {
        String(value.split(separator: ":").last ?? Substring(value))
    }
}

private struct ChromeReleaseResponse: Decodable {
    let releases: [ChromeRelease]
}

private struct ChromeRelease: Decodable {
    let version: String
    let fraction: Double
}

private struct GitHubLatestRelease: Decodable {
    let tagName: String
    let name: String?
    let htmlURL: URL?
    let body: String?
    let prerelease: Bool?
    let draft: Bool?
    let assets: [Asset]?

    struct Asset: Decodable {
        let name: String
        let url: URL
        let digest: String?
        let size: Int64?

        enum CodingKeys: String, CodingKey {
            case name, digest, size
            case url = "browser_download_url"
        }
    }

    enum CodingKeys: String, CodingKey {
        case assets
        case tagName = "tag_name"
        case name
        case htmlURL = "html_url"
        case body
        case prerelease
        case draft
    }
}

private struct VisualStudioCodeRelease: Decodable {
    let name: String?
    let productVersion: String?
}

private struct HomebrewCaskRelease: Decodable {
    let version: String
    let updatesItself: Bool?
    let isWithdrawn: Bool?

    enum CodingKeys: String, CodingKey {
        case version
        case isWithdrawn = "disabled"
        case updatesItself = "auto_updates"
    }
}

private struct AppStoreLookupResponse: Decodable {
    struct Release: Decodable {
        let bundleIdentifier: String?
        let version: String?
        let releaseNotes: String?
        let trackViewURL: URL?
        let kind: String?

        enum CodingKeys: String, CodingKey {
            case kind
            case bundleIdentifier = "bundleId"
            case version
            case releaseNotes
            case trackViewURL = "trackViewUrl"
        }
    }

    let results: [Release]
}

private struct VisualStudioMarketplaceExtension: Decodable {
    struct Version: Decodable {
        struct Property: Decodable {
            let key: String
            let value: String
        }

        let version: String
        let targetPlatform: String?
        let properties: [Property]?

        var isPrerelease: Bool {
            property("Microsoft.VisualStudio.Code.PreRelease") == "true"
        }

        var engine: String? {
            property("Microsoft.VisualStudio.Code.Engine")
        }

        private func property(_ key: String) -> String? {
            properties?.first(where: { $0.key == key })?.value
        }
    }

    let versions: [Version]
}
