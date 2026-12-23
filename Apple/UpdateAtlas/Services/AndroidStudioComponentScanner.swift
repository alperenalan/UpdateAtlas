import Foundation

/// Reads the same local roots verified by the separate Android Studio PoC.
/// No installation or update command is run during inventory discovery.
struct AndroidStudioComponentScanner: Sendable {
    let homeDirectory: URL

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
    }

    func scan(studio: ApplicationCandidate, offline: Bool = false,
              control: ScanControl = ScanControl()) -> [ApplicationCandidate] {
        guard studio.bundleIdentifier == "com.google.android.studio",
              let data = boundedData(at: URL(fileURLWithPath: studio.path)
                .appendingPathComponent("Contents/Resources/product-info.json")),
              let product = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let directoryName = product["dataDirectoryName"] as? String,
              directoryName.range(of: #"^AndroidStudio[0-9]{4}\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil
        else { return [] }

        let settings = homeDirectory.appendingPathComponent("Library/Application Support/Google")
            .appendingPathComponent(directoryName)
        let build = product["buildNumber"] as? String ?? ""
        var candidates: [ApplicationCandidate] = []
        let pluginsRoot = settings.appendingPathComponent("plugins")
        let plugins = (try? FileManager.default.contentsOfDirectory(at: pluginsRoot,
            includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        for folder in plugins.prefix(500) where !control.shouldStop {
            guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true,
                  let metadata = pluginMetadata(in: folder, control: control) else { continue }
            candidates.append(ApplicationCandidate(
                inventoryID: "android-plugin:\(folder.path)", path: folder.path,
                name: metadata.name ?? folder.lastPathComponent,
                bundleIdentifier: "android-plugin:\(metadata.id ?? folder.lastPathComponent)",
                displayVersion: metadata.version ?? "Unknown", buildVersion: "", teamIdentifier: nil,
                parentInventoryID: studio.inventoryID, parentManagerBundleIdentifier: studio.bundleIdentifier,
                isSystemApplication: false,
                info: ["AndroidStudioComponent": "plugin", "AndroidPluginID": metadata.id ?? "",
                       "AndroidStudioBuild": build,
                       "AndroidPluginMetadata": metadata.source], kind: .extension))
        }

        let sdkRoot = sdkLocation(settings: settings)
        let sdkCheck = offline ? nil : checkSDK(studio: studio, sdkRoot: sdkRoot, control: control)
        if FileManager.default.fileExists(atPath: sdkRoot.path),
           let enumerator = FileManager.default.enumerator(at: sdkRoot,
              includingPropertiesForKeys: [.isRegularFileKey],
              options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            var count = 0
            while let file = enumerator.nextObject() as? URL, !control.shouldStop, count < 2_000 {
                guard file.lastPathComponent == "package.xml",
                      let xml = boundedData(at: file),
                      let metadata = XMLFields(data: xml),
                      let path = metadata.localPackagePath else { continue }
                count += 1
                let version = [metadata.major, metadata.minor, metadata.micro]
                    .compactMap { $0 }.joined(separator: ".")
                var info = ["AndroidStudioComponent": "sdk", "AndroidSDKPackagePath": path,
                            "AndroidSDKRoot": sdkRoot.path]
                if let sdkCheck, sdkCheck.installed.contains(path.replacingOccurrences(of: ";", with: "/")) {
                    info["AndroidSDKCheck"] = "verified"
                    info["AndroidSDKLatestVersion"] = sdkCheck.updates[path.replacingOccurrences(of: ";", with: "/")]
                }
                candidates.append(ApplicationCandidate(
                    inventoryID: "android-sdk:\(sdkRoot.path):\(path)", path: file.deletingLastPathComponent().path,
                    name: path.replacingOccurrences(of: ";", with: " / "),
                    bundleIdentifier: "android-sdk:\(path)", displayVersion: version.isEmpty ? "Unknown" : version,
                    buildVersion: "", teamIdentifier: nil, parentInventoryID: studio.inventoryID,
                    parentManagerBundleIdentifier: studio.bundleIdentifier, isSystemApplication: false,
                    info: info, kind: .managedComponent))
            }
        }
        return candidates
    }

    private func checkSDK(studio: ApplicationCandidate, sdkRoot: URL,
                          control: ScanControl) -> (installed: Set<String>, updates: [String: String])? {
        let cli = URL(fileURLWithPath: studio.path)
            .appendingPathComponent("Contents/plugins/android/resources/android-cli/bin/android")
        guard FileManager.default.isExecutableFile(atPath: cli.path),
              let result = try? PackageCommandRunner.run(executable: cli.path,
                  arguments: ["sdk", "list", "--sdk=\(sdkRoot.path)"], timeout: 15,
                  control: control, maximumOutputBytes: 2 * 1_048_576),
              result.terminationStatus == 0,
              let output = String(data: result.output, encoding: .utf8) else { return nil }
        var installed = Set<String>()
        var updates: [String: String] = [:]
        var inInstalled = false
        for raw in output.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line == "Installed packages:" { inInstalled = true; continue }
            if line.hasSuffix("packages:") { inInstalled = false; continue }
            guard inInstalled else { continue }
            let columns = line.split(whereSeparator: \.isWhitespace).map(String.init)
            guard columns.count >= 3, columns[1].first?.isNumber == true else { continue }
            installed.insert(columns[0])
            if columns.count >= 4, columns[2] == "->", columns[3].first?.isNumber == true {
                updates[columns[0]] = columns[3]
            }
        }
        return installed.isEmpty ? nil : (installed, updates)
    }

    private func sdkLocation(settings: URL) -> URL {
        let config = settings.appendingPathComponent("options/android.sdk.path.xml")
        if let data = boundedData(at: config), let fields = XMLFields(data: data),
           let raw = fields.sdkPath {
            if raw.hasPrefix("$USER_HOME$/") {
                return homeDirectory.appendingPathComponent(String(raw.dropFirst("$USER_HOME$/".count)))
            }
            if raw.hasPrefix("/") { return URL(fileURLWithPath: raw) }
        }
        return homeDirectory.appendingPathComponent("Library/Android/sdk")
    }

    private func pluginMetadata(in folder: URL, control: ScanControl) -> (id: String?, name: String?, version: String?, source: String)? {
        let direct = folder.appendingPathComponent("META-INF/plugin.xml")
        if let data = boundedData(at: direct), let fields = XMLFields(data: data) {
            return (fields.pluginID, fields.pluginName, fields.pluginVersion, direct.path)
        }
        let lib = folder.appendingPathComponent("lib")
        let jars = ((try? FileManager.default.contentsOfDirectory(at: lib,
            includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "jar" }.sorted { $0.path < $1.path }
        for jar in jars.prefix(24) where !control.shouldStop {
            guard let result = try? PackageCommandRunner.run(executable: "/usr/bin/unzip",
                arguments: ["-p", jar.path, "META-INF/plugin.xml"], timeout: 2,
                control: control, maximumOutputBytes: 1_048_576),
                result.terminationStatus == 0, let fields = XMLFields(data: result.output) else { continue }
            return (fields.pluginID, fields.pluginName, fields.pluginVersion, jar.path)
        }
        return nil
    }

    private func boundedData(at url: URL) -> Data? {
        guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
              size <= 1_048_576 else { return nil }
        return try? Data(contentsOf: url)
    }
}

private final class XMLFields: NSObject, XMLParserDelegate {
    var pluginID: String?
    var pluginName: String?
    var pluginVersion: String?
    var localPackagePath: String?
    var major: String?
    var minor: String?
    var micro: String?
    var sdkPath: String?
    private var path: [String] = []
    private var text = ""

    init?(data: Data) {
        super.init()
        let parser = XMLParser(data: data)
        parser.delegate = self
        guard parser.parse() else { return nil }
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        path.append(name)
        text = ""
        if name == "localPackage" { localPackagePath = attributes["path"] }
        if name == "option", attributes["name"] == "androidSdkAbsolutePath" { sdkPath = attributes["value"] }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.isEmpty {
            if path.count == 2, path.first == "idea-plugin" {
                switch path.last {
                case "id": pluginID = value
                case "name": pluginName = value
                case "version": pluginVersion = value
                default: break
                }
            }
            if path.contains("localPackage"), path.contains("revision") {
                switch path.last {
                case "major": major = value
                case "minor": minor = value
                case "micro": micro = value
                default: break
                }
            }
        }
        if !path.isEmpty { path.removeLast() }
        text = ""
    }
}
