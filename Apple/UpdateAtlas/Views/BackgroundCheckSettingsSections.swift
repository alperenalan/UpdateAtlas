import AppKit
import SwiftUI

/// "Off" and every interval in one picker, instead of a switch that enables a second control.
struct AutomaticCheckPicker: View {
    @ObservedObject var service: BackgroundCheckService

    var body: some View {
        Picker(AppL10n.text("Automatic check"), selection: Binding(
            get: { service.isEnabled ? service.interval.rawValue : 0 },
            set: { value in
                if let interval = CheckInterval(rawValue: value) { service.setInterval(interval) }
                service.setEnabled(value != 0)
            }
        )) {
            Text(AppL10n.text("Off")).tag(0)
            ForEach(CheckInterval.allCases) { Text($0.title).tag($0.rawValue) }
        }
    }
}

struct AutomaticCheckNote: View {
    @ObservedObject var service: BackgroundCheckService

    var body: some View {
        Text([next, AppL10n.text("Checks run while Update Atlas is open, including in the menu bar. They pause during sleep and never install updates. Quit stops the schedule.")]
            .compactMap { $0 }.joined(separator: " "))
    }

    private var next: String? {
        guard service.isEnabled, let date = service.nextCheckDate else { return nil }
        if service.isRunningScheduledScan { return AppL10n.text("Checking now…") }
        if date <= Date() { return AppL10n.text("Waiting for the current task") + "." }
        return AppL10n.text("Next check") + ": " + AppL10n.relativeDate(date) + "."
    }
}

struct NotificationSettingsGroup: View {
    @ObservedObject var checks: BackgroundCheckService
    @ObservedObject private var notifications = UpdateNotificationService.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Section(AppL10n.text("Notifications")) {
            SettingsToggle(title: AppL10n.text("Send notifications"), detail: AppL10n.text("Only once for each version."),
                           isOn: Binding(get: { notifications.isEnabled },
                                         set: { value in Task { await notifications.setEnabled(value) } }))
            if notifications.isEnabled {
                if !checks.isEnabled {
                    Label(AppL10n.text("The automatic check is off, so notifications come only after you start a scan."), systemImage: "info.circle")
                        .font(.callout).foregroundStyle(.secondary)
                }
                SettingsToggle(title: AppL10n.text("Play notification sound"),
                               isOn: Binding(get: { notifications.soundEnabled }, set: { notifications.soundEnabled = $0 }))
                SettingsToggle(title: AppL10n.text("Notify for applications"),
                               isOn: Binding(get: { notifications.notifyApplications }, set: { notifications.notifyApplications = $0 }))
                SettingsToggle(title: AppL10n.text("Notify for games"),
                               isOn: Binding(get: { notifications.notifyGames }, set: { notifications.notifyGames = $0 }))
                SettingsToggle(title: AppL10n.text("Notify for packages & CLI tools"),
                               isOn: Binding(get: { notifications.notifyPackages }, set: { notifications.notifyPackages = $0 }))
                LabeledContent {
                    if notifications.isRequestingPermission { ProgressView().controlSize(.small) }
                    if notifications.permission == .notRequested {
                        // Before macOS has asked, System Settings has nothing to change yet.
                        Button("Allow Notifications…") { Task { await notifications.setEnabled(true) } }
                            .disabled(notifications.isRequestingPermission)
                    } else if notifications.permission != .allowed {
                        Button("Open macOS Notification Settings") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
                        }
                    } else {
                        Button("Send Test Notification") { Task { await notifications.sendTestNotification() } }
                    }
                } label: {
                    Text(notifications.permission.title)
                    if let error = notifications.errorMessage { Text(error) }
                }
            }
        }
        .task { await notifications.refreshPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await notifications.refreshPermission() } }
        }
    }
}
