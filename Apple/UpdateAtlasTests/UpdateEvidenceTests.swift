import XCTest
@testable import UpdateAtlas

/// Every "false update" here was seen on a real Mac in December 2026. Each has a counterpart that
/// proves the rule does not hide a genuine update.
final class UpdateEvidenceTests: XCTestCase {
    private var session: URLSession!

    override func setUp() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [EvidenceURLProtocol.self]
        session = URLSession(configuration: configuration)
        EvidenceURLProtocol.responses = [:]
    }

    override func tearDown() {
        session.invalidateAndCancel()
        EvidenceURLProtocol.responses = [:]
    }

    // MARK: App Store

    private let lookup = "https://itunes.apple.com/lookup?bundleId=fixture.store&country=tr"

    private func storeLookup(kind: String, version: String) -> String {
        #"{"results":[{"bundleId":"fixture.store","kind":"\#(kind)","version":"\#(version)","trackViewUrl":"https://apps.apple.com/tr/app/fixture/id123?uo=4"}]}"#
    }

    private func macPage(_ version: String, platform: String = "mac") -> String {
        #"<html><script type="application/json" id="serialized-server-data">{"data":[{"intent":{"platform":"\#(platform)"},"data":{"shelfMapping":{"mostRecentVersion":{"items":[{"text":"Fixes","primarySubtitle":"Version \#(version)"}]}}}}]}</script></html>"#
    }

    private func storeCheck(installed: String, kind: String, lookupVersion: String, page: String?) async -> UpdateCheckResult {
        EvidenceURLProtocol.responses = [lookup: storeLookup(kind: kind, version: lookupVersion)]
        if let page { EvidenceURLProtocol.responses["https://apps.apple.com/tr/app/fixture/id123?platform=mac"] = page }
        return await check(application(bundle: "fixture.store", version: installed, mechanism: .appStore,
                                       provider: .init(type: .appleAppStoreLookup, url: URL(string: lookup)!, channel: "tr")))
    }

    func testMobileVersionOfAUniversalPurchaseIsNotAMacUpdate() async {
        let result = await storeCheck(installed: "4.4.0", kind: "software", lookupVersion: "4.4.1", page: macPage("4.4.0"))
        XCTAssertEqual(result.availability, .upToDate)
        XCTAssertEqual(result.latestVersion, "4.4.0")
        XCTAssertEqual(result.candidateVersion, "4.4.1")
        XCTAssertEqual(result.holdReason, .otherPlatform)
    }

    func testMacPageStillReportsARealMacUpdate() async {
        let result = await storeCheck(installed: "4.3.0", kind: "software", lookupVersion: "4.4.1", page: macPage("4.4.0"))
        XCTAssertEqual(result.availability, .updateAvailable)
        XCTAssertEqual(result.latestVersion, "4.4.0")
        XCTAssertNil(result.holdReason)
    }

    func testUnreadableMacPageNeverBecomesAnUpdate() async {
        for page in [nil, "<html></html>", macPage("9.0", platform: "iphone")] {
            let result = await storeCheck(installed: "4.4.0", kind: "software", lookupVersion: "4.4.1", page: page)
            XCTAssertEqual(result.availability, .sourcePending)
            XCTAssertNil(result.latestVersion)
            XCTAssertEqual(result.candidateVersion, "4.4.1")
        }
    }

    func testMacOnlyProductNeedsNoSecondRequest() async {
        let result = await storeCheck(installed: "27.2", kind: "mac-software", lookupVersion: "27.3", page: nil)
        XCTAssertEqual(result.availability, .updateAvailable)
        XCTAssertEqual(result.latestVersion, "27.3")
    }

    func testAppThatTheFirstCountryDoesNotSellIsFoundInAnother() async {
        func inCountry(_ code: String) -> String { lookup.replacingOccurrences(of: "country=tr", with: "country=" + code) }
        let sold = #"{"results":[{"bundleId":"fixture.store","kind":"mac-software","version":"2.0","trackViewUrl":"https://apps.apple.com/de/app/fixture/id123"}]}"#
        let item = application(bundle: "fixture.store", version: "1.0", mechanism: .appStore,
                               provider: .init(type: .appleAppStoreLookup, url: URL(string: lookup)!, channel: "tr"))
        EvidenceURLProtocol.responses = [lookup: #"{"results":[]}"#, inCountry("us"): #"{"results":[]}"#, inCountry("de"): sold]
        let found = await check(item)
        XCTAssertEqual(found.availability, .updateAvailable)
        XCTAssertEqual(found.latestVersion, "2.0")

        EvidenceURLProtocol.responses = Dictionary(uniqueKeysWithValues: ["tr", "us", "de", "jp", "cn"].map { (inCountry($0), #"{"results":[]}"#) })
        let unknown = await check(item)
        XCTAssertEqual(unknown.availability, .checkFailed)
        XCTAssertNil(unknown.latestVersion)
    }

    // MARK: Homebrew against the vendor's own updater

    private let cask = "https://formulae.brew.sh/api/cask/fixture.json"
    private let feed = "https://vendor.example.com/appcast.xml"

    private func caskApp(bundle: String = "fixture.app", version: String, feedURL: String? = nil,
                         openSource: Bool? = nil) -> InstalledApplication {
        application(bundle: bundle, version: version, mechanism: .externalManager,
                    provider: .init(type: .homebrewCask, url: URL(string: cask)!, channel: "stable"),
                    info: feedURL.map { ["SUFeedURL": $0] } ?? [:], openSource: openSource)
    }

    func testVendorUpdaterOutranksHomebrew() async {
        EvidenceURLProtocol.responses = [cask: #"{"version":"2.0.91.130","auto_updates":true}"#]
        let app = caskApp(bundle: "com.nvidia.gfnpc.mall", version: "2.0.91.121")
        let current = await check(app) { _ in "2.0.91.121" }
        XCTAssertEqual(current.availability, .upToDate)
        XCTAssertEqual(current.candidateVersion, "2.0.91.130")
        XCTAssertEqual(current.holdReason, .vendorNotOffering)
        XCTAssertEqual(current.source, .vendorUpdater)

        let offered = await check(app) { _ in "2.0.91.125" }
        XCTAssertEqual(offered.availability, .updateAvailable)
        XCTAssertEqual(offered.latestVersion, "2.0.91.125")
    }

    func testSelfUpdatingAppNeedsMoreThanHomebrewUnlessTheUserAsksForIt() async {
        EvidenceURLProtocol.responses = [cask: #"{"version":"2.1","auto_updates":true}"#]
        let held = await check(caskApp(version: "2.0"))
        XCTAssertEqual(held.availability, .sourcePending)
        XCTAssertEqual(held.candidateVersion, "2.1")
        XCTAssertEqual(held.holdReason, .homebrewOnly)

        let shown = await check(caskApp(version: "2.0"), evidence: .init(showHomebrewOnlyReleases: true))
        XCTAssertEqual(shown.availability, .updateAvailable)
        XCTAssertEqual(shown.latestVersion, "2.1")

        EvidenceURLProtocol.responses = [cask: #"{"version":"2.1"}"#]
        let manual = await check(caskApp(version: "2.0"))
        XCTAssertEqual(manual.availability, .updateAvailable, "Homebrew is the only public source for an app without an updater")
    }

    func testOwnFeedDecidesEvenWhenHomebrewLags() async {
        EvidenceURLProtocol.responses = [cask: #"{"version":"2.0","auto_updates":true}"#, feed: appcast([("2.1", "2.1", "")])]
        let result = await check(caskApp(version: "2.0", feedURL: feed))
        XCTAssertEqual(result.availability, .updateAvailable)
        XCTAssertEqual(result.latestVersion, "2.1")
        XCTAssertEqual(result.source, .sparkleAppcast)
    }

    func testBrokenOwnFeedDoesNotHideTheHomebrewCandidate() async {
        EvidenceURLProtocol.responses = [cask: #"{"version":"2.1","auto_updates":true}"#]
        let result = await check(caskApp(version: "2.0", feedURL: feed))
        XCTAssertEqual(result.holdReason, .homebrewOnly)
    }

    // MARK: Sparkle requirements

    private func appcast(_ items: [(build: String, version: String, extra: String)]) -> String {
        "<rss><channel>" + items.map {
            "<item><sparkle:version>\($0.build)</sparkle:version><sparkle:shortVersionString>\($0.version)</sparkle:shortVersionString>\($0.extra)</item>"
        }.joined() + "</channel></rss>"
    }

    func testReleaseForAnotherSystemIsNotOffered() throws {
        let mac = MacEnvironment(system: "15.2.0", isAppleSilicon: false)
        for extra in ["<sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>",
                      "<sparkle:maximumSystemVersion>14.9</sparkle:maximumSystemVersion>",
                      "<sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>",
                      #"<enclosure url="https://a.example/x.exe" sparkle:os="windows" length="5"/>"#] {
            let parsed = try XCTUnwrap(SparkleAppcastParser.parse(
                in: Data(appcast([("30", "3.0", extra), ("20", "2.0", "")]).utf8), mac: mac))
            XCTAssertEqual(parsed.latestRelease?.displayVersion, "2.0", extra)
            XCTAssertEqual(parsed.incompatibleRelease?.displayVersion, "3.0", extra)
        }
        let suitable = try XCTUnwrap(SparkleAppcastParser.parse(in: Data(appcast([
            ("30", "3.0", "<sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>"), ("20", "2.0", "")
        ]).utf8), mac: mac))
        XCTAssertEqual(suitable.latestRelease?.displayVersion, "3.0")
        XCTAssertNil(suitable.incompatibleRelease)
    }

    func testReleaseFactsComeFromTheFullDownloadNotADelta() throws {
        let extra = """
        <pubDate>Wed, 23 Dec 2026 10:00:00 +0000</pubDate>
        <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
        <enclosure url="https://a.example/full.zip" length="24000000"/>
        <sparkle:deltas><enclosure url="https://a.example/d.delta" sparkle:version="1" length="10"/></sparkle:deltas>
        """
        let release = try XCTUnwrap(SparkleAppcastParser.parse(in: Data(appcast([("30", "3.0", extra)]).utf8),
            mac: .init(system: "27.0", isAppleSilicon: true))?.latestRelease)
        XCTAssertEqual(release.buildVersion, "30")
        XCTAssertEqual(release.facts, ReleaseFacts(minimumSystem: "13.0", downloadBytes: 24_000_000,
                                                   publishedAt: ISO8601DateFormatter().date(from: "2026-12-23T10:00:00Z")))
    }

    // MARK: Packaging numbers and major versions

    func testPackagingSuffixIsNotAnUpdate() {
        XCTAssertTrue(UpdateEvidencePolicy.isRepackaging("5.0.9-2", of: "5.0.9"))
        XCTAssertTrue(UpdateEvidencePolicy.isRepackaging("5.0.9+1", of: "5.0.9"))
        XCTAssertFalse(UpdateEvidencePolicy.isRepackaging("5.0.10-2", of: "5.0.9"))
        XCTAssertFalse(UpdateEvidencePolicy.isRepackaging("7.1.1-47", of: "7.1.1-46"))
        XCTAssertFalse(UpdateEvidencePolicy.isRepackaging("5.1", of: "5.0.9"))
        XCTAssertFalse(UpdateEvidencePolicy.isRepackaging("2.0.0-beta.1", of: "2.0.0"))
    }

    func testRepackagedReleaseBecomesACurrentItemWithACandidate() {
        let app = application(bundle: "com.utmapp.UTM", version: "5.0.9", mechanism: .githubReleases, openSource: true)
        let result = UpdateEvidencePolicy.review(available("5.0.9-2", from: "5.0.9", source: .githubReleases), for: app)
        XCTAssertEqual(result.availability, .upToDate)
        XCTAssertEqual(result.latestVersion, "5.0.9")
        XCTAssertEqual(result.candidateVersion, "5.0.9-2")
        XCTAssertEqual(result.holdReason, .repackaged)
    }

    func testOnlyAPossiblyPaidMajorVersionWaitsForADecision() {
        func isMajor(_ old: String, _ new: String, openSource: Bool? = false, mechanism: UpdateMechanismKind = .externalManager,
                     source: UpdateCheckSource = .sparkleAppcast) -> Bool {
            UpdateEvidencePolicy.isMajorUpgrade(from: old, to: new,
                application: application(bundle: "fixture", version: old, mechanism: mechanism, openSource: openSource), source: source)
        }
        XCTAssertTrue(isMajor("25.0", "26.3.0"))
        XCTAssertTrue(isMajor("4.9", "5.0", openSource: nil))
        XCTAssertFalse(isMajor("26.2", "26.3.0"))
        XCTAssertFalse(isMajor("4.9", "5.0", openSource: true))
        XCTAssertFalse(isMajor("4.9", "5.0", mechanism: .appStore, source: .appStore))
        XCTAssertFalse(isMajor("142.0", "143.0"), "Browsers raise the major number every month")
        XCTAssertFalse(isMajor("26.1218.42203", "27.105.100"), "Date-based numbering is not a paid upgrade")
        XCTAssertFalse(isMajor("2026.3", "2027.1"))
        XCTAssertFalse(isMajor("0.9", "1.0"))
    }

    // MARK: Running version

    func testObsidianPayloadOutranksItsBundleVersion() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("evidence-" + UUID().uuidString)
        let obsidian = folder.appendingPathComponent("obsidian")
        try FileManager.default.createDirectory(at: obsidian, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for file in ["obsidian-1.14.9.asar", "obsidian-1.16.2.asar", "obsidian-1.9.0.asar", "obsidian-9.9.asar.tmp", "obsidian.json"] {
            try Data().write(to: obsidian.appendingPathComponent(file))
        }
        func payload(_ bundle: String, _ version: String) -> String? {
            RunningVersionMetadata.payload(bundleIdentifier: bundle, bundleVersion: version, applicationSupport: folder)?.version
        }
        XCTAssertEqual(payload("md.obsidian", "1.15.1"), "1.16.2")
        XCTAssertNil(payload("md.obsidian", "1.17.0"), "A newer bundle ignores older payloads")
        XCTAssertNil(payload("other.app", "1.0"))
    }

    func testRunningVersionExplainsTheRejectedNumber() {
        let app = application(bundle: "md.obsidian", version: "1.16.2", mechanism: .squirrel,
            info: [RunningVersionMetadata.bundleVersionKey: "1.15.1", RunningVersionMetadata.evidenceKey: "obsidian-1.16.2.asar"])
        let current = UpdateCheckResult(availability: .upToDate, installedVersion: "1.16.2", latestVersion: "1.16.2",
                                        checkedAt: nil, source: .jsonDocument, detail: "")
        XCTAssertEqual(UpdateEvidencePolicy.review(current, for: app).holdReason, .alreadyRunning)
        XCTAssertNil(UpdateEvidencePolicy.review(available("1.17.0", from: "1.16.2", source: .jsonDocument), for: app).holdReason)
    }

    func testVendorStatusFileIsReadStrictly() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("evidence-" + UUID().uuidString)
        let file = folder.appendingPathComponent("NVIDIA/GeForceNOW/updatestatus.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func offered() -> String? { VendorUpdaterStatus.offeredVersion(bundleIdentifier: "com.nvidia.gfnpc.mall", applicationSupport: folder) }
        XCTAssertNil(offered())
        try Data(#"{"updateCheckStatus":{"availableVersion":"2.0.91.121"}}"#.utf8).write(to: file)
        XCTAssertEqual(offered(), "2.0.91.121")
        try Data(#"{"updateCheckStatus":{"availableVersion":""}}"#.utf8).write(to: file)
        XCTAssertNil(offered())
    }

    // MARK: Apple's Python

    func testXcodePythonPackagesAreNotUpdatesButUserPackagesAre() async {
        // One Apple Python lists both kinds, so only the package's own location can tell them apart.
        func package(_ location: String) -> InstalledApplication {
            let listing = Data(#"[{"name":"six","version":"1.15.0","location":"\#(location)"}]"#.utf8)
            let candidate = PackageInventoryScanner.parsePythonPip(data: listing, executablePath: "/usr/bin/python3",
                outdatedData: Data(#"[{"name":"six","version":"1.15.0","latest_version":"1.17.0"}]"#.utf8),
                environmentPath: "/Applications/Xcode.app/Contents/Developer/usr")[0]
            return application(bundle: "pip:six", version: "1.15.0", mechanism: .python, kind: .package,
                               provenance: candidate.packageProvenance)
        }
        let xcode = await check(package("/Applications/Xcode.app/Contents/Developer/Library/Frameworks/Python3.framework/Versions/3.9/lib/python3.9/site-packages"))
        XCTAssertEqual(xcode.availability, .managedExternally)
        let user = await check(package("/Users/someone/Library/Python/3.9/lib/python/site-packages"))
        XCTAssertEqual(user.availability, .updateAvailable)
    }

    // MARK: Skipping and counting

    func testSuffixedHomebrewVersionsCompareOnlyWhatIsOrdered() async {
        func package(_ installed: String) -> InstalledApplication {
            application(bundle: "brew:fixture", version: installed, mechanism: .homebrew, kind: .package,
                provenance: PackageProvenance(identifier: "fixture", manager: .homebrewCask,
                    managerExecutablePath: "/opt/homebrew/bin/brew", installLocation: nil, explicitlyInstalled: true,
                    homepage: nil, summary: nil, isOutdated: false, latestVersion: nil, sourceTap: "homebrew/cask"))
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        EvidenceURLProtocol.responses = ["https://formulae.brew.sh/api/cask/fixture.json":
            #"{"tap":"homebrew/cask","token":"fixture","generated_date":"\#(today)","version":"1.6.1,5833"}"#]
        let same = await check(package("1.6.1,5833"))
        XCTAssertEqual(same.availability, .upToDate)
        let newerRelease = await check(package("1.6.0,5800"))
        XCTAssertEqual(newerRelease.availability, .updateAvailable)
        for unordered in ["1.6.1,5800", "1.6.0-R5"] {
            let result = await check(package(unordered))
            XCTAssertEqual(result.availability, .sourcePending, unordered)
        }
    }

    func testSkippingHidesOneVersionOrOneMajorLine() throws {
        let suite = testSettingsName("fixture-skips")
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        func app(_ latest: String, major: Bool) -> InstalledApplication {
            var app = application(bundle: "fixture", version: "25.0", mechanism: .externalManager)
            app.updateCheck = available(latest, from: "25.0", source: .sparkleAppcast)
            app.updateCheck.isMajorUpgrade = major ? true : nil
            return app
        }
        SkippedVersions.skip(app("25.1", major: false), in: defaults)
        XCTAssertTrue(SkippedVersions.contains(app("25.1", major: false), in: defaults))
        XCTAssertFalse(SkippedVersions.contains(app("25.2", major: false), in: defaults))
        SkippedVersions.skip(app("26.3.0", major: true), in: defaults)
        XCTAssertTrue(SkippedVersions.contains(app("26.4", major: true), in: defaults))
        XCTAssertFalse(SkippedVersions.contains(app("27.0", major: true), in: defaults))
        SkippedVersions.restore(app("26.4", major: true).id, in: defaults)
        XCTAssertFalse(SkippedVersions.contains(app("26.4", major: true), in: defaults))
    }

    func testMajorUpgradeIsNotCountedAsAConfirmedUpdate() {
        var app = application(bundle: "fixture.major." + UUID().uuidString, version: "25.0", mechanism: .externalManager)
        app.updateCheck = available("26.3.0", from: "25.0", source: .sparkleAppcast)
        XCTAssertTrue(app.isConfirmedUpdate)
        app.updateCheck.isMajorUpgrade = true
        XCTAssertTrue(app.isAwaitingDecision)
        XCTAssertFalse(app.isConfirmedUpdate)
        XCTAssertEqual(MenuBarUpdateSummary.count([app]).total, 0)
    }

    func testResultsSavedBeforeTheseFieldsStillDecode() throws {
        let old = #"{"availability":"updateAvailable","installedVersion":"1","latestVersion":"2","detail":""}"#
        let result = try JSONDecoder().decode(UpdateCheckResult.self, from: Data(old.utf8))
        XCTAssertNil(result.holdReason)
        XCTAssertNil(result.isMajorUpgrade)
    }

    // MARK: Helpers

    private func check(_ app: InstalledApplication, evidence: UpdateEvidenceSettings = .init(),
                       vendorOffer: @escaping @Sendable (String) -> String? = { _ in nil }) async -> UpdateCheckResult {
        await UpdateCheckService(session: session, allowPrereleaseForStable: false, evidence: evidence, vendorOffer: vendorOffer)
            .check([app])[0].updateCheck
    }

    private func available(_ latest: String, from installed: String, source: UpdateCheckSource) -> UpdateCheckResult {
        UpdateCheckResult(availability: .updateAvailable, installedVersion: installed, latestVersion: latest,
                          checkedAt: nil, source: source, detail: "")
    }

    private func application(bundle: String, version: String, mechanism: UpdateMechanismKind,
                             provider: CatalogVersionProvider? = nil, info: [String: String] = [:],
                             openSource: Bool? = nil, kind: InventoryItemKind = .application,
                             provenance: PackageProvenance? = nil) -> InstalledApplication {
        InstalledApplication(inventoryID: bundle, path: "/Applications/Fixture.app", name: "Fixture",
            bundleIdentifier: bundle, displayVersion: version, buildVersion: version, teamIdentifier: nil,
            status: .supported, mechanism: mechanism, mechanismName: "Fixture", confidence: .verified, evidence: [],
            parentManagerBundleIdentifier: nil, parentManagerName: nil, vendorURL: nil, versionProvider: provider,
            catalogEntryID: nil, isOpenSource: openSource, notes: "", kind: kind,
            packageProvenance: provenance, componentInfo: info)
    }
}

private final class EvidenceURLProtocol: URLProtocol {
    static var responses: [String: String] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let body = Self.responses[url.absoluteString],
              let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable))
            return
        }
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
