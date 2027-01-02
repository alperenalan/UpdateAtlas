import Foundation
import Sparkle

/// The app's own update channel is deliberately separate from software catalog checks.
///
/// The feed lives on the product site. While the site does not serve it, the same signed file is read
/// from the public repository instead. Sparkle still requires the feed's signature, so the second
/// address can only offer what the signing key approved. Every check starts with the site again.
@MainActor
final class SelfUpdateService: NSObject, SPUUpdaterDelegate {
    static let shared = SelfUpdateService()

    private var controller: SPUStandardUpdaterController?
    private let feed: String?
    private let fallbackFeed: String?
    private var usesFallback = false
    private var isChoosingFeed = false
    private var userIsWaiting = false

    var isAvailable: Bool { controller != nil }

    override private init() {
        feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String
        fallbackFeed = Self.validFallback(Bundle.main.object(forInfoDictionaryKey: "UAFallbackFeedURL") as? String)
        super.init()
        guard !AppIdentity.isDevelopment, Self.isConfigured(in: .main) else { return }
        controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
    }

    func checkForUpdates() {
        guard let updater = controller?.updater else { return }
        // Sparkle brings a check or an offer that is already open to the front.
        guard !updater.sessionInProgress else { return updater.checkForUpdates() }
        // Choose the address first: after a failed check Sparkle would already have shown an error.
        userIsWaiting = true
        chooseFeedAndCheck(updater)
    }

    // MARK: SPUUpdaterDelegate

    func feedURLString(for updater: SPUUpdater) -> String? {
        usesFallback ? fallbackFeed : nil
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        let wasFallback = usesFallback
        usesFallback = false
        // A scheduled check fails silently, so it can be repeated at the second address.
        let repeats = updateCheck == .updatesInBackground && !wasFallback && Self.mayBeFeedFailure(error)
        if userIsWaiting || repeats { chooseFeedAndCheck(updater) }
    }

    // MARK: Choosing the address

    /// Runs the check the user asked for, or else repeats a scheduled one if the site is the problem.
    private func chooseFeedAndCheck(_ updater: SPUUpdater) {
        guard !isChoosingFeed else { return }
        isChoosingFeed = true
        Task {
            if fallbackFeed != nil, let feed, let url = URL(string: feed) {
                usesFallback = await !Self.servesFeed(at: url)
            }
            isChoosingFeed = false
            if userIsWaiting {
                // A scheduled check may have started meanwhile; its end calls this again.
                guard !updater.sessionInProgress || updater.canCheckForUpdates else { return }
                userIsWaiting = false
                updater.checkForUpdates()
            } else if usesFallback, !updater.sessionInProgress {
                updater.checkForUpdatesInBackground()
            }
        }
    }

    private static func servesFeed(at url: URL) async -> Bool {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 8
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse else { return false }
        return isFeed(status: http.statusCode, body: data)
    }

    /// An error page, or another page at a lost address, must not count as the feed.
    nonisolated static func isFeed(status: Int, body: Data) -> Bool {
        status == 200 && body.range(of: Data("<!-- sparkle-signatures:".utf8)) != nil
    }

    /// Finding no update and a cancelled installation are answers, not failures.
    nonisolated static func mayBeFeedFailure(_ error: (any Error)?) -> Bool {
        guard let error = error as NSError?, error.domain == SUSparkleErrorDomain else { return false }
        return [SUError.downloadError, .appcastError, .appcastParseError, .signatureError, .validationError]
            .contains { Int($0.rawValue) == error.code }
    }

    nonisolated static func validFallback(_ value: String?) -> String? {
        isSecureFeed(value) ? value : nil
    }

    static func isConfigured(in bundle: Bundle) -> Bool {
        isConfigured(
            feed: bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String,
            publicKey: bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String
        )
    }

    static func isConfigured(feed: String?, publicKey: String?) -> Bool {
        guard isSecureFeed(feed),
              let publicKey,
              Data(base64Encoded: publicKey)?.count == 32 else { return false }
        return true
    }

    private nonisolated static func isSecureFeed(_ value: String?) -> Bool {
        guard let value,
              let url = URL(string: value),
              url.scheme?.lowercased() == "https",
              url.host?.isEmpty == false, url.user == nil, url.password == nil,
              url.fragment == nil else { return false }
        return true
    }
}
