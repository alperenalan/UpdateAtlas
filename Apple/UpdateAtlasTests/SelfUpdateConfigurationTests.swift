import Foundation
import Sparkle
import Testing
@testable import UpdateAtlas

private let validPublicKey = Data(repeating: 0x42, count: 32).base64EncodedString()

@Suite("Sparkle feed configuration")
struct SelfUpdateConfigurationTests {
    @Test("Only HTTPS feeds with a valid 32-byte Ed25519 public key enable self-updates",
          arguments: [
            (nil as String?, validPublicKey as String?, false),
            ("" as String?, validPublicKey as String?, false),
            ("http://updates.example.test/appcast.xml" as String?, validPublicKey as String?, false),
            ("https://updates.example.test/appcast.xml" as String?, nil as String?, false),
            ("https://updates.example.test/appcast.xml" as String?, "" as String?, false),
            ("https://updates.example.test/appcast.xml" as String?, "not-base64" as String?, false),
            ("https://updates.example.test/appcast.xml" as String?, "YWJj" as String?, false),
            ("https://user:password@updates.example.test/appcast.xml" as String?, validPublicKey as String?, false),
            ("https://updates.example.test/appcast.xml#fragment" as String?, validPublicKey as String?, false),
            ("https://updates.example.test/appcast.xml" as String?, validPublicKey as String?, true)
          ])
    @MainActor
    func requiresSecureFeedAndKey(feed: String?, key: String?, expected: Bool) {
        #expect(SelfUpdateService.isConfigured(feed: feed, publicKey: key) == expected)
    }

    @Test("Only a secure second address is used")
    func acceptsOnlySecureFallback() {
        let address = "https://updates.example.test/appcast.xml"
        #expect(SelfUpdateService.validFallback(address) == address)
        #expect(SelfUpdateService.validFallback("http://updates.example.test/appcast.xml") == nil)
        #expect(SelfUpdateService.validFallback("") == nil)
        #expect(SelfUpdateService.validFallback(nil) == nil)
    }

    @Test("An error page or a foreign page does not count as the feed")
    func recognizesTheFeed() {
        let signed = Data("<rss></rss><!-- sparkle-signatures:\nedSignature: x\n-->".utf8)
        #expect(SelfUpdateService.isFeed(status: 200, body: signed))
        #expect(!SelfUpdateService.isFeed(status: 503, body: signed))
        #expect(!SelfUpdateService.isFeed(status: 200, body: Data("<html>This domain is for sale</html>".utf8)))
    }

    @Test("Only a failed feed is tried again, never an answer",
          arguments: [
            (SUError.downloadError, true),
            (.appcastError, true),
            (.appcastParseError, true),
            (.signatureError, true),
            (.noUpdateError, false),
            (.installationCanceledError, false),
            (.installationError, false)
          ])
    func retriesOnlyFeedFailures(code: SUError, expected: Bool) {
        let error = NSError(domain: SUSparkleErrorDomain, code: Int(code.rawValue))
        #expect(SelfUpdateService.mayBeFeedFailure(error) == expected)
        #expect(!SelfUpdateService.mayBeFeedFailure(nil))
    }
}
