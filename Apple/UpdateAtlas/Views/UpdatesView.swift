import SwiftUI

struct UpdatesView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @ObservedObject private var liveScan: LiveScan
    @AppStorage("updates.rejected-expanded-v1") private var isRejectedExpanded = true
    @AppStorage("updates.skipped-expanded-v1") private var isSkippedExpanded = false
    @AppStorage("updates.excluded-expanded-v1") private var isExcludedExpanded = false

    init(viewModel: AppInventoryViewModel) {
        self.viewModel = viewModel
        liveScan = viewModel.liveScan
    }

    private var isShowingScan: Bool {
        viewModel.isForegroundScan && (liveScan.isChecking || viewModel.lastScanDate == nil)
    }

    var body: some View {
        Group {
            if isShowingScan {
                ScanProgressView(viewModel: viewModel, liveScan: liveScan)
            } else if viewModel.lastScanDate == nil {
                notScanned
            } else if hasNothingToList {
                EverythingCurrent(viewModel: viewModel)
            } else {
                results
            }
        }
        .navigationTitle(AppL10n.text("Updates"))
        .navigationSubtitle(subtitle)
    }

    private var hasNothingToList: Bool {
        viewModel.readyUpdates.isEmpty && viewModel.awaitingDecision.isEmpty
            && viewModel.rejectedCandidates.isEmpty && viewModel.skippedUpdates.isEmpty && viewModel.excludedUpdates.isEmpty
    }

    private var results: some View {
        let installable = viewModel.installableUpdates, guided = viewModel.guidedUpdates
        let awaiting = viewModel.awaitingDecision
        return List(selection: $viewModel.selectedApplicationID) {
            if installable.isEmpty && guided.isEmpty {
                Section {
                    Label {
                        Text(AppL10n.text("Everything is up to date"))
                        Text(AppL10n.text("All software that can be verified is on its latest version."))
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                    .padding(.vertical, 6)
                    .selectionDisabled()
                }
            }
            if !installable.isEmpty {
                Section {
                    ForEach(installable) { UpdateRow(application: $0, viewModel: viewModel) }
                } header: {
                    HStack {
                        ListHeader(title: AppL10n.text("Update Atlas can do these"), count: installable.count,
                                   note: viewModel.batchUpdates.count > 1 ? AppL10n.text("You confirm once; they are installed one after another.")
                                       : AppL10n.text("Nothing is installed before you confirm."))
                        Spacer(minLength: 8)
                        UpdateAllButton(viewModel: viewModel)
                    }
                    .fullWidthRow()
                }
            }
            if !guided.isEmpty {
                Section {
                    ForEach(guided) { UpdateRow(application: $0, viewModel: viewModel) }
                } header: {
                    ListHeader(title: AppL10n.text("These need a step from you"), count: guided.count,
                               note: AppL10n.text("Update Atlas cannot install these; it takes you to the right place."))
                }
            }
            if !awaiting.isEmpty {
                Section {
                    ForEach(awaiting) { UpdateRow(application: $0, viewModel: viewModel, isDecision: true) }
                } header: {
                    ListHeader(title: AppL10n.text("Waiting for your decision"), count: awaiting.count, note: AppL10n.text("New major versions are not counted."))
                }
            }
            rejected
            skipped
            excluded
        }
        .listStyle(.inset)
    }

    @ViewBuilder
    private var rejected: some View {
        let items = viewModel.rejectedCandidates
        if !items.isEmpty {
            DisclosureGroup(isExpanded: $isRejectedExpanded) {
                ForEach(items) { application in
                    HStack(spacing: 10) {
                        ApplicationIcon(application: application, size: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(application.name).lineLimit(1)
                                Text(application.updateCheck.candidateVersion ?? "")
                                    .monospacedDigit().strikethrough().foregroundStyle(.secondary).lineLimit(1)
                            }
                            Text(application.updateCheck.holdExplanation ?? "")
                                .font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            } label: {
                ListHeader(title: AppL10n.plural("%lld candidates rejected", singular: "%lld candidate rejected", count: items.count),
                       note: AppL10n.text("A higher number was found, but it is not an update for you."))
                    .font(.headline).padding(.top, 8)
            }
        }
    }

    @ViewBuilder
    private var skipped: some View {
        let items = viewModel.skippedUpdates
        if !items.isEmpty {
            DisclosureGroup(isExpanded: $isSkippedExpanded) {
                ForEach(items) { application in
                    let latest = application.updateCheck.latestVersion ?? ""
                    HStack(spacing: 10) {
                        ApplicationIcon(application: application, size: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(application.name).lineLimit(1)
                            VersionChange.text(installed: application.displayVersion, latest: latest)
                                .font(.callout.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                                .accessibilityLabel(VersionChange.spoken(installed: application.displayVersion, latest: latest))
                        }
                        Spacer(minLength: 8)
                        Button(AppL10n.text("Show Again")) { viewModel.restoreSkippedVersion(of: application) }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(AppL10n.text("Show Again") + ", " + application.name)
                    }
                    .padding(.vertical, 4)
                    .fullWidthRow()
                }
            } label: {
                ListHeader(title: AppL10n.text("Skipped versions"), note: AppL10n.text("A newer release appears here again."))
                    .font(.headline).padding(.top, 8)
            }
        }
    }

    /// A setting hides these from the count; without this line the number could not be explained.
    @ViewBuilder
    private var excluded: some View {
        let items = viewModel.excludedUpdates
        if !items.isEmpty {
            DisclosureGroup(isExpanded: $isExcludedExpanded) {
                ForEach(items) { UpdateRow(application: $0, viewModel: viewModel, showsActions: false) }
            } label: {
                ListHeader(title: AppL10n.text("Left out by your settings"), count: items.count,
                           note: AppL10n.text("System Python packages. They stay in the library and are not counted."))
                    .font(.headline).padding(.top, 8)
            }
        }
    }

    private var notScanned: some View {
        ContentUnavailableView {
            Label(AppL10n.text("Not scanned yet"), systemImage: "arrow.down.circle")
        } description: {
            Text("Scan this Mac to see installed software and where its updates come from.")
        } actions: {
            Button(AppL10n.text("Scan Now")) { Task { await viewModel.scan() } }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isScanning)
        }
    }

    private var subtitle: String {
        if isShowingScan { return AppL10n.text("Checking") }
        guard let date = viewModel.lastScanDate else { return "" }
        return [AppL10n.plural("%lld items checked", singular: "%lld item checked", count: viewModel.applications.count),
                AppL10n.relativeDate(date)].joined(separator: " · ")
    }
}

/// Shown when Update Atlas can install at least two of the listed updates itself.
private struct UpdateAllButton: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @ObservedObject private var directUpdater = DirectUpdateService.shared

    var body: some View {
        if let batch = directUpdater.batch, batch.phase == .running {
            ProgressView().controlSize(.small)
            Text(verbatim: "\(batch.position) / \(batch.items.count)").monospacedDigit().foregroundStyle(.secondary)
            Button(AppL10n.text("Show Progress")) { directUpdater.isBatchPresented = true }
        } else {
            let count = viewModel.batchUpdates.count
            if count > 1 {
                Button(String(format: AppL10n.text("Update %lld Together…"), count)) { viewModel.requestAllUpdates() }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isScanning || directUpdater.activeApplicationID != nil)
                    .help(AppL10n.text("Updates from the App Store, or with the app’s own updater, keep their own button."))
            }
        }
    }
}

