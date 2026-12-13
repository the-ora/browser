import Foundation
@testable import Ora
import Testing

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
