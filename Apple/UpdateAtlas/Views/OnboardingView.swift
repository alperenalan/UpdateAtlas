import AppKit
import SwiftUI

/// One page: what the app does, what it never does, and one choice. Everything else has a safe
/// default and lives in Settings.
struct OnboardingView: View {
    let onStart: (_ preferences: OnboardingPreferences, _ checksDaily: Bool) throws -> Void

    @State private var preferences = OnboardingPreferences.current()
    @State private var checksDaily = UserDefaults.standard.object(forKey: BackgroundCheckSettings.enabledKey) as? Bool ?? true
    @State private var startError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 26) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 104, height: 104).accessibilityHidden(true)
                Text(AppL10n.text("All the software on your Mac, in one list"))
                    .font(.system(size: 32, weight: .bold)).tracking(-0.5)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 20) {
                point("square.grid.2x2", AppL10n.text("Finds installed software"),
                      AppL10n.text("Apps, games, command-line tools and packages."))
                point("checkmark", AppL10n.text("Proves every update"),
                      AppL10n.text("What it cannot confirm is not shown as an update."))
                point("hand.raised", AppL10n.text("Installs nothing unless you ask"),
                      AppL10n.text("There is no account, and your list is not uploaded."))
            }
            .padding(.top, 32)
            Spacer(minLength: 16)
            if let startError {
                Text(startError).font(.system(size: 13)).foregroundStyle(Theme.attention).padding(.bottom, 10)
            }
            HStack(spacing: 14) {
                Toggle(AppL10n.text("Check every day on its own"), isOn: $checksDaily).toggleStyle(.checkbox)
                    .layoutPriority(1)
                Spacer(minLength: 12)
                Picker(AppL10n.text("Language"), selection: $preferences.languageCode) {
                    ForEach(LanguageSettings.primaryLanguages) { Text($0.displayTitle).tag($0.id) }
                }
                .labelsHidden().frame(minWidth: 140, maxWidth: 170)
                Button(AppL10n.text("Start Scanning")) {
                    do { try onStart(preferences, checksDaily) } catch { startError = error.localizedDescription }
                }
                .atlasButton(.primary)
                .fixedSize()
                .keyboardShortcut(.defaultAction)
            }
            .font(.system(size: 14))
        }
        .padding(.horizontal, 56)
        .padding(.vertical, 48)
        .frame(width: 720, height: 560)
        .foregroundStyle(Theme.text)
        .background(Theme.background)
        .environment(\.locale, LanguageSettings.effectiveLocale(for: preferences.languageCode))
        .onChange(of: preferences.languageCode) { _, newValue in
            LanguageSettings.setLanguageCode(newValue)
            UpdateAtlasMenuBarController.shared.refresh()
        }
    }

    private func point(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(.tint)
                .frame(width: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold))
                Text(detail).font(.system(size: 14.5)).foregroundStyle(Theme.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