/// A section title, the number of its rows, and a note below it.
struct ListHeader: View {
    let title: String
    var count: Int?
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) { heading; explanation }
            .fixedSize(horizontal: false, vertical: true)
    }

    private var heading: some View { Text(verbatim: title + (count.map { " · \($0)" } ?? "")) }
    private var explanation: some View { Text(note).fontWeight(.regular).foregroundStyle(.secondary) }
}

/// The toolbar's one button for scanning: it starts a scan, and stops the one that is running.
struct ScanButton: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        // The results of the last scan stay on screen while software is being found.
        if viewModel.isForegroundScan {
            Button { viewModel.cancelScan() } label: { Label(AppL10n.text("Stop"), systemImage: "xmark") }
                .help(AppL10n.text("Stop"))
        } else if viewModel.isScanning {
            ProgressView().controlSize(.small).help(viewModel.scanPhase)
                .accessibilityLabel(AppL10n.text("Scanning…"))
        } else {
            Button { Task { await viewModel.scan() } } label: {
                Label(AppL10n.text("Scan"), systemImage: "arrow.clockwise")
            }
            .help(AppL10n.text("Scan"))
        }
    }
}

/// One update: what changes, who says so, and the step that gets it.
struct UpdateRow: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel
    var isDecision = false
    var showsActions = true

    var body: some View {
        // Beside the open inspector the buttons move below the text instead of cutting it.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                summary
                if showsActions { actions }
            }
            VStack(alignment: .leading, spacing: 8) {
                summary
                if showsActions { HStack(spacing: 8) { actions }.padding(.leading, 46) }
            }
        }
        .padding(.vertical, 6)
        .fullWidthRow()
        .contextMenu {
            if showsActions {
                Button(AppL10n.text("Skip This Version")) { viewModel.skipVersion(of: application) }
                Button("Show in Finder") { viewModel.showInFinder(application) }
            }
        }
    }

    private var summary: some View {
        let latest = application.updateCheck.latestVersion ?? ""
        return HStack(spacing: 10) {
            ApplicationIcon(application: application, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(application.name).fontWeight(.medium).lineLimit(1).layoutPriority(1)
                    VersionChange.text(installed: application.displayVersion, latest: latest)
                        .monospacedDigit().foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                        .accessibilityLabel(VersionChange.spoken(installed: application.displayVersion, latest: latest))
                }
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(isDecision ? 2 : 1)
            }
            // The ideal width decides when the buttons move: enough for a long version pair.
            .frame(idealWidth: 260, maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(AppL10n.text("Shows the evidence"))
    }

    @ViewBuilder private var actions: some View {
        if isDecision {
            if let url = MenuBarUpdateAction.releasePageURL(for: application) {
                Button(AppL10n.text("Release Notes")) { viewModel.openURL(url) }.buttonStyle(.bordered)
            }
            if let step = UpdateStep(for: application, in: viewModel), step == .openApplication || step == .openManager {
                UpdateActionButton(application: application, viewModel: viewModel)
            }
            Button(skipTitle) { viewModel.skipVersion(of: application) }.buttonStyle(.bordered)
        } else {
            UpdateActionButton(application: application, viewModel: viewModel)
        }
    }

    private var skipTitle: String {
        let major = application.updateCheck.latestVersion.flatMap { UpdateEvidencePolicy.leadingNumbers($0).first }
        return String(format: AppL10n.text("Skip %@"), major.map(String.init) ?? application.updateCheck.latestVersion ?? "")
    }

    private var detail: String {
        if isDecision { return AppL10n.text("New major version. Check whether your license covers it.") }
        let what = application.localizedPurposeText
        let step = UpdateStep(for: application, in: viewModel)
        if let step, step != .install, showsActions {
            return [step.shortExplanation(for: application), what].compactMap { $0 }.joined(separator: " · ")
        }
        let facts = application.updateCheck.facts
        let source = application.packageProvenance?.manager.title ?? application.updateCheck.source?.plainTitle
        return [source,
                facts?.downloadBytes.map { $0.formatted(.byteCount(style: .file).locale(AppL10n.locale)) },
                facts?.publishedAt.map { $0.formatted(.dateTime.day().month(.wide).locale(AppL10n.locale)) },
                ManagerUpdatePolicy.action(for: application) == .sparkleConfirmation
                    ? AppL10n.text("its own updater asks separately") : nil,
                what]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// Shown when no confirmed update is left; it also says what could not be checked.
private struct EverythingCurrent: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        ContentUnavailableView {
            Label(AppL10n.text("Everything is up to date"), systemImage: "checkmark.circle")
        } description: {
            Text(AppL10n.text("All software that can be verified is on its latest version."))
            Text(viewModel.coverageText)
        }
    }
}

