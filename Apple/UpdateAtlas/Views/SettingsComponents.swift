import SwiftUI

/// A titled card of setting rows separated by hairlines.
struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content }.cardSurface()
        }
    }
}

struct SettingsRow<Control: View>: View {
    let title: String
    var detail: String?
    var isFirst = false
    @ViewBuilder var control: Control

    var body: some View {
        VStack(spacing: 0) {
            if !isFirst { Theme.line.frame(height: 1) }
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .medium))
                    if let detail {
                        Text(detail).font(.system(size: 13)).foregroundStyle(Theme.muted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                control
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
        }
    }
}

struct SettingsToggle: View {
    let title: String
    var detail: String?
    var isFirst = false
    @Binding var isOn: Bool

    var body: some View {
        SettingsRow(title: title, detail: detail, isFirst: isFirst) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
                .accessibilityHint(detail ?? "")
        }
    }
}
