import AppKit
import SwiftUI

/// The one palette of the app. Every colour has a light and a dark value; text pairs meet WCAG AA.
enum Theme {
    static let background = color(light: 0xF7F9FC, dark: 0x0E1420)
    static let sidebar = color(light: 0xE9EEF6, dark: 0x141C2B)
    static let card = color(light: 0xFFFFFF, dark: 0x182233)
    static let line = color(light: 0xD5DDEA, dark: 0x28344A)
    static let text = color(light: 0x111A2B, dark: 0xEAF0FA)
    static let muted = color(light: 0x51607A, dark: 0xA3B3CB)
    static let accent = color(light: 0x1558C0, dark: 0x6DB3FF)
    static let button = color(light: 0x1A66DB, dark: 0x1A66DB)
    static let secondaryButton = color(light: 0xD8E1EF, dark: 0x243148)
    static let attention = color(light: 0x855400, dark: 0xF2BC5B)
    static let attentionCard = color(light: 0xFFF5DF, dark: 0x2C2618)
    static let selection = color(light: 0xD6E3F8, dark: 0x22314C)
    static let good = color(light: 0x0B6B5C, dark: 0x7FD1C0)

    static let sidebarWidth: CGFloat = 232
    static let inspectorWidth: CGFloat = 356
    static let cardRadius: CGFloat = 14
    static let controlRadius: CGFloat = 10

    private static func color(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(value >> 16 & 0xFF) / 255, green: CGFloat(value >> 8 & 0xFF) / 255,
                           blue: CGFloat(value & 0xFF) / 255, alpha: 1)
        })
    }
}

/// Filled buttons of the main window. `primary` marks the one recommended step of a card or panel.
struct AtlasButtonStyle: ButtonStyle {
    enum Role { case primary, secondary }
    var role: Role = .secondary
    var fillsWidth = false
    @Environment(\.isEnabled) private var isEnabled
    @AppStorage(AppearanceSettings.accentColorKey) private var accentRawValue = AppearanceSettings.defaultAccentColor

    func makeBody(configuration: Configuration) -> some View {
        let accent = AppAccentColor(rawValue: accentRawValue) ?? .atlas
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(fillsWidth ? 2 : 1)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, fillsWidth ? 6 : 0)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 34)
            .foregroundStyle(role == .primary ? (accent.prefersDarkCheckmark ? Color.black : .white) : Theme.text)
            .background(role == .primary ? accent.buttonColor : Theme.secondaryButton,
                        in: RoundedRectangle(cornerRadius: Theme.controlRadius))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: Theme.controlRadius))
    }
}

extension View {
    func atlasButton(_ role: AtlasButtonStyle.Role = .secondary, fillsWidth: Bool = false) -> some View {
        buttonStyle(AtlasButtonStyle(role: role, fillsWidth: fillsWidth))
    }

    func cardSurface(_ fill: Color = Theme.card, border: Color = Theme.line) -> some View {
        background(fill, in: RoundedRectangle(cornerRadius: Theme.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius).strokeBorder(border, lineWidth: 1))
    }
}

struct PageHeader<Actions: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.4)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { actions }
        }
    }
}

struct SectionTitle: View {
    let title: String
    let note: String
    var color = Theme.text

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
                .accessibilityAddTraits(.isHeader)
            Text(note).font(.system(size: 13)).foregroundStyle(Theme.muted)
        }
    }
}

/// "26.1218.42203 → 26.1218.51550" with only the changed part emphasised.
struct VersionChange: View {
    let installed: String
    let latest: String

    var body: some View {
        let (installed, latest) = Self.withoutBuild(installed: installed, latest: latest)
        let split = Self.split(installed: installed, latest: latest)
        return (Text(verbatim: installed + " → " + split.shared)
            + Text(verbatim: split.changed).fontWeight(.semibold).foregroundColor(Theme.text))
            .font(.system(size: 13.5, design: .monospaced))
            .foregroundStyle(Theme.muted)
            .lineLimit(1)
            .truncationMode(.middle)
            .accessibilityLabel(AppL10n.text("\(installed) to \(latest)"))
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

    /// Homebrew writes "1.6.3,6436761342181376"; the build after the comma matters only when the versions match.
    static func withoutBuild(installed: String, latest: String) -> (String, String) {
        let old = String(installed.prefix { $0 != "," }), new = String(latest.prefix { $0 != "," })
        return old == new || old.isEmpty || new.isEmpty ? (installed, latest) : (old, new)
    }
}
