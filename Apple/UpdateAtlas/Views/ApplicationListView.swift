import SwiftUI

/// The library: everything that was found, with its checked source and state.
struct ApplicationListView: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        GeometryReader { geometry in
            NativeInventoryTable(viewModel: viewModel, availableWidth: geometry.size.width)
        }
        .overlay { if !viewModel.hasMatchingApplications { emptyState } }
        .searchable(text: $viewModel.searchText, placement: .toolbar, prompt: Text(AppL10n.text("Search")))
        .navigationTitle(title)
        .navigationSubtitle(isShowingAll ? viewModel.coverageText : "")
    }

    private var isShowingAll: Bool { viewModel.selectedFilterID == InventoryScope.allInOne.id }

    private var title: String {
        isShowingAll ? AppL10n.text("Library") : viewModel.selectedFilterTitle
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(viewModel.lastScanDate == nil && viewModel.applications.isEmpty
                    ? AppL10n.text("Not scanned yet")
                    : viewModel.searchText.isEmpty ? AppL10n.text("No Software") : AppL10n.text("No Search Results"),
                  systemImage: "magnifyingglass")
        } description: {
            Text(viewModel.isScanning ? viewModel.scanPhase
                 : viewModel.searchText.isEmpty ? AppL10n.text("Try another category or clear the search field.")
                 : AppL10n.text("Try another search or clear the search field."))
        }
        .allowsHitTesting(false)
    }
}

/// Specialist filters, columns and grouping of the library table.
struct LibraryFilterMenu: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @State private var isRemnantsPresented = false

    var body: some View {
        let isFiltering = viewModel.selectedCompany != nil || viewModel.selectedSpecialFilter != nil
        Menu {
            filterMenu
        } label: {
            Label("More Filters", systemImage: isFiltering ? "line.3.horizontal.decrease.circle.fill"
                                                           : "line.3.horizontal.decrease.circle")
        }
        .help("More Filters")
        .popover(isPresented: $isRemnantsPresented) { remnants }
    }

    @ViewBuilder
    private var filterMenu: some View {
        Section(AppL10n.text("More Filters")) {
            ForEach(viewModel.specialFilters) { filter in
                Toggle(isOn: Binding(
                    get: { viewModel.selectedFilterID == filter.id },
                    set: { viewModel.openFilter($0 ? filter.id : InventoryScope.allInOne.id) }
                )) { Text(verbatim: "\(filter.title) (\(filter.count))") }
            }
        }
        Section {
            Menu(viewModel.selectedCompany ?? AppL10n.text("Company")) {
                Button("All Companies") { viewModel.selectedCompany = nil }
                Divider()
                ForEach(viewModel.companyFilters) { filter in
                    Toggle(filter.title, isOn: Binding(
                        get: { viewModel.selectedCompany == filter.title },
                        set: { viewModel.selectedCompany = $0 ? filter.title : nil }
                    ))
                }
            }
            Menu("Visible Columns") {
                ForEach(InventoryColumn.displayOrder) { column in
                    Toggle(column.title, isOn: Binding(
                        get: { viewModel.visibleColumns.contains(column) },
                        set: { _ in viewModel.toggleColumn(column) }
                    ))
                    .disabled(column.isRequired)
                }
            }
            Button(viewModel.hasExpandedBranches ? "Collapse All" : "Expand All") { viewModel.toggleAllBranches() }
            if !viewModel.directInstallRemnants.isEmpty {
                Button("Installation remnants") { isRemnantsPresented = true }
            }
        }
    }

    private var remnants: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Installation remnants").font(.headline)
            Text("These launchers point to missing files and are not counted as installed.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(viewModel.directInstallRemnants, id: \.path) { remnant in
                VStack(alignment: .leading, spacing: 2) {
                    Text(remnant.name)
                    Text(remnant.path).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
        .padding(16)
        .frame(width: 360, alignment: .leading)
    }
}
