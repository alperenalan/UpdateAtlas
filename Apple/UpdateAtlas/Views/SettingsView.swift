import SwiftUI
import AppKit

struct SettingsView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @AppStorage(InventorySettings.includeSystemApplicationsKey)
    private var includeSystemApplications = InventorySettings.defaultIncludeSystemApplications
    @AppStorage(InventorySettings.hideSystemPythonPackagesKey)
    private var hideSystemPythonPackages = InventorySettings.defaultHideSystemPythonPackages
    @AppStorage(InventorySettings.defaultViewKey)
    private var defaultView = InventorySettings.defaultView
    @AppStorage(AppearanceSettings.appearanceKey)
    private var appearanceRawValue = AppearanceSettings.defaultAppearance
    @AppStorage(AppearanceSettings.accentColorKey)
    private var accentColorRawValue = AppearanceSettings.defaultAccentColor
    @AppStorage(ReleaseChannelSettings.allowPrereleaseForStableKey)
    private var allowPrereleaseForStable = ReleaseChannelSettings.defaultAllowPrereleaseForStable
    @AppStorage(MenuBarSettings.enabledKey)
    private var isMenuBarEnabled = MenuBarSettings.defaultEnabled
    @AppStorage(MenuBarSettings.showCountKey)
    private var showMenuBarCount = MenuBarSettings.defaultShowCount
    @AppStorage(MenuBarSettings.showAppIconsKey)
    private var showMenuBarAppIcons = MenuBarSettings.defaultShowAppIcons
    @AppStorage(LanguageSettings.languageCodeKey)
    private var languageCode = LanguageSettings.defaultLanguageCode
    @State private var launchAtLoginEnabled = false
    @AppStorage(LaunchAtLoginService.openInMenuBarOnlyKey)
    private var openInMenuBarOnly = LaunchAtLoginService.defaultOpenInMenuBarOnly
    @State private var launchAtLoginError: String?

    @AppStorage(UpdateEvidenceSettings.separateMajorUpgradesKey) private var separateMajorUpgrades = true
    @AppStorage(UpdateEvidenceSettings.showHomebrewOnlyKey) private var showHomebrewOnly = false
    @State private var tab = Tab.general
    @State private var sourcesPage = SourcesPage.folders

    private enum Tab: CaseIterable, Identifiable {
        case general, sources, commandLine, about
        var id: Self { self }
        var title: String {
            switch self {
            case .general: AppL10n.text("General")
            case .sources: AppL10n.text("Sources")
            case .commandLine: AppL10n.text("Command line")
            case .about: AppL10n.text("About")
            }
        }
    }

    private enum SourcesPage { case folders, catalog }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(AppL10n.text("Settings")).font(.system(size: 22, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                ForEach(Tab.allCases) { item in
                    Button { tab = item } label: {
                        Text(item.title)
                            .font(.system(size: 14, weight: tab == item ? .semibold : .medium))
                            .foregroundStyle(tab == item ? Theme.text : Theme.muted)
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(tab == item ? Theme.selection : .clear, in: RoundedRectangle(cornerRadius: Theme.controlRadius))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 14)
            switch tab {
            case .general: generalPane
            case .sources: sourcesPane
            case .commandLine: commandLinePane
            case .about: aboutPane
            }
        }
        .frame(width: 720, height: 660)
        .foregroundStyle(Theme.text)
        .background(Theme.background)
        .environment(\.locale, LanguageSettings.effectiveLocale(for: languageCode))
        .onChange(of: appearanceRawValue) { _, newValue in AppearanceSettings.apply(newValue) }
        .onChange(of: isMenuBarEnabled) { _, _ in UpdateAtlasMenuBarController.shared.refresh() }
        .onChange(of: showMenuBarCount) { _, _ in UpdateAtlasMenuBarController.shared.refresh() }
        .onChange(of: showMenuBarAppIcons) { _, _ in UpdateAtlasMenuBarController.shared.refresh() }
        .onChange(of: hideSystemPythonPackages) { _, _ in viewModel.updateDecisionsChanged() }
        .onChange(of: separateMajorUpgrades) { _, _ in viewModel.updateDecisionsChanged() }
    }

    private var generalPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 14) {
                        labeledPicker(AppL10n.text("Language")) {
                            Picker(AppL10n.text("Language"), selection: $languageCode) {
                                ForEach(LanguageSettings.primaryLanguages) { Text($0.displayTitle).tag($0.id) }
                            }
                            .onChange(of: languageCode) { _, newValue in
                                LanguageSettings.setLanguageCode(newValue)
                                UpdateAtlasMenuBarController.shared.refresh()
                            }
                        }
                        labeledPicker(AppL10n.text("Appearance")) {
                            Picker(AppL10n.text("Appearance"), selection: $appearanceRawValue) {
                                ForEach(AppAppearance.allCases) { Text($0.title).tag($0.rawValue) }
                            }
                        }
                        labeledPicker(AppL10n.text("Automatic check")) {
                            AutomaticCheckPicker(service: viewModel.backgroundChecks)
                        }
                    }
                    AutomaticCheckNote(service: viewModel.backgroundChecks)
                }
                SettingsGroup(title: AppL10n.text("What counts as an update?")) {
                    SettingsToggle(title: AppL10n.text("Show new major versions separately"),
                                   detail: AppL10n.text("Such as 25 to 26. They are not counted and send no notification."),
                                   isFirst: true, isOn: $separateMajorUpgrades)
                    SettingsToggle(title: AppL10n.text("Show beta versions too"),
                                   detail: AppL10n.text("When off, only stable versions are compared. Applies to the next scan."),
                                   isOn: $allowPrereleaseForStable)
                    SettingsToggle(title: AppL10n.text("Show versions seen only on Homebrew"),
                                   detail: AppL10n.text("Can mislead when the publisher’s own updater has not confirmed them. Applies to the next scan."),
                                   isOn: $showHomebrewOnly)
                    SettingsToggle(title: AppL10n.text("Leave out system Python packages"),
                                   detail: AppL10n.text("They stay in the library and are not counted."),
                                   isOn: $hideSystemPythonPackages)
                }
                SettingsGroup(title: AppL10n.text("Background")) {
                    SettingsToggle(title: AppL10n.text("Open when the Mac starts"), detail: launchAtLoginError,
                                   isFirst: true, isOn: launchAtLogin)
                    if launchAtLoginEnabled {
                        SettingsToggle(title: AppL10n.text("Start in the menu bar at login"),
                                       detail: AppL10n.text("Starts without opening the window."), isOn: $openInMenuBarOnly)
                    }
                    SettingsToggle(title: AppL10n.text("Show Update Atlas in the menu bar"),
                                   detail: AppL10n.text("Closing the window keeps it running there."), isOn: $isMenuBarEnabled)
                    if isMenuBarEnabled {
                        SettingsToggle(title: AppL10n.text("Show the count in the menu bar"),
                                       detail: AppL10n.text("Only confirmed updates are counted."), isOn: $showMenuBarCount)
                        SettingsToggle(title: AppL10n.text("Show app icons beside updates in the menu"), isOn: $showMenuBarAppIcons)
                    }
                }
                NotificationSettingsGroup()
                SettingsGroup(title: AppL10n.text("Software List")) {
                    SettingsRow(title: AppL10n.text("Default view"), isFirst: true) {
                        Picker(AppL10n.text("Default view"), selection: $defaultView) {
                            ForEach(DefaultInventoryView.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden().fixedSize()
                    }
                    SettingsRow(title: AppL10n.text("More Filters"), detail: viewModel.groupingMode.explanation) {
                        Picker(AppL10n.text("More Filters"), selection: $viewModel.groupingMode) {
                            ForEach(GroupingMode.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden().fixedSize()
                    }
                    SettingsToggle(title: AppL10n.text("Exclude apps managed by macOS"),
                                   detail: AppL10n.text("Changing this scans again."),
                                   isOn: Binding(get: { !includeSystemApplications }, set: { includeSystemApplications = !$0 }))
                        .disabled(viewModel.isScanning)
                        .onChange(of: includeSystemApplications) { _, _ in Task { await viewModel.scan() } }
                    SettingsRow(title: AppL10n.text("Accent color"), detail: selectedAccentColor.title) {
                        HStack(spacing: 7) {
                            ForEach(AppAccentColor.allCases) { accent in
                                AccentSwatch(accent: accent, isSelected: accent == selectedAccentColor) {
                                    accentColorRawValue = accent.rawValue
                                }
                            }
                        }
                    }
                    SettingsRow(title: AppL10n.text("Welcome screen"), detail: AppL10n.text("Shows the first page again.")) {
                        Button(AppL10n.text("Show")) { OnboardingSettings.reset() }.atlasButton()
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 28)
        }
        .onAppear {
            LaunchAtLoginService.shared.refreshStatus()
            launchAtLoginEnabled = LaunchAtLoginService.isEnabled()
            launchAtLoginError = LaunchAtLoginService.shared.statusMessage
        }
    }

    private func labeledPicker(_ title: String, @ViewBuilder picker: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(Theme.muted).accessibilityHidden(true)
            picker().labelsHidden().controlSize(.large).fixedSize().frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { launchAtLoginEnabled },
            set: { newValue in
                do {
                    try LaunchAtLoginService.setEnabled(newValue)
                    launchAtLoginError = LaunchAtLoginService.shared.statusMessage
                } catch {
                    launchAtLoginError = error.localizedDescription
                }
                launchAtLoginEnabled = LaunchAtLoginService.isEnabled()
            }
        )
    }

    private var sourcesPane: some View {
        VStack(spacing: 0) {
            Picker(AppL10n.text("Sources"), selection: $sourcesPage) {
                Text("Discovery").tag(SourcesPage.folders)
                Text("Catalog").tag(SourcesPage.catalog)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            Group {
                if sourcesPage == .folders { DiscoverySettingsView(viewModel: viewModel) }
                else { CatalogSettingsView(viewModel: viewModel) }
            }
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private var commandLinePane: some View {
        if AppIdentity.isDevelopment {
            Text("Update Atlas Dev keeps its settings and scan history separate. Its bundled CLI stays inside the app; the installed update-atlas command belongs to the production app.")
                .foregroundStyle(Theme.muted)
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            CLIAITabView().scrollContentBackground(.hidden)
        }
    }

    private var aboutPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 18) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable().frame(width: 80, height: 80)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            Text(AppIdentity.displayName).font(.title.bold())
                            #if DEBUG
                            DebugBuildBadge()
                            #endif
                        }
                        Text(appVersionText).foregroundStyle(.secondary)
                    }
                }
                Text("See what is installed on your Mac and where each update comes from.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Label("Open Source", systemImage: "chevron.left.forwardslash.chevron.right")
                    Text(verbatim: "· GPL-3.0-only")
                        .foregroundStyle(.secondary)
                }
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Links").font(.headline)
                    Link(destination: AboutLinks.repositoryURL) {
                        Label("Open Source Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    Link(destination: AboutLinks.websiteURL) {
                        Label("alperenalan.com", systemImage: "globe")
                    }
                    SupportDevelopmentLink()
                    Text("Update Atlas is free. Supporting development is optional and never changes scanning or update results.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Divider()
                Text("Made in Istanbul by Alperen Alan")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var appVersionText: String {
        let info = Bundle.main.infoDictionary
        return String(format: String(localized: "Version %@ (Build %@)", bundle: AppL10n.bundle, locale: AppL10n.locale),
                      info?["CFBundleShortVersionString"] as? String ?? "—",
                      info?["CFBundleVersion"] as? String ?? "—")
    }

    private var selectedAccentColor: AppAccentColor {
        AppAccentColor(rawValue: accentColorRawValue) ?? .atlas
    }
}

/// One colour dot in the System Settings style: the selected dot carries an inner white mark,
/// and System shows the multicolour dot macOS uses for "follow the system accent".
private struct AccentSwatch: View {
    let accent: AppAccentColor
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            Circle()
                .fill(fill)
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5))
                .overlay {
                    if isSelected {
                        Circle().fill(.white).frame(width: 6, height: 6)
                    }
                }
                .padding(2)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(accent.title)
        .accessibilityLabel(accent.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var fill: AnyShapeStyle {
        if accent == .system {
            AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red],
                                          center: .center))
        } else {
            AnyShapeStyle(accent.previewColor)
        }
    }
}
