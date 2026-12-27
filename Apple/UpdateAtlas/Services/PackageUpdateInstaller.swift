import AppKit
import CryptoKit
import Foundation

/// Downloads the publisher's package, proves it is the same app from the same publisher, and swaps the
/// bundle. Every check runs before the installed app is touched, and the old app stays in the Trash.
enum PackageUpdateInstaller {
    enum Stage: Sendable { case downloading(Double), checking, installing }

    enum Failure: LocalizedError, Equatable {
        case notDownloaded, wrongChecksum, unconfirmedApp, needsNewerSystem, stillRunning, notAllowed, notRestored

        var errorDescription: String? {
            switch self {
            case .notDownloaded: AppL10n.text("The update could not be downloaded or unpacked. Nothing was changed.")
            case .wrongChecksum: AppL10n.text("The download does not match the publisher’s checksum. Nothing was changed.")
            case .unconfirmedApp: AppL10n.text("The downloaded app’s signature, identity or version could not be confirmed. Nothing was changed.")
            case .needsNewerSystem: AppL10n.text("The new version needs a newer macOS. Nothing was changed.")
            case .stillRunning: AppL10n.text("Quit the app before updating it here, then try again. You can also use its own updater.")
            case .notAllowed: AppL10n.text("macOS did not allow replacing the app. Allow Update Atlas in System Settings under Privacy & Security, App Management, then try again. Nothing was changed.")
            case .notRestored: AppL10n.text("The new version could not be put in place. The previous app is in the Trash; use Put Back to restore it.")
            }
        }
    }

    static func install(
        _ application: InstalledApplication, package: UpdatePackage,
        session: URLSession = .init(configuration: .ephemeral),
        isRunning: @Sendable (URL) -> Bool = isRunning,
        moveToTrash: @Sendable (URL) throws -> URL = moveToTrash,
        stage: @escaping @Sendable (Stage) -> Void
    ) async throws {
        let installed = URL(fileURLWithPath: application.path)
        try confirmInstalled(application, at: installed, isRunning: isRunning)
        let files = FileManager.default
        // The folder is on the app's own volume, so the final move is one rename.
        guard let work = try? files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                        appropriateFor: installed, create: true) else { throw Failure.notAllowed }
        defer { try? files.removeItem(at: work) }

        let archive = work.appendingPathComponent("package." + package.url.pathExtension.lowercased())
        stage(.downloading(0))
        try await download(package, to: archive, session: session) { stage(.downloading($0)) }
        stage(.checking)
        guard try matches(package.checksum, file: archive) else { throw Failure.wrongChecksum }
        let candidate = try unpack(archive, isDiskImage: package.isDiskImage, into: work,
                                   bundleIdentifier: application.bundleIdentifier)
        try confirmCandidate(candidate, for: application, version: package.version)

