import Foundation
@testable import Ora
import Testing
import WebKit

struct ExtensionWindowOrderingTests {
    @Test func focusedWindowComesFirstAndTheRestKeepTheirOrder() {
        #expect(ExtensionWindowOrdering.ordered([1, 2, 3, 4], focused: 3) == [3, 1, 2, 4])
    }

    @Test func withoutAFocusedWindowTheOrderIsUnchanged() {
        #expect(ExtensionWindowOrdering.ordered([1, 2, 3], focused: nil) == [1, 2, 3])
    }

    @Test func anUnknownFocusedWindowIsIgnored() {
        #expect(ExtensionWindowOrdering.ordered([1, 2], focused: 9) == [1, 2])
    }
}

struct ExtensionIdentifierTests {
    @Test func identifierIsStableForTheSameFolder() {
        let first = ExtensionStorage.uniqueIdentifier(forDirectoryName: "ublock")
        let second = ExtensionStorage.uniqueIdentifier(forDirectoryName: "ublock")
        #expect(first == second)
    }

    @Test func differentFoldersGetDifferentIdentifiers() {
        let ublock = ExtensionStorage.uniqueIdentifier(forDirectoryName: "ublock")
        let darkReader = ExtensionStorage.uniqueIdentifier(forDirectoryName: "dark-reader")
        #expect(ublock != darkReader)
    }

    @Test func identifierIsANameBasedUUID() throws {
        let identifier = ExtensionStorage.uniqueIdentifier(forDirectoryName: "ublock")
        let uuid = try #require(UUID(uuidString: identifier))
        #expect(uuid.uuidString == identifier)
        // Version nibble 5 (third group), RFC 4122 variant (fourth group starts with 8-b).
        let groups = identifier.split(separator: "-")
        #expect(groups[2].first == "5")
        #expect(groups[3].first.map { "89AB".contains($0) } == true)
    }
}

struct ExtensionStorageTests {
    private let fileManager = FileManager.default

    private func makeStorage() throws -> ExtensionStorage {
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("ora-extension-tests-\(UUID().uuidString)", isDirectory: true)
        let storage = ExtensionStorage(rootDirectory: root)
        try storage.ensureRootDirectory()
        return storage
    }

    private func makeDirectory(_ url: URL, withManifest: Bool) throws {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        if withManifest {
            try Data("{}".utf8).write(to: url.appendingPathComponent(ExtensionStorage.manifestFileName))
        }
    }

    @Test func listsOnlyFoldersSortedByName() throws {
        let storage = try makeStorage()
        defer { try? fileManager.removeItem(at: storage.rootDirectory) }
        try makeDirectory(storage.rootDirectory.appendingPathComponent("zeta"), withManifest: true)
        try makeDirectory(storage.rootDirectory.appendingPathComponent("alpha"), withManifest: false)
        try Data().write(to: storage.rootDirectory.appendingPathComponent("stray.zip"))

        #expect(storage.installedDirectories().map(\.lastPathComponent) == ["alpha", "zeta"])
    }

    @Test func normalizeLayoutHoistsASingleWrappingFolderAndDropsMacOSMetadata() throws {
        let storage = try makeStorage()
        defer { try? fileManager.removeItem(at: storage.rootDirectory) }
        let extensionDir = storage.rootDirectory.appendingPathComponent("my-extension")
        let wrapper = extensionDir.appendingPathComponent("my-extension")
        try makeDirectory(wrapper, withManifest: true)
        try Data().write(to: wrapper.appendingPathComponent("background.js"))
        try makeDirectory(extensionDir.appendingPathComponent("__MACOSX"), withManifest: false)

        storage.normalizeLayout(of: extensionDir)

        #expect(storage.hasManifest(extensionDir))
        #expect(fileManager.fileExists(atPath: extensionDir.appendingPathComponent("background.js").path))
        #expect(!fileManager.fileExists(atPath: wrapper.path))
        #expect(!fileManager.fileExists(atPath: extensionDir.appendingPathComponent("__MACOSX").path))
    }

