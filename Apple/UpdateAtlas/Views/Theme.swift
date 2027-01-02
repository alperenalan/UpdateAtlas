import SwiftUI

/// The interface uses system colours, text styles and controls. Only the brand colour is our own.
enum Theme {
    static let brand = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0x6D / 255, green: 0xB3 / 255, blue: 1, alpha: 1)
            : NSColor(srgbRed: 0x15 / 255, green: 0x58 / 255, blue: 0xC0 / 255, alpha: 1)
    })
}

/// A state colour that gives way to the selection's own text colour on a selected row.
private struct StateColor: ViewModifier {
    let color: Color
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View {
        content.foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(color))
    }
}

extension View {
    /// Rows and section headers end at the same edge, so their buttons stand in one column.
    func fullWidthRow() -> some View { frame(maxWidth: .infinity, alignment: .leading) }

    func stateColor(_ color: Color) -> some View { modifier(StateColor(color: color)) }
}

/// "26.1218.42203 → 26.1218.51550" with only the changed part emphasised.
enum VersionChange {
    static func text(installed: String, latest: String) -> Text {
        let (installed, latest) = withoutBuild(installed: installed, latest: latest)
        let split = split(installed: installed, latest: latest)
        return Text(verbatim: installed + " → " + split.shared) + Text(verbatim: split.changed).fontWeight(.semibold)
    }

    static func spoken(installed: String, latest: String) -> String {
        let (installed, latest) = withoutBuild(installed: installed, latest: latest)
        return AppL10n.text("\(installed) to \(latest)")
    }

    static func split(installed: String, latest: String) -> (shared: String, changed: String) {
        let separators: Set<Character> = [".", "_", "-"]
        let common = zip(installed, latest).prefix { $0 == $1 }.count
        guard common < latest.count else { return ("", latest) }
        var shared = latest.prefix(common)
        if common == installed.count, let next = latest.dropFirst(common).first, separators.contains(next) {
            shared = latest.prefix(common + 1)
        } else {
            while let last = shared.last, !separators.contains(last) { shared.removeLast() }
        }
        return (String(shared), String(latest.dropFirst(shared.count)))
    }

    static func withoutBuild(_ version: String) -> String {
        let short = String(version.prefix { $0 != "," })
        return short.isEmpty ? version : short
    }

    /// Homebrew writes "1.6.3,6436761342181376"; the build after the comma matters only when the versions match.
    static func withoutBuild(installed: String, latest: String) -> (String, String) {
        let old = String(installed.prefix { $0 != "," }), new = String(latest.prefix { $0 != "," })
        return old == new || old.isEmpty || new.isEmpty ? (installed, latest) : (old, new)
    }
}
