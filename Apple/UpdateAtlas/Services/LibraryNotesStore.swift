import Foundation

/// The user's own words about their software: why it is here, and whether it is a favorite.
/// Entries outlive an uninstall, so a note is there again when the app comes back.
struct LibraryNotesStore {
    struct Entry: Codable, Equatable {
        var name: String
        var note = ""
        var isFavorite = false
        var updatedAt: Date
    }

    private struct Document: Codable {
        var schemaVersion = 1
        var entries: [String: Entry] = [:]
    }

    enum NotesError: Error { case unsupportedSchema }

    static var defaultURL: URL {
        InstallationHistoryStore.defaultURL.deletingLastPathComponent().appendingPathComponent("library-notes-v1.json")
    }

    private let fileURL: URL?
    private var document = Document()
    let loadError: Error?

    /// A nil URL is an in-memory store, for previews and tests.
    init(fileURL: URL? = LibraryNotesStore.defaultURL) {
        self.fileURL = fileURL
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else {
            loadError = nil
            return
        }
        do {
            let decoded = try JSONDecoder().decode(Document.self, from: Data(contentsOf: fileURL))
            guard decoded.schemaVersion == 1 else { throw NotesError.unsupportedSchema }
            document = decoded
            loadError = nil
        } catch {
            // Never overwrite notes that we cannot read.
            loadError = error
        }
    }

    /// An app keeps its note when it moves to another folder, so its bundle identifier is the key.
    /// These keys are permanent: changing them would orphan what people wrote.
    static func key(for application: InstalledApplication) -> String {
        let isApp = application.path.hasSuffix(".app") && application.packageProvenance == nil
        return isApp && !application.bundleIdentifier.isEmpty
            ? "bundle:" + application.bundleIdentifier.lowercased() : application.inventoryID
    }

    func entry(for application: InstalledApplication) -> Entry? { document.entries[Self.key(for: application)] }

    mutating func update(_ application: InstalledApplication, at date: Date = Date(), _ change: (inout Entry) -> Void) throws {
        if let loadError { throw loadError }
        let key = Self.key(for: application)
        let old = document.entries[key]
        var entry = old ?? Entry(name: application.name, updatedAt: date)
        change(&entry)
        entry.note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard entry.note != old?.note ?? "" || entry.isFavorite != old?.isFavorite ?? false else { return }
        entry.name = application.name
        entry.updatedAt = date
        var next = document
        next.entries[key] = entry.note.isEmpty && !entry.isFavorite ? nil : entry
        if let fileURL {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: fileURL, options: .atomic)
        }
        document = next
    }
}