    @Test func normalizeLayoutLeavesAnAlreadyFlatFolderAlone() throws {
        let storage = try makeStorage()
        defer { try? fileManager.removeItem(at: storage.rootDirectory) }
        let extensionDir = storage.rootDirectory.appendingPathComponent("flat")
        try makeDirectory(extensionDir, withManifest: true)
        try makeDirectory(extensionDir.appendingPathComponent("icons"), withManifest: false)

        storage.normalizeLayout(of: extensionDir)

        #expect(storage.hasManifest(extensionDir))
        #expect(fileManager.fileExists(atPath: extensionDir.appendingPathComponent("icons").path))
    }

    @Test func importFolderRejectsFoldersWithoutAManifest() throws {
        let storage = try makeStorage()
        defer { try? fileManager.removeItem(at: storage.rootDirectory) }
        let source = fileManager.temporaryDirectory.appendingPathComponent("ora-no-manifest-\(UUID().uuidString)")
        try makeDirectory(source, withManifest: false)
        defer { try? fileManager.removeItem(at: source) }

        #expect(throws: ExtensionStorage.StorageError.self) {
            try storage.importFolder(source)
        }
    }

    @Test func importFolderCopiesTheExtensionAndRefusesDuplicates() throws {
        let storage = try makeStorage()
        defer { try? fileManager.removeItem(at: storage.rootDirectory) }
        let source = fileManager.temporaryDirectory.appendingPathComponent("ora-source-\(UUID().uuidString)")
        try makeDirectory(source, withManifest: true)
        defer { try? fileManager.removeItem(at: source) }

        let installed = try storage.importFolder(source)

        #expect(installed.deletingLastPathComponent().standardizedFileURL == storage.rootDirectory.standardizedFileURL)
        #expect(storage.hasManifest(installed))
        #expect(throws: ExtensionStorage.StorageError.self) {
            try storage.importFolder(source)
        }
    }

    @Test func removeOnlyDeletesFoldersInsideTheRoot() throws {
        let storage = try makeStorage()
        defer { try? fileManager.removeItem(at: storage.rootDirectory) }
        let outside = fileManager.temporaryDirectory.appendingPathComponent("ora-outside-\(UUID().uuidString)")
        try makeDirectory(outside, withManifest: true)
        defer { try? fileManager.removeItem(at: outside) }
        let inside = storage.rootDirectory.appendingPathComponent("inside")
        try makeDirectory(inside, withManifest: true)

        try storage.remove(outside)
        try storage.remove(inside)

        #expect(fileManager.fileExists(atPath: outside.path))
        #expect(!fileManager.fileExists(atPath: inside.path))
    }
}

struct ExtensionPermissionSummaryTests {
    @Test func allSitesAccessComesFirst() {
        let lines = ExtensionPermissionSummary.lines(permissions: ["tabs"], hosts: ["example.com"], allHosts: true)
        #expect(lines == [
            "Read and change your data on all websites",
            "See the address and title of your open tabs"
        ])
    }

    @Test func aWildcardHostMeansAllSites() {
        let lines = ExtensionPermissionSummary.lines(permissions: [], hosts: ["*"], allHosts: false)
        #expect(lines == ["Read and change your data on all websites"])
    }

    @Test func namedSitesAreListedWithoutSubdomainWildcards() {
        let lines = ExtensionPermissionSummary.lines(
            permissions: [],
            hosts: ["*.github.com", "github.com", "example.org"],
            allHosts: false
        )
        #expect(lines == ["Read and change your data on example.org, github.com"])
    }

    @Test func longSiteListsAreCounted() {
        let hosts = Set((1 ... 7).map { "site\($0).com" })
        let lines = ExtensionPermissionSummary.lines(permissions: [], hosts: hosts, allHosts: false)
        let expected = "Read and change your data on site1.com, site2.com, site3.com, site4.com, site5.com and 2 more"
        #expect(lines == [expected])
    }

    @Test func harmlessPermissionsAreNotListed() {
        let lines = ExtensionPermissionSummary.lines(
            permissions: ["storage", "alarms", "contextMenus"],
            hosts: [],
            allHosts: false
        )
        #expect(lines.isEmpty)
    }

    @Test func requestBlockingPermissionsShareOneLine() {
        let lines = ExtensionPermissionSummary.lines(
            permissions: ["webRequest", "declarativeNetRequest", "nativeMessaging"],
            hosts: [],
            allHosts: false
        )
        #expect(lines == ["Communicate with other apps on your Mac", "Block or change network requests"])
    }
}

