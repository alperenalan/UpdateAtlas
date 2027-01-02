import Testing
import Foundation
@testable import UpdateAtlas

@Suite("Inventory presentation")
@MainActor
struct InventoryPresentationTests {
    @Test("The requested clients have their own type and stay in the games view")
    func gameClientsHaveDistinctType() {
        for bundleID in ["com.valvesoftware.steam", "com.gog.galaxy",
                         "org.prismlauncher.PrismLauncher", "com.epicgames.EpicGamesLauncher",
                         "com.nvidia.gfnpc.mall"] {
            #expect(ApplicationScanner.isGameClient(bundleIdentifier: bundleID))
            let client = application(id: bundleID, name: bundleID, version: "1",
                bundleIdentifier: bundleID, kind: .gameClient)
            #expect(client.kind.title == String(localized: "Game Client", bundle: AppL10n.bundle,
                locale: AppL10n.locale))
            #expect(InventoryScope.games.includes(client))
            #expect(!InventoryScope.applications.includes(client))
            #expect(client.contributesToGameCount)
        }
        #expect(!ApplicationScanner.isGameClient(bundleIdentifier: "org.blenderfoundation.blender"))

        let brewed = application(id: "steam-cask", name: "Steam", version: "1",
            bundleIdentifier: "com.valvesoftware.steam", kind: .gameClient,
            packageManager: .homebrewCask)
        #expect(InventoryScope.games.includes(brewed))
        #expect(InventoryScope.homebrewInstallations.includes(brewed))
    }

    @Test("Installed-version sorting is numeric and reverses on a second header click")
    func installedVersionSortIsNumeric() {
        let old = application(id: "old", name: "Beta", version: "1.0")
        let nine = application(id: "nine", name: "Zeta", version: "2.0.9")
        let ten = application(id: "ten", name: "Alpha", version: "2.0.10")
        let model = AppInventoryViewModel(initialApplications: [nine, ten, old])
        model.selectedFilterID = InventoryScope.allInOne.id

        model.sort(by: .installedVersion)
        #expect(model.visibleApplications.map(\.id) == [old.id, nine.id, ten.id])

        model.sort(by: .installedVersion)
        #expect(model.visibleApplications.map(\.id) == [ten.id, nine.id, old.id])
    }

    @Test("A search shows a child of a closed owner as a row of its own")
    func childSearchIsNeverHidden() {
        let parent = application(id: "manager", name: "Manager", version: "1.0")
        let child = application(
            id: "extension", name: "Extension", version: "2.0",
            parentInventoryID: parent.id, kind: .extension
        )
        let unrelated = application(id: "other", name: "Other", version: "1.0")
        let model = AppInventoryViewModel(initialApplications: [unrelated, child, parent])
        model.selectedFilterID = InventoryScope.allInOne.id
        #expect(model.visibleApplications.map(\.id) == [parent.id, unrelated.id])
        model.searchText = "Extension"

        #expect(model.visibleApplications.map(\.id) == [child.id])
        #expect(NativeInventoryRow.snapshot(from: model).count == 1)
        model.searchText = "com.example.extension"
        #expect(model.visibleApplications.isEmpty)
    }

    @Test("Search matches names and companies, not identifiers or mechanisms")
    func searchUsesOnlyVisibleIdentity() {
        let brewPackage = application(id: "formula", name: "Alpha", version: "1",
            bundleIdentifier: "org.example.hidden-token", mechanism: .homebrew,
            packageManager: .homebrewFormula)
        let chrome = application(id: "chrome", name: "Chrome", version: "1",
            bundleIdentifier: "com.google.Chrome")
        let model = AppInventoryViewModel(initialApplications: [brewPackage, chrome])
        model.selectedFilterID = InventoryScope.allInOne.id
        for query in ["homebrew", "hidden-token", "formula"] {
            model.searchText = query
            #expect(model.visibleApplications.isEmpty)
        }
        model.searchText = "Alpha"
        #expect(model.visibleApplications.map(\.id) == [brewPackage.id])
        model.searchText = "Google"
        #expect(model.visibleApplications.map(\.id) == [chrome.id])
    }

    @Test("Primary navigation has distinct destinations and the inventory has no duplicate category headers")
    func primaryNavigationShowsOneFlatInventory() {
        let standard = application(id: "standard", name: "Standard", version: "1")
        let apple = application(id: "apple", name: "Apple App", version: "1", mechanism: .system)
        let vm = application(id: "vm", name: "Guest", version: "1", kind: .virtualMachine)
        let brew = application(id: "brew", name: "brew", version: "1", kind: .package,
                               packageManager: .homebrewFormula)
        let pip = application(id: "pip", name: "pip", version: "1", kind: .package,
                              packageManager: .pythonPip)
        let model = AppInventoryViewModel(initialApplications: [standard, apple, vm, brew, pip])
        model.selectedFilterID = InventoryScope.allInOne.id

        let primary = model.primaryStatusFilters + model.primaryLibraryFilters
        #expect(Set(primary.map(\.id)).count == primary.count)
        #expect(Set(primary.map(\.id)).isDisjoint(with: model.additionalFilters.map(\.id)))
        #expect(Set((primary + model.additionalFilters).map(\.id)) == Set(model.filters.map(\.id)))
        #expect(model.primaryLibraryFilters.map(\.id) == [
            InventoryScope.allInOne.id, InventoryScope.applications.id, InventoryScope.games.id,
            InventoryScope.packageManagers.id, InventoryScope.homebrewInstallations.id,
            InventoryScope.commandLineTools.id,
            InventoryScope.virtualMachinesAndBottles.id
        ])
        #expect(NativeInventoryRow.snapshot(from: model).compactMap(\.application?.id).count == 5)

        model.selectedFilterID = InventoryScope.applications.id
        #expect(model.scopeFilters.first { $0.id == InventoryScope.applications.id }?.count == 3)
        #expect(NativeInventoryRow.snapshot(from: model).compactMap(\.application?.id).count == 3)

        model.selectedFilterID = InventoryScope.packageManagers.id
        #expect(model.packageManagerFilters.first?.count == 2)
        #expect(NativeInventoryRow.snapshot(from: model).compactMap(\.application?.id).count == 2)
    }

    @Test("Homebrew installations and dependencies have separate sidebar destinations")
    func homebrewRoleFilters() {
        let direct = application(id: "direct", name: "Direct", version: "1", kind: .commandLineTool,
                                 packageManager: .homebrewFormula)
        let dependency = application(id: "dependency", name: "Dependency", version: "1", kind: .package,
                                     packageManager: .homebrewFormula, explicitlyInstalled: false)
        let model = AppInventoryViewModel(initialApplications: [direct, dependency])
        #expect(model.primaryLibraryFilters.first { $0.id == InventoryScope.homebrewInstallations.id }?.count == 1)
        #expect(model.primaryLibraryFilters.first { $0.id == InventoryScope.homebrewDependencies.id }?.count == 1)
        model.selectedFilterID = InventoryScope.homebrewInstallations.id
        #expect(model.visibleApplications.map(\.id) == ["direct"])
        model.selectedFilterID = InventoryScope.homebrewDependencies.id
        #expect(model.visibleApplications.map(\.id) == ["dependency"])
    }

    @Test("Homebrew has a parent row and requested installs stay apart from dependencies")
    func homebrewManagerOwnsSortedPackages() {
        let manager = application(id: "brew", name: "Homebrew", version: "1",
            bundleIdentifier: HomebrewIdentity.bundleIdentifier, kind: .commandLineTool)
        let direct = application(id: "direct", name: "Zeta", version: "1",
            parentInventoryID: manager.id, kind: .commandLineTool,
            packageManager: .homebrewFormula)
        let dependency = application(id: "dependency", name: "Alpha", version: "1",
            parentInventoryID: manager.id, kind: .package,
            packageManager: .homebrewFormula, explicitlyInstalled: false)
        let model = AppInventoryViewModel(initialApplications: [direct, dependency, manager])
        model.expandedManagerIDs.insert(manager.id)
        model.selectedFilterID = InventoryScope.allInOne.id
        #expect(model.visibleApplications.map(\.id) == [manager.id, dependency.id, direct.id])
        model.selectedFilterID = InventoryScope.homebrewInstallations.id
        #expect(model.visibleApplications.map(\.id) == [manager.id, direct.id])
        model.selectedFilterID = InventoryScope.homebrewDependencies.id
        #expect(model.visibleApplications.map(\.id) == [manager.id, dependency.id])
    }

    @Test("Large Homebrew inventories retain one sorted hierarchy")
    func largeHomebrewHierarchy() {
        let manager = application(id: "brew", name: "Homebrew", version: "1",
            bundleIdentifier: HomebrewIdentity.bundleIdentifier, kind: .commandLineTool)
        let packages = (0..<1_200).reversed().map { index in
            application(id: "package-\(index)", name: String(format: "Package %04d", index), version: "1",
                parentInventoryID: manager.id, kind: .package,
                packageManager: .homebrewFormula, explicitlyInstalled: index.isMultiple(of: 2))
        }
        let model = AppInventoryViewModel(initialApplications: packages + [manager])
        model.selectedFilterID = InventoryScope.allInOne.id
        model.expandedManagerIDs.insert(manager.id)
        let rows = NativeInventoryRow.snapshot(from: model)
        #expect(rows.count == 1_201)
        #expect(rows.first?.application?.id == manager.id)
        #expect(rows.dropFirst().compactMap(\.application?.name) == (0..<1_200).map {
            String(format: "Package %04d", $0)
        })
    }

    @Test("Every level is alphabetical and branches start closed")
    func alphabeticalLevelsAndToggleAll() {
        let brew = application(id: "brew", name: "Homebrew", version: "1",
            bundleIdentifier: HomebrewIdentity.bundleIdentifier, kind: .commandLineTool)
        let node = application(id: "node", name: "Node", version: "1",
            parentInventoryID: brew.id, kind: .commandLineTool)
        let leaf = application(id: "leaf", name: "Aardvark", version: "1",
            parentInventoryID: brew.id, kind: .package)
        let npm = application(id: "npm", name: "npm", version: "1",
            parentInventoryID: node.id, kind: .commandLineTool)
        let model = AppInventoryViewModel(initialApplications: [leaf, npm, node, brew])
        model.selectedFilterID = InventoryScope.allInOne.id
        #expect(model.visibleApplications.map(\.id) == ["brew"])
        #expect(!model.hasExpandedBranches)
        model.toggleAllBranches()
        #expect(model.visibleApplications.map(\.id) == ["brew", "leaf", "node", "npm"])
        model.toggleAllBranches()
        #expect(model.visibleApplications.map(\.id) == ["brew"])
    }

    @Test("Company filters use verified identities and combine with text search")
    func companyFilters() {
        let google = application(id: "chrome", name: "Chrome", version: "1",
            bundleIdentifier: "com.google.Chrome")
        let microsoft = application(id: "word", name: "Word", version: "1",
            bundleIdentifier: "com.microsoft.Word")
        let canva = application(id: "affinity", name: "Affinity", version: "1",
            bundleIdentifier: "com.seriflabs.affinitydesigner2")
        let apple = application(id: "safari", name: "Safari", version: "1",
            bundleIdentifier: "com.apple.Safari")
        let component = application(id: "managed", name: "Managed Component", version: "1",
            parentInventoryID: google.id, kind: .managedComponent)
        let plugin = application(id: "plugin", name: "Third-party Plugin", version: "1",
            parentInventoryID: google.id, kind: .extension)
        let model = AppInventoryViewModel(initialApplications: [google, microsoft, canva, apple, component, plugin])
        #expect(Set(model.companyFilters.map(\.title)) == Set(["Apple", "Canva", "Google", "Microsoft"]))
        #expect(model.companyFilters.first { $0.title == "Google" }?.count == 2)
        #expect(InventoryBrand.symbolName(for: "Apple") == "apple.logo")
        #expect(InventoryBrand.symbolName(for: "Google") == nil)

        model.selectedFilterID = InventoryScope.allInOne.id
        model.selectedCompany = "Google"
        model.expandedManagerIDs.insert(google.id)
        #expect(model.visibleApplications.map(\.id) == [google.id, component.id])
        model.searchText = "Managed"
        #expect(model.visibleApplications.map(\.id) == [component.id])
        #expect(!model.visibleApplications.contains { $0.id == plugin.id })
        model.searchText = "Google"
        #expect(model.visibleApplications.map(\.id) == [google.id, component.id])
    }

    @Test("Known CLI vendors have their actual company")
    func cliCompanyAttribution() {
        let claude = application(id: "claude", name: "Claude Code", version: "1",
            bundleIdentifier: "direct-cli:claude-code", kind: .commandLineTool)
        let codex = application(id: "codex", name: "Codex CLI", version: "1",
            bundleIdentifier: "direct-cli:codex-cli", kind: .commandLineTool)
        let muse = application(id: "muse", name: "Muse Code", version: "1",
            bundleIdentifier: "direct-cli:muse-code", kind: .commandLineTool)
        #expect(InventoryBrand.name(for: claude, catalog: nil) == "Anthropic")
        #expect(InventoryBrand.name(for: codex, catalog: nil) == "OpenAI")
        #expect(InventoryBrand.name(for: muse, catalog: nil) == "Meta")
        for name in ["Muse", "Muse Code"] {
            let unrelated = application(id: "unrelated", name: name, version: "1",
                bundleIdentifier: "com.example.not-meta")
            #expect(InventoryBrand.name(for: unrelated, catalog: nil) == nil)
        }
        let cloudflareCLI = application(id: "cf", name: "Cloudflare CLI (cf)", version: "1",
            bundleIdentifier: "cf", kind: .commandLineTool, packageManager: .npm)
        #expect(InventoryBrand.name(for: cloudflareCLI, catalog: nil) == "Cloudflare")
    }

    @Test("NVIDIA and Blender keep their catalog company identities")
    func nvidiaAndBlenderCompanyAttribution() {
        let nvidia = application(id: "geforce", name: "GeForce NOW", version: "1",
            bundleIdentifier: "com.nvidia.gfnpc.mall")
        let blender = application(id: "blender", name: "Blender", version: "1",
            bundleIdentifier: "org.blenderfoundation.blender")
        #expect(InventoryBrand.name(for: nvidia, catalog: nil) == "NVIDIA")
        #expect(InventoryBrand.name(for: blender, catalog: nil) == "Blender Foundation")
    }

    @Test("Minecraft installations are Microsoft items without attributing third-party components")
    func minecraftCompanyAttribution() {
        let instance = application(id: "minecraft-instance", name: "Minecraft · Survival", version: "1.21",
            bundleIdentifier: "prism-instance:survival", kind: .game)
        let component = application(id: "minecraft-component", name: "Example Mod", version: "1",
            bundleIdentifier: "prism-component:example.mod", parentInventoryID: instance.id, kind: .runtime)
        let model = AppInventoryViewModel(initialApplications: [instance, component])
        #expect(model.companyName(for: instance) == "Microsoft")
        #expect(model.companyName(for: component) == nil)
    }

    @Test("Catalog publishers become brands without changing rule identity")
    func catalogPublisherBrand() {
        let entry = CatalogEntry(id: "publisher-test", displayName: "Example App",
            publisher: "Rogue Amoeba",
            match: CatalogMatch(bundleIdentifiers: ["com.example.publisher"],
                teamIdentifiers: nil, pathSuffixes: nil),
            mechanism: CatalogMechanism(type: .sparkle, name: "Sparkle",
                feedURL: nil, managerBundleIdentifier: nil),
            support: .supported, vendorURL: nil, notes: nil)
        let catalog = RemoteCatalog(schemaVersion: 1, catalogID: "test", revision: 1,
            generatedAt: Date(), expiresAt: nil, entries: [entry])
        let app = application(id: "publisher", name: "Example App", version: "1",
            bundleIdentifier: "com.example.publisher")
        #expect(InventoryBrand.name(for: app, catalog: catalog) == "Rogue Amoeba")
        #expect(InventoryBrand.name(for: app, catalog: nil) == nil)
        for name in ["Muse", "Muse Code"] {
            let unrelated = application(id: "publisher", name: name, version: "1",
                bundleIdentifier: "com.example.publisher")
            #expect(InventoryBrand.name(for: unrelated, catalog: catalog) == "Rogue Amoeba")
        }
    }

    @Test("An active filter remains visible when its count reaches zero")
    func selectedEmptyFilterRemainsReachable() {
        let model = AppInventoryViewModel(initialApplications: [application(id: "app", name: "App", version: "1")])
        model.selectedFilterID = "update.checkFailed"
        #expect(model.primaryStatusFilters.first { $0.id == model.selectedFilterID }?.count == 0)
        #expect(model.visibleApplications.isEmpty)

        model.selectedFilterID = "game-platform.\(GamePlatformKind.steam.rawValue)"
        #expect(model.additionalFilters.first { $0.id == model.selectedFilterID }?.count == 0)

        model.selectedFilterID = "package-manager.\(PackageManagerKind.homebrewFormula.rawValue)"
        #expect(model.additionalFilters.first { $0.id == model.selectedFilterID }?.count == 0)

        model.selectedFilterID = InventoryScope.allInOne.id
        model.selectedCompany = "Google"
        #expect(model.companyFilters.first { $0.title == "Google" }?.count == 0)
        #expect(model.visibleApplications.isEmpty)
    }

    @Test("Up To Date excludes outdated owners and owners with updated children")
    func upToDateOnlyShowsCurrentItems() {
        var code = application(id: "code", name: "Code", version: "1")
        code.updateCheck = updateResult(.updateAvailable)
        var extensionItem = application(id: "extension", name: "Extension", version: "1",
                                        parentInventoryID: code.id, kind: .extension)
        extensionItem.updateCheck = updateResult(.upToDate)
        var comfy = application(id: "comfy", name: "Comfy Desktop", version: "1")
        comfy.updateCheck = updateResult(.upToDate)
        var comfyUI = application(id: "comfyui", name: "ComfyUI", version: "1",
                                  parentInventoryID: comfy.id, kind: .managedComponent)
        comfyUI.updateCheck = updateResult(.updateAvailable)
        let model = AppInventoryViewModel(initialApplications: [code, extensionItem, comfy, comfyUI])
        model.selectedFilterID = DefaultInventoryView.upToDate.filterID
        model.expandedManagerIDs = [code.id, comfy.id]

        #expect(model.visibleApplications.map(\.id) == [extensionItem.id])
        #expect(model.updateStatusFilters.first(where: { $0.id == "update.upToDate" })?.count == 1)
        let rows = NativeInventoryRow.snapshot(from: model)
        #expect(rows.count == 1)
        if let row = rows.first,
           case .application(let item, let depth, let hasChildren, _, _) = row {
            #expect(item.id == extensionItem.id)
            #expect(depth == 0)
            #expect(!hasChildren)
        } else { Issue.record("Expected an application row") }

        model.selectedFilterID = DefaultInventoryView.updateAvailable.filterID
        let updateRows = NativeInventoryRow.snapshot(from: model)
        #expect(updateRows.compactMap(\.application?.id).contains(comfyUI.id))
        #expect(updateRows.contains { row in
            if case .application(let item, _, let hasChildren, _, _) = row {
                return item.id == comfy.id && hasChildren
            }
            return false
        })
    }

    @Test("An owner chevron appears only when this filter can reveal a child")
    func chevronFollowsFilteredChildren() {
        var parent = application(id: "parent", name: "Parent", version: "1")
        parent.updateCheck = updateResult(.upToDate)
        var child = application(id: "child", name: "Child", version: "1",
                                parentInventoryID: parent.id, kind: .managedComponent)
        child.updateCheck = updateResult(.upToDate)
        let model = AppInventoryViewModel(initialApplications: [parent, child])
        model.selectedFilterID = DefaultInventoryView.upToDate.filterID

        let collapsed = NativeInventoryRow.snapshot(from: model)
        #expect(collapsed.count == 1)
        if let row = collapsed.first,
           case .application(_, _, let hasChildren, _, let expanded) = row {
            #expect(hasChildren && !expanded)
        } else { Issue.record("Expected an application row") }
        model.toggleExpanded(parent)
        #expect(NativeInventoryRow.snapshot(from: model).compactMap(\.application?.id) == [parent.id, child.id])

        // A flat list has no owner above a row, so nothing may look indented or expandable.
        model.searchText = "i"
        #expect(model.isFlatList)
        #expect(NativeInventoryRow.snapshot(from: model).allSatisfy {
            if case .application(_, let depth, let hasChildren, _, _) = $0 { return depth == 0 && !hasChildren }
            return false
        })
    }

    @Test("A selection is cleared when the current filter no longer displays it")
    func hiddenSelectionIsCleared() {
        let application = application(id: "selected", name: "Selected", version: "1.0")
        let model = AppInventoryViewModel(initialApplications: [application])
        model.selectedFilterID = InventoryScope.allInOne.id
        model.selectedApplicationID = application.id

        model.selectedFilterID = "update.updateAvailable"
        model.clearSelectionIfHidden()

        #expect(model.visibleApplications.isEmpty)
        #expect(model.selectedApplicationID == nil)
    }

    @Test("Menu update selection clears filters and expands its owner")
    func menuSelectionRevealsChild() {
        let owner = application(id: "manager", name: "Manager", version: "1")
        let child = application(id: "child", name: "Child", version: "1", parentInventoryID: owner.id)
        let model = AppInventoryViewModel(initialApplications: [owner, child])
        model.searchText = "unrelated"
        model.selectedFilterID = "update.upToDate"
        model.revealApplication(id: child.id)
        #expect(model.searchText.isEmpty)
        #expect(model.selectedFilterID == InventoryScope.allInOne.id)
        #expect(model.expandedManagerIDs.contains(owner.id))
        #expect(model.visibleTableApplicationIDs.contains(child.id))
        #expect(model.selectedApplicationID == child.id)
    }

    @Test("Menu list includes only confirmed updates once and sorts by name")
    func menuListUsesConfirmedUpdates() {
        var zeta = application(id: "z", name: "Zeta", version: "1")
        var alpha = application(id: "a", name: "Alpha", version: "1")
        let pending = application(id: "pending", name: "Pending", version: "1")
        zeta.updateCheck = UpdateCheckResult(availability: .updateAvailable, installedVersion: "1", latestVersion: "2", checkedAt: nil, source: nil, detail: "")
        alpha.updateCheck = zeta.updateCheck
        let items = [zeta, pending, alpha, zeta]
        #expect(MenuBarUpdateList.items(in: items).map(\.id) == ["a", "z"])
        #expect(MenuBarUpdateSummary.count(items).total == 2)
    }

    @Test("Menu update clicks prefer a verified updater, then the store, manager, app, or inspector")
    func menuUpdateActionRouting() {
        let app = application(id: "app", name: "App", version: "1")
        let store = application(id: "store", name: "Store App", version: "1", mechanism: .appStore)
        #expect(MenuBarUpdateAction.choose(for: app, updateAction: .sparkleConfirmation,
                                           managerAvailable: true, applicationAvailable: true) == .update)
        #expect(MenuBarUpdateAction.choose(for: store, updateAction: .appStorePage,
                                           managerAvailable: false, applicationAvailable: true) == .appStore)
        #expect(MenuBarUpdateAction.choose(for: app, updateAction: nil,
                                           managerAvailable: true, applicationAvailable: true) == .openManager)
        #expect(MenuBarUpdateAction.choose(for: app, updateAction: nil,
                                           managerAvailable: false, applicationAvailable: true) == .openApplication)
        #expect(MenuBarUpdateAction.choose(for: app, updateAction: nil,
                                           managerAvailable: false, applicationAvailable: false) == .inspect)
    }

    @Test("Inline actions prefer an updater, then a release or vendor page, then the app")
    func inlineOpenActionRouting() {
        var app = application(id: "app", name: "App", version: "1")
        app.updateCheck = updateResult(.updateAvailable)
        let current = application(id: "current", name: "Current", version: "1")
        var store = application(id: "store", name: "Store", version: "1", mechanism: .appStore)
        store.updateCheck = updateResult(.updateAvailable)
        var managed = application(id: "managed", name: "Managed", version: "1", mechanism: .externalManager)
        managed.updateCheck = updateResult(.updateAvailable)
        var releasePage = application(id: "release", name: "Release Page", version: "1", mechanism: .githubReleases)
        releasePage.updateCheck = updateResult(.updateAvailable)

        #expect(MenuBarUpdateAction.inlineOpen(for: app, updateAction: nil,
                                               managerAvailable: true, applicationAvailable: false) == .openManager)
        #expect(MenuBarUpdateAction.inlineOpen(for: app, updateAction: nil,
                                               managerAvailable: false, applicationAvailable: true) == .openApplication)
        #expect(MenuBarUpdateAction.inlineOpen(for: app, updateAction: nil,
                                               managerAvailable: false, applicationAvailable: false) == nil)
        #expect(MenuBarUpdateAction.inlineOpen(for: managed, updateAction: nil,
                                               managerAvailable: true, applicationAvailable: false) == .openManager)
        #expect(MenuBarUpdateAction.inlineOpen(for: managed, updateAction: nil,
                                               managerAvailable: false, applicationAvailable: true) == nil)
        #expect(MenuBarUpdateAction.inlineOpen(for: app, updateAction: .sparkleConfirmation,
                                               managerAvailable: true, applicationAvailable: true) == nil)
        #expect(MenuBarUpdateAction.inlineOpen(for: store, updateAction: .appStorePage,
                                               managerAvailable: false, applicationAvailable: true) == nil)
        #expect(MenuBarUpdateAction.inlineOpen(for: current, updateAction: nil,
                                               managerAvailable: false, applicationAvailable: true) == nil)
        #expect(MenuBarUpdateAction.inlineOpen(for: releasePage, updateAction: nil,
                                               managerAvailable: false, applicationAvailable: true,
                                               releasePageAvailable: true, websiteAvailable: true) == .openReleasePage)
        #expect(MenuBarUpdateAction.inlineOpen(for: releasePage, updateAction: nil,
                                               managerAvailable: false, applicationAvailable: false,
                                               websiteAvailable: true) == .openWebsite)
        #expect(MenuBarUpdateAction.inlineOpen(for: releasePage, updateAction: nil,
                                               managerAvailable: false, applicationAvailable: true) == .openApplication)
        #expect(MenuBarUpdateAction.safeWebURL(URL(string: "https://github.com/example/app/releases/tag/2")) != nil)
        #expect(MenuBarUpdateAction.safeWebURL(URL(string: "file:///tmp/fake-release")) == nil)
        #expect(MenuBarUpdateAction.safeWebURL(URL(string: "https://user:pass@example.com/release")) == nil)
    }

    @Test("GitHub release and vendor-backed apps get visible row actions")
    func releaseBackedRowActions() {
        var jellyfin = application(id: "jellyfin", name: "Jellyfin Server", version: "12.2",
                                    mechanism: .githubReleases,
                                    releaseNotesURL: URL(string: "https://github.com/jellyfin/jellyfin/releases/tag/v12.3"))
        jellyfin.updateCheck = UpdateCheckResult(
            availability: .updateAvailable, installedVersion: "12.2", latestVersion: "12.3",
            checkedAt: nil, source: nil, detail: "",
            releaseNotesURL: URL(string: "file:///tmp/untrusted-release")
        )
        var openDesign = application(id: "open-design", name: "Open Design", version: "0.21.1",
                                      mechanism: .githubReleases,
                                      vendorURL: URL(string: "https://github.com/nexu-io/open-design"))
        openDesign.updateCheck = updateResult(.updateAvailable)
        let model = AppInventoryViewModel(initialApplications: [jellyfin, openDesign])

        #expect(model.inlineOpenAction(for: jellyfin) == .openReleasePage)
        #expect(MenuBarUpdateAction.releasePageURL(for: jellyfin) == jellyfin.releaseNotesURL)
        #expect(model.inlineOpenAction(for: openDesign) == .openWebsite)
    }

    @Test("Managed update opens its inventoried parent even without Launch Services registration")
    func inventoriedManagerRoute() throws {
        let project = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let scratch = project.appendingPathComponent(".temporary_files/tests/manager-route-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: scratch) }
        let bundle = scratch.appendingPathComponent("Manager.app")
        let contents = bundle.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "com.example.manager", "CFBundlePackageType": "APPL",
                    "CFBundleExecutable": "Manager"]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))

        let manager = application(id: "manager", name: "Manager", version: "1", path: bundle.path)
        var child = application(id: "child", name: "Managed", version: "1",
                                parentInventoryID: manager.id,
                                parentManagerBundleIdentifier: manager.bundleIdentifier,
                                kind: .managedComponent, mechanism: .externalManager)
        child.updateCheck = updateResult(.updateAvailable)
        let model = AppInventoryViewModel(initialApplications: [manager, child])
        #expect(model.managerApplicationURL(for: child)?.path == bundle.path)
        #expect(model.inlineOpenAction(for: child) == .openManager)
    }

    @Test("Menu preference defaults on and preserves an existing off preference")
    func menuPreferenceUpgrade() {
        let name = testSettingsName("test-menu")
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(MenuBarSettings.isEnabled(in: defaults))
        defaults.set(false, forKey: MenuBarSettings.enabledKey)
        #expect(!MenuBarSettings.isEnabled(in: defaults))
        defaults.set(true, forKey: MenuBarSettings.enabledKey)
        #expect(MenuBarSettings.isEnabled(in: defaults))
    }

    private func application(
        id: String,
        name: String,
        version: String,
        bundleIdentifier: String? = nil,
        path: String? = nil,
        parentInventoryID: String? = nil,
        parentManagerBundleIdentifier: String? = nil,
        kind: InventoryItemKind = .application,
        mechanism: UpdateMechanismKind = .sparkle,
        packageManager: PackageManagerKind? = nil,
        explicitlyInstalled: Bool = true,
        vendorURL: URL? = nil,
        releaseNotesURL: URL? = nil
    ) -> InstalledApplication {
        InstalledApplication(
            inventoryID: id,
            path: path ?? "/Applications/\(name).app",
            name: name,
            bundleIdentifier: bundleIdentifier ?? "com.example.\(id)",
            displayVersion: version,
            buildVersion: version,
            teamIdentifier: nil,
            status: .supported,
            mechanism: mechanism,
            mechanismName: "Sparkle",
            confidence: .verified,
            evidence: [],
            parentInventoryID: parentInventoryID,
            parentManagerBundleIdentifier: parentManagerBundleIdentifier,
            parentManagerName: nil,
            vendorURL: vendorURL,
            catalogEntryID: nil,
            releaseNotesURL: releaseNotesURL,
            notes: "",
            kind: kind,
            packageProvenance: packageManager.map {
                PackageProvenance(identifier: id, manager: $0, managerExecutablePath: "/usr/bin/\($0.rawValue)",
                                  installLocation: nil, explicitlyInstalled: explicitlyInstalled, homepage: nil,
                                  summary: nil, isOutdated: nil)
            }
        )
    }

    private func updateResult(_ availability: UpdateAvailability) -> UpdateCheckResult {
        UpdateCheckResult(availability: availability, installedVersion: "1", latestVersion: "2",
                          checkedAt: nil, source: nil, detail: "")
    }
}
