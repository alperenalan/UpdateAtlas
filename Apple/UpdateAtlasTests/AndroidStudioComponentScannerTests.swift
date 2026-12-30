import Foundation
import Testing
@testable import UpdateAtlas

struct AndroidStudioComponentScannerTests {
    @Test func localPluginAndSDKPackageAppearUnderStudio() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent(".temporary_files/tests/AndroidComponentTests/" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let studio = root.appendingPathComponent("Android Studio.app")
        let product = studio.appendingPathComponent("Contents/Resources/product-info.json")
        let plugin = root.appendingPathComponent("Library/Application Support/Google/AndroidStudio2026.2.2/plugins/test/META-INF/plugin.xml")
        let sdk = root.appendingPathComponent("Library/Android/sdk/emulator/package.xml")
        try FileManager.default.createDirectory(at: product.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: plugin.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sdk.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"dataDirectoryName":"AndroidStudio2026.2.2"}"#.utf8).write(to: product)
        try Data("<idea-plugin><id>example.plugin</id><name>Example Plugin</name><version>2.3</version></idea-plugin>".utf8).write(to: plugin)
        try Data("<repository><localPackage path=\"emulator\"><revision><major>37</major><minor>2</minor><micro>12</micro></revision></localPackage></repository>".utf8).write(to: sdk)
        let parent = ApplicationCandidate(path: studio.path, name: "Android Studio",
            bundleIdentifier: "com.google.android.studio", displayVersion: "2026.2.2",
            buildVersion: "", teamIdentifier: nil, parentManagerBundleIdentifier: nil,
            isSystemApplication: false, info: [:])
        let children = AndroidStudioComponentScanner(homeDirectory: root).scan(studio: parent)
        #expect(children.count == 2)
        #expect(children.allSatisfy { $0.parentInventoryID == parent.inventoryID })
        #expect(children.first { $0.name == "Example Plugin" }?.displayVersion == "2.3")
        #expect(children.first { $0.name == "emulator" }?.displayVersion == "37.2.12")
    }
}
