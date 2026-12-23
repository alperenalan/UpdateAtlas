import SwiftUI

struct InstallationHistoryView: View {
    @ObservedObject var viewModel: AppInventoryViewModel

    var body: some View {
        let applications = Dictionary(viewModel.applications.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                PageHeader(title: AppL10n.text("History"),
                           subtitle: AppL10n.text("Installations and version changes seen on this Mac")) { EmptyView() }
                if let error = viewModel.historyError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 13)).foregroundStyle(Theme.attention)
                }
                if viewModel.historyEvents.isEmpty {
                    ContentUnavailableView(
                        "No History Yet",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("The first complete scan creates a baseline. Later scans record newly detected software and installed version changes.")
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.top, 90)
                }
                ForEach(HistoryDay.groups(of: viewModel.historyEvents)) { group in
                    VStack(alignment: .leading, spacing: 11) {
                        Text(group.title).font(.system(size: 15, weight: .semibold))
                            .accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            ForEach(group.events) { event in
                                if event.id != group.events.first?.id { Theme.line.frame(height: 1) }
                                HistoryEventRow(event: event, application: applications[event.itemID],
                                                showsTime: group.isToday) {
                                    viewModel.revealApplication(id: event.itemID)
                                }
                            }
                        }
                        .cardSurface()
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 28)
            .frame(maxWidth: 960, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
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
            HStack(spacing: 12) {
                if let application {
                    ApplicationIcon(application: application, size: 32)
                } else {
                    Image(systemName: "shippingbox").foregroundStyle(Theme.muted).frame(width: 32, height: 32)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(event.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                    Text(Self.summary(event)).font(.system(size: 13)).foregroundStyle(Theme.muted).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(showsTime ? event.observedAt.formatted(.dateTime.hour().minute().locale(AppL10n.locale))
                     : event.observedAt.formatted(.dateTime.day().month(.wide).locale(AppL10n.locale)))
                    .font(.system(size: 13).monospacedDigit()).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(application == nil)
        .accessibilityElement(children: .combine)
    }

    static func summary(_ event: InstallationHistoryEvent) -> String {
        let version = event.version ?? "?"
        switch event.kind {
        case .versionChanged:
            return String(format: AppL10n.text("Moved from %@ to %@"), event.previousVersion ?? "?", version)
        case .newlyDetected:
            return event.version.map { String(format: AppL10n.text("%@ installed"), $0) } ?? AppL10n.text("New software detected")
        case .reappeared:
            return AppL10n.text("Software detected again") + (event.version.map { " · \($0)" } ?? "")
        }
    }
}
