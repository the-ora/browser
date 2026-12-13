import SwiftUI

/// Lists remembered camera/microphone decisions and lets the user forget them, so the
/// site is asked again next time (the-ora/browser#170).
struct SitePermissionsSettingsCard: View {
    @ObservedObject var settings: SettingsStore

    private var entries: [SitePermissionSettings] {
        settings.sitePermissions.values.sorted { $0.origin < $1.origin }
    }

    var body: some View {
        SettingsCard(
            header: "Site Permissions",
            description: "Camera and microphone decisions you asked Ora to remember. "
                + "Private windows never remember decisions."
        ) {
            if entries.isEmpty {
                Text("No sites yet. Ora asks the first time a site wants your camera or microphone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(entries) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.origin)
                                    .lineLimit(1)
                                Text(summary(for: entry))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Reset") {
                                settings.removeSitePermission(origin: entry.origin)
                            }
                            .help("Forget these decisions; the site will be asked again")
                        }
                    }

                    Divider()

                    Button("Reset All") {
                        settings.sitePermissions = [:]
                    }
                }
            }
        }
    }

    private func summary(for entry: SitePermissionSettings) -> String {
        SitePermissionKind.allCases.compactMap { kind in
            guard let decision = entry.decision(for: kind) else {
                return nil
            }
            return "\(kind.displayName): \(decision == .allow ? "Allowed" : "Blocked")"
        }
        .joined(separator: " · ")
    }
}
