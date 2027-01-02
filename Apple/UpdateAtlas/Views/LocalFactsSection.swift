import SwiftUI

extension LocalFacts {
    var lastOpenedText: String {
        if let lastOpenedAt { return AppL10n.relativeDate(lastOpenedAt, time: false) }
        return hasNoRecordedOpening ? AppL10n.text("Not recorded") : "—"
    }
    /// "Opened 4 months ago", for the list of apps that were not opened lately.
    var openedAgoText: String {
        guard let lastOpenedAt else { return AppL10n.text("Not recorded") }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = AppL10n.locale
        return String(format: AppL10n.text("Opened %@"), formatter.localizedString(for: lastOpenedAt, relativeTo: Date()))
    }
    var addedText: String { addedAt.map { AppL10n.relativeDate($0, time: false) } ?? "—" }
    var sizeText: String { sizeBytes.map { $0.formatted(.byteCount(style: .file).locale(AppL10n.locale)) } ?? "—" }
}

/// How the item is used, as far as this Mac knows it.
struct LocalFactsSection: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        let facts = application.localFacts
        // The line under the name already says it, unless our own words are shown there.
        let summary = application.packageProvenance?.summary.flatMap { $0 == application.purposeText ? nil : $0 } ?? ""
        if !summary.isEmpty || facts != LocalFacts() {
            Section {
                if !summary.isEmpty {
                    Text(summary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                if facts.lastOpenedAt != nil || facts.hasNoRecordedOpening {
                    LabeledContent(AppL10n.text("Last opened"), value: facts.lastOpenedText)
                        .help(AppL10n.text("The last opening that macOS recorded on this Mac."))
                }
                if facts.addedAt != nil {
                    LabeledContent(AppL10n.text("Added"), value: facts.addedText)
                        .help(AppL10n.text("When this copy was put in its folder. An update can reset the date."))
                }
                if facts.sizeBytes != nil { LabeledContent(AppL10n.text("Size"), value: facts.sizeText) }
                if let category = facts.category, category.title != application.purposeText {
                    LabeledContent(AppL10n.text("Category"), value: category.title)
                }
                if viewModel.isKept(application), application.isUnopened {
                    LabeledContent(AppL10n.text("Apps you keep")) {
                        Button(AppL10n.text("Show Again")) { viewModel.setKept(false, for: application) }
                    }
                }
            }
        }
    }
}

/// The user's own note. It is saved shortly after typing stops, and when the item or the app is closed.
struct NoteSection: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel
    @State private var text: String
    @FocusState private var isFocused: Bool

    init(application: InstalledApplication, viewModel: AppInventoryViewModel) {
        self.application = application
        self.viewModel = viewModel
        _text = State(initialValue: viewModel.note(for: application))
    }

    var body: some View {
        Section(AppL10n.text("Your note")) {
            TextField(AppL10n.text("Your note"), text: $text, prompt: Text(AppL10n.text("Why did you install this?")), axis: .vertical)
                .labelsHidden()
                .lineLimit(2...8)
                .focused($isFocused)
            if let error = viewModel.notesError {
                Label(error, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: takeFocusIfAsked)
        .onChange(of: viewModel.noteFocusID) { takeFocusIfAsked() }
        .task(id: text) {
            guard (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            save()
        }
        .onDisappear(perform: save)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in save() }
    }

    private func takeFocusIfAsked() {
        guard viewModel.noteFocusID == application.id else { return }
        // The field takes the keyboard only after the panel is on screen.
        Task {
            isFocused = true
            viewModel.noteFocusID = nil
        }
    }

    private func save() {
        guard text.trimmingCharacters(in: .whitespacesAndNewlines) != viewModel.note(for: application) else { return }
        viewModel.setNote(text, for: application)
    }
}