struct ExtensionArchiveTests {
    @Test func unzipWarningsStillCountAsSuccess() {
        #expect(ExtensionStorage.unzipSucceeded(status: 0))
        #expect(ExtensionStorage.unzipSucceeded(status: 1))
        #expect(!ExtensionStorage.unzipSucceeded(status: 9))
    }

    @Test func importsACrxWithItsHeaderBeforeTheZipData() throws {
        let fileManager = FileManager.default
        let work = fileManager.temporaryDirectory.appendingPathComponent("ora-crx-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: work) }
        let source = work.appendingPathComponent("source")
        try fileManager.createDirectory(at: source, withIntermediateDirectories: true)
        try Data(#"{"manifest_version":3,"name":"Test","version":"1.0"}"#.utf8)
            .write(to: source.appendingPathComponent(ExtensionStorage.manifestFileName))

        let zip = work.appendingPathComponent("plain.zip")
        let zipper = Process()
        zipper.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zipper.currentDirectoryURL = source
        zipper.arguments = ["-q", "-r", zip.path, "."]
        try zipper.run()
        zipper.waitUntilExit()
        try #require(zipper.terminationStatus == 0)

        // CRX3: magic, version, header length, header — then the zip.
        var crx = Data("Cr24".utf8)
        crx.append(contentsOf: [3, 0, 0, 0, 4, 0, 0, 0, 0xDE, 0xAD, 0xBE, 0xEF])
        try crx.append(Data(contentsOf: zip))
        let archive = work.appendingPathComponent("test-extension.crx")
        try crx.write(to: archive)

        let storage = ExtensionStorage(rootDirectory: work.appendingPathComponent("installed"))
        let installed = try storage.importArchive(archive)
        #expect(installed.lastPathComponent == "test-extension")
        #expect(storage.hasManifest(installed))
        #expect(!fileManager.fileExists(atPath: installed.appendingPathComponent(".import.zip").path))
    }
}

struct ChromeWebStoreTests {
    private let uBlockLite = "ddkjiahejlhfcafbddmgiahcphecmpfh"

    @Test func readsTheIDFromDetailPages() throws {
        let withSlug = try #require(
            URL(string: "https://chromewebstore.google.com/detail/ublock-origin-lite/\(uBlockLite)")
        )
        let withQuery = try #require(URL(string: "https://chromewebstore.google.com/detail/\(uBlockLite)?hl=en"))
        let withTab = try #require(URL(string: "https://chromewebstore.google.com/detail/x/\(uBlockLite)/reviews"))
        #expect(ChromeWebStore.extensionID(fromStorePage: withSlug) == uBlockLite)
        #expect(ChromeWebStore.extensionID(fromStorePage: withQuery) == uBlockLite)
        #expect(ChromeWebStore.extensionID(fromStorePage: withTab) == uBlockLite)
    }

    @Test func ignoresOtherPagesAndSites() throws {
        let home = try #require(URL(string: "https://chromewebstore.google.com/"))
        let otherSite = try #require(URL(string: "https://example.com/detail/x/\(uBlockLite)"))
        let plainHTTP = try #require(URL(string: "http://chromewebstore.google.com/detail/x/\(uBlockLite)"))
        #expect(ChromeWebStore.extensionID(fromStorePage: home) == nil)
        #expect(ChromeWebStore.extensionID(fromStorePage: otherSite) == nil)
        #expect(ChromeWebStore.extensionID(fromStorePage: plainHTTP) == nil)
    }

    @Test func validatesExtensionIDs() {
        #expect(ChromeWebStore.isValidExtensionID(uBlockLite))
        #expect(!ChromeWebStore.isValidExtensionID("ddkjiahejlhfcafbddmgiahcphecmpf"))
        #expect(!ChromeWebStore.isValidExtensionID("ddkjiahejlhfcafbddmgiahcphecmpfz"))
        #expect(!ChromeWebStore.isValidExtensionID("ddkjiahejlhfcafbddmgiahcphecmpf'"))
    }

    @Test func onlyTheStoreOriginIsTrusted() {
        #expect(ChromeWebStore.isStoreOrigin(scheme: "https", host: "chromewebstore.google.com", port: 0))
        #expect(!ChromeWebStore.isStoreOrigin(scheme: "http", host: "chromewebstore.google.com", port: 0))
        #expect(!ChromeWebStore.isStoreOrigin(scheme: "https", host: "chromewebstore.google.com.evil.test", port: 0))
        #expect(!ChromeWebStore.isStoreOrigin(scheme: "https", host: "chromewebstore.google.com", port: 8443))
    }

    @Test func parsesInstallRequests() {
        #expect(ChromeWebStore.installRequestID(from: ["action": "install", "id": uBlockLite]) == uBlockLite)
        #expect(ChromeWebStore.installRequestID(from: ["action": "remove", "id": uBlockLite]) == nil)
        #expect(ChromeWebStore.installRequestID(from: ["action": "install", "id": "https://evil.test/x.crx"]) == nil)
        #expect(ChromeWebStore.installRequestID(from: "install") == nil)
    }

    @Test func downloadURLKeepsTheNestedQueryEncoded() throws {
        let url = try #require(ChromeWebStore.downloadURL(forExtensionID: uBlockLite))
        #expect(url.host == "clients2.google.com")
        #expect(url.absoluteString.hasSuffix("&x=id%3D\(uBlockLite)%26uc"))
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.first { $0.name == "x" }?.value == "id=\(uBlockLite)&uc")
        #expect(ChromeWebStore.downloadURL(forExtensionID: "nope") == nil)
    }

