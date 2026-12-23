import SwiftUI
import AppKit

struct ContentView: View {
    @ObservedObject var viewModel: AppInventoryViewModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage(OnboardingSettings.completedKey) private var hasCompletedOnboarding = false
    @ObservedObject private var languageSettings = LanguageSettings.shared
    @ObservedObject private var launchAtLoginService = LaunchAtLoginService.shared
    @State private var isOnboardingPresented = false
    @State private var didApplyStartupVisibility = false

    var body: some View {
        HStack(spacing: 0) {
            SidebarView(viewModel: viewModel)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    page.frame(maxWidth: .infinity, maxHeight: .infinity)
                    if section == .updates, viewModel.isInspectorPresented, viewModel.selectedApplication != nil {
                        InspectorView(viewModel: viewModel).frame(width: Theme.inspectorWidth)
                    }
                }
                StatusFooter(viewModel: viewModel)
            }
        }
        .foregroundStyle(Theme.text)
        .background(Theme.background)
        .ignoresSafeArea(.container, edges: .top)
        .environment(\.locale, languageSettings.effectiveLocale)
        .sheet(isPresented: Binding(
            get: { viewModel.isSupportReminderPresented && !isOnboardingPresented },
            set: { if !$0 { viewModel.dismissSupportReminder() } }
        )) {
            SupportReminderView(viewModel: viewModel)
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
                    for window in NSApp.windows where window.identifier?.rawValue == "main" || window.title == "Update Atlas" {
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
            for window in NSApp.windows where window.identifier?.rawValue == "main" || window.title == "Update Atlas" {
                window.orderOut(nil)
            }
        }
    }
}
