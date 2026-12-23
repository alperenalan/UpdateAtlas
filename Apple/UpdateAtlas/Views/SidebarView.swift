import SwiftUI

/// The three places of the app. Specialist filters live inside the library.
enum AppSection: CaseIterable, Identifiable {
    case updates, library, history

    var id: Self { self }

    init(filterID: String) {
        switch filterID {
        case DefaultInventoryView.updateAvailable.filterID: self = .updates
        case "history": self = .history
        default: self = .library
        }
    }

    var title: String {
        switch self {
        case .updates: AppL10n.text("Updates")
        case .library: AppL10n.text("Library")
        case .history: AppL10n.text("History")
        }
    }

    var symbolName: String {
        switch self {
        case .updates: "arrow.down.circle"
        case .library: "square.grid.2x2"
        case .history: "clock"
        }
    }
}

struct SidebarView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @State private var libraryFilterID = InventoryScope.allInOne.id

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(AppSection.allCases) { section in
                row(section)
            }
            Spacer(minLength: 0)
            #if DEBUG
            DebugBuildBadge().padding(.horizontal, 12).padding(.bottom, 6)
            #endif
            SettingsLink {
                sidebarLabel(AppL10n.text("Settings"), symbol: "gearshape")
            }
            .buttonStyle(.plain)
            SupportDevelopmentLink()
                .labelStyle(SidebarLabelStyle())
                .foregroundStyle(Theme.muted)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.top, 50)
        .padding(.bottom, 14)
        .frame(width: Theme.sidebarWidth)
        .frame(maxHeight: .infinity)
        .background(Theme.sidebar)
        .overlay(alignment: .trailing) { Theme.line.frame(width: 1) }
        .onChange(of: viewModel.selectedFilterID, initial: true) { _, id in
            if AppSection(filterID: id) == .library { libraryFilterID = id }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppL10n.text("Sections"))
    }

    private func row(_ section: AppSection) -> some View {
        let isSelected = AppSection(filterID: viewModel.selectedFilterID) == section
        return Button {
            guard !isSelected else { return }
            viewModel.openFilter(filterID(for: section))
        } label: {
            HStack(spacing: 11) {
                Image(systemName: section.symbolName)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Theme.muted))
                    .frame(width: 18)
                Text(section.title).fontWeight(isSelected ? .semibold : .medium)
                Spacer(minLength: 4)
                if let count = count(for: section) {
                    Text(count, format: .number)
                        .font(.system(size: 13).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
            .font(.system(size: 14))
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(isSelected ? Theme.selection : .clear, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
            .contentShape(RoundedRectangle(cornerRadius: Theme.controlRadius))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func filterID(for section: AppSection) -> String {
        switch section {
        case .updates: DefaultInventoryView.updateAvailable.filterID
        case .library: libraryFilterID
        case .history: "history"
        }
    }

    private func count(for section: AppSection) -> Int? {
        guard viewModel.lastScanDate != nil else { return nil }
        return switch section {
        case .updates: viewModel.menuBarUpdateSummary.total
        case .library: viewModel.applications.count
        case .history: nil
        }
    }

    private func sidebarLabel(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).labelStyle(SidebarLabelStyle())
    }
}

private struct SidebarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 11) {
            configuration.icon.foregroundStyle(Theme.muted).frame(width: 18)
            configuration.title
            Spacer(minLength: 0)
        }
        .font(.system(size: 14, weight: .medium))
        .padding(.horizontal, 11)
        .frame(height: 38)
        .contentShape(Rectangle())
    }
}
