import SwiftUI

struct UpdatesView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @ObservedObject private var liveScan: LiveScan
    @AppStorage("updates.rejected-expanded-v1") private var isRejectedExpanded = true
    @AppStorage("updates.skipped-expanded-v1") private var isSkippedExpanded = false

    init(viewModel: AppInventoryViewModel) {
        self.viewModel = viewModel
        liveScan = viewModel.liveScan
    }

    private var isShowingScan: Bool {
        viewModel.isForegroundScan && (liveScan.isChecking || viewModel.lastScanDate == nil)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if isShowingScan {
                    ScanProgressSection(viewModel: viewModel, liveScan: liveScan)
                } else if viewModel.lastScanDate == nil {
                    notScanned
                } else {
                    results
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: 960, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private var results: some View {
        let ready = viewModel.readyUpdates
        let awaiting = viewModel.awaitingDecision
        PageHeader(title: ready.isEmpty ? AppL10n.text("Updates")
                    : AppL10n.plural("%lld updates ready", singular: "%lld update ready", count: ready.count),
                   subtitle: summary) {
            ScanButton(viewModel: viewModel)
        }
        if ready.isEmpty {
            EverythingCurrent(viewModel: viewModel)
        } else {
            VStack(spacing: 10) {
                ForEach(ready) { UpdateCard(application: $0, viewModel: viewModel) }
            }
        }
        if !awaiting.isEmpty {
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle(title: AppL10n.text("Waiting for your decision"),
                             note: AppL10n.text("New major versions are not counted."), color: Theme.attention)
                ForEach(awaiting) { UpdateCard(application: $0, viewModel: viewModel, isDecision: true) }
            }
        }
        rejected
        skipped
    }

    @ViewBuilder
    private var rejected: some View {
        let items = viewModel.rejectedCandidates
        if !items.isEmpty {
            CollapsibleGroup(
                title: AppL10n.plural("%lld candidates rejected", singular: "%lld candidate rejected", count: items.count),
                note: AppL10n.text("A higher number was found, but it is not an update for you."),
                isExpanded: $isRejectedExpanded
            ) {
                ForEach(items) { application in
                    Theme.line.frame(height: 1)
                    Button { viewModel.selectedApplicationID = application.id } label: {
                        HStack(alignment: .top, spacing: 12) {
                            ApplicationIcon(application: application, size: 28)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(application.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                Text(application.updateCheck.candidateVersion ?? "")
                                    .font(.system(size: 13, design: .monospaced)).strikethrough()
                                    .foregroundStyle(Theme.muted).lineLimit(1).layoutPriority(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(application.updateCheck.holdExplanation ?? "")
                                .font(.system(size: 13)).foregroundStyle(Theme.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .background(viewModel.selectedApplicationID == application.id ? Theme.selection : .clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    @ViewBuilder
    private var skipped: some View {
        let items = viewModel.skippedUpdates
        if !items.isEmpty {
            CollapsibleGroup(title: AppL10n.text("Skipped versions"),
                             note: AppL10n.text("A newer release appears here again."),
                             isExpanded: $isSkippedExpanded) {
                ForEach(items) { application in
                    Theme.line.frame(height: 1)
                    HStack(spacing: 12) {
                        ApplicationIcon(application: application, size: 28)
                        Text(application.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                        VersionChange(installed: application.displayVersion,
                                      latest: application.updateCheck.latestVersion ?? "")
                        Spacer(minLength: 8)
                        Button(AppL10n.text("Show again")) { viewModel.restoreSkippedVersion(of: application) }
                            .atlasButton()
                            .accessibilityLabel(AppL10n.text("Show again") + ", " + application.name)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                }
            }
        }
    }

    private var notScanned: some View {
        VStack(spacing: 14) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().frame(width: 104, height: 104).accessibilityHidden(true)
            Text(AppL10n.text("Not scanned yet")).font(.system(size: 24, weight: .bold))
            Text("Scan this Mac to see installed software and where its updates come from.")
                .foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            Button(AppL10n.text("Scan Now")) { Task { await viewModel.scan() } }
                .atlasButton(.primary)
                .disabled(viewModel.isScanning)
        }
        .font(.system(size: 14))
        .frame(maxWidth: .infinity)
        .padding(.top, 140)
    }

    private var summary: String {
        [AppL10n.plural("%lld items checked", singular: "%lld item checked", count: viewModel.applications.count),
         viewModel.lastScanDate.map { AppL10n.relativeDate($0) }].compactMap { $0 }.joined(separator: " · ")
    }
}

struct ScanButton: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        // The results of the last scan stay on screen while software is being found.
        let canStop = viewModel.isForegroundScan
        Button {
            if canStop { viewModel.cancelScan() } else { Task { await viewModel.scan() } }
        } label: {
            HStack(spacing: 7) {
                if viewModel.isScanning { ProgressView().controlSize(.small) }
                else { Image(systemName: "arrow.clockwise") }
                Text(canStop ? AppL10n.text("Stop") : viewModel.isScanning ? AppL10n.text("Scanning…") : AppL10n.text("Scan"))
            }
        }
        .atlasButton()
        .disabled(viewModel.isScanning && !canStop)
        .help(viewModel.isScanning ? viewModel.scanPhase : AppL10n.text("Scan"))
    }
}

/// One update: what changes, who says so, and the step that gets it.
struct UpdateCard: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel
    var isDecision = false
    var showsActions = true

    var body: some View {
        let isSelected = viewModel.selectedApplicationID == application.id
        // Beside the open inspector the buttons move below the text instead of cutting it.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                summary
                if showsActions { actions }
            }
            VStack(alignment: .leading, spacing: 10) {
                summary
                if showsActions { HStack(spacing: 12) { actions }.padding(.leading, 58) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .cardSurface(isSelected ? Theme.selection : isDecision ? Theme.attentionCard : Theme.card,
                     border: isSelected ? Theme.accent : Theme.line)
        .contextMenu {
            Button(AppL10n.text("Skip this version")) { viewModel.skipVersion(of: application) }
            Button("Show in Finder") { viewModel.showInFinder(application) }
        }
    }

    private var summary: some View {
        Button { viewModel.selectedApplicationID = application.id } label: {
            HStack(spacing: 14) {
                ApplicationIcon(application: application, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    // The name must stay readable beside the open inspector in a narrow window.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) { name; versionChange }
                        VStack(alignment: .leading, spacing: 3) { name; versionChange }
                    }
                    Text(detail).font(.system(size: 13)).foregroundStyle(Theme.muted)
                        .lineLimit(isDecision ? 2 : 1)
                }
                // The ideal width decides when the buttons move: enough for a long version pair.
                .frame(idealWidth: 190, maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(showsActions)
        .accessibilityElement(children: .combine)
        .accessibilityHint(AppL10n.text("Shows the evidence"))
    }

    @ViewBuilder private var actions: some View {
        if isDecision {
            if let url = MenuBarUpdateAction.releasePageURL(for: application) {
                Button(AppL10n.text("Release notes")) { viewModel.openURL(url) }.atlasButton()
            }
            Button(skipTitle) { viewModel.skipVersion(of: application) }.atlasButton()
        } else {
            UpdateActionButton(application: application, viewModel: viewModel)
        }
    }

    private var name: some View {
        Text(application.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
    }

    private var versionChange: some View {
        VersionChange(installed: application.displayVersion, latest: application.updateCheck.latestVersion ?? "")
    }

    private var skipTitle: String {
        let major = application.updateCheck.latestVersion.flatMap { UpdateEvidencePolicy.leadingNumbers($0).first }
        return String(format: AppL10n.text("Skip %@"), major.map(String.init) ?? application.updateCheck.latestVersion ?? "")
    }

    private var detail: String {
        if isDecision { return AppL10n.text("New major version. Check whether your license covers it.") }
        let facts = application.updateCheck.facts
        let source = application.packageProvenance?.manager.title ?? application.updateCheck.source?.title
        return [source,
                facts?.downloadBytes.map { $0.formatted(.byteCount(style: .file).locale(AppL10n.locale)) },
                facts?.publishedAt.map { $0.formatted(.dateTime.day().month(.wide).locale(AppL10n.locale)) },
                application.packageProvenance?.summary]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

private struct CollapsibleGroup<Content: View>: View {
    let title: String
    let note: String
    @Binding var isExpanded: Bool
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Button { isExpanded.toggle() } label: {
                HStack {
                    SectionTitle(title: title, note: note)
                    Spacer(minLength: 8)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? AppL10n.text("Expanded") : AppL10n.text("Collapsed"))
            if isExpanded { content }
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(Theme.line, lineWidth: 1))
    }
}

/// Shown when no confirmed update is left; it also says what could not be checked.
private struct EverythingCurrent: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        let coverage = viewModel.coverageSummary
        VStack(spacing: 12) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().frame(width: 104, height: 104).accessibilityHidden(true)
            Text(AppL10n.text("Everything is up to date")).font(.system(size: 24, weight: .bold))
            Text(AppL10n.text("All software that can be verified is on its latest version."))
                .font(.system(size: 14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                stat(coverage.verifiedItemCount, AppL10n.text("verified"))
                stat(coverage.managerOwnedItemCount, AppL10n.text("managed by another app"))
                stat(coverage.uncheckedItemCount, AppL10n.text("could not be checked"))
            }
            .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }

    private func stat(_ value: Int, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value, format: .number).font(.system(size: 20, weight: .semibold).monospacedDigit())
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .frame(width: 168)
        .frame(minHeight: 72)
        .cardSurface()
        .accessibilityElement(children: .combine)
    }
}

/// The system bar lags behind a scan of a few seconds and turns gray in an inactive window.
private struct ScanBar: View {
    let fraction: Double

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(Theme.line)
            Capsule().fill(Theme.accent).frame(width: geometry.size.width * min(1, max(0, fraction)))
        }
        .frame(height: 6)
        .accessibilityElement()
    }
}

/// Results arrive while the scan runs. Nothing is listed before its evidence is complete.
private struct ScanProgressSection: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @ObservedObject var liveScan: LiveScan

    var body: some View {
        PageHeader(title: AppL10n.text("Checking"), subtitle: status) {
            Button(AppL10n.text("Stop")) { viewModel.cancelScan() }.atlasButton()
        }
        Group {
            if liveScan.isChecking {
                ScanBar(fraction: Double(liveScan.completedCount) / Double(max(1, liveScan.totalCount)))
            } else {
                ProgressView().progressViewStyle(.linear)
            }
        }
        .accessibilityLabel(AppL10n.text("Scan progress"))
        .accessibilityValue(status)
        if !liveScan.confirmed.isEmpty {
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle(title: AppL10n.text("Verified so far"),
                             note: AppL10n.text("You can keep using the app during the scan."))
                ForEach(liveScan.confirmed) {
                    UpdateCard(application: $0, viewModel: viewModel, showsActions: false)
                }
            }
        }
        if !liveScan.inProgress.isEmpty {
            VStack(alignment: .leading, spacing: 11) {
                SectionTitle(title: AppL10n.text("Being checked"),
                             note: AppL10n.text("Nothing is listed before its evidence is complete."))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10)], spacing: 10) {
                    ForEach(liveScan.inProgress) { application in
                        HStack(spacing: 10) {
                            ApplicationIcon(application: application, size: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(application.name).font(.system(size: 13.5, weight: .medium)).lineLimit(1)
                                Text(application.mechanismName).font(.system(size: 12))
                                    .foregroundStyle(Theme.muted).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .cardSurface()
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private var status: String {
        guard liveScan.isChecking else { return viewModel.scanPhase }
        let count = "\(liveScan.completedCount) / \(liveScan.totalCount)"
        guard let current = liveScan.inProgress.first else { return count }
        return count + " · " + String(format: AppL10n.text("now %@"), current.name)
    }
}
