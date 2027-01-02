import SwiftUI

struct InventoryTableCell: View {
    let row: NativeInventoryRow
    let column: InventoryColumn
    let isSpacious: Bool
    @ObservedObject var viewModel: AppInventoryViewModel
    @AppStorage(AppearanceSettings.accentColorKey)
    private var accentColorRawValue = AppearanceSettings.defaultAccentColor

    var body: some View {
        Group {
            switch row {
            case .application(let app, let depth, let hasChildren, let managedUpdates, let expanded):
                applicationCell(app, depth: depth, hasChildren: hasChildren,
                                managedUpdates: managedUpdates, expanded: expanded)
            }
        }
        .tint((AppAccentColor(rawValue: accentColorRawValue) ?? .atlas).effectiveColor)
        .font(isSpacious ? .body : .callout)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, isSpacious ? 9 : 5)
    }

    @ViewBuilder
    private func applicationCell(_ app: InstalledApplication, depth: Int, hasChildren: Bool,
                                 managedUpdates: Int, expanded: Bool) -> some View {
        switch column {
        case .name:
            HStack(spacing: 6) {
                if depth > 0 { Color.clear.frame(width: CGFloat(depth) * 15 - 6) }
                if hasChildren {
                    Button {
                        viewModel.toggleExpanded(app)
                        viewModel.clearSelectionIfHidden()
                    } label: {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                            .font(.caption)
                            .frame(width: 18, height: 34)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "Managed items:", bundle: AppL10n.bundle, locale: AppL10n.locale) + " " + app.name)
                    .accessibilityValue(expanded ? String(localized: "Expanded", bundle: AppL10n.bundle, locale: AppL10n.locale) : String(localized: "Collapsed", bundle: AppL10n.bundle, locale: AppL10n.locale))
                } else { Color.clear.frame(width: 18, height: 34) }
                ApplicationIcon(application: app, size: isSpacious ? 30 : 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(app.name).fontWeight(.medium).lineLimit(1)
                        if viewModel.isFavorite(app) {
                            Image(systemName: "star.fill").font(.caption2).stateColor(.yellow)
                                .accessibilityLabel(AppL10n.text("Favorite"))
                        }
                        if app.inventoryReleaseChannel != "notApplicable", app.releaseChannel.kind != .stable {
                            ChannelBadge(channel: app.releaseChannel, compact: true)
                        }
                    }
                    if let subtitle = subtitle(app) {
                        Text(subtitle).font(isSpacious ? .caption : .caption2)
                            .foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
            }
        case .installedVersion:
            Text(app.versionLabel).monospacedDigit().lineLimit(1).truncationMode(.middle)
        case .latestVersion:
            Text(app.updateCheck.latestVersion ?? "—").monospacedDigit()
                .stateColor(app.isConfirmedUpdate ? .accentColor : .secondary)
                .lineLimit(1).truncationMode(.middle)
        case .checkSource:
            Text(app.updateCheck.source?.plainTitle ?? "—").foregroundStyle(.secondary).lineLimit(1)
        case .company:
            if let company = viewModel.companyName(for: app) {
                Label {
                    Text(company).lineLimit(1)
                } icon: {
                    CompanyLogo(name: company)
                }
            } else {
                Text(verbatim: "—").foregroundStyle(.secondary)
            }
        case .lastOpened:
            Text(app.localFacts.lastOpenedText).foregroundStyle(.secondary).lineLimit(1)
        case .added:
            Text(app.localFacts.addedText).foregroundStyle(.secondary).lineLimit(1)
        case .size:
            Text(app.localFacts.sizeText).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
        case .category:
            Text(app.localFacts.category?.title ?? "—").foregroundStyle(.secondary).lineLimit(1)
        case .type: Text(app.typeTitle).lineLimit(1)
        case .parent: Text(app.parentManagerName ?? "—").lineLimit(1)
        case .updateMechanism:
            if app.mechanism == .appStore {
                Label(app.mechanismName, systemImage: "apple.logo").lineLimit(2)
            } else if app.mechanism == .homebrew {
                Label(app.mechanismName, systemImage: app.mechanism.symbolName).lineLimit(2)
            } else { Text(app.mechanismName).lineLimit(2) }
        case .mechanismStatus: StatusLabel(status: app.status)
        case .openSource:
            Text(app.isOpenSource.map { $0 ? String(localized: "Yes", bundle: AppL10n.bundle, locale: AppL10n.locale) : String(localized: "No", bundle: AppL10n.bundle, locale: AppL10n.locale) }
                 ?? String(localized: "Unknown", bundle: AppL10n.bundle, locale: AppL10n.locale))
        case .updateStatus:
            VStack(alignment: .leading, spacing: 2) {
                if managedUpdates > 0 && !app.isConfirmedUpdate {
                    Label(AppL10n.plural("%lld managed updates", singular: "%lld managed update", count: managedUpdates),
                          systemImage: "arrow.down.circle")
                        .stateColor(.accentColor).lineLimit(1)
                } else {
                    let status = ItemStatus(app)
                    HStack(spacing: 6) {
                        // A sign on every current row would hide the few that need attention.
                        if status.tone != .good, let symbol = status.symbolName { Image(systemName: symbol).stateColor(status.tone.color) }
                        Text(status.title).lineLimit(1).foregroundStyle([.neutral, .good].contains(status.tone) ? .secondary : .primary)
                    }
                }
            }
        }
    }

    /// What the item is for, and whose copy it is where the list does not show its owner above it.
    private func subtitle(_ app: InstalledApplication) -> String? {
        let owner = viewModel.isFlatList
            ? app.parentManagerName.map { String(localized: "Managed by", bundle: AppL10n.bundle, locale: AppL10n.locale) + " " + $0 } : nil
        let showsCategory = !viewModel.visibleColumns.contains(.category)
        let parts = [viewModel.descriptionLine(for: app, includesCategory: showsCategory),
                     app.packageProvenance?.environmentLabel ?? owner].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
