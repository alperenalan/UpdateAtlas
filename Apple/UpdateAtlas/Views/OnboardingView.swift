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
        VStack(spacing: 0) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().frame(width: 88, height: 88).accessibilityHidden(true)
            Text(AppL10n.text("All the software on your Mac, in one list"))
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
            VStack(alignment: .leading, spacing: 18) {
                point("square.grid.2x2", AppL10n.text("Finds installed software"),
                      AppL10n.text("Apps, games, command-line tools and packages."))
                point("checkmark.seal", AppL10n.text("Proves every update"),
                      AppL10n.text("What it cannot confirm is not shown as an update."))
                point("hand.raised", AppL10n.text("Installs nothing unless you ask"),
                      AppL10n.text("There is no account, and your list is not uploaded."))
            }
            .padding(.top, 28)
            Spacer(minLength: 20)
            if let startError {
                Label(startError, systemImage: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
                    .padding(.bottom, 10)
            }
            HStack(spacing: 14) {
                Toggle(AppL10n.text("Check every day on its own"), isOn: $checksDaily).toggleStyle(.checkbox)
                    .layoutPriority(1)
                Spacer(minLength: 12)
                Picker(AppL10n.text("Language"), selection: $preferences.languageCode) {
                    ForEach(LanguageSettings.primaryLanguages) { Text($0.displayTitle).tag($0.id) }
                }
                .labelsHidden().frame(minWidth: 120, maxWidth: 150)
            }
            Button {
                do { try onStart(preferences, checksDaily) } catch { startError = error.localizedDescription }
            } label: {
                Text(AppL10n.text("Start Scanning")).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 16)
        }
        .padding(.horizontal, 48)
        .padding(.vertical, 32)
        .frame(width: 540, height: 560)
        .environment(\.locale, LanguageSettings.effectiveLocale(for: preferences.languageCode))
        .onChange(of: preferences.languageCode) { _, newValue in
            LanguageSettings.setLanguageCode(newValue)
            UpdateAtlasMenuBarController.shared.refresh()
        }
    }

    private func point(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbol).font(.title).foregroundStyle(.tint)
                .frame(width: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
