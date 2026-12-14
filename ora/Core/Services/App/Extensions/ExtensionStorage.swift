import CryptoKit
import Foundation

/// On-disk layout of installed web extensions: one unpacked folder per
/// extension inside `Application Support/extensions`.
///
/// Pure file-system logic with no WebKit dependency, so it can be unit tested.
struct ExtensionStorage {
    enum StorageError: LocalizedError {
        case missingManifest(URL)
        case alreadyInstalled(String)
        case extractionFailed(Int32)

        var errorDescription: String? {
            switch self {
            case let .missingManifest(url):
                "No manifest.json found in \(url.lastPathComponent)."
            case let .alreadyInstalled(name):
                "An extension named \(name) is already installed."
            case let .extractionFailed(status):
                "Unzipping the extension failed (exit status \(status))."
            }
        }
    }

    static let manifestFileName = "manifest.json"
    private static let macOSMetadataFolder = "__MACOSX"

    let rootDirectory: URL
    private let fileManager: FileManager

    init(rootDirectory: URL, fileManager: FileManager = .default) {
        self.rootDirectory = rootDirectory
        self.fileManager = fileManager
    }

    /// The folder the branch has always used, so extensions installed before
    /// the port keep loading.
    static var `default`: ExtensionStorage {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ExtensionStorage(rootDirectory: support.appendingPathComponent("extensions", isDirectory: true))
    }

    /// Stable per-extension identifier derived from its folder name. WebKit
    /// keys an extension's origin (and so its storage) on the context's
    /// unique identifier, which otherwise changes on every launch.
    static func uniqueIdentifier(forDirectoryName name: String) -> String {
        var bytes = Array(SHA256.hash(data: Data("ora.extension.\(name)".utf8)).prefix(16))
        // RFC 4122 name-based layout: version 5, variant 10xx.
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        let uuid = UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
        return uuid.uuidString
    }

    func ensureRootDirectory() throws {
        try fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
    }

    /// Sub-folders of the root, sorted by name. Folders without a manifest are
    /// included so a broken install still shows up (and can be removed).
    func installedDirectories() -> [URL] {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: rootDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return contents
            .filter(isDirectory)
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    func hasManifest(_ directory: URL) -> Bool {
        fileManager.fileExists(atPath: directory.appendingPathComponent(Self.manifestFileName).path)
    }

    /// Copies an unpacked extension folder into the root and returns its new location.
    func importFolder(_ source: URL) throws -> URL {
        guard hasManifest(source) else {
            throw StorageError.missingManifest(source)
        }
        try ensureRootDirectory()
        let destination = rootDirectory.appendingPathComponent(source.lastPathComponent, isDirectory: true)
        guard !fileManager.fileExists(atPath: destination.path) else {
            throw StorageError.alreadyInstalled(source.lastPathComponent)
        }
        try fileManager.copyItem(at: source, to: destination)
        return destination
    }

    /// Unpacks a `.zip`, `.xpi` or `.crx` archive into a new folder named after it.
    func importArchive(_ archive: URL) throws -> URL {
        try ensureRootDirectory()
        let name = archive.deletingPathExtension().lastPathComponent
        let destination = rootDirectory.appendingPathComponent(name, isDirectory: true)
        guard !fileManager.fileExists(atPath: destination.path) else {
            throw StorageError.alreadyInstalled(name)
        }
        try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)

        do {
            // Copy into our container first: the unzip child process doesn't
            // inherit the sandbox extension for the user-selected file.
            let localArchive = destination.appendingPathComponent(".import.zip")
            try fileManager.copyItem(at: archive, to: localArchive)
            try unzip(localArchive, into: destination)
            try? fileManager.removeItem(at: localArchive)
            normalizeLayout(of: destination)
            guard hasManifest(destination) else {
                throw StorageError.missingManifest(archive)
            }
            return destination
        } catch {
            try? fileManager.removeItem(at: destination)
            throw error
        }
    }

    func remove(_ directory: URL) throws {
        guard directory.deletingLastPathComponent().standardizedFileURL == rootDirectory.standardizedFileURL else {
            return
        }
        try fileManager.removeItem(at: directory)
    }

    /// Drops the `__MACOSX` folder Finder adds to archives, and when the
    /// manifest sits inside a single wrapping folder, moves its contents up.
    func normalizeLayout(of directory: URL) {
        try? fileManager.removeItem(at: directory.appendingPathComponent(Self.macOSMetadataFolder))
        guard !hasManifest(directory),
              let children = try? fileManager.contentsOfDirectory(
                  at: directory,
                  includingPropertiesForKeys: [.isDirectoryKey],
                  options: [.skipsHiddenFiles]
              ),
              children.count == 1,
              let nested = children.first,
              isDirectory(nested),
              hasManifest(nested),
              let nestedContents = try? fileManager.contentsOfDirectory(at: nested, includingPropertiesForKeys: nil)
        else {
            return
        }

        // Move the wrapper aside first, in case it contains an item with its own name.
        let staging = directory.appendingPathComponent(".flatten-\(UUID().uuidString)")
        guard (try? fileManager.moveItem(at: nested, to: staging)) != nil else { return }
        for item in nestedContents {
            let source = staging.appendingPathComponent(item.lastPathComponent)
            try? fileManager.moveItem(at: source, to: directory.appendingPathComponent(item.lastPathComponent))
        }
        try? fileManager.removeItem(at: staging)
    }

    private func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return fileManager.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    private func unzip(_ archive: URL, into destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-q", "-o", archive.path, "-d", destination.path]
        try process.run()
        process.waitUntilExit()
        guard Self.unzipSucceeded(status: process.terminationStatus) else {
            throw StorageError.extractionFailed(process.terminationStatus)
        }
    }

    /// `unzip` exits with 1 for warnings it recovered from, such as the header a
    /// Chrome `.crx` puts before the zip data. The manifest check that follows
    /// still catches an archive that didn't really unpack.
    static func unzipSucceeded(status: Int32) -> Bool {
        status == 0 || status == 1
    }
}
