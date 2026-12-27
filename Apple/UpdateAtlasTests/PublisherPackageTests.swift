import CryptoKit
import Foundation
import Testing
@testable import UpdateAtlas

@Suite(.serialized)
struct PublisherPackageTests {
    private static let hash = Data(repeating: 7, count: 64).base64EncodedString()

    // MARK: - Electron

    @Test func electronConfigurationNamesThePublisherFeed() {
        #expect(ElectronUpdateConfiguration.feedURL(in: "owner: openbot-hub\nrepo: openbot\nprovider: github\n")?.absoluteString
            == "https://github.com/openbot-hub/openbot/releases/latest/download/latest-mac.yml")
        #expect(ElectronUpdateConfiguration.feedURL(in: "provider: generic\nurl: https://example.com/darwin/stable/\nchannel: stable\n")?.absoluteString
            == "https://example.com/darwin/stable/stable-mac.yml")
        #expect(ElectronUpdateConfiguration.feedURL(in: "provider: generic\nurl: 'https://example.com/a'\n")?.absoluteString
            == "https://example.com/a/latest-mac.yml")
    }

    @Test(arguments: [
        "provider: generic\nurl: ''\n",
        "provider: generic\nurl: http://example.com/\n",
        "provider: generic\nurl: https://example.com/\nchannel: beta\n",
        "provider: github\nowner: a\nrepo: ../b\n",
        "provider: github\nowner: a\nrepo: b\nprivate: true\n",
        "provider: github\nowner: a\nrepo: b\nhost: github.example.com\n",
        "provider: s3\nbucket: a\n", ""
    ])
    func unusableElectronConfigurationNamesNothing(_ text: String) {
        #expect(ElectronUpdateConfiguration.feedURL(in: text) == nil)
    }

    @Test func electronFeedPicksTheAppleSiliconArchive() throws {
        let feed = try #require(ElectronFeed("""
        version: 0.96.7
        files:
          - url: App-0.96.7-x64.zip
            sha512: \(Self.hash)
            size: 10
          - url: App-0.96.7-arm64.dmg
            sha512: \(Self.hash)
            size: 20
          - url: /files/App 0.96.7-arm64.zip
            sha512: \(Self.hash)
            size: 30
        path: App-0.96.7-x64.zip
        sha512: \(Self.hash)
        releaseDate: '2026-12-26T10:00:00.000Z'
        stagingPercentage: 10
        """))
        #expect(feed.version == "0.96.7")
        #expect(feed.stagingPercentage == 10)
        #expect(feed.publishedAt != nil)
        let base = try #require(URL(string: "https://example.com/r/latest-mac.yml"))
        let package = try #require(feed.package(relativeTo: base))
        #expect(package.url.absoluteString == "https://example.com/files/App%200.96.7-arm64.zip")
        #expect(package.byteCount == 30)
        #expect(package.checksum == .sha512(Self.hash))
    }

    @Test func electronFeedWithoutAChecksumOffersNoPackage() throws {
        let feed = try #require(ElectronFeed("version: 2.0.0\nfiles:\n  - url: a.zip\n"))
        let base = try #require(URL(string: "https://example.com/latest-mac.yml"))
        #expect(feed.package(relativeTo: base) == nil)
        #expect(ElectronFeed("<html>not found</html>") == nil)
        #expect(ElectronFeed("path: a.zip\n") == nil)
    }

    @Test func packageRejectsUnsafeLocationsAndHashes() throws {
        func package(_ url: String, _ checksum: UpdatePackage.Checksum) throws -> UpdatePackage? {
            UpdatePackage(version: "1", url: try #require(URL(string: url)), checksum: checksum, byteCount: nil)
        }
        let sha = String(repeating: "a", count: 64)
        #expect(try package("https://example.com/a.zip", .sha256(sha)) != nil)
        #expect(try package("http://example.com/a.zip", .sha256(sha)) == nil)
        #expect(try package("https://user@example.com/a.zip", .sha256(sha)) == nil)
        #expect(try package("https://example.com/a.pkg", .sha256(sha)) == nil)
        #expect(try package("https://example.com/a.zip", .sha256("abc")) == nil)
        #expect(try package("https://example.com/a.zip", .sha512("abc")) == nil)
    }

    // MARK: - Google

    @Test func googleAnswerCountsOnlyWhenItNamesARelease() throws {
        let sha = String(repeating: "b", count: 64)
        let answer = Data(#")]}'"#.utf8) + Data("""
        \n{"response":{"app":[{"appid":"com.google.GeminiMacOS","status":"ok","updatecheck":{"status":"ok",
        "urls":{"url":[{"codebase":"http://dl.google.com/x/"},{"codebase":"https://dl.google.com/x/"}]},
        "manifest":{"version":"1.160.0.1","packages":{"package":[{"name":"Gemini.dmg","hash_sha256":"\(sha)","size":42}]}}}}]}}
        """.utf8)
        let release = try #require(GoogleUpdateService.release(in: answer, productID: "com.google.GeminiMacOS"))
        #expect(release.version == "1.160.0.1")
        #expect(release.package?.url.absoluteString == "https://dl.google.com/x/Gemini.dmg")
        #expect(release.package?.byteCount == 42)
        #expect(GoogleUpdateService.release(in: answer, productID: "com.google.Other") == nil)
        let none = Data(#"{"response":{"app":[{"appid":"a","updatecheck":{"status":"noupdate"}}]}}"#.utf8)
        #expect(GoogleUpdateService.release(in: none, productID: "a") == nil)
    }

    // MARK: - GitHub

    @Test func gitHubAssetIsUsedOnlyWhenOneCanBeMeant() throws {
        func pick(_ names: [String], digest: String? = "sha256:" + String(repeating: "c", count: 64)) throws -> String? {
            GitHubPackageSelection.package(version: "1", assets: try names.map {
                .init(name: $0, url: try #require(URL(string: "https://github.com/a/b/releases/download/v1/\($0)")), digest: digest, size: 1)
            })?.url.lastPathComponent
        }
        #expect(try pick(["Unsloth-Desktop-MacOS.dmg", "Unsloth-windows.zip"]) == "Unsloth-Desktop-MacOS.dmg")
        #expect(try pick(["App-arm64.dmg", "App-x64.dmg", "App-arm64.zip"]) == "App-arm64.dmg")
        #expect(try pick(["App-arm64.dmg"], digest: nil) == nil)
        // The .NET build of Godot has the same identity as the standard one.
        #expect(try pick(["Godot_v4.8-stable_linux.arm64.zip", "Godot_v4.8-stable_macos.arm64.zip",
                          "Godot_v4.8-stable_mono_macos.arm64.zip"]) == nil)
        #expect(try pick(["source.zip"]) == nil)
    }

    @Test(arguments: [("v2.0.1", UpdateAvailability.updateAvailable), ("2.0.1", .updateAvailable),
                      ("2.0.0", .upToDate), ("nightly", .checkFailed)])
    func gitHubTagMayDropItsPrefix(tag: String, expected: UpdateAvailability) async throws {
        let url = "https://api.github.com/repos/a/b/releases/latest"
        let provider = CatalogVersionProvider(type: .githubLatestRelease, url: try #require(URL(string: url)),
                                              channel: "stable", versionPrefix: "v")
        let item = try application(provider: url, kind: provider)
        let result = try await check(item, url: url, body: Data(#"{"tag_name":"\#(tag)"}"#.utf8))
        #expect(result.availability == expected)
    }

    // MARK: - Checks end to end

    @Test func electronCheckCarriesThePackageAndHonoursTheChannel() async throws {
        let url = "https://fixture.example.com/latest-mac.yml"
        let item = try application(provider: url)
        let newer = try await check(item, url: url, body: feed("2.0.1"))
        #expect(newer.availability == .updateAvailable)
        #expect(newer.package?.version == "2.0.1")
        #expect(newer.facts?.downloadBytes == 5)
        let current = try await check(item, url: url, body: feed("2.0.0"))
        #expect(current.availability == .upToDate)
        #expect(current.package == nil)
        let beta = try await check(item, url: url, body: feed("2.1.0-beta.1"))
        #expect(beta.availability == .upToDate)
    }

    @Test func onlyAConfirmedPublisherAppMayBeReplaced() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = "https://fixture.example.com/latest-mac.yml"
        func action(team: String? = "TEAM", mechanism: UpdateMechanismKind = .squirrel, version: String = "2.0.1",
                    installed: String = "2.0.0", folder path: String? = nil) async throws -> ManagerUpdatePolicy.Action? {
            var item = try application(provider: url, folder: path ?? folder.path, team: team, mechanism: mechanism, version: installed)
            item.updateCheck = try await check(item, url: url, body: feed(version))
            return ManagerUpdatePolicy.action(for: item)
        }
        #expect(try await action() == .publisherPackageConfirmation)
        // A beta installation may take the next beta of the same project.
        let source = CatalogVersionProvider(type: .electronYAML, url: try #require(URL(string: url)), channel: "beta")
        var beta = try application(provider: url, folder: folder.path, version: "2.1.0-beta.1", kind: source)
        beta.updateCheck = try await check(beta, url: url, body: feed("2.1.0-beta.2"))
        #expect(ManagerUpdatePolicy.action(for: beta) == .publisherPackageConfirmation)
        #expect(try await action(version: "2.1.0-beta.2") == nil)
        #expect(try await action(team: nil) == nil)
        #expect(try await action(version: "2.0.0") == nil)
        #expect(try await action(version: "3.0.0") == nil) // a new major version may need a new license
        #expect(try await action(folder: "/System/Applications") == nil)
        #expect(try await action(mechanism: .appStore) == .appStorePage)
    }

    @Test func checksumsAreComparedWithTheFile() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("abc".utf8).write(to: file)
        let sha256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        let sha512 = "3a81oZNherrMQXNJriBBMRLm+k6JqX6iCp7u5ktV05ohkpkqJ0/BqDa6PCOj/uu9RU1EI2Q86A4qmslPpUyknw=="
        #expect(try PackageUpdateInstaller.matches(.sha256(sha256), file: file))
        #expect(try PackageUpdateInstaller.matches(.sha512(sha512), file: file))
        #expect(try !PackageUpdateInstaller.matches(.sha512(Self.hash), file: file))
    }

    /// Set TEST_RUNNER_PACKAGE_APP to a copy of a notarized app that is not running. The copy is packed,
    /// served to the installer as a newer release, and replaced; nothing outside its folder is touched.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["PACKAGE_APP"] != nil), arguments: ["zip", "dmg"])
    func installerReplacesACopyOfARealApp(_ type: String) async throws {
        let app = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["PACKAGE_APP"]))
        let info = try #require(ApplicationBundleMetadataReader.infoDictionary(at: app))
        let version = try #require(info["CFBundleShortVersionString"] as? String)
        let work = app.deletingLastPathComponent().appendingPathComponent("work-" + type)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let archive = work.appendingPathComponent("package." + type)
        // hdiutil packs the content of a folder, so the app needs one around it.
        let staging = work.appendingPathComponent("staging")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: app, to: staging.appendingPathComponent(app.lastPathComponent))
        let packed = type == "zip"
            ? try shell("/usr/bin/ditto", ["-c", "-k", "--keepParent", app.path, archive.path])
            : try shell("/usr/bin/hdiutil", ["create", "-srcfolder", staging.path, "-format", "UDZO", archive.path])
        #expect(packed == 0)
        let data = try Data(contentsOf: archive)
        let url = try #require(URL(string: "https://fixture.example.com/package.\(type)"))
        let checksum = UpdatePackage.Checksum.sha512(Data(SHA512.hash(data: data)).base64EncodedString())
        let package = try #require(UpdatePackage(version: version, url: url, checksum: checksum, byteCount: Int64(data.count)))
        let team = try #require(ProcessInfo.processInfo.environment["PACKAGE_TEAM"])
        func item(_ installedVersion: String, team: String) throws -> InstalledApplication {
            try application(provider: url.absoluteString, path: app.path, team: team, version: installedVersion,
                            bundle: try #require(info["CFBundleIdentifier"] as? String),
                            build: info["CFBundleVersion"] as? String ?? "")
        }
        let trash = work.appendingPathComponent("trash.app")
        let session = fixtureSession([url.absoluteString: (200, data)])
        defer { session.invalidateAndCancel() }
        func install(_ item: InstalledApplication, _ package: UpdatePackage, running: Bool = false) async throws {
            try await PackageUpdateInstaller.install(item, package: package, session: session, isRunning: { _ in running },
                moveToTrash: { try FileManager.default.moveItem(at: $0, to: trash); return trash }, stage: { _ in })
        }
        let identity = { try FileManager.default.attributesOfItem(atPath: app.path)[.systemFileNumber] as? Int }
        let before = try identity()

        await #expect(throws: PackageUpdateInstaller.Failure.stillRunning) { try await install(item("0.0.1", team: team), package, running: true) }
        await #expect(throws: PackageUpdateInstaller.Failure.unconfirmedApp) { try await install(item("0.0.1", team: "OTHERTEAM1"), package) }
        await #expect(throws: PackageUpdateInstaller.Failure.unconfirmedApp) { try await install(item(version, team: team), package) }
        let wrong = try #require(UpdatePackage(version: version, url: url, checksum: .sha512(Self.hash), byteCount: nil))
        await #expect(throws: PackageUpdateInstaller.Failure.wrongChecksum) { try await install(item("0.0.1", team: team), wrong) }
        #expect(try identity() == before)

        try await install(item("0.0.1", team: team), package)
        #expect(try identity() != before)
        #expect(FileManager.default.fileExists(atPath: trash.path))
        #expect(DirectUpdateService.hasValidSignature(app, bundleIdentifier: try item("0", team: team).bundleIdentifier, teamIdentifier: team))
    }

    // MARK: - Helpers

    private func feed(_ version: String) -> Data {
        Data("version: \(version)\nfiles:\n  - url: a-arm64.zip\n    sha512: \(Self.hash)\n    size: 5\n".utf8)
    }

    private func check(_ item: InstalledApplication, url: String, body: Data) async throws -> UpdateCheckResult {
        let session = fixtureSession([url: (200, body)])
        defer { session.invalidateAndCancel() }
        let checked = await UpdateCheckService(session: session, allowPrereleaseForStable: false).check([item])
        return try #require(checked.first).updateCheck
    }

    private func fixtureSession(_ responses: [String: (Int, Data)]) -> URLSession {
        PackageURLProtocol.responses = responses
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PackageURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func application(provider: String, folder: String = "/nowhere", path: String? = nil, team: String? = "TEAM",
                             mechanism: UpdateMechanismKind = .squirrel, version: String = "2.0.0",
                             bundle: String = "fixture.package", build: String = "1",
                             kind source: CatalogVersionProvider? = nil) throws -> InstalledApplication {
        InstalledApplication(inventoryID: "package", path: path ?? folder + "/Fixture.app", name: "Fixture",
            bundleIdentifier: bundle, displayVersion: version, buildVersion: build, teamIdentifier: team,
            status: .supported, mechanism: mechanism, mechanismName: "Fixture", confidence: .verified, evidence: [],
            parentManagerBundleIdentifier: nil, parentManagerName: nil, vendorURL: nil,
            versionProvider: try source ?? CatalogVersionProvider(type: .electronYAML, url: #require(URL(string: provider)),
                                                    channel: "stable", releaseChannel: .stable),
            catalogEntryID: nil, notes: "", kind: .application, packageProvenance: nil)
    }

    private func shell(_ executable: String, _ arguments: [String]) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }
}

private final class PackageURLProtocol: URLProtocol {
    nonisolated(unsafe) static var responses: [String: (Int, Data)] = [:]
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let (status, data) = Self.responses[url.absoluteString],
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist)); return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
