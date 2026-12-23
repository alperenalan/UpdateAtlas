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
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        identity(application)
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(EvidenceStep.steps(for: application)) { EvidenceStepRow(step: $0) }
                        }
                        whatsNew(application)
                        Theme.line.frame(height: 1)
                        actions(application)
                        Theme.line.frame(height: 1)
                        DisclosureGroup(isExpanded: $isTechnicalDetailsExpanded) {
                            VStack(alignment: .leading, spacing: 16) {
                                metadata(application)
                                history(application)
                                if !application.notes.isEmpty { notes(application) }
                                coverage(application)
                                technicalFields(application)
                                confidence(application)
                                evidence(application)
                            }
                            .padding(.top, 12)
                        } label: {
                            Text("Technical Details").font(.system(size: 14, weight: .semibold))
                        }
                    }
                    .padding(24)
                }
                .scrollBounceBehavior(.basedOnSize)
                .id(application.id)
            } else {
                Color.clear
            }
        }
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar)
        .overlay(alignment: .leading) { Theme.line.frame(width: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppL10n.text("Details"))
    }

    private func identity(_ application: InstalledApplication) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ApplicationIcon(application: application, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(application.name).font(.system(size: 20, weight: .semibold)).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                verdict(application)
                if application.inventoryReleaseChannel != "notApplicable", application.releaseChannel.kind != .stable {
                    ChannelBadge(channel: application.releaseChannel)
                }
            }
            .padding(.top, 5)
            Spacer(minLength: 0)
            Button { viewModel.isInspectorPresented = false } label: {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.muted).frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .help("Hide Inspector")
            .accessibilityLabel(Text("Hide Inspector"))
        }
    }

    private func verdict(_ application: InstalledApplication) -> some View {
        let status = ItemStatus(application)
        return Text(status.verdict).font(.system(size: 14, weight: .medium))
            .foregroundStyle(status.tone.color)
    }

    @ViewBuilder
    private func whatsNew(_ application: InstalledApplication) -> some View {
        let managed = viewModel.managedUpdateCount(for: application)
        if managed > 0 {
            Label(AppL10n.plural("%lld managed updates", singular: "%lld managed update", count: managed),
                  systemImage: "arrow.down.circle.fill")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(.tint)
        }
        if application.updateCheck.availability == .updateAvailable,
           let summary = application.updateCheck.releaseNotesSummary?.trimmingCharacters(in: .whitespacesAndNewlines),
           !summary.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("What’s New").font(.system(size: 13)).foregroundStyle(Theme.muted)
                Text(summary).font(.system(size: 13)).lineLimit(8).textSelection(.enabled)
            }
        }
    }

    private func coverage(_ application: InstalledApplication) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mechanism Status")
                .font(.caption)
                .foregroundStyle(Theme.muted)
            StatusLabel(status: application.status)
                .font(.headline)
            Text(statusExplanation(application.status))
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func metadata(_ application: InstalledApplication) -> some View {
        VStack(spacing: 8) {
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
                HStack(alignment: .top, spacing: 10) {
                    Text("Install Location")
                        .font(.caption).foregroundStyle(Theme.muted)
                        .frame(width: 104, alignment: .leading)
                    Button { viewModel.showInFinder(application) } label: {
                        Text(application.packageProvenance?.installLocation ?? application.path)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.link)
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
            VStack(spacing: 8) {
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
            HStack {
                Text("Confidence")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text(application.confidence.title)
                    .fontWeight(.medium)
            }
            HStack(spacing: 4) {
                ForEach(1...5, id: \.self) { index in
                    Capsule()
                        .fill(index <= application.confidence.rawValue ? Color.green : Color.secondary.opacity(0.18))
                        .frame(height: 6)
                }
            }
            Text("Based on bundle metadata, signing identity, path, and catalog evidence.")
                .font(.caption)
                .foregroundStyle(Theme.muted)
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
                    .foregroundStyle(Theme.muted)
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
                            .foregroundStyle(Theme.muted)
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
                            .foregroundStyle(Theme.muted)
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
                .foregroundStyle(Theme.muted)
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
                HStack { ProgressView().controlSize(.small); Text(status).font(.system(size: 13)) }
                Text("Keep Update Atlas open until the manager finishes.")
                    .font(.system(size: 13)).foregroundStyle(Theme.muted)
            }
            if let step = UpdateStep(for: application, in: viewModel) {
                explanation(step.explanation(for: application))
                UpdateActionButton(application: application, viewModel: viewModel, fillsWidth: true)
            } else if ManagerUpdatePolicy.offersInlineUpdate(for: application)
                        || ManagerUpdatePolicy.action(for: application) == .microsoftAutoUpdateConfirmation {
                Button(AppL10n.text("Check and update…")) { viewModel.requestUpdate(application) }
                    .atlasButton(fillsWidth: true)
                    .disabled(viewModel.isScanning || directUpdater.activeApplicationID != nil)
            }
            if isSkipped {
                Button(AppL10n.text("Show again")) { viewModel.restoreSkippedVersion(of: application) }
                    .atlasButton(fillsWidth: true)
            } else if isAvailable {
                Button(AppL10n.text("Skip this version")) { viewModel.skipVersion(of: application) }
                    .atlasButton(fillsWidth: true)
            }
            if isAvailable {
                if let url = FalseUpdateReport.url(for: application) {
                    Button { viewModel.openURL(url) } label: {
                        Label(AppL10n.text("Report a false update"), systemImage: "exclamationmark.circle")
                    }
                    .atlasButton(fillsWidth: true)
                    .help(AppL10n.text("Opens a GitHub form with this item’s name, versions and source filled in. You decide whether to post it."))
                }
            } else {
                if application.path.hasSuffix(".app") {
                    Button(String(format: AppL10n.text("Open %@"), application.name)) { viewModel.openApplication(application) }
                        .atlasButton(fillsWidth: true)
                        .disabled(!application.existsOnDisk || directUpdater.activeApplicationID == application.id)
                }
                Button("Show in Finder") { viewModel.showInFinder(application) }
                    .atlasButton(fillsWidth: true)
                    .disabled(!application.existsOnDisk)
            }
            links(application)
        }
    }

    private func explanation(_ text: String) -> some View {
        Text(text).font(.system(size: 14)).foregroundStyle(Theme.muted)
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
            Text(AppL10n.text("More"))
        }
        .menuStyle(.button)
        .atlasButton(fillsWidth: true)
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
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.muted)
                .frame(width: 104, alignment: .leading)
            Text(value)
                .font(.callout)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
