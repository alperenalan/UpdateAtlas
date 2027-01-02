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

    var body: some View {
        TabView {
            generalPane.tabItem { Label(AppL10n.text("General"), systemImage: "gearshape") }
            updatesPane.tabItem { Label(AppL10n.text("Updates"), systemImage: "arrow.down.circle") }
            DiscoverySettingsView(viewModel: viewModel)
                .tabItem { Label(AppL10n.text("Discovery"), systemImage: "folder") }
            CatalogSettingsView(viewModel: viewModel)
                .tabItem { Label(AppL10n.text("Catalog"), systemImage: "books.vertical") }
            commandLinePane.tabItem { Label(AppL10n.text("Command line"), systemImage: "terminal") }
            aboutPane.tabItem { Label(AppL10n.text("About"), systemImage: "info.circle") }
        }
        .frame(width: 640, height: 580)
        .environment(\.locale, LanguageSettings.effectiveLocale(for: languageCode))
        .onChange(of: appearanceRawValue) { _, newValue in AppearanceSettings.apply(newValue) }
        .onChange(of: isMenuBarEnabled) { _, _ in UpdateAtlasMenuBarController.shared.refresh() }
        .onChange(of: showMenuBarCount) { _, _ in UpdateAtlasMenuBarController.shared.refresh() }
        .onChange(of: showMenuBarAppIcons) { _, _ in UpdateAtlasMenuBarController.shared.refresh() }
        .onChange(of: hideSystemPythonPackages) { _, _ in viewModel.updateDecisionsChanged() }
        .onChange(of: separateMajorUpgrades) { _, _ in viewModel.updateDecisionsChanged() }
    }

    private var generalPane: some View {
        Form {
            Section {
                Picker(AppL10n.text("Language"), selection: $languageCode) {
                    ForEach(LanguageSettings.primaryLanguages) { Text($0.displayTitle).tag($0.id) }
                }
                .onChange(of: languageCode) { _, newValue in
                    LanguageSettings.setLanguageCode(newValue)
                    UpdateAtlasMenuBarController.shared.refresh()
                }
                Picker(AppL10n.text("Appearance"), selection: $appearanceRawValue) {
                    ForEach(AppAppearance.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker(AppL10n.text("Accent color"), selection: $accentColorRawValue) {
                    ForEach(AppAccentColor.allCases) { Text($0.title).tag($0.rawValue) }
                }
            }
            Section(AppL10n.text("Background")) {
                SettingsToggle(title: AppL10n.text("Open when the Mac starts"), detail: launchAtLoginError, isOn: launchAtLogin)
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
            Section(AppL10n.text("Software List")) {
                Picker(AppL10n.text("Default view"), selection: $defaultView) {
                    ForEach(DefaultInventoryView.allCases) { Text($0.title).tag($0) }
                }
                Picker(selection: $viewModel.groupingMode) {
                    ForEach(GroupingMode.allCases) { Text($0.title).tag($0) }
                } label: {
                    Text(AppL10n.text("More Filters"))
                    Text(viewModel.groupingMode.explanation)
                }
                SettingsToggle(title: AppL10n.text("Exclude apps managed by macOS"),
                               detail: AppL10n.text("Changing this scans again."),
                               isOn: Binding(get: { !includeSystemApplications }, set: { includeSystemApplications = !$0 }))
                    .disabled(viewModel.isScanning)
                    .onChange(of: includeSystemApplications) { _, _ in Task { await viewModel.scan() } }
                LabeledContent {
                    Button(AppL10n.text("Show")) { OnboardingSettings.reset() }
                } label: {
                    Text(AppL10n.text("Welcome screen"))
                    Text(AppL10n.text("Shows the first page again."))
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            LaunchAtLoginService.shared.refreshStatus()
            launchAtLoginEnabled = LaunchAtLoginService.isEnabled()
            launchAtLoginError = LaunchAtLoginService.shared.statusMessage
        }
    }

    private var updatesPane: some View {
        Form {
            Section {
                AutomaticCheckPicker(service: viewModel.backgroundChecks)
            } footer: {
                AutomaticCheckNote(service: viewModel.backgroundChecks)
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Section(AppL10n.text("What counts as an update?")) {
                SettingsToggle(title: AppL10n.text("Show new major versions separately"),
                               detail: AppL10n.text("Such as 25 to 26. They are not counted and send no notification."),
                               isOn: $separateMajorUpgrades)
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
            NotificationSettingsGroup(checks: viewModel.backgroundChecks)
        }
        .formStyle(.grouped)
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

    @ViewBuilder
    private var commandLinePane: some View {
        if AppIdentity.isDevelopment {
            Text("Update Atlas Dev keeps its settings and scan history separate. Its bundled CLI stays inside the app; the installed update-atlas command belongs to the production app.")
                .foregroundStyle(.secondary)
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            CLIAITabView()
        }
    }

    private var aboutPane: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable().frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(AppIdentity.displayName).font(.title2.bold())
                            #if DEBUG
                            DebugBuildBadge()
                            #endif
                        }
                        Text(appVersionText).foregroundStyle(.secondary)
                    }
                }
                Text("See what is installed on your Mac and where each update comes from.")
                    .foregroundStyle(.secondary)
            }
            Section("Links") {
                LabeledContent {
                    Text(verbatim: "GPL-3.0-only")
                } label: {
                    Link(destination: AboutLinks.repositoryURL) {
                        Label("Open Source Repository", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                }
                Link(destination: AboutLinks.websiteURL) { Label("alperenalan.com", systemImage: "globe") }
            }
            Section {
                SupportDevelopmentLink()
            } footer: {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Update Atlas is free. Supporting development is optional and never changes scanning or update results.")
                    Text("Made in Istanbul by Alperen Alan")
                }
                .font(.callout).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }

    private var appVersionText: String {
        let info = Bundle.main.infoDictionary
        return String(format: String(localized: "Version %@ (Build %@)", bundle: AppL10n.bundle, locale: AppL10n.locale),
                      info?["CFBundleShortVersionString"] as? String ?? "—",
                      info?["CFBundleVersion"] as? String ?? "—")
    }
}
