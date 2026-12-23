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
                panel(title: [AppL10n.text("Terminal Output"), viewModel.applications.first { $0.id == itemID }?.name]
                        .compactMap { $0 }.joined(separator: " · "),
                      symbol: "terminal", isExpanded: $isOutputExpanded) {
                    Text(directUpdater.managerOutput).font(.system(size: 12, design: .monospaced))
                }
            }
            if let warning = viewModel.scanError {
                panel(title: warning, symbol: "info.circle",
                      isExpanded: viewModel.scanDiagnostics.isEmpty ? nil : $isIssuesExpanded) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(viewModel.scanDiagnostics.enumerated()), id: \.offset) { _, issue in
                            Text(issue.message).font(.system(size: 12))
                        }
                    }
                }
            }
        }
        .onChange(of: directUpdater.managerOutput.isEmpty) { _, isEmpty in if isEmpty { isOutputExpanded = true } }
    }

    private func panel(title: String, symbol: String, isExpanded: Binding<Bool>?,
                       @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { isExpanded?.wrappedValue.toggle() } label: {
                HStack(spacing: 8) {
                    Image(systemName: symbol)
                    Text(title).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let isExpanded { Image(systemName: isExpanded.wrappedValue ? "chevron.down" : "chevron.up") }
                }
                .font(.system(size: 13)).foregroundStyle(Theme.muted)
                .frame(minHeight: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isExpanded == nil)
            if isExpanded?.wrappedValue == true {
                ScrollView {
                    content().textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 140)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 6)
        .background(Theme.sidebar)
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}
