import SwiftUI

struct BrowserWebContentView: View {
    @Environment(\.theme) var theme
    @EnvironmentObject var tabManager: TabManager
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var toolbarManager: ToolbarManager
    @EnvironmentObject private var peekController: PeekController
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

            ZStack {
                // Recently used tabs stay attached under the active one
                // (hidden, not clickable), so switching back to them shows
                // the page as it was instead of re-rendering it.
                ForEach(layerTabs, id: \.id) { layerTab in
                    let isActive = layerTab.id == tab.id
                    // Under Peek the tab's page stays visible but no longer
                    // takes the keyboard or mouse buttons.
                    BrowserTabLayer(tab: layerTab, isActive: isActive && !peekController.isPresented)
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

                if let peekSession = peekController.session {
                    PeekOverlayView(
                        session: peekSession,
                        onClose: {
                            withAnimation(.easeOut(duration: 0.15)) {
                                peekController.close()
                            }
                        },
                        onOpenInNewTab: {
                            // Not animated: the page moves into the new tab
                            // right away, it must not linger in Peek too.
                            tabManager.openPeekInNewTab()
                        }
                    )
                    .id(peekSession.id)
                    .transition(.opacity)
                    .zIndex(3)
                }
            }
        }
        .animation(.easeOut(duration: 0.2), value: appState.isURLBarEditing)
        // Peek belongs to the tab it was opened over.
        .onChange(of: tab.id) {
            peekController.close()
        }
        .onDisappear {
            peekController.close()
        }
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
                BrowserPageView(page: page, isActive: isActive).id(tab.id)
                    .overlay(alignment: .topLeading) {
                        if let triggerState = tab.passwordTriggerOverlayState {
                            PasswordAutofillTriggerView(overlay: triggerState, tab: tab)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if let passwordOverlayState = tab.passwordOverlayState {
                            PasswordAutofillOverlayView(overlay: passwordOverlayState, tab: tab)
                        }
                    }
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
}
