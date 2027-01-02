import AppKit
import SwiftUI

/// Apps that were not opened lately, as a list of decisions: what it is, what the user wrote about it, and what to do.
struct UnopenedListView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @AppStorage("library.kept-expanded-v1") private var isKeptExpanded = false

    var body: some View {
        let items = viewModel.unopenedApplications
        List(selection: $viewModel.selectedApplicationID) {
            if !items.isEmpty {
                Section {
                    ForEach(items) { UnopenedRow(application: $0, viewModel: viewModel) }
                } header: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(summary(items)).font(.title2.weight(.semibold)).foregroundStyle(.primary)
                        Text(AppL10n.text("Largest first. Remember what it is for, then decide."))
                            .fontWeight(.regular).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
            } else if viewModel.searchText.isEmpty {
                Label {
                    Text(AppL10n.text("Nothing to decide"))
                    Text(AppL10n.text("Every app with a recorded opening was opened in the last 30 days, or you chose to keep it."))
                } icon: {
                    Image(systemName: PersonalList.unopened.symbolName).foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
                .selectionDisabled()
            }
            kept
            unrecorded
        }
        .listStyle(.inset)
    }

    private func summary(_ items: [InstalledApplication]) -> String {
        let bytes = items.compactMap(\.localFacts.sizeBytes).reduce(0, +)
        return [AppL10n.plural("%lld apps", singular: "%lld app", count: items.count),
                bytes > 0 ? bytes.formatted(.byteCount(style: .file).locale(AppL10n.locale)) : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private var kept: some View {
        let items = viewModel.keptApplications
        if !items.isEmpty {
            DisclosureGroup(isExpanded: $isKeptExpanded) {
                ForEach(items) { application in
                    HStack(spacing: 10) {
                        ApplicationIcon(application: application, size: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(application.name).lineLimit(1)
                            Text(application.localFacts.openedAgoText).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        Button(AppL10n.text("Show Again")) { viewModel.setKept(false, for: application) }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(AppL10n.text("Show Again") + ", " + application.name)
                    }
                    .padding(.vertical, 4)
                    .fullWidthRow()
                }
            } label: {
                ListHeader(title: AppL10n.text("Apps you keep"), note: AppL10n.text("They come back only if you open them and then leave them again."))
                    .font(.headline)
            }
        }
    }

    @ViewBuilder
    private var unrecorded: some View {
        let names = viewModel.unrecordedApplications.map(\.name)
        if !names.isEmpty, viewModel.searchText.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: AppL10n.text("No recorded opening: %@"), names.formatted(.list(type: .and).locale(AppL10n.locale))))
                Text(AppL10n.text("Nobody knows when they were last used, so they are not in this list."))
            }
            .font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
            .fullWidthRow()
            .selectionDisabled()
        }
    }
}

private struct UnopenedRow: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        let note = viewModel.note(for: application)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                ApplicationIcon(application: application, size: 44).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(application.name).font(.headline).lineLimit(1)
                    Text(application.purposeText ?? application.kind.title).foregroundStyle(.secondary).lineLimit(2)
                    if note.isEmpty {
                        Button(AppL10n.text("Add a Note")) { viewModel.editNote(of: application) }.buttonStyle(.link)
                            .accessibilityLabel(AppL10n.text("Add a Note") + ", " + application.name)
                    } else {
                        Text(String(format: AppL10n.text("Your note: %@"), note)).lineLimit(3)
                    }
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 2) {
                    if application.localFacts.sizeBytes != nil {
                        Text(application.localFacts.sizeText).fontWeight(.medium).monospacedDigit()
                    }
                    Text(application.localFacts.openedAgoText).font(.callout).foregroundStyle(.secondary)
                }
                .fixedSize()
            }
            HStack(spacing: 8) {
                Button(AppL10n.text("Open")) { viewModel.openApplication(application) }
                    .accessibilityLabel(AppL10n.text("Open") + ", " + application.name)
                Button(AppL10n.text("Keep")) { viewModel.setKept(true, for: application) }
                    .help(AppL10n.text("Takes the app off this list. Nothing on the Mac changes."))
                    .accessibilityLabel(AppL10n.text("Keep") + ", " + application.name)
                RemovalControl(application: application, viewModel: viewModel)
            }
            .buttonStyle(.bordered)
            .padding(.leading, 56)
        }
        .padding(.vertical, 8)
        .fullWidthRow()
    }
}

/// The honest way to remove an installation: the Trash, its manager's command, or the manager's name.
struct RemovalControl: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel
    var fillsWidth = false
    @ObservedObject private var directUpdater = DirectUpdateService.shared

    var body: some View {
        switch RemovalPolicy(for: application) {
        case .moveToTrash:
            button(AppL10n.text("Move to Trash…")) { viewModel.requestRemoval(of: application) }
                .disabled(viewModel.isScanning || viewModel.isRemoving || directUpdater.activeApplicationID != nil)
        case .homebrew(let command):
            if fillsWidth {
                explanation(AppL10n.text("Homebrew installed this app. Remove it with Homebrew, so that its records stay correct."))
            }
            button(AppL10n.text("Copy Remove Command")) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(command, forType: .string)
            }
            .help(command)
        case .manager(let name):
            explanation(String(format: AppL10n.text("To remove it, use %@."), name))
        case nil: EmptyView()
        }
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).frame(maxWidth: fillsWidth ? .infinity : nil) }
            .buttonStyle(.bordered)
            .accessibilityLabel(title + ", " + application.name)
    }

    private func explanation(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
