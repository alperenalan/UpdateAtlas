import SwiftUI

/// The three places of the app. The library's categories are rows of their own in the sidebar.
enum AppSection {
    case updates, library, history

    init(filterID: String) {
        switch filterID {
        case DefaultInventoryView.updateAvailable.filterID: self = .updates
        case "history": self = .history
        default: self = .library
        }
    }
}

struct SidebarView: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        List(selection: Binding<String?>(
            get: { viewModel.selectedFilterID },
            set: { id in if let id, id != viewModel.selectedFilterID { viewModel.openFilter(id) } }
        )) {
            row(AppL10n.text("Updates"), symbol: "arrow.down.circle", id: DefaultInventoryView.updateAvailable.filterID,
                count: viewModel.lastScanDate == nil ? 0 : viewModel.menuBarUpdateSummary.total)
            row(AppL10n.text("History"), symbol: "clock", id: "history", count: 0)
            Section(AppL10n.text("Library")) {
                row(AppL10n.text("All"), symbol: "square.grid.2x2", id: InventoryScope.allInOne.id,
                    count: viewModel.applications.count)
                ForEach(viewModel.personalFilters) { row($0.title, symbol: $0.symbolName, id: $0.id, count: $0.count) }
                ForEach(viewModel.categoryFilters) { row($0.title, symbol: $0.symbolName, id: $0.id, count: $0.count) }
                if let filter = viewModel.selectedSpecialFilter {
                    row(filter.title, symbol: filter.symbolName, id: filter.id, count: filter.count)
                }
            }
        }
        .listStyle(.sidebar)
        .accessibilityLabel(AppL10n.text("Sections"))
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                #if DEBUG
                DebugBuildBadge()
                #endif
                SupportDevelopmentLink().buttonStyle(.plain).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
    }

    private func row(_ title: String, symbol: String, id: String, count: Int) -> some View {
        Label(title, systemImage: symbol).badge(count).tag(id)
    }
}
