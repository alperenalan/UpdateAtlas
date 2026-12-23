import SwiftUI

/// Manager output and scan problems, below every page because they are not tied to one.
struct StatusFooter: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @ObservedObject private var directUpdater = DirectUpdateService.shared
    @State private var isOutputExpanded = true
    @State private var isIssuesExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            if !directUpdater.managerOutput.isEmpty, let itemID = directUpdater.managerApplicationID {
                panel(isExpanded: $isOutputExpanded) {
                    Text(directUpdater.managerOutput).font(.callout.monospaced())
                } label: {
                    Label([AppL10n.text("Terminal Output"), viewModel.applications.first { $0.id == itemID }?.name]
                        .compactMap { $0 }.joined(separator: " · "), systemImage: "terminal")
                }
            }
            if let warning = viewModel.scanError {
                if viewModel.scanDiagnostics.isEmpty {
                    bar { Label(warning, systemImage: "info.circle").foregroundStyle(.secondary) }
                } else {
                    panel(isExpanded: $isIssuesExpanded) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(viewModel.scanDiagnostics.enumerated()), id: \.offset) { _, issue in
                                Text(issue.message)
                            }
                        }
                    } label: {
                        Label(warning, systemImage: "info.circle").foregroundStyle(.secondary)
                    }
                }
            }
        }
        .font(.callout)
        .onChange(of: directUpdater.managerOutput.isEmpty) { _, isEmpty in if isEmpty { isOutputExpanded = true } }
    }

    private func panel(isExpanded: Binding<Bool>, @ViewBuilder content: () -> some View,
                       @ViewBuilder label: () -> some View) -> some View {
        let content = content(), label = label()
        return bar {
            DisclosureGroup(isExpanded: isExpanded) {
                ScrollView {
                    content.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 140)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            } label: { label }
        }
    }

    private func bar(@ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) {
            Divider()
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
        }
        .background(.bar)
    }
}
