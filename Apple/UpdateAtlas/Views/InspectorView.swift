import SwiftUI

/// One item: what it is and what the user wrote about it, or what its update would do.
/// How the update was checked is one click away.
struct InspectorView: View {
    @ObservedObject private var directUpdater = DirectUpdateService.shared
    @ObservedObject var viewModel: AppInventoryViewModel
    @Environment(\.locale) private var locale
    @AppStorage("inspectorTechnicalDetailsExpanded") private var isTechnicalDetailsExpanded = false
    @AppStorage("inspector.evidence-expanded-v1") private var isEvidenceExpanded = false

    var body: some View {
        Group {
            if let application = viewModel.selectedApplication {
                Form {
                    Section { identity(application) }
                    // The Updates page asks "what happens if I update"; the library asks "what is this".
                    if isUpdatesPage {
                        updateSections(application)
                        Section { actions(application) }
                    } else {
                        NoteSection(application: application, viewModel: viewModel)
                        LocalFactsSection(application: application, viewModel: viewModel)
                        stateSection(application)
                        updateSections(application)
                        Section { actions(application) }
                    }
                    evidenceSection(application)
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

    private var isUpdatesPage: Bool { AppSection(filterID: viewModel.selectedFilterID) == .updates }

    private func hasUpdate(_ application: InstalledApplication) -> Bool {
        application.updateCheck.availability == .updateAvailable
    }

    /// The two versions, and what a click on Update would do.
    @ViewBuilder
    private func updateSections(_ application: InstalledApplication) -> some View {
        if hasUpdate(application) {
            if isUpdatesPage {
                Section {
                    LabeledContent(AppL10n.text("Installed"), value: application.versionLabel)
                    releaseFacts(application)
                }
            }
            if application.updateCheck.isMajorUpgrade == true {
                Section { warning(AppL10n.text("New major version. Check whether your license covers it.")) }
            }
        }
        whatsNew(application)
        if hasUpdate(application), let step = UpdateStep(for: application, in: viewModel) {
            let lines = step.consequences(for: application)
            Section(AppL10n.text("If you choose to update")) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            if lines.count > 1 { Text(verbatim: "\(index + 1).").monospacedDigit().foregroundStyle(.secondary) }
                            Text(line).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func releaseFacts(_ application: InstalledApplication) -> some View {
        let facts = application.updateCheck.facts
        LabeledContent(AppL10n.text("Latest version"), value: application.updateCheck.latestVersion ?? "—")
        if let date = facts?.publishedAt {
            LabeledContent(AppL10n.text("Published"), value: date.formatted(.dateTime.day().month(.wide).year().locale(AppL10n.locale)))
        }
        if let bytes = facts?.downloadBytes {
            LabeledContent(AppL10n.text("Download"), value: bytes.formatted(.byteCount(style: .file).locale(AppL10n.locale)))
        }
    }

    private func stateSection(_ application: InstalledApplication) -> some View {
        Section {
            LabeledContent(AppL10n.text("Status")) { state(application) }
            LabeledContent(AppL10n.text("Installed Version"), value: application.versionLabel)
            // A failed or doubtful check is said here; a clean one waits below.
            if hasUpdate(application) {
                releaseFacts(application)
            } else {
                ForEach(EvidenceStep.steps(for: application).filter { $0.state == .attention }) { EvidenceStepRow(step: $0) }
            }
        }
    }

    private func evidenceSection(_ application: InstalledApplication) -> some View {
        Section {
            DisclosureGroup(AppL10n.text("How was the update checked?"), isExpanded: $isEvidenceExpanded) {
                ForEach(EvidenceStep.steps(for: application)) { EvidenceStepRow(step: $0) }
                if hasUpdate(application), let url = FalseUpdateReport.url(for: application) {
                    wide(AppL10n.text("Report a False Update")) { viewModel.openURL(url) }
                        .help(AppL10n.text("Opens a GitHub form with this item’s name, versions and source filled in. You decide whether to post it."))
                }
                DisclosureGroup("Technical Details", isExpanded: $isTechnicalDetailsExpanded) {
                    VStack(alignment: .leading, spacing: 10) {
                        metadata(application)
                        technicalFields(application)
                        history(application)
                        if !application.notes.isEmpty { notes(application) }
                        if application.status != .supported { coverage(application) }
                        confidence(application)
                        evidence(application)
                    }
                    .padding(.top, 6)
                }
            }
        }
    }

    private func warning(_ text: String) -> some View {
        Label { Text(text).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
        }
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
                if isUpdatesPage {
                    state(application)
                } else if let line = viewModel.descriptionLine(for: application) {
                    Text(line).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(application.typeTitle).font(.callout).foregroundStyle(.secondary)
                }
                if application.inventoryReleaseChannel != "notApplicable", application.releaseChannel.kind != .stable {
                    ChannelBadge(channel: application.releaseChannel)
                }
            }
            Spacer(minLength: 0)
            favoriteButton(application)
            links(application)
        }
    }

    private func state(_ application: InstalledApplication) -> some View {
        let status = ItemStatus(application)
        return HStack(spacing: 5) {
            if status.tone != .good, let symbol = status.symbolName { Image(systemName: symbol).foregroundStyle(status.tone.color) }
            Text(status.verdict).foregroundStyle(.secondary)
        }
        .font(isUpdatesPage ? .callout : .body)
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
            InspectorField(label: "Type", value: application.typeTitle)
            if let facts = application.discovery {
                InspectorField(label: "Discovery Source", value: facts.sourceTitle)
                if let platform = facts.platform { InspectorField(label: "Platform", value: platform) }
                if let state = facts.stateTitle { InspectorField(label: "Container State", value: state) }
                if let version = facts.manifestVersion { InspectorField(label: "Manifest Version", value: version) }
            }
            if let gamePlatform = application.gamePlatform {
                InspectorField(label: "Game Platform", value: gamePlatform.title)
            }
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
                            VersionChange.text(installed: event.previousVersion ?? "?", latest: event.version ?? "?")
                                .font(.caption)
                        } else if let version = event.version {
                            Text(VersionChange.withoutBuild(version)).font(.caption)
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
            Text(AppL10n.text("About its updates"))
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
            if UpdateStep(for: application, in: viewModel) != nil {
                UpdateActionButton(application: application, viewModel: viewModel, fillsWidth: true)
            } else if ManagerUpdatePolicy.offersInlineUpdate(for: application)
                        || ManagerUpdatePolicy.action(for: application) == .microsoftAutoUpdateConfirmation {
                wide(AppL10n.text("Check and Update…")) { viewModel.requestUpdate(application) }
                    .disabled(viewModel.isScanning || directUpdater.activeApplicationID != nil)
            }
            if isSkipped {
                wide(AppL10n.text("Show Again")) { viewModel.restoreSkippedVersion(of: application) }
            } else if isAvailable {
                wide(AppL10n.text("Skip This Version")) { viewModel.skipVersion(of: application) }
            }
            if isUpdatesPage {
                wide(AppL10n.text("Show in Library")) { viewModel.revealApplication(id: application.id) }
            } else {
                // An app that updates itself has this button already, as its update step.
                if application.path.hasSuffix(".app"), UpdateStep(for: application, in: viewModel) != .openApplication {
                    wide(AppL10n.text("Open Application")) { viewModel.openApplication(application) }
                        .disabled(!application.existsOnDisk || directUpdater.activeApplicationID == application.id)
                }
                wide(AppL10n.text("Show in Finder")) { viewModel.showInFinder(application) }
                    .disabled(!application.existsOnDisk)
                RemovalControl(application: application, viewModel: viewModel, fillsWidth: true)
            }
        }
        .controlSize(.large)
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
            if isUpdatesPage, RemovalPolicy(for: application) == .moveToTrash {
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
