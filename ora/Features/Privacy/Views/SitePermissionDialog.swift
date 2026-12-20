import SwiftUI

extension DialogManager {
    /// Asks whether a site may use the camera and/or microphone (the-ora/browser#170).
    /// Dismissing the dialog (Escape, clicking the backdrop) denies the request without
    /// remembering it, so `completion` is always called exactly once.
    func promptSitePermission(
        _ request: SitePermissionRequest,
        allowsRemembering: Bool,
        completion: @escaping (SitePermissionPromptResult) -> Void
    ) {
        final class AnswerState { var answered = false }
        let state = AnswerState()

        func answer(_ result: SitePermissionPromptResult) {
            guard !state.answered else { return }
            state.answered = true
            completion(result)
        }

        var dialog = Dialog { id in
            SitePermissionDialogView(
                request: request,
                allowsRemembering: allowsRemembering
            ) { result in
                answer(result)
                self.dismiss(id: id)
            }
        }
        dialog.onDismiss = {
            answer(SitePermissionPromptResult(decision: .deny, remember: false))
        }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            dialogs.append(dialog)
        }
    }
}

private struct SitePermissionDialogView: View {
    let request: SitePermissionRequest
    let allowsRemembering: Bool
    let onAnswer: (SitePermissionPromptResult) -> Void

    @State private var remember = true
    @Environment(\.theme) private var theme

    private var capabilityText: String {
        if request.kinds == [.camera, .microphone] {
            return "your camera and microphone"
        }
        return request.kinds.contains(.camera) ? "your camera" : "your microphone"
    }

    private var symbolName: String {
        request.kinds.contains(.camera) ? "video.fill" : "mic.fill"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Image(systemName: symbolName)
                    .font(.system(size: 32))
                    .foregroundColor(theme.mutedForeground)
                    .padding(.bottom, 16)

                Text("Allow \u{201C}\(request.displayHost)\u{201D} to use \(capabilityText)?")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(theme.foreground)
                    .fixedSize(horizontal: false, vertical: true)

                if let embeddingHost = request.embeddingHost {
                    Text("Requested by a frame embedded on \(embeddingHost).")
                        .font(.system(size: 13))
                        .foregroundColor(theme.mutedForeground)
                        .padding(.top, 4)
                }

                if allowsRemembering {
                    Toggle("Remember for this site", isOn: $remember)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 13))
                        .padding(.top, 12)
                } else {
                    Text("This decision only applies to this request.")
                        .font(.system(size: 13))
                        .foregroundColor(theme.mutedForeground)
                        .padding(.top, 12)
                }

                Spacer()

                HStack {
                    // Escape dismisses the dialog instead, which denies only this request.
                    OraButton(label: "Don\u{2019}t Allow", variant: .secondary) {
                        onAnswer(SitePermissionPromptResult(decision: .deny, remember: allowsRemembering && remember))
                    }
                    Spacer()
                    // No Return shortcut: granting device access should be a deliberate click.
                    OraButton(label: "Allow") {
                        onAnswer(SitePermissionPromptResult(decision: .allow, remember: allowsRemembering && remember))
                    }
                }
            }
            .frame(width: ContainerConstants.UI.minDialogWidth, height: ContainerConstants.UI.minDialogHeight)
            .padding(12)
            .background(theme.popoverMutedBackground)
            .cornerRadius(11)
            .overlay {
                ConditionallyConcentricRectangle(cornerRadius: 11)
                    .stroke(theme.border, lineWidth: 0.5)
            }
        }
        .padding(3)
        .background(theme.popoverBackground)
        .cornerRadius(14)
        .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
    }
}
