import SwiftUI
import AppKit

struct ContentView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage(OnboardingSettings.completedKey) private var hasCompletedOnboarding = false
    @ObservedObject private var languageSettings = LanguageSettings.shared
    @ObservedObject private var directUpdater = DirectUpdateService.shared
    @ObservedObject private var launchAtLoginService = LaunchAtLoginService.shared
    @State private var isOnboardingPresented = false
    @State private var didApplyStartupVisibility = false

    var body: some View {
        NavigationSplitView {
            SidebarView(viewModel: viewModel)
                .navigationSplitViewColumnWidth(min: 190, ideal: 215, max: 300)
        } detail: {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .bottom, spacing: 0) { StatusFooter(viewModel: viewModel) }
                .toolbar { toolbar }
                .inspector(isPresented: isInspectorShown) {
                    InspectorView(viewModel: viewModel)
                        .inspectorColumnWidth(min: 280, ideal: 320, max: 440)
                }
        }
        .environment(\.locale, languageSettings.effectiveLocale)
        .sheet(isPresented: Binding(
            get: { viewModel.isSupportReminderPresented && !isOnboardingPresented },
            set: { if !$0 { viewModel.dismissSupportReminder() } }
        )) {
            SupportReminderView(viewModel: viewModel)
                .environment(\.locale, languageSettings.effectiveLocale)
        }
        .sheet(isPresented: Binding(
            get: { directUpdater.isBatchPresented && !isOnboardingPresented },
            set: { directUpdater.isBatchPresented = $0 }
        )) {
            UpdateBatchView(viewModel: viewModel)
                .environment(\.locale, languageSettings.effectiveLocale)
        }
        .onAppear {
            viewModel.isInspectorPresented = viewModel.selectedApplication != nil
            UpdateNotificationService.shared.attach { ids in
                viewModel.revealNotificationItems(ids)
                openWindow(id: "main")
                NSApp.activate()
            }
            UpdateAtlasMenuBarController.shared.attach(
                viewModel: viewModel,
                openMainWindow: {
                    openWindow(id: "main")
                    for window in NSApp.windows where window.isUpdateAtlasMain {
                        window.makeKeyAndOrderFront(nil)
                    }
                },
                openSettingsWindow: { openSettings() }
            )
            applyStartupVisibilityIfNeeded()
        }
        .onChange(of: launchAtLoginService.hasRecordedLaunchEvent) { _, _ in
            applyStartupVisibilityIfNeeded()
        }
        .onChange(of: hasCompletedOnboarding) { _, completed in
            if OnboardingSettings.shouldPresent(
                completed: completed,
                uninstalling: SelfUninstallService.shared.isUninstalling
            ) {
                openWindow(id: "main")
                NSApp.activate()
                isOnboardingPresented = true
            }
        }
        .sheet(isPresented: $isOnboardingPresented) {
            OnboardingView { preferences, checksDaily in
                try preferences.save()
                let checks = viewModel.backgroundChecks
                if checksDaily, !checks.isEnabled { checks.setInterval(.daily) }
                checks.setEnabled(checksDaily)
                viewModel.selectedFilterID = preferences.defaultView.filterID
                hasCompletedOnboarding = true
                isOnboardingPresented = false
                UpdateAtlasMenuBarController.shared.refresh()
                Task {
                    await UpdateNotificationService.shared.requestPermissionIfEnabled()
                    await viewModel.start()
                }
            }
            .interactiveDismissDisabled()
        }
        .task {
            guard !SelfUninstallService.shared.isUninstalling else { return }
            if hasCompletedOnboarding {
                await UpdateNotificationService.shared.requestPermissionIfEnabled()
                await viewModel.start()
            } else {
                isOnboardingPresented = true
            }
        }
    }

    private var isInspectorShown: Binding<Bool> {
        Binding(
            get: { section != .history && viewModel.isInspectorPresented && viewModel.selectedApplication != nil },
            set: { viewModel.isInspectorPresented = $0 }
        )
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if section != .history {
            ToolbarItem(placement: .primaryAction) { ScanButton(viewModel: viewModel) }
            if section == .library {
                ToolbarItem(placement: .primaryAction) { LibraryFilterMenu(viewModel: viewModel) }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    viewModel.isInspectorPresented.toggle()
                } label: {
                    Label(inspectorTitle, systemImage: "sidebar.trailing")
                }
                .help(inspectorTitle)
                .disabled(viewModel.selectedApplication == nil)
            }
        }
    }

    private var inspectorTitle: String {
        isInspectorShown.wrappedValue ? AppL10n.text("Hide Inspector") : AppL10n.text("Show Inspector")
    }

    private var section: AppSection { AppSection(filterID: viewModel.selectedFilterID) }

    @ViewBuilder
    private var page: some View {
        switch section {
        case .updates: UpdatesView(viewModel: viewModel)
        case .library: ApplicationListView(viewModel: viewModel)
        case .history: InstallationHistoryView(viewModel: viewModel)
        }
    }

    private func applyStartupVisibilityIfNeeded() {
        guard !didApplyStartupVisibility, launchAtLoginService.hasRecordedLaunchEvent else { return }
        didApplyStartupVisibility = true
        guard hasCompletedOnboarding, launchAtLoginService.shouldStartQuietlyInMenuBar else { return }
        DispatchQueue.main.async {
            for window in NSApp.windows where window.isUpdateAtlasMain {
                window.orderOut(nil)
            }
        }
    }
}

extension NSWindow {
    /// The title names the current page, so only the scene's identifier tells the main window apart.
    var isUpdateAtlasMain: Bool { identifier?.rawValue.hasPrefix("main") == true }
}
