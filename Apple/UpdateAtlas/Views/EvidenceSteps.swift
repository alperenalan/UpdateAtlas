import SwiftUI

/// The state of one item in the words of the list and the inspector.
enum ItemStatus: Equatable {
    case confirmed, awaitingDecision, skipped, current, managed, managedBySystem, updatedElsewhere, checking, unchecked

    enum Tone { case accent, attention, good, neutral
        var color: Color {
            switch self {
            case .accent: .accentColor
            case .attention: .orange
            case .good: .green
            case .neutral: .secondary
            }
        }
    }

    init(_ application: InstalledApplication) {
        switch application.updateCheck.availability {
        case .updateAvailable:
            self = SkippedVersions.contains(application) ? .skipped : application.isAwaitingDecision ? .awaitingDecision : .confirmed
        case .upToDate: self = .current
        // Steam or a skills folder has no app above it, so "another app" would be wrong.
        case .managedExternally: self = application.parentManagerName == nil ? .updatedElsewhere : .managed
        case .managedBySystem: self = .managedBySystem
        case .checking: self = .checking
        case .notChecked, .checkFailed, .sourcePending: self = .unchecked
        }
    }

    var title: String {
        switch self {
        case .confirmed: AppL10n.text("Update Available")
        case .awaitingDecision: AppL10n.text("Waiting for your decision")
        case .skipped: AppL10n.text("Skipped")
        case .current: AppL10n.text("Up to Date")
        case .managed: AppL10n.text("Managed by another app")
        case .managedBySystem: AppL10n.text("Managed by macOS")
        case .updatedElsewhere: AppL10n.text("Updated elsewhere")
        case .checking: AppL10n.text("Checking…")
        case .unchecked: AppL10n.text("Could not be checked")
        }
    }

    var verdict: String { self == .confirmed ? AppL10n.text("Update confirmed") : title }

    var tone: Tone {
        switch self {
        case .confirmed: .accent
        case .awaitingDecision: .attention
        case .current: .good
        case .skipped, .managed, .managedBySystem, .updatedElsewhere, .checking, .unchecked: .neutral
        }
    }

    var symbolName: String? {
        switch self {
        case .confirmed: "arrow.down.circle.fill"
        case .awaitingDecision: "questionmark.circle.fill"
        case .current: "checkmark.circle.fill"
        default: nil
        }
    }
}

struct EvidenceStep: Identifiable, Equatable {
    enum State { case confirmed, attention, unknown }

    let id: String
    let value: String
    let detail: String
    let state: State

    static func steps(for application: InstalledApplication) -> [EvidenceStep] {
        let check = application.updateCheck
        return installed(application) + [source(check)] + compatibility(check) + [comparison(application)]
    }

    private static func installed(_ application: InstalledApplication) -> [EvidenceStep] {
        if application.componentInfo[RunningVersionMetadata.evidenceKey] != nil,
           let bundled = application.componentInfo[RunningVersionMetadata.bundleVersionKey] {
            return [
                EvidenceStep(id: AppL10n.text("Written in the package"), value: bundled,
                             detail: AppL10n.text("The number macOS shows"), state: .attention),
                EvidenceStep(id: AppL10n.text("Actually running"), value: application.displayVersion,
                             detail: AppL10n.text("The app downloaded this version and runs it"), state: .confirmed)
            ]
        }
        let detail = application.packageProvenance.map { String(format: AppL10n.text("Read from %@"), $0.manager.title) }
            ?? (application.path.hasSuffix(".app") ? AppL10n.text("Read from the app") : AppL10n.text("Read from the installation"))
        return [EvidenceStep(id: AppL10n.text("Installed"), value: application.versionLabel, detail: detail, state: .confirmed)]
    }

    private static func source(_ check: UpdateCheckResult) -> EvidenceStep {
        guard let source = check.source else {
            return EvidenceStep(id: AppL10n.text("Source"), value: AppL10n.text("No source checked"),
                                detail: check.detail, state: .unknown)
        }
        let failed = check.availability == .checkFailed
        return EvidenceStep(id: AppL10n.text("Source"), value: source.title,
                            detail: failed ? check.detail : check.checkedAt.map { AppL10n.relativeDate($0) } ?? "",
                            state: failed ? .attention : .confirmed)
    }

    private static func compatibility(_ check: UpdateCheckResult) -> [EvidenceStep] {
        let title = AppL10n.text("Right for this Mac?")
        if check.holdReason == .incompatibleSystem || check.holdReason == .otherPlatform {
            return [EvidenceStep(id: title, value: AppL10n.text("No"), detail: check.holdExplanation ?? "", state: .attention)]
        }
        guard check.availability == .updateAvailable else { return [] }
        if let minimum = check.facts?.minimumSystem {
            return [EvidenceStep(id: title, value: AppL10n.text("Yes"),
                                 detail: String(format: AppL10n.text("macOS %@ or later"), minimum), state: .confirmed)]
        }
        return [EvidenceStep(id: title, value: AppL10n.text("Not stated"),
                             detail: AppL10n.text("The source names no system requirement."), state: .unknown)]
    }

    private static func comparison(_ application: InstalledApplication) -> EvidenceStep {
        let check = application.updateCheck
        let title = AppL10n.text("Comparison")
        if let candidate = check.candidateVersion, let explanation = check.holdExplanation {
            return EvidenceStep(id: title, value: String(format: AppL10n.text("%@ is not an update for you"), candidate),
                                detail: explanation, state: .confirmed)
        }
        switch check.availability {
        case .updateAvailable:
            let detail = check.isMajorUpgrade == true
                ? AppL10n.text("New major version. Check whether your license covers it.")
                : check.facts?.build.map { String(format: AppL10n.text("Build %@"), $0) } ?? check.detail
            return EvidenceStep(id: title, value: String(format: AppL10n.text("%@ is newer"), check.latestVersion ?? "?"),
                                detail: detail, state: check.isMajorUpgrade == true ? .attention : .confirmed)
        case .upToDate:
            return EvidenceStep(id: title, value: AppL10n.text("No newer version"),
                                detail: check.latestVersion.map { String(format: AppL10n.text("Latest version: %@"), $0) } ?? check.detail,
                                state: .confirmed)
        default:
            return EvidenceStep(id: title, value: AppL10n.text("Not compared"),
                                detail: check.source == nil ? "" : check.detail, state: .unknown)
        }
    }
}

struct EvidenceStepRow: View {
    let step: EvidenceStep

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(step.id).font(.callout).foregroundStyle(.secondary)
                Text(step.value).fontWeight(.medium).textSelection(.enabled)
                if !step.detail.isEmpty {
                    Text(step.detail).font(.callout).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        // A form centres a narrow row; every step starts at the same edge.
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch step.state {
        case .confirmed: "checkmark.circle.fill"
        case .attention: "exclamationmark.triangle.fill"
        case .unknown: "minus.circle"
        }
    }

    private var color: Color {
        switch step.state {
        case .confirmed: .green
        case .attention: .orange
        case .unknown: .secondary
        }
    }
}