    @Test func pageStateUpdatesOnlyAcceptKnownValues() {
        #expect(ChromeWebStoreScript.stateUpdate(extensionID: uBlockLite, state: "installed") != nil)
        #expect(ChromeWebStoreScript.stateUpdate(extensionID: uBlockLite, state: "'); alert(1); ('") == nil)
        #expect(ChromeWebStoreScript.stateUpdate(extensionID: "x'); alert(1); ('", state: "installed") == nil)
    }
}

struct ExtensionGrantStoreTests {
    private func makeStore() throws -> (ExtensionGrantStore, UserDefaults, String) {
        let suite = "ora-grant-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        return (ExtensionGrantStore(defaults: defaults), defaults, suite)
    }

    @Test func grantsAccumulatePerExtension() throws {
        let (store, defaults, suite) = try makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.add(permissions: ["tabs"], for: "one")
        store.add(permissions: ["cookies"], matchPatterns: ["https://example.com/*"], for: "one")
        store.add(permissions: ["history"], for: "two")

        #expect(store.grants(for: "one").permissions == ["tabs", "cookies"])
        #expect(store.grants(for: "one").matchPatterns == ["https://example.com/*"])
        #expect(store.grants(for: "two").permissions == ["history"])
    }

    @Test func removingAnExtensionForgetsItsGrants() throws {
        let (store, defaults, suite) = try makeStore()
        defer { defaults.removePersistentDomain(forName: suite) }
        store.add(permissions: ["tabs"], for: "one")
        store.removeAll(for: "one")
        #expect(store.grants(for: "one") == ExtensionGrantStore.Grants())
    }

    @Test func allowedURLsBecomeSiteWidePatterns() throws {
        let page = try #require(URL(string: "https://Docs.Example.com/a/b?c=d"))
        let file = try #require(URL(string: "file:///tmp/x.html"))
        #expect(ExtensionGrantStore.matchPattern(for: page) == "https://docs.example.com/*")
        #expect(ExtensionGrantStore.matchPattern(for: file) == nil)
    }
}

struct ExtensionPatternCoverageTests {
    /// Stand-in for WebKit's pattern matching: `*.site` covers `site` and its subdomains.
    private func covers(_ broad: String, _ narrow: String) -> Bool {
        if broad == narrow || broad == "*" {
            return true
        }
        guard broad.hasPrefix("*.") else { return false }
        let base = String(broad.dropFirst(2))
        let narrowBase = narrow.hasPrefix("*.") ? String(narrow.dropFirst(2)) : narrow
        return narrowBase == base || narrowBase.hasSuffix("." + base)
    }

    @Test func dropsPatternsCoveredByABroaderOne() {
        let cover = ExtensionPatternCoverage.minimalCover(
            ["www.youtube.com", "*.youtube.com", "youtube.com", "m.youtube.com"],
            covers: covers
        )
        #expect(cover == ["*.youtube.com"])
    }

