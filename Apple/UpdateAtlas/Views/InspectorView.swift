import SwiftUI

/// Why an update is reported, or why it is not, as steps the user can check.
struct InspectorView: View {
    @ObservedObject private var directUpdater = DirectUpdateService.shared
    @ObservedObject var viewModel: AppInventoryViewModel
    @Environment(\.locale) private var locale
    @AppStorage("inspectorTechnicalDetailsExpanded") private var isTechnicalDetailsExpanded = false

    var body: some View {
        Group {
            if let application = viewModel.selectedApplication {
                Form {
                    Section { identity(application) }
                    // An update comes first; otherwise the question is what this item is.
                    if application.updateCheck.availability == .updateAvailable {
                        updateSections(application)
                        personalSections(application)
                    } else {
                        personalSections(application)
                        updateSections(application)
                    }
                    Section {
                        DisclosureGroup("Technical Details", isExpanded: $isTechnicalDetailsExpanded) {
                            VStack(alignment: .leading, spacing: 10) {
                                metadata(application)
                                technicalFields(application)
                                history(application)
                                if !application.notes.isEmpty { notes(application) }
                                coverage(application)
                                confidence(application)
                                evidence(application)
                            }
                            .padding(.top, 6)
                        }
                    }
                }
                .formStyle(.grouped)
                .id(application.id)
            } else {
                Color.clear
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppL10n.text("Details"))
    }

    @ViewBuilder
    private func updateSections(_ application: InstalledApplication) -> some View {
        Section {
            ForEach(EvidenceStep.steps(for: application)) { EvidenceStepRow(step: $0) }
        }
        whatsNew(application)
        Section { actions(application) }
    }

    @ViewBuilder
    private func personalSections(_ application: InstalledApplication) -> some View {
        LocalFactsSection(application: application)
        NoteSection(application: application, viewModel: viewModel)
    }

    private func favoriteButton(_ application: InstalledApplication) -> some View {
        let isFavorite = viewModel.isFavorite(application)
        let title = isFavorite ? AppL10n.text("Remove from Favorites") : AppL10n.text("Add to Favorites")
        return Button { viewModel.toggleFavorite(application) } label: {
            Label(title, systemImage: isFavorite ? "star.fill" : "star").labelStyle(.iconOnly)
                .foregroundStyle(isFavorite ? AnyShapeStyle(.yellow) : AnyShapeStyle(.secondary))
        }
        .buttonStyle(.borderless)
        .help(title)
    }

    private func identity(_ application: InstalledApplication) -> some View {
        HStack(spacing: 12) {
            ApplicationIcon(application: application, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(application.name).font(.title3.weight(.semibold)).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                verdict(application)
                if application.inventoryReleaseChannel != "notApplicable", application.releaseChannel.kind != .stable {
                    ChannelBadge(channel: application.releaseChannel)
                }
            }
            Spacer(minLength: 0)
            favoriteButton(application)
            links(application)
        }
    }

    private func verdict(_ application: InstalledApplication) -> some View {
        let status = ItemStatus(application)
        return HStack(spacing: 5) {
            if let symbol = status.symbolName { Image(systemName: symbol).foregroundStyle(status.tone.color) }
            Text(status.verdict).foregroundStyle(.secondary)
        }
        .font(.callout)
    }

    @ViewBuilder
    private func whatsNew(_ application: InstalledApplication) -> some View {
        let managed = viewModel.managedUpdateCount(for: application)
        if managed > 0 {
            Section {
                Label(AppL10n.plural("%lld managed updates", singular: "%lld managed update", count: managed),
                      systemImage: "arrow.down.circle.fill")
            }
        }
        if application.updateCheck.availability == .updateAvailable,
           let summary = application.updateCheck.releaseNotesSummary?.trimmingCharacters(in: .whitespacesAndNewlines),
           !summary.isEmpty {
            Section("What’s New") {
                Text(summary).font(.callout).lineLimit(8).textSelection(.enabled)
            }
        }
    }

    private func coverage(_ application: InstalledApplication) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mechanism Status")
                .font(.caption)
                .foregroundStyle(.secondary)
            StatusLabel(status: application.status)
            Text(statusExplanation(application.status))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func metadata(_ application: InstalledApplication) -> some View {
        Group {
            InspectorField(label: "Type", value: application.kind.title)
            if let facts = application.discovery {
                InspectorField(label: "Discovery Source", value: facts.sourceTitle)
                if let platform = facts.platform { InspectorField(label: "Platform", value: platform) }
                if let state = facts.stateTitle { InspectorField(label: "Container State", value: state) }
                if let version = facts.manifestVersion { InspectorField(label: "Manifest Version", value: version) }
            }
            if let gamePlatform = application.gamePlatform {
                InspectorField(label: "Game Platform", value: gamePlatform.title)
            }
            InspectorField(label: "Installed Version", value: application.versionLabel)
            if application.inventoryReleaseChannel != "notApplicable" {
                InspectorField(label: "Release Channel", value: application.releaseChannel.title)
            }
            if let managerName = application.parentManagerName {
                InspectorField(label: "Parent Manager", value: managerName)
            }
            InspectorField(
                label: "Open Source",
                value: application.isOpenSource.map {
                    $0 ? String(localized: "Yes", bundle: AppL10n.bundle, locale: AppL10n.locale) : String(localized: "No", bundle: AppL10n.bundle, locale: AppL10n.locale)
                } ?? String(localized: "Unknown", bundle: AppL10n.bundle, locale: AppL10n.locale)
            )
            InspectorField(label: "Update Mechanism", value: application.mechanismName)
            InspectorField(
                label: [.application, .gameClient, .game].contains(application.kind)
                    ? "Bundle Identifier"
                    : "Package Identifier",
                value: application.bundleIdentifier
            )
            if !application.path.isEmpty {
                LabeledContent("Install Location") {
                    Button(application.packageProvenance?.installLocation ?? application.path) {
                        viewModel.showInFinder(application)
                    }
                    .buttonStyle(.link)
                    .multilineTextAlignment(.trailing)
                    .help("Show in Finder")
                    .disabled(!application.existsOnDisk)
                }
            }
            if let provenance = application.packageProvenance {
                InspectorField(label: "Package Manager", value: provenance.manager.title)
                if let environment = provenance.environmentLabel {
                    InspectorField(label: "Environment", value: environment)
                }
            }
        }
    }

    @ViewBuilder
    private func technicalFields(_ application: InstalledApplication) -> some View {
        let facts = application.discovery
        if facts?.service != nil || facts?.imageID != nil
            || application.packageProvenance != nil || application.catalogEntryID != nil {
            Group {
                if let service = facts?.service { InspectorField(label: "Compose Service", value: service) }
                if let image = facts?.imageID { InspectorField(label: "Image Identity", value: image) }
                if let provenance = application.packageProvenance {
                    InspectorField(label: "Manager Path", value: provenance.managerExecutablePath)
                }
                if let catalogEntryID = application.catalogEntryID {
                    InspectorField(label: "Catalog Rule", value: catalogEntryID)
                }
            }
        }
    }

    private func confidence(_ application: InstalledApplication) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Confidence") {
                Gauge(value: Double(application.confidence.rawValue), in: 0...5) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity).tint(.green).frame(width: 70).accessibilityHidden(true)
                Text(application.confidence.title)
            }
            Text("Based on bundle metadata, signing identity, path, and catalog evidence.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func history(_ application: InstalledApplication) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Installation & Update History")
                .font(.subheadline.weight(.semibold))
            let events = viewModel.historyEvents(for: application.id)
            if events.isEmpty {
                Text("No observed changes yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(events) { event in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.kind == .newlyDetected
                            ? String(localized: "New software detected", bundle: AppL10n.bundle, locale: locale)
                            : event.kind == .reappeared
                                ? String(localized: "Software detected again", bundle: AppL10n.bundle, locale: locale)
                                : String(localized: "Installed version changed", bundle: AppL10n.bundle, locale: locale))
                            .font(.callout.weight(.medium))
                        if event.kind == .versionChanged {
                            Text(verbatim: "\(event.previousVersion ?? "?") → \(event.version ?? "?")")
                                .font(.caption)
                        } else if let version = event.version {
                            Text(version).font(.caption)
                        }
                        Text(event.observedAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(locale)))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func evidence(_ application: InstalledApplication) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Detection Evidence")
                .font(.subheadline.weight(.semibold))
            ForEach(application.evidence) { item in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: item.level == .warning ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(item.level.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.callout.weight(.medium))
                        Text(item.detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    private func notes(_ application: InstalledApplication) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Notes")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(application.notes)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func actions(_ application: InstalledApplication) -> some View {
        let isAvailable = application.updateCheck.availability == .updateAvailable
        let isSkipped = isAvailable && SkippedVersions.contains(application)
        VStack(alignment: .leading, spacing: 10) {
            if directUpdater.activeApplicationID == application.id, let status = directUpdater.managerStatus {
                HStack { ProgressView().controlSize(.small); Text(status) }
                explanation(AppL10n.text("Keep Update Atlas open until the manager finishes."))
            }
            if let step = UpdateStep(for: application, in: viewModel) {
                explanation(step.explanation(for: application))
                UpdateActionButton(application: application, viewModel: viewModel, fillsWidth: true)
            } else if ManagerUpdatePolicy.offersInlineUpdate(for: application)
                        || ManagerUpdatePolicy.action(for: application) == .microsoftAutoUpdateConfirmation {
                wide(AppL10n.text("Check and update…")) { viewModel.requestUpdate(application) }
                    .disabled(viewModel.isScanning || directUpdater.activeApplicationID != nil)
            }
            if isSkipped {
                wide(AppL10n.text("Show again")) { viewModel.restoreSkippedVersion(of: application) }
            } else if isAvailable {
                wide(AppL10n.text("Skip this version")) { viewModel.skipVersion(of: application) }
            }
            if isAvailable {
                if let url = FalseUpdateReport.url(for: application) {
                    wide(AppL10n.text("Report a false update")) { viewModel.openURL(url) }
                        .help(AppL10n.text("Opens a GitHub form with this item’s name, versions and source filled in. You decide whether to post it."))
                }
            } else {
                if application.path.hasSuffix(".app") {
                    wide(String(format: AppL10n.text("Open %@"), application.name)) { viewModel.openApplication(application) }
                        .disabled(!application.existsOnDisk || directUpdater.activeApplicationID == application.id)
                }
                wide(AppL10n.text("Show in Finder")) { viewModel.showInFinder(application) }
                    .disabled(!application.existsOnDisk)
                removal(application)
            }
        }
        .controlSize(.large)
    }

    /// Only an installation that nothing else manages can be moved to the Trash here.
    @ViewBuilder
    private func removal(_ application: InstalledApplication) -> some View {
        switch RemovalPolicy(for: application) {
        case .moveToTrash:
            wide(AppL10n.text("Move to Trash…")) { viewModel.requestRemoval(of: application) }
                .disabled(viewModel.isScanning || viewModel.isRemoving || directUpdater.activeApplicationID != nil)
        case .homebrew(let command):
            explanation(AppL10n.text("Homebrew installed this app. Remove it with Homebrew, so that its records stay correct."))
            wide(AppL10n.text("Copy remove command")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
            }
            .help(command)
        case .manager(let name):
            explanation(String(format: AppL10n.text("To remove it, use %@."), name))
        case nil: EmptyView()
        }
    }

    private func wide(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: .infinity) }.buttonStyle(.bordered)
    }

    private func explanation(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func links(_ application: InstalledApplication) -> some View {
        Menu {
            if application.path.hasSuffix(".app") {
                Button("Open Application") { viewModel.openApplication(application) }
                    .disabled(!application.existsOnDisk || directUpdater.activeApplicationID == application.id)
            }
            Button("Show in Finder") { viewModel.showInFinder(application) }.disabled(!application.existsOnDisk)
            if viewModel.managerApplicationURL(for: application) != nil {
                Button(String(format: AppL10n.text("Open %@"), application.parentManagerName ?? application.name)) {
                    viewModel.openManager(for: application)
                }
                .disabled(directUpdater.activeApplicationID == application.id)
            }
            if application.updateCheck.availability == .updateAvailable, RemovalPolicy(for: application) == .moveToTrash {
                Button(AppL10n.text("Move to Trash…")) { viewModel.requestRemoval(of: application) }
                    .disabled(viewModel.isScanning || viewModel.isRemoving || directUpdater.activeApplicationID != nil)
            }
            if application.mechanism == .appStore {
                Button("Open App Store Page") { viewModel.openAppStore(for: application) }
            }
            Divider()
            if application.vendorURL != nil {
                Button("Open Website") { viewModel.openVendorWebsite(application) }
            }
            if let url = application.updateCheck.releaseNotesURL ?? application.releaseNotesURL {
                Button("View Version Changelog") { viewModel.openURL(url) }
            }
            if let url = application.sourceCodeURL {
                Button("Open Source Repository") { viewModel.openURL(url) }
            }
        } label: {
            Label(AppL10n.text("More"), systemImage: "ellipsis.circle").labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(AppL10n.text("More"))
    }

    private func statusExplanation(_ status: UpdateSupportStatus) -> String {
        switch status {
        case .supported: String(localized: "A known update mechanism can be monitored.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .managedExternally: String(localized: "Updates are owned by another application or by macOS.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .needsCatalog: String(localized: "The mechanism is visible, but its public update source still needs a catalog rule.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .unsupported: String(localized: "No supported update source was found. No freshness claim is made.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        case .checkFailed: String(localized: "The last update-source check failed and should be retried.", bundle: AppL10n.bundle, locale: AppL10n.locale)
        }
    }
}

private struct InspectorField: View {
    let label: LocalizedStringKey
    let value: String

    var body: some View {
        LabeledContent(label) {
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
    }
}
