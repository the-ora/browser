import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct ExtensionsSettingsView: View {
    var body: some View {
        if #available(macOS 15.4, *) {
            InstalledExtensionsSettings()
        } else {
            SettingsSection {
                SettingsCard(
                    header: "Extensions",
                    description: "Web extensions require macOS 15.4 or later."
                ) {
                    EmptyView()
                }
            }
        }
    }
}

@available(macOS 15.4, *)
private struct InstalledExtensionsSettings: View {
    @ObservedObject private var manager = ExtensionManager.shared
    @State private var errorMessage: String?
    @State private var isInstalling = false
    @State private var pendingUninstall: InstalledWebExtension?

    private var failedDirectories: [URL] {
        manager.loadFailures.keys.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    var body: some View {
        SettingsSection {
            SettingsCard(
                header: "Install",
                description: "Install an unpacked extension folder (containing manifest.json) or a .zip, .crx or "
                    + ".xpi archive. You'll see what it can access before it's added. Extensions never run in "
                    + "private windows. Turn an extension off to stop it everywhere without removing it."
            ) {
                HStack(spacing: 8) {
                    Button("Install from Folder…") {
                        chooseAndInstall(folders: true)
                    }
                    Button("Install from Archive…") {
                        chooseAndInstall(folders: false)
                    }
                    if isInstalling {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                .disabled(isInstalling)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            SettingsCard(header: "Installed Extensions") {
                if manager.installedExtensions.isEmpty, failedDirectories.isEmpty {
                    Text("No extensions installed.")
                        .foregroundStyle(.secondary)
                }
                ForEach(manager.installedExtensions) { installed in
                    installedRow(installed)
                }
                ForEach(failedDirectories, id: \.self) { directory in
                    failedRow(directory)
                }
            }

            Text("Extensions folder: \(manager.storage.rootDirectory.path)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .alert(
            "Remove \(pendingUninstall?.displayName ?? "extension")?",
            isPresented: Binding(
                get: { pendingUninstall != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingUninstall = nil
                    }
                }
            )
        ) {
            Button("Remove", role: .destructive) {
                if let pendingUninstall {
                    manager.uninstall(pendingUninstall)
                }
                pendingUninstall = nil
            }
            Button("Cancel", role: .cancel) {
                pendingUninstall = nil
            }
        } message: {
            Text("The extension and its files are deleted.")
        }
    }

    private func installedRow(_ installed: InstalledWebExtension) -> some View {
        HStack(spacing: 10) {
            if let icon = installed.webExtension.icon(for: NSSize(width: 24, height: 24)) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: "puzzlepiece.extension")
                    .frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(installed.displayName)
                if let summary = installed.webExtension.displayDescription, !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            if let version = installed.webExtension.version {
                Text(version)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Toggle("On", isOn: Binding(
                get: { manager.isEnabled(installed) },
                set: { isOn in
                    Task { await manager.setEnabled(isOn, for: installed) }
                }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .help(manager.isEnabled(installed) ? "Turn off" : "Turn on")
            Button("Remove") {
                pendingUninstall = installed
            }
        }
        .opacity(manager.isEnabled(installed) ? 1 : 0.6)
    }

    private func failedRow(_ directory: URL) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(directory.lastPathComponent)
                Text(manager.loadFailures[directory] ?? "Failed to load.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Remove") {
                manager.removeFailedDirectory(directory)
            }
        }
    }

    private func chooseAndInstall(folders: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = folders
        panel.canChooseFiles = !folders
        panel.allowsMultipleSelection = false
        if !folders {
            panel.allowedContentTypes = [.zip] + ["xpi", "crx"].compactMap { UTType(filenameExtension: $0) }
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }

        errorMessage = nil
        isInstalling = true
        Task {
            do {
                if folders {
                    try await manager.installFolder(url)
                } else {
                    try await manager.installArchive(url)
                }
            } catch is CancellationError {
                // The user declined the permission prompt; nothing to report.
            } catch {
                errorMessage = error.localizedDescription
            }
            isInstalling = false
        }
    }
}