    @Test func keepsPatternsThatDontOverlap() {
        let cover = ExtensionPatternCoverage.minimalCover(["example.com", "www.example.com"], covers: covers)
        #expect(cover == ["example.com", "www.example.com"])
    }

    @Test func allSitesCoversEverything() {
        let cover = ExtensionPatternCoverage.minimalCover(["a.test", "*", "*.b.test"], covers: covers)
        #expect(cover == ["*"])
    }

    @Test func duplicatesCollapseToOne() {
        let cover = ExtensionPatternCoverage.minimalCover(["a.test", "a.test"], covers: covers)
        #expect(cover == ["a.test"])
    }
}

/// Runs a real `WKWebExtensionController` with in-memory storage and its own
/// defaults, so nothing touches the app's extensions or settings.
@MainActor
struct ExtensionManagerLoadingTests {
    @Test func overlappingSitesAreGrantedOnce() async throws {
        guard #available(macOS 15.4, *) else { return }
        try await ExtensionManagerLoadingChecks().overlappingSitesAreGrantedOnce()
    }

    @Test func turningOffUnloadsAndStaysOffAfterRelaunch() async throws {
        guard #available(macOS 15.4, *) else { return }
        try await ExtensionManagerLoadingChecks().turningOffUnloadsAndStaysOffAfterRelaunch()
    }
}

@available(macOS 15.4, *)
@MainActor
private struct ExtensionManagerLoadingChecks {
    private struct Fixture {
        let root: URL
        let suite: String
        let defaults: UserDefaults

        @MainActor
        func makeManager() -> ExtensionManager {
            ExtensionManager(
                storage: ExtensionStorage(rootDirectory: root),
                defaults: defaults,
                configuration: .nonPersistent()
            )
        }

        func cleanUp() {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
    }

    /// One extension whose content-script sites overlap its host permission,
    /// the way most real manifests do.
    private func makeFixture() throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ora-ext-\(UUID().uuidString)")
        let folder = root.appendingPathComponent("overlapping")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let manifest = """
        {
          "manifest_version": 3,
          "name": "Overlapping",
          "version": "1.0",
          "host_permissions": ["*://*.example.com/*"],
          "content_scripts": [{ "matches": ["*://example.com/*", "*://www.example.com/*"], "js": ["content.js"] }]
        }
        """
        try Data(manifest.utf8).write(to: folder.appendingPathComponent("manifest.json"))
        try Data("void 0;".utf8).write(to: folder.appendingPathComponent("content.js"))
        let suite = "ora-extension-manager-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        return Fixture(root: root, suite: suite, defaults: defaults)
    }

    private func grantedPatterns(_ installed: InstalledWebExtension) -> [String] {
        installed.context.grantedPermissionMatchPatterns.keys.map(\.string).sorted()
    }

    func overlappingSitesAreGrantedOnce() async throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        let manager = fixture.makeManager()
        await manager.loadInstalledExtensions()?.value

        let installed = try #require(manager.installedExtensions.first)
        #expect(manager.loadFailures.isEmpty)
        #expect(grantedPatterns(installed) == ["*://*.example.com/*"])
        #expect(manager.controller.extensionContexts.contains(installed.context))
    }

    func turningOffUnloadsAndStaysOffAfterRelaunch() async throws {
        let fixture = try makeFixture()
        defer { fixture.cleanUp() }
        let manager = fixture.makeManager()
        await manager.loadInstalledExtensions()?.value
        let installed = try #require(manager.installedExtensions.first)

        await manager.setEnabled(false, for: installed)
        #expect(!manager.isEnabled(installed))
        #expect(manager.enabledExtensions.isEmpty)
        #expect(manager.controller.extensionContexts.isEmpty)
        #expect(manager.installedExtensions.count == 1)

        let relaunched = fixture.makeManager()
        await relaunched.loadInstalledExtensions()?.value
        let again = try #require(relaunched.installedExtensions.first)
        #expect(!relaunched.isEnabled(again))
        #expect(relaunched.controller.extensionContexts.isEmpty)

        await relaunched.setEnabled(true, for: again)
        #expect(relaunched.isEnabled(again))
        #expect(relaunched.controller.extensionContexts.contains(again.context))
        #expect(grantedPatterns(again) == ["*://*.example.com/*"])
    }
}