/// Results arrive while the scan runs. Nothing is listed before its evidence is complete.
private struct ScanProgressView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @ObservedObject var liveScan: LiveScan

    var body: some View {
        List {
            Section {
                Group {
                    if liveScan.isChecking {
                        ProgressView(value: Double(liveScan.completedCount), total: Double(max(1, liveScan.totalCount))) {
                            Text(AppL10n.text("Checking"))
                        } currentValueLabel: {
                            Text(status).monospacedDigit().lineLimit(1)
                        }
                    } else {
                        ProgressView { Text(status) }.progressViewStyle(.linear)
                    }
                }
                .accessibilityLabel(AppL10n.text("Scan progress"))
                .accessibilityValue(status)
                .padding(.vertical, 8)
                .fullWidthRow()
                .listRowSeparator(.hidden)
            }
            if !liveScan.confirmed.isEmpty {
                Section {
                    ForEach(liveScan.confirmed) {
                        UpdateRow(application: $0, viewModel: viewModel, showsActions: false)
                    }
                } header: {
                    ListHeader(title: AppL10n.text("Verified so far"),
                               note: AppL10n.text("You can keep using the app during the scan."))
                }
            }
            if !liveScan.inProgress.isEmpty {
                Section {
                    ForEach(liveScan.inProgress) { application in
                        HStack(spacing: 10) {
                            ApplicationIcon(application: application, size: 24)
                            Text(application.name).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(application.mechanismName).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .padding(.vertical, 2)
                        .fullWidthRow()
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    ListHeader(title: AppL10n.text("Being checked"),
                               note: AppL10n.text("Nothing is listed before its evidence is complete."))
                }
            }
        }
        .listStyle(.inset)
    }

    private var status: String {
        guard liveScan.isChecking else { return viewModel.scanPhase }
        let count = "\(liveScan.completedCount) / \(liveScan.totalCount)"
        guard let current = liveScan.inProgress.first else { return count }
        return count + " · " + String(format: AppL10n.text("now %@"), current.name)
    }
}
