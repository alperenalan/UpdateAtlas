import AppKit
import SwiftUI
import XCTest
@testable import UpdateAtlas

final class NativeInventoryTableTests: XCTestCase {
    @MainActor
    private func preservingPreferences(_ body: () throws -> Void) rethrows {
        let keys = [InventoryColumn.defaultsKey, InventoryColumn.widthDefaultsKey]
        let saved = keys.map { UserDefaults.standard.object(forKey: $0) }
        defer {
            for (key, value) in zip(keys, saved) {
                if let value { UserDefaults.standard.set(value, forKey: key) }
                else { UserDefaults.standard.removeObject(forKey: key) }
            }
        }
        try body()
    }

    @MainActor
    private func model(_ applications: [InstalledApplication] = []) -> AppInventoryViewModel {
        let model = AppInventoryViewModel(initialApplications: applications)
        model.selectedFilterID = InventoryScope.allInOne.id
        model.visibleColumns = InventoryColumn.defaults
        model.columnWidths = Dictionary(uniqueKeysWithValues: InventoryColumn.allCases.map { ($0, $0.defaultWidth) })
        return model
    }

    @MainActor
    func testHeaderAndColumnsUseNativeResizeAndVisibilityAffordances() {
        preservingPreferences {
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model())
            let scroll = coordinator.makeScrollView()
            let table = scroll.documentView as! NSTableView
            XCTAssertNotNil(table.headerView)
            XCTAssertGreaterThan(table.headerView!.frame.height, 0)
            XCTAssertTrue(table.allowsColumnResizing)
            XCTAssertEqual(table.columnAutoresizingStyle, .uniformColumnAutoresizingStyle)
            XCTAssertFalse(table.usesAlternatingRowBackgroundColors)
            XCTAssertTrue(scroll.hasHorizontalScroller)
            for column in table.tableColumns {
                let kind = InventoryColumn(rawValue: column.identifier.rawValue)!
                XCTAssertTrue(column.resizingMask.contains(.userResizingMask))
                XCTAssertTrue(column.resizingMask.contains(.autoresizingMask))
                XCTAssertEqual(column.minWidth, kind.minimumWidth)
                XCTAssertEqual(coordinator.tableView(table, userCanChangeVisibilityOf: column), !kind.isRequired)
            }
        }
    }

    @MainActor
    func testUserWidthPersistsButAutomaticResizeDoesNotReplaceItsPreference() {
        preservingPreferences {
            let model = model()
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model)
            let scroll = coordinator.makeScrollView()
            let table = scroll.documentView as! NSTableView
            let column = table.tableColumns.first { $0.identifier.rawValue == InventoryColumn.installedVersion.rawValue }!
            let savedWidth = model.width(for: .installedVersion)
            column.width = 235
            coordinator.tableViewColumnDidResize(Notification(name: NSTableView.columnDidResizeNotification,
                                                              object: table, userInfo: ["NSTableColumn": column]))
            XCTAssertEqual(model.width(for: .installedVersion), savedWidth)
            coordinator.recordUserColumnWidth(column, kind: .installedVersion)
            coordinator.update(from: model)
            XCTAssertEqual(column.width, 235, accuracy: 0.1)
            XCTAssertEqual(model.width(for: .installedVersion), 235, accuracy: 0.1)
            let restored = AppInventoryViewModel()
            XCTAssertEqual(restored.width(for: .installedVersion), 235, accuracy: 0.1)
        }
    }

    @MainActor
    func testColumnsWithoutFactsHideWithoutChangingTheSavedChoice() {
        preservingPreferences {
            let model = model([application("one")])
            model.visibleColumns = [.name, .updateStatus, .size]
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model)
            let table = coordinator.makeScrollView().documentView as! NSTableView
            let size = table.tableColumns.first { $0.identifier.rawValue == InventoryColumn.size.rawValue }!
            XCTAssertTrue(model.emptyColumns.isEmpty)
            XCTAssertFalse(size.isHidden)
            model.selectedFilterID = LibraryCategory(model.applications[0]).id
            coordinator.update(from: model)
            XCTAssertTrue(size.isHidden)
            XCTAssertTrue(model.visibleColumns.contains(.size))
        }
    }

    @MainActor
    func testRowDensityFollowsAvailableDetailWidth() {
        preservingPreferences {
            let model = model([application("one")])
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model, availableWidth: 900)
            let scroll = coordinator.makeScrollView()
            let table = scroll.documentView as! NSTableView
            XCTAssertEqual(InventoryTableLayout(availableWidth: 900).rowHeight, 40)
            XCTAssertFalse(InventoryTableLayout(availableWidth: 900).isSpacious)
            coordinator.update(from: model, availableWidth: 1_600)
            XCTAssertEqual(table.rowHeight, 46)
            XCTAssertTrue(InventoryTableLayout(availableWidth: 1_600).isSpacious)
            coordinator.update(from: model, availableWidth: 900)
            XCTAssertEqual(table.rowHeight, 40)
        }
    }

    @MainActor
    func testSelectedRowTextTurnsLightOnTheSelectionColour() throws {
        try preservingPreferences {
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model([application("one")]))
            let table = coordinator.makeScrollView().documentView as! NSTableView
            let column = table.tableColumns.first { $0.identifier.rawValue == InventoryColumn.installedVersion.rawValue }
            let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: column, row: 0) as? NSTableCellView)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 46), styleMask: .borderless,
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .aqua)
            window.contentView = cell

            func textBrightness(_ style: NSView.BackgroundStyle) throws -> CGFloat {
                cell.backgroundStyle = style
                RunLoop.main.run(until: Date().addingTimeInterval(0.2))
                cell.layoutSubtreeIfNeeded()
                let image = try XCTUnwrap(cell.bitmapImageRepForCachingDisplay(in: cell.bounds))
                cell.cacheDisplay(in: cell.bounds, to: image)
                var values: [CGFloat] = []
                for x in 0..<image.pixelsWide {
                    for y in 0..<image.pixelsHigh {
                        if let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.8 {
                            values.append(color.brightnessComponent)
                        }
                    }
                }
                XCTAssertFalse(values.isEmpty, "The cell drew no text")
                return values.reduce(0, +) / CGFloat(max(1, values.count))
            }

            XCTAssertLessThan(try textBrightness(.normal), 0.4)
            XCTAssertGreaterThan(try textBrightness(.emphasized), 0.8)
        }
    }

    @MainActor
    func testNativeSortDescriptorsUseNumericInventoryOrdering() {
        preservingPreferences {
            let nine = application("nine", version: "2.0.9")
            let ten = application("ten", version: "2.0.10")
            let model = model([ten, nine])
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model)
            let scroll = coordinator.makeScrollView()
            let table = scroll.documentView as! NSTableView
            table.sortDescriptors = [NSSortDescriptor(key: InventoryColumn.installedVersion.rawValue, ascending: true)]
            coordinator.tableView(table, sortDescriptorsDidChange: [])
            coordinator.update(from: model)
            XCTAssertEqual(coordinator.rows.compactMap { $0.application?.id }, [nine.id, ten.id])
            table.sortDescriptors = [NSSortDescriptor(key: InventoryColumn.installedVersion.rawValue, ascending: false)]
            coordinator.tableView(table, sortDescriptorsDidChange: [])
            coordinator.update(from: model)
            XCTAssertEqual(coordinator.rows.compactMap { $0.application?.id }, [ten.id, nine.id])
        }
    }

    @MainActor
    func testFlatInventoryRowsRemainSelectableAndNilSelectionStaysEmpty() {
        preservingPreferences {
            let app = application("app")
            let model = model([app])
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model)
            let scroll = coordinator.makeScrollView()
            let table = scroll.documentView as! NSTableView
            XCTAssertEqual(coordinator.rows.count, 1)
            XCTAssertTrue(coordinator.tableView(table, shouldSelectRow: 0))
            XCTAssertEqual(table.selectedRow, -1)
            model.selectedApplicationID = app.id
            coordinator.update(from: model)
            XCTAssertEqual(table.selectedRow, 0)
            model.clearSelection()
            coordinator.update(from: model)
            XCTAssertEqual(table.selectedRow, -1)
        }
    }

    @MainActor
    func testFilteringFlatRowsKeepsKeyboardNavigationInSync() {
        preservingPreferences {
            let app = application("app")
            let model = model([app])
            XCTAssertEqual(model.visibleTableApplicationIDs, [app.id])
            model.selectedApplicationID = app.id
            model.selectedFilterID = "update.updateAvailable"
            model.clearSelectionIfHidden()
            XCTAssertNil(model.selectedApplicationID)
            XCTAssertTrue(model.visibleTableApplicationIDs.isEmpty)
            XCTAssertTrue(NativeInventoryRow.snapshot(from: model).isEmpty)
            XCTAssertEqual(model.applications.count, 1)
            model.selectAdjacent(offset: 1)
            XCTAssertNil(model.selectedApplicationID)
            model.selectedFilterID = InventoryScope.allInOne.id
            model.selectAdjacent(offset: 1)
            XCTAssertEqual(model.selectedApplicationID, app.id)
        }
    }

    @MainActor
    func testNativeSelectionAndColumnVisibilityStayInSyncWithModel() {
        preservingPreferences {
            let app = application("app")
            let model = model([app])
            let coordinator = NativeInventoryTable.Coordinator(viewModel: model)
            let scroll = coordinator.makeScrollView()
            let table = scroll.documentView as! NSTableView
            table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
            coordinator.tableViewSelectionDidChange(Notification(name: NSTableView.selectionDidChangeNotification, object: table))
            XCTAssertEqual(model.selectedApplicationID, app.id)
            let column = table.tableColumns.first { $0.identifier.rawValue == InventoryColumn.updateMechanism.rawValue }!
            column.isHidden = true
            coordinator.tableView(table, userDidChangeVisibilityOf: [column])
            coordinator.update(from: model)
            XCTAssertFalse(model.visibleColumns.contains(.updateMechanism))
            XCTAssertTrue(column.isHidden)
            XCTAssertFalse(AppInventoryViewModel().visibleColumns.contains(.updateMechanism))
            model.toggleColumn(.updateMechanism)
            coordinator.update(from: model)
            XCTAssertFalse(column.isHidden)
        }
    }

    @MainActor
    func testColumnWidthCannotBeBelowMinimumOrNonfinite() {
        preservingPreferences {
            let model = model()
            model.setColumnWidth(10, for: .name)
            XCTAssertEqual(model.width(for: .name), InventoryColumn.name.minimumWidth)
            model.setColumnWidth(.nan, for: .name)
            model.setColumnWidth(.infinity, for: .name)
            XCTAssertEqual(model.width(for: .name), InventoryColumn.name.minimumWidth)
        }
    }

    private func application(_ id: String, version: String = "1.0") -> InstalledApplication {
        InstalledApplication(
            inventoryID: id, path: "/Applications/" + id + ".app", name: id,
            bundleIdentifier: "test." + id, displayVersion: version, buildVersion: "1",
            teamIdentifier: nil, status: .needsCatalog, mechanism: .unknown,
            mechanismName: "Unknown", confidence: .low, evidence: [],
            parentManagerBundleIdentifier: nil, parentManagerName: nil, vendorURL: nil,
            catalogEntryID: nil, notes: "", kind: .application, packageProvenance: nil
        )
    }
}
