import AppKit
import os.log

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "ChromeWebStore")

@available(macOS 15.4, *)
extension ExtensionManager {
    /// Outcome shown on the store page's button.
    enum ChromeWebStoreInstallResult: String {
        case installed
        case failed
        /// The user declined the permission prompt: back to "Add to Ora".
        case idle
    }

    /// Downloads an extension from the Chrome Web Store and installs it after
    /// the usual permission prompt. Ora builds the download URL from the ID
    /// itself; the page never supplies one.
    func installFromChromeWebStore(id: String) async -> ChromeWebStoreInstallResult {
        if installedExtensions.contains(where: { $0.directory.lastPathComponent == id }) {
            return .installed
        }
        guard let url = ChromeWebStore.downloadURL(forExtensionID: id) else { return .failed }

        let fileManager = FileManager.default
        let workDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("ora-chrome-web-store-\(UUID().uuidString)", isDirectory: true)
        defer { try? fileManager.removeItem(at: workDirectory) }

        do {
            let (downloaded, response) = try await URLSession.shared.download(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw Self.extensionError(
                    code: 4,
                    "The Chrome Web Store didn't provide this extension. It may need a newer version of Chrome."
                )
            }
            try fileManager.createDirectory(at: workDirectory, withIntermediateDirectories: true)
            // Named by ID: the installed folder, and so the extension's storage, keep that name.
            let archive = workDirectory.appendingPathComponent("\(id).crx")
            try fileManager.moveItem(at: downloaded, to: archive)
            try await installArchive(archive)
            logger.info("Installed \(id) from the Chrome Web Store")
            return .installed
        } catch is CancellationError {
            return .idle
        } catch {
            logger.error("Installing \(id) from the Chrome Web Store failed: \(error.localizedDescription)")
            showInstallError(error)
            return .failed
        }
    }

    private func showInstallError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Couldn't add the extension"
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
}
