import Foundation

/// The app and its bundled CLI use the containing app's identity. The Dev build
/// has a separate preferences domain and Application Support directory.
enum AppIdentity {
    static let productionBundleIdentifier = "com.alperenalan.updateatlas"
    static let developmentBundleIdentifier = "com.alperenalan.updateatlas.dev"

    static var bundleIdentifier: String {
        let found = BundledAppResources.versionInfo()?["CFBundleIdentifier"] as? String
        return found == developmentBundleIdentifier ? developmentBundleIdentifier : productionBundleIdentifier
    }

    static var isDevelopment: Bool { bundleIdentifier == developmentBundleIdentifier }
    static var displayName: String { isDevelopment ? "Update Atlas Dev" : "Update Atlas" }
    static var applicationSupportName: String { isDevelopment ? "UpdateAtlasDev" : "UpdateAtlas" }
}
