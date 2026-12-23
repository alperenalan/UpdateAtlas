import SwiftUI

/// The library: everything that was found, with its checked source and state.
struct ApplicationListView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @FocusState private var isSearchFocused: Bool
    @State private var isRemnantsPresented = false

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: AppL10n.text("Library"), subtitle: coverage) {
                    TextField(AppL10n.text("Search"), text: $viewModel.searchText, prompt: Text(AppL10n.text("Search")))
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($isSearchFocused)
                        .padding(.horizontal, 12)
                        .frame(width: 190, height: 34)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                        .overlay(RoundedRectangle(cornerRadius: Theme.controlRadius)
                            .strokeBorder(isSearchFocused ? Theme.accent : Theme.line, lineWidth: 1))
                    ScanButton(viewModel: viewModel)
                }
                .padding(.horizontal, 32)
                chips
                ZStack {
                    NativeInventoryTable(viewModel: viewModel, availableWidth: geometry.size.width - 40)
                    if !viewModel.hasMatchingApplications { emptyState }
                }
                .padding(.horizontal, 20)
            }
            .padding(.top, 28)
            .overlay(alignment: .trailing) {
                // Over the table, so that opening details never moves its columns.
                if viewModel.isInspectorPresented, viewModel.selectedApplication != nil {
                    InspectorView(viewModel: viewModel)
                        .frame(width: Theme.inspectorWidth)
                        .shadow(color: .black.opacity(0.18), radius: 12, x: -4)
                }
            }
        }
        .onChange(of: isSearchFocused) { _, focused in viewModel.isSearchFieldFocused = focused }
        .onDisappear { viewModel.isSearchFieldFocused = false }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    chip(AppL10n.text("All"), count: viewModel.applications.count, id: InventoryScope.allInOne.id)
                    ForEach(viewModel.categoryFilters) { chip($0.title, count: $0.count, id: $0.id) }
                    if let filter = specialFilter { chip(filter.title, count: filter.count, id: filter.id) }
                }
                .padding(.leading, 32)
                .padding(.vertical, 1)
            }
            .scrollIndicators(.never)
            Menu {
                filterMenu
            } label: {
                Image(systemName: "line.3.horizontal.decrease")
                    .frame(width: 34, height: 34).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
            .help("More Filters")
            .accessibilityLabel(Text("More Filters"))
            .padding(.trailing, 28)
            .popover(isPresented: $isRemnantsPresented) { remnants }
        }
    }

    private func chip(_ title: String, count: Int, id: String) -> some View {
        let isSelected = viewModel.selectedFilterID == id
        return Button { viewModel.openFilter(id) } label: {
            HStack(spacing: 7) {
                Text(title).fontWeight(isSelected ? .semibold : .medium)
                Text(count, format: .number).foregroundStyle(Theme.muted).monospacedDigit()
            }
            .font(.system(size: 13))
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(isSelected ? Theme.selection : Theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Theme.accent : Theme.line, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// A specialist filter chosen from the menu or in Settings shows up as a chip of its own.
    private var specialFilter: InventoryFilter? {
        guard viewModel.selectedFilterID != InventoryScope.allInOne.id else { return nil }
        return specialFilters.first { $0.id == viewModel.selectedFilterID }
    }

    private var specialFilters: [InventoryFilter] {
        viewModel.filters.filter { filter in
            if case .category = filter.kind { return false }
            return filter.id != InventoryScope.allInOne.id && filter.id != DefaultInventoryView.updateAvailable.filterID
        }
    }

    @ViewBuilder
    private var filterMenu: some View {
        Section(AppL10n.text("More Filters")) {
            ForEach(specialFilters) { filter in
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

    private var coverage: String {
        guard !viewModel.applications.isEmpty else { return AppL10n.text("Not scanned yet") }
        let summary = viewModel.coverageSummary
        return [
            "\(summary.verifiedItemCount) " + AppL10n.text("verified"),
            "\(summary.managerOwnedItemCount) " + AppL10n.text("managed by another app"),
            "\(summary.uncheckedItemCount) " + AppL10n.text("could not be checked")
        ].joined(separator: " · ")
    }
}
