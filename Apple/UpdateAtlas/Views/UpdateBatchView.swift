import AppKit
import Combine
import SwiftUI

/// Several updates in one window: the question, the running installation and the result, item by item.
struct UpdateBatchView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @ObservedObject private var updater = DirectUpdateService.shared
    /// Apps are opened and closed while the question is on screen.
    @State private var openIDs = Set<String>()

    var body: some View {
        if let batch = updater.batch {
            VStack(alignment: .leading, spacing: 16) {
                header(batch)
                List(batch.items) { item in
                    BatchRow(item: item, isOpen: openIDs.contains(item.id), isConfirming: batch.phase == .confirming,
                             status: updater.managerStatus)
                }
                .listStyle(.bordered)
                .frame(height: min(400, CGFloat(batch.items.count) * 47 + 12))
                buttons(batch)
            }
            .padding(20)
            .frame(width: 500)
            .onAppear(perform: readOpenApplications)
            .onReceive(workspaceChanges) { _ in readOpenApplications() }
        }
    }

    private var workspaceChanges: some Publisher<Notification, Never> {
        let center = NSWorkspace.shared.notificationCenter
        return center.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .merge(with: center.publisher(for: NSWorkspace.didTerminateApplicationNotification))
            .receive(on: RunLoop.main)
    }

    private func readOpenApplications() {
        openIDs = Set((updater.batch?.items ?? []).filter { UpdateBatch.isOpen($0.application) }.map(\.id))
    }

    private func header(_ batch: UpdateBatch) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 48, height: 48).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title(batch)).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Text(explanation(batch)).font(.callout).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func title(_ batch: UpdateBatch) -> String {
        switch batch.phase {
        case .confirming: AppL10n.plural("Update %lld items?", singular: "Update %lld item?", count: batch.items.count)
        case .running: String(format: AppL10n.text("Installing update %1$lld of %2$lld"), batch.position, batch.items.count)
        case .finished: String(format: AppL10n.text("%1$lld of %2$lld updates installed"), batch.updatedCount, batch.items.count)
        }
    }

    private func explanation(_ batch: UpdateBatch) -> String {
        switch batch.phase {
        case .confirming:
            let actions = batch.items.map { ManagerUpdatePolicy.action(for: $0.application) }
            var parts = [AppL10n.text("They are installed one after another. An open app is left as it is.")]
            if actions.contains(.homebrewConfirmation) || actions.contains(.microsoftAutoUpdateConfirmation) {
                parts.append(AppL10n.text("A package manager may run installer scripts or ask for your macOS password."))
            }
            if actions.contains(.publisherPackageConfirmation) {
                parts.append(AppL10n.text("When an app is replaced with its publisher’s package, the old version moves to the Trash."))
            }
            return parts.joined(separator: " ")
        case .running: return AppL10n.text("You can close this window; the updates go on. Keep Update Atlas open.")
        case .finished:
            let movedToTrash = batch.items.contains { item in
                item.step == .updated && item.application.updateCheck.source != nil && item.application.packageProvenance == nil
                    && PackageUpdatePolicy.package(for: item.application) != nil
            }
            return movedToTrash ? AppL10n.text("Old versions replaced with the publisher’s package are in the Trash.")
                : batch.updatedCount == batch.items.count ? AppL10n.text("The installed versions were read again.")
                : AppL10n.text("The reason is shown below each item that was not updated.")
        }
    }

    private func buttons(_ batch: UpdateBatch) -> some View {
        // Two long labels do not fit beside each other in every language.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttonRow(batch) }
            VStack(alignment: .trailing, spacing: 8) { buttonRow(batch) }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .controlSize(.large)
    }

    @ViewBuilder
    private func buttonRow(_ batch: UpdateBatch) -> some View {
        switch batch.phase {
        case .confirming:
            Button(AppL10n.text("Cancel"), role: .cancel) { updater.isBatchPresented = false }
                .keyboardShortcut(.cancelAction)
            Button(AppL10n.text("Update")) { updater.confirmBatch() }
                .keyboardShortcut(.defaultAction)
                .disabled(viewModel.isScanning || updater.activeApplicationID != nil)
        case .running:
            Button(updater.isStoppingBatch ? AppL10n.text("Stopping…") : AppL10n.text("Stop After This One")) { updater.stopBatch() }
                .disabled(updater.isStoppingBatch || batch.items.allSatisfy { $0.step != .waiting })
                .help(AppL10n.text("The running update is finished first."))
            Button(AppL10n.text("Continue in Background")) { updater.isBatchPresented = false }
                .keyboardShortcut(.defaultAction)
        case .finished:
            let retryable = updater.retryableBatchItems
            if !retryable.isEmpty {
                Button(retryable.count == 1 ? String(format: AppL10n.text("Try %@ Again"), retryable[0].name)
                       : AppL10n.text("Try the Rest Again")) { updater.retryBatch() }
                    .disabled(viewModel.isScanning || updater.activeApplicationID != nil)
            }
            Button(AppL10n.text("Done")) { updater.isBatchPresented = false }
                .keyboardShortcut(.defaultAction)
        }
    }
}

private struct BatchRow: View {
    let item: UpdateBatch.Item
    let isOpen: Bool
    let isConfirming: Bool
    let status: String?

    var body: some View {
        HStack(spacing: 10) {
            ApplicationIcon(application: item.application, size: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(item.application.name).fontWeight(.medium).lineLimit(1)
                    Text(version).monospacedDigit().foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(detail)
            }
            Spacer(minLength: 8)
            symbol.frame(width: 18)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private var version: String {
        VersionChange.withoutBuild(installed: item.application.displayVersion, latest: item.application.updateCheck.latestVersion ?? "").1
    }

    private var warnsAboutOpenApp: Bool { isConfirming && isOpen }

    private var detail: String {
        switch item.step {
        case .waiting:
            guard isConfirming else { return AppL10n.text("Waiting for its turn") }
            if isOpen { return AppL10n.text("Open right now. It is skipped unless you quit it.") }
            let source = item.application.packageProvenance?.manager.title ?? item.application.parentManagerName ?? AppL10n.text("Publisher")
            let size = item.application.updateCheck.facts?.downloadBytes.map { $0.formatted(.byteCount(style: .file).locale(AppL10n.locale)) }
            return [source, size].compactMap { $0 }.joined(separator: " · ")
        case .running: return status ?? AppL10n.text("Checking the installed version…")
        case .updated: return AppL10n.text("Updated")
        case .notUpdated(let reason): return reason
        }
    }

    @ViewBuilder private var symbol: some View {
        switch item.step {
        case .waiting:
            Image(systemName: warnsAboutOpenApp ? "exclamationmark.circle" : "clock")
                .foregroundStyle(warnsAboutOpenApp ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).accessibilityHidden(true)
        case .running: ProgressView().controlSize(.small).accessibilityHidden(true)
        case .updated: Image(systemName: "checkmark").foregroundStyle(.green).accessibilityHidden(true)
        case .notUpdated: Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).accessibilityHidden(true)
        }
    }
}
