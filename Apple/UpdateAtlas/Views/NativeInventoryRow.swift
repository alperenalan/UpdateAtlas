import Foundation

enum NativeInventoryRow: Equatable {
    case application(InstalledApplication, depth: Int, hasChildren: Bool, managedUpdates: Int, expanded: Bool)

    var application: InstalledApplication? {
        if case .application(let application, _, _, _, _) = self { return application }
        return nil
    }

    @MainActor
    static func snapshot(from model: AppInventoryViewModel) -> [Self] {
        let presentation = model.inventoryPresentation()
        let matchingIDs = presentation.matchingIDs
        // A flat list is ordered by name alone, so an indent would name the wrong owner.
        let isFlat = model.isFlatList
        return presentation.visible.map { application in
            let hasChildren = !isFlat && model.hasManagedChildren(application, among: matchingIDs)
            return .application(application, depth: isFlat ? 0 : model.hierarchyDepth(of: application, among: matchingIDs),
                                hasChildren: hasChildren,
                                managedUpdates: model.managedUpdateCount(for: application),
                                expanded: hasChildren && model.expandedManagerIDs.contains(application.id))
        }
    }
}
