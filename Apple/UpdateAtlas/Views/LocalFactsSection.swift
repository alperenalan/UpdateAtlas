import SwiftUI

extension LocalFacts {
    var lastOpenedText: String {
        if let lastOpenedAt { return AppL10n.relativeDate(lastOpenedAt, time: false) }
        return hasNoRecordedOpening ? AppL10n.text("Not recorded") : "—"
    }
    var addedText: String { addedAt.map { AppL10n.relativeDate($0, time: false) } ?? "—" }
    var sizeText: String { sizeBytes.map { $0.formatted(.byteCount(style: .file).locale(AppL10n.locale)) } ?? "—" }
}

/// What the item is and how it is used, for the moment when its name says nothing any more.
struct LocalFactsSection: View {
    let application: InstalledApplication

    var body: some View {
        let facts = application.localFacts
        let summary = application.packageProvenance?.summary ?? ""
        if !summary.isEmpty || facts != LocalFacts() {
            Section {
                if !summary.isEmpty {
                    Text(summary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                if let category = facts.category { LabeledContent(AppL10n.text("Category"), value: category.title) }
                if facts.lastOpenedAt != nil || facts.hasNoRecordedOpening {
                    LabeledContent(AppL10n.text("Last opened"), value: facts.lastOpenedText)
                        .help(AppL10n.text("The last opening that macOS recorded on this Mac."))
                }
                if facts.addedAt != nil {
                    LabeledContent(AppL10n.text("Added"), value: facts.addedText)
                        .help(AppL10n.text("When this copy was put in its folder. An update can reset the date."))
                }
                if facts.sizeBytes != nil { LabeledContent(AppL10n.text("Size"), value: facts.sizeText) }
            }
        }
    }
}

/// The user's own note. It is saved shortly after typing stops, and when the item or the app is closed.
struct NoteSection: View {
    let application: InstalledApplication
    @ObservedObject var viewModel: AppInventoryViewModel
    @State private var text: String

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
            if let error = viewModel.notesError {
                Label(error, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.secondary)
            }
        }
        .task(id: text) {
            guard (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            save()
        }
        .onDisappear(perform: save)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in save() }
    }

    private func save() {
        guard text.trimmingCharacters(in: .whitespacesAndNewlines) != viewModel.note(for: application) else { return }
        viewModel.setNote(text, for: application)
    }
}
