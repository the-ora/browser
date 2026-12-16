import SwiftUI

struct BrowserWebContentView: View {
    @Environment(\.theme) var theme
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var toolbarManager: ToolbarManager
    let tab: Tab

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !toolbarManager.isToolbarHidden {
                URLBar(
                    onSidebarToggle: {
                        NotificationCenter.default.post(
                            name: .toggleSidebar, object: nil
                        )
                    }
                )
                .zIndex(1)
                .transition(
                    .asymmetric(
                        insertion: .push(from: .top),
                        removal: .push(from: .bottom)
                    )
                )
            }

            ResponsiveModeBar(tab: tab)

            ZStack {
                // Recently used tabs stay attached under the active one
                // (hidden, not clickable), so switching back to them shows
                // the page as it was instead of re-rendering it.
                ForEach(layerTabs, id: \.id) { layerTab in
                    let isActive = layerTab.id == tab.id
                    BrowserTabLayer(tab: layerTab, isActive: isActive)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .opacity(isActive ? 1 : 0)
                        .allowsHitTesting(isActive)
                        .accessibilityHidden(!isActive)
                        .zIndex(isActive ? 1 : 0)
                }

                if appState.isURLBarEditing {
                    Color.black.opacity(0.15)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            DispatchQueue.main.async {
                                appState.isURLBarEditing = false
                            }
                        }
                        .transition(.opacity)
                        .zIndex(2)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: appState.isURLBarEditing)
        .responsiveModeCommands(tab: tab)
    }

    private var layerTabs: [Tab] {
        let warmTabs = tabManager.warmTabs
        return warmTabs.contains { $0.id == tab.id } ? warmTabs : [tab]
    }
}

/// One tab's page, with its overlays, in the stack of `BrowserWebContentView`.
struct BrowserTabLayer: View {
    @Environment(\.theme) var theme
    @EnvironmentObject private var appState: AppState
    // Redraws the password overlays when a responsive fit changes the page zoom.
    @ObservedObject private var responsiveStore = ResponsiveModeStore.shared
    let tab: Tab
    let isActive: Bool

    var body: some View {
        if tab.isWebViewReady {
            if tab.hasNavigationError, let error = tab.navigationError {
                StatusPageView(
                    error: error,
                    failedURL: tab.failedURL,
                    onRetry: { tab.retryNavigation() },
                    onGoBack: tab.canGoBack
                        ? {
                            tab.goBack()
                            tab.clearNavigationError()
                        } : nil,
                    onContinueAnyway: {
                        tab.continueToInsecureSite()
                    }
                )
                .id(tab.id)
            } else if let page = tab.browserPage {
                ResponsivePageFrame(tabID: tab.id, page: page) {
                    BrowserPageView(page: page, isActive: isActive)
                        .overlay(alignment: .topLeading) {
                            if let triggerState = tab.passwordTriggerOverlayState {
                                PasswordAutofillTriggerView(overlay: scaledToPage(triggerState, page: page), tab: tab)
                            }
                        }
                        .overlay(alignment: .topLeading) {
                            if let passwordOverlayState = tab.passwordOverlayState {
                                PasswordAutofillOverlayView(overlay: scaledToPage(passwordOverlayState, page: page), tab: tab)
                            }
                        }
                }
                .id(tab.id)
                .overlay(alignment: .topTrailing) {
                    if appState.showFinderIn == tab.id {
                        FindView(page: page)
                            .padding(.top, 16)
                            .padding(.trailing, 16)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if let hovered = tab.hoveredLinkURL, !hovered.isEmpty {
                        LinkPreview(text: hovered)
                    }
                }
                .animation(.easeOut(duration: 0.12), value: tab.hoveredLinkURL)
            } else {
                ZStack {
                    Rectangle().fill(theme.background)
                    ProgressView().frame(width: 32, height: 32)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            ZStack {
                Rectangle().fill(theme.background)
                ProgressView().frame(width: 32, height: 32)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // Converts a field rectangle in CSS px to the page's own frame, which starts at the overlays' origin.
    private func scaledToPage(_ state: PasswordAutofillOverlayState, page: BrowserPage) -> PasswordAutofillOverlayState {
        let scale = ViewportMapping.pageScale(pageZoom: page.pageZoom, magnification: 1)
        return state.withFieldRect(ViewportMapping.viewRect(state.focus.rect.cgRect, scale: scale))
    }
}

extension PasswordAutofillOverlayState {
    // Returns the state with the focused field at another rectangle.
    func withFieldRect(_ rect: CGRect) -> PasswordAutofillOverlayState {
        PasswordAutofillOverlayState(
            focus: PasswordBridgeFocusPayload(
                fieldID: focus.fieldID,
                hostname: focus.hostname,
                action: focus.action,
                fieldKind: focus.fieldKind,
                usernameFieldID: focus.usernameFieldID,
                passwordFieldIDs: focus.passwordFieldIDs,
                rect: PasswordBridgeRect(
                    originX: rect.minX,
                    originY: rect.minY,
                    width: rect.width,
                    height: rect.height
                )
            ),
            savedPasswordEntries: savedPasswordEntries,
            emailSuggestions: emailSuggestions,
            generatedPassword: generatedPassword,
            selectedSuggestionIndex: selectedSuggestionIndex
        )
    }
}