        stage(.installing)
        try confirmInstalled(application, at: installed, isRunning: isRunning)
        let old: URL
        do { old = try moveToTrash(installed) } catch { throw Failure.notAllowed }
        do { try files.moveItem(at: candidate, to: installed) } catch {
            do { try files.moveItem(at: old, to: installed) } catch { throw Failure.notRestored }
            throw Failure.notAllowed
        }
    }

    // MARK: - Checks

    private static func confirmInstalled(_ application: InstalledApplication, at url: URL,
                                         isRunning: (URL) -> Bool) throws {
        guard !isRunning(url) else { throw Failure.stillRunning }
        guard let info = ApplicationBundleMetadataReader.infoDictionary(at: url),
              (info["CFBundleVersion"] as? String ?? "") == application.buildVersion || application.buildVersion.isEmpty,
              DirectUpdateService.hasValidSignature(url, bundleIdentifier: application.bundleIdentifier,
                                                    teamIdentifier: application.teamIdentifier)
        else { throw Failure.unconfirmedApp }
    }

    static func confirmCandidate(_ candidate: URL, for application: InstalledApplication, version: String) throws {
        guard let info = ApplicationBundleMetadataReader.infoDictionary(at: candidate),
              let found = info["CFBundleShortVersionString"] as? String ?? info["CFBundleVersion"] as? String,
              VersionComparator.isSame(found, version),
              VersionComparator.isNewer(found, than: application.displayVersion),
              DirectUpdateService.hasValidSignature(candidate, bundleIdentifier: application.bundleIdentifier,
                                                    teamIdentifier: application.teamIdentifier),
              runsNatively(candidate) || !runsNatively(URL(fileURLWithPath: application.path)),
              // Gatekeeper's own answer covers notarization and a revoked certificate.
              (try? run("/usr/sbin/spctl", ["--assess", "--type", "execute", candidate.path])) == 0
        else { throw Failure.unconfirmedApp }
        if let minimum = info["LSMinimumSystemVersion"] as? String {
            let system = ProcessInfo.processInfo.operatingSystemVersion
            let current = "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
            guard !VersionComparator.isNewer(minimum, than: current) else { throw Failure.needsNewerSystem }
        }
    }

    private static func runsNatively(_ url: URL) -> Bool {
        Bundle(url: url)?.executableArchitectures?.contains { $0.intValue == NSBundleExecutableArchitectureARM64 } == true
    }

    static func matches(_ checksum: UpdatePackage.Checksum, file: URL) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        func digest<Function: HashFunction>(_ function: Function) throws -> Function.Digest {
            var function = function
            while let chunk = try handle.read(upToCount: 4 * 1_024 * 1_024), !chunk.isEmpty { function.update(data: chunk) }
            return function.finalize()
        }
        switch checksum {
        case .sha256(let expected): return try digest(SHA256()).map { String(format: "%02x", $0) }.joined() == expected
        case .sha512(let expected): return try Data(digest(SHA512())) == Data(base64Encoded: expected)
        }
    }

    // MARK: - Files

    private static func download(_ package: UpdatePackage, to destination: URL, session: URLSession,
                                 progress: @escaping @Sendable (Double) -> Void) async throws {
        let observer = DownloadProgress(report: progress)
        do {
            let (file, response) = try await session.download(from: package.url, delegate: observer)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  http.url?.scheme?.lowercased() == "https" else { throw Failure.notDownloaded }
            try FileManager.default.moveItem(at: file, to: destination)
        } catch { throw Failure.notDownloaded }
        if let expected = package.byteCount {
            let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
            guard size.map(Int64.init) == expected else { throw Failure.wrongChecksum }
        }
    }

    private static func unpack(_ archive: URL, isDiskImage: Bool, into work: URL, bundleIdentifier: String) throws -> URL {
        let content = work.appendingPathComponent("content", isDirectory: true)
        guard isDiskImage else {
            guard try run("/usr/bin/ditto", ["-x", "-k", archive.path, content.path]) == 0 else { throw Failure.notDownloaded }
            return try application(in: content, bundleIdentifier: bundleIdentifier)
        }
        // macOS refuses to read an image mounted inside the temporary folder; hdiutil creates and removes this one.
        let volume = URL(fileURLWithPath: "/Volumes/UpdateAtlas-" + UUID().uuidString, isDirectory: true)
        guard try run("/usr/bin/hdiutil", ["attach", archive.path, "-readonly", "-nobrowse", "-noautoopen",
                                           "-mountpoint", volume.path]) == 0 else { throw Failure.notDownloaded }
        defer {
            if (try? run("/usr/bin/hdiutil", ["detach", volume.path])) != 0 {
                _ = try? run("/usr/bin/hdiutil", ["detach", volume.path, "-force"])
            }
        }
        let source = try application(in: volume, bundleIdentifier: bundleIdentifier)
        let copy = content.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        guard try run("/usr/bin/ditto", [source.path, copy.path]) == 0 else { throw Failure.notDownloaded }
        return copy
    }

    /// The one app with the expected identity, at the top or one folder down.
    static func application(in folder: URL, bundleIdentifier: String) throws -> URL {
        func children(_ url: URL) -> [URL] {
            ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? [])
                .filter {
                    let values = try? $0.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    return values?.isDirectory == true && values?.isSymbolicLink != true
                }
        }
        let top = children(folder)
        let nested = top.filter { $0.pathExtension != "app" }.flatMap(children)
        let matches = (top + nested).filter {
            $0.pathExtension == "app" && Bundle(url: $0)?.bundleIdentifier == bundleIdentifier
        }
        guard matches.count == 1 else { throw Failure.unconfirmedApp }
        return matches[0]
    }

    private static func run(_ executable: String, _ arguments: [String]) throws -> Int32 {
        do {
            return try PackageCommandRunner.run(executable: executable, arguments: arguments, timeout: 600,
                                                control: ScanControl(timeout: 600)).terminationStatus
        } catch { throw Failure.notDownloaded }
    }

    @Sendable static func isRunning(_ url: URL) -> Bool {
        let path = url.resolvingSymlinksInPath().path
        return NSWorkspace.shared.runningApplications.contains {
            guard let running = $0.bundleURL?.resolvingSymlinksInPath().path else { return false }
            return running == path || running.hasPrefix(path + "/")
        }
    }

    @Sendable static func moveToTrash(_ url: URL) throws -> URL {
        var result: NSURL?
        try FileManager.default.trashItem(at: url, resultingItemURL: &result)
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        return result as URL
    }
}

private final class DownloadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let report: @Sendable (Double) -> Void
    private var observation: NSKeyValueObservation?

    init(report: @escaping @Sendable (Double) -> Void) { self.report = report }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let report = report
        observation = task.progress.observe(\.fractionCompleted) { progress, _ in report(progress.fractionCompleted) }
    }
}
