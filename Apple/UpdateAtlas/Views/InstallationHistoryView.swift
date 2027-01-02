import SwiftUI

struct InstallationHistoryView: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        let applications = Dictionary(viewModel.applications.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        Group {
            if viewModel.historyEvents.isEmpty, viewModel.historyError == nil {
                ContentUnavailableView(
                    "No History Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("The first complete scan creates a baseline. Later scans record newly detected software and installed version changes.")
                )
            } else {
                List {
                    if let error = viewModel.historyError {
                        Label(error, systemImage: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
                    }
                    ForEach(HistoryDay.groups(of: viewModel.historyEvents)) { group in
                        Section(group.title) {
                            ForEach(group.events) { event in
                                HistoryEventRow(event: event, application: applications[event.itemID],
                                                showsTime: group.isToday) {
                                    viewModel.revealApplication(id: event.itemID)
                                }
                            }
                        }
                    }
                }
                .listStyle(.inset)
            }
        }
        .navigationTitle(AppL10n.text("History"))
        .navigationSubtitle(AppL10n.text("Installations and version changes seen on this Mac"))
    }
}

/// Today's events together, everything older by month.
struct HistoryDay: Identifiable {
    let id: String
    let title: String
    let isToday: Bool
    var events: [InstallationHistoryEvent]

    static func groups(of events: [InstallationHistoryEvent], now: Date = Date(),
                       calendar: Calendar = .current) -> [HistoryDay] {
        var result: [HistoryDay] = []
        for event in events.sorted(by: { $0.observedAt > $1.observedAt }) {
            let isToday = calendar.isDate(event.observedAt, inSameDayAs: now)
            let month = calendar.dateComponents([.year, .month], from: event.observedAt)
            let id = isToday ? "today" : "\(month.year ?? 0)-\(month.month ?? 0)"
            if result.last?.id == id {
                result[result.count - 1].events.append(event)
            } else {
                let title = isToday ? AppL10n.text("Today")
                    : event.observedAt.formatted(.dateTime.month(.wide).year().locale(AppL10n.locale))
                result.append(HistoryDay(id: id, title: title, isToday: isToday, events: [event]))
            }
        }
        return result
    }
}

struct HistoryEventRow: View {
    let event: InstallationHistoryEvent
    let application: InstalledApplication?
    let showsTime: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let application {
                    ApplicationIcon(application: application, size: 28)
                } else {
                    Image(systemName: "shippingbox").foregroundStyle(.secondary).frame(width: 28, height: 28)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.name).fontWeight(.medium).lineLimit(1)
                    Text(Self.summary(event)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(showsTime ? event.observedAt.formatted(.dateTime.hour().minute().locale(AppL10n.locale))
                     : event.observedAt.formatted(.dateTime.day().month(.wide).locale(AppL10n.locale)))
                    .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .fullWidthRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(application == nil)
        .accessibilityElement(children: .combine)
    }

    static func summary(_ event: InstallationHistoryEvent) -> String {
        switch event.kind {
        case .versionChanged:
            let (old, new) = VersionChange.withoutBuild(installed: event.previousVersion ?? "?", latest: event.version ?? "?")
            return String(format: AppL10n.text("Moved from %@ to %@"), old, new)
        case .newlyDetected:
            return event.version.map { String(format: AppL10n.text("%@ installed"), VersionChange.withoutBuild($0)) } ?? AppL10n.text("New software detected")
        case .reappeared:
            return AppL10n.text("Software detected again") + (event.version.map { " · " + VersionChange.withoutBuild($0) } ?? "")
        }
    }
}
