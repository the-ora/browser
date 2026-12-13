import AppKit
import os.log
import WebKit

private let logger = Logger(subsystem: "com.orabrowser.ora", category: "ExtensionManager")

/// A loaded extension and the folder it was loaded from.
@available(macOS 15.4, *)
struct InstalledWebExtension: Identifiable {
    let directory: URL
    let context: WKWebExtensionContext

    var id: URL {
        directory
    }

    var webExtension: WKWebExtension {
        context.webExtension
    }

    var displayName: String {
        webExtension.displayName ?? directory.lastPathComponent
    }
}

enum ExtensionWindowOrdering {
    /// Window order reported to `windows.getAll`: the focused window first,
    /// then the others in the order they were opened.
    static func ordered<Key: Equatable>(_ keys: [Key], focused: Key?) -> [Key] {
        guard let focused, keys.contains(focused) else { return keys }
        return [focused] + keys.filter { $0 != focused }
    }
}

/// Owns the app-wide `WKWebExtensionController`, the installed extensions and
/// the tab/window wrappers WebKit uses to implement the `tabs`/`windows` APIs.
@available(macOS 15.4, *)
@MainActor
final class ExtensionManager: NSObject, ObservableObject {
    static let shared = ExtensionManager()

    let controller: WKWebExtensionController
    let storage: ExtensionStorage
    private let grantStore: ExtensionGrantStore
    private let defaults: UserDefaults

    @Published private(set) var installedExtensions: [InstalledWebExtension] = []
    /// Folder names of installed extensions the user turned off. They stay
    /// installed but are not loaded, so they run nowhere.
    @Published private(set) var disabledDirectoryNames: Set<String>
    /// Folders in the extensions directory that failed to load, with the reason.
    @Published private(set) var loadFailures: [URL: String] = [:]

    private var windowWrappers: [ObjectIdentifier: ExtensionWindowWrapper] = [:]
    private var windowOrder: [ObjectIdentifier] = []
    private var tabWrappersByID: [UUID: ExtensionTabWrapper] = [:]
    /// The toolbar button last clicked for each extension context.
    private var clickedAnchors: [ObjectIdentifier: WeakViewBox] = [:]
    /// Every toolbar button of each extension context, one per window, for
    /// popups the extension opens itself (`action.openPopup()`, commands).
    private var buttonAnchors: [ObjectIdentifier: [WeakViewBox]] = [:]
    private var keyWindowObserver: NSObjectProtocol?
    private var hasLoadedInstalledExtensions = false

    private final class WeakViewBox {
        weak var view: NSView?

        init(_ view: NSView) {
            self.view = view
        }
    }

    private static let disabledDefaultsKey = "extensions.disabledDirectoryNames"

    /// - Parameter configuration: Defaults to persistent, shared storage, so
    ///   extension data survives relaunches.
    init(
        storage: ExtensionStorage = .default,
        defaults: UserDefaults = .standard,
        configuration: WKWebExtensionController.Configuration = .default()
    ) {
        controller = WKWebExtensionController(configuration: configuration)
        self.storage = storage
        self.defaults = defaults
        grantStore = ExtensionGrantStore(defaults: defaults)
        disabledDirectoryNames = Set(defaults.stringArray(forKey: Self.disabledDefaultsKey) ?? [])
        super.init()
        controller.delegate = self
        keyWindowObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let window = note.object as? NSWindow
            MainActor.assumeIsolated {
                self?.windowDidBecomeKey(window)
            }
        }
    }

    // MARK: - Installed extensions

    /// Loads every folder in the extensions directory. Runs once per launch.
    /// - Returns: The loading task, or nil when loading already started.
    @discardableResult
    func loadInstalledExtensions() -> Task<Void, Never>? {
        guard !hasLoadedInstalledExtensions else { return nil }
        hasLoadedInstalledExtensions = true
        let directories = storage.installedDirectories()
        // One at a time, in folder order, so toolbar buttons keep a stable order.
        return Task {
            for directory in directories {
                await load(from: directory)
            }
        }
    }

    /// Copies an unpacked extension folder into the extensions directory and loads it.
    func installFolder(_ source: URL) async throws {
        let directory = try storage.importFolder(source)
        try await loadOrRemove(directory, askingForConsent: true)
    }

    /// Unpacks a `.zip`/`.xpi` archive into the extensions directory and loads it.
    func installArchive(_ archive: URL) async throws {
        // Unzipping runs a child process; keep it off the main thread.
        let storage = storage
        let directory = try await Task.detached { try storage.importArchive(archive) }.value
        try await loadOrRemove(directory, askingForConsent: true)
    }

    /// The extensions that are on: the ones that run and show toolbar buttons.
    var enabledExtensions: [InstalledWebExtension] {
        installedExtensions.filter(isEnabled)
    }

    func isEnabled(_ installed: InstalledWebExtension) -> Bool {
        !disabledDirectoryNames.contains(installed.directory.lastPathComponent)
    }

    /// Turns an extension on or off without removing it. Off unloads it at
    /// once: its background page stops, its toolbar button goes away and its
    /// content scripts no longer run (open pages drop them when they reload).
    func setEnabled(_ enabled: Bool, for installed: InstalledWebExtension) async {
        guard enabled != isEnabled(installed) else { return }
        let name = installed.directory.lastPathComponent
        if enabled {
            disabledDirectoryNames.remove(name)
            saveDisabledDirectoryNames()
            do {
                try await start(installed.context)
            } catch {
                logger.error("Turning on \(installed.displayName) failed: \(error.localizedDescription)")
                disabledDirectoryNames.insert(name)
                saveDisabledDirectoryNames()
            }
        } else {
            disabledDirectoryNames.insert(name)
            saveDisabledDirectoryNames()
            stop(installed.context)
        }
    }

    private func saveDisabledDirectoryNames() {
        defaults.set(disabledDirectoryNames.sorted(), forKey: Self.disabledDefaultsKey)
    }

    private func start(_ context: WKWebExtensionContext) async throws {
        try controller.load(context)
        guard context.webExtension.hasBackgroundContent else { return }
        do {
            try await context.loadBackgroundContent()
        } catch {
            logger.error("Background content failed to load: \(error.localizedDescription)")
        }
    }

    private func stop(_ context: WKWebExtensionContext) {
        guard controller.extensionContexts.contains(context) else { return }
        do {
            try controller.unload(context)
        } catch {
            let name = context.webExtension.displayName ?? "extension"
            logger.error("Unloading \(name) failed: \(error.localizedDescription)")
        }
    }

    func uninstall(_ installed: InstalledWebExtension) {
        stop(installed.context)
        installedExtensions.removeAll { $0.directory == installed.directory }
        if disabledDirectoryNames.remove(installed.directory.lastPathComponent) != nil {
            saveDisabledDirectoryNames()
        }
        grantStore.removeAll(for: installed.context.uniqueIdentifier)
        clickedAnchors[ObjectIdentifier(installed.context)] = nil
        buttonAnchors[ObjectIdentifier(installed.context)] = nil
        removeDirectory(installed.directory)
    }

    func removeFailedDirectory(_ directory: URL) {
        loadFailures[directory] = nil
        removeDirectory(directory)
    }

    private func removeDirectory(_ directory: URL) {
        do {
            try storage.remove(directory)
        } catch {
            logger.error("Removing \(directory.lastPathComponent) failed: \(error.localizedDescription)")
        }
    }

    private func loadOrRemove(_ directory: URL, askingForConsent: Bool) async throws {
        do {
            try await loadThrowing(from: directory, askingForConsent: askingForConsent)
        } catch {
            removeDirectory(directory)
            throw error
        }
    }

    private func load(from directory: URL) async {
        do {
            try await loadThrowing(from: directory)
        } catch {
            logger.error("Loading extension at \(directory.path) failed: \(error.localizedDescription)")
            loadFailures[directory] = error.localizedDescription
        }
    }

    private func loadThrowing(from directory: URL, askingForConsent: Bool = false) async throws {
        guard !installedExtensions.contains(where: { $0.directory == directory }) else { return }

        let webExtension = try await WKWebExtension(resourceBaseURL: directory)
        if askingForConsent, !ExtensionPermissionPrompt.confirmInstall(of: webExtension) {
            throw CancellationError()
        }
        let context = WKWebExtensionContext(for: webExtension)
        context.uniqueIdentifier = ExtensionStorage.uniqueIdentifier(forDirectoryName: directory.lastPathComponent)
        context.isInspectable = true
        grantAccess(to: context)

        if !disabledDirectoryNames.contains(directory.lastPathComponent) {
            try await start(context)
        }
        loadFailures[directory] = nil
        installedExtensions.append(InstalledWebExtension(directory: directory, context: context))
        logger.info("Loaded extension \(webExtension.displayName ?? directory.lastPathComponent)")
    }

    /// Grants what the manifest requires (the user agreed to it at install)
    /// plus what the user allowed in earlier sessions.
    private func grantAccess(to context: WKWebExtensionContext) {
        let saved = grantStore.grants(for: context.uniqueIdentifier)
        let permissions = context.webExtension.requestedPermissions
            .union(saved.permissions.map { WKWebExtension.Permission(rawValue: $0) })
        for permission in permissions {
            context.setPermissionStatus(.grantedExplicitly, for: permission)
        }
        var patterns = Array(context.webExtension.allRequestedMatchPatterns)
        patterns += saved.matchPatterns.compactMap { try? WKWebExtension.MatchPattern(string: $0) }
        for pattern in patterns {
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
        removeOverlappingSiteGrants(in: context)
    }

    /// Keeps only site grants no other grant already covers. WebKit runs
    /// content scripts once per granted pattern that matches the page, so
    /// overlapping grants (see `ExtensionPatternCoverage`) run them twice.
    private func removeOverlappingSiteGrants(in context: WKWebExtensionContext) {
        let granted = context.grantedPermissionMatchPatterns.keys.sorted { $0.string < $1.string }
        let kept = ExtensionPatternCoverage.minimalCover(granted, covers: { $0.matches($1) })
        guard kept.count < granted.count else { return }
        let keptStrings = Set(kept.map(\.string))
        for pattern in granted where !keptStrings.contains(pattern.string) {
            context.setPermissionStatus(.unknown, for: pattern)
        }
        // Clearing a pattern can also clear broader grants that cover it
        // (clearing `*://example.com/*` drops `*://*.example.com/*`), so
        // grant the kept set again.
        for pattern in kept {
            context.setPermissionStatus(.grantedExplicitly, for: pattern)
        }
    }

    /// Runs after WebKit applied what a prompt's completion handler granted.
    private func removeOverlappingSiteGrantsSoon(in context: WKWebExtensionContext) {
        DispatchQueue.main.async { [weak self, weak context] in
            guard let self, let context else { return }
            removeOverlappingSiteGrants(in: context)
        }
    }

    static func extensionError(code: Int, _ message: String) -> NSError {
        NSError(domain: "OraExtensionError", code: code, userInfo: [NSLocalizedDescriptionKey: message])
    }

    // MARK: - Toolbar actions

    /// Runs the extension's toolbar action for `tab`: shows its popup anchored
    /// to `anchor`, or fires `action.onClicked` when it has no popup.
    func performAction(for installed: InstalledWebExtension, tab: Tab?, anchor: NSView) {
        clickedAnchors[ObjectIdentifier(installed.context)] = WeakViewBox(anchor)
        installed.context.performAction(for: tab.flatMap(tabWrapper(for:)))
    }

    /// Records a toolbar button so popups can open under it without a click.
    func registerToolbarButton(_ button: NSView, for installed: InstalledWebExtension) {
        let key = ObjectIdentifier(installed.context)
        var anchors = buttonAnchors[key, default: []].filter { $0.view != nil }
        if !anchors.contains(where: { $0.view === button }) {
            anchors.append(WeakViewBox(button))
        }
        buttonAnchors[key] = anchors
    }

    /// Where to show a context's popup: the button just clicked, else its
    /// button in the key window, else any of its buttons on screen.
    private func popupAnchor(for context: WKWebExtensionContext) -> NSView? {
        let key = ObjectIdentifier(context)
        let boxes = [clickedAnchors[key]].compactMap(\.self) + buttonAnchors[key, default: []]
        let candidates = boxes.compactMap(\.view).filter { $0.window != nil }
        return candidates.first { $0.window?.isKeyWindow == true } ?? candidates.first
    }

    func action(for installed: InstalledWebExtension, tab: Tab?) -> WKWebExtension.Action? {
        installed.context.action(for: tab.flatMap(tabWrapper(for:)))
    }

    // MARK: - Windows

    func registerWindow(for tabManager: TabManager) {
        let key = ObjectIdentifier(tabManager)
        guard windowWrappers[key] == nil else { return }
        let wrapper = ExtensionWindowWrapper(tabManager: tabManager, manager: self)
        windowWrappers[key] = wrapper
        windowOrder.append(key)
        controller.didOpenWindow(wrapper)
    }

    func unregisterWindow(for tabManager: TabManager) {
        let key = ObjectIdentifier(tabManager)
        guard let wrapper = windowWrappers.removeValue(forKey: key) else { return }
        windowOrder.removeAll { $0 == key }
        for tabWrapper in tabWrappers(in: wrapper) {
            controller.didCloseTab(tabWrapper, windowIsClosing: true)
            if let id = tabWrapper.tab?.id {
                tabWrappersByID[id] = nil
            }
        }
        controller.didCloseWindow(wrapper)
    }

    func windowWrapper(containing tabWrapper: ExtensionTabWrapper) -> ExtensionWindowWrapper? {
        guard let tabManager = tabWrapper.tab?.tabManager else { return nil }
        return windowWrappers[ObjectIdentifier(tabManager)]
    }

    private var focusedWindowKey: ObjectIdentifier? {
        guard let keyWindow = NSApp.keyWindow else { return nil }
        return windowOrder.first { windowWrappers[$0]?.nsWindow === keyWindow }
    }

    private var orderedWindows: [ExtensionWindowWrapper] {
        ExtensionWindowOrdering.ordered(windowOrder, focused: focusedWindowKey).compactMap { windowWrappers[$0] }
    }

    private func windowDidBecomeKey(_ window: NSWindow?) {
        guard let key = windowOrder.first(where: { windowWrappers[$0]?.nsWindow === window }) else { return }
        controller.didFocusWindow(windowWrappers[key])
    }

    // MARK: - Tabs

    func tabWrapper(for tab: Tab) -> ExtensionTabWrapper? {
        tabWrappersByID[tab.id]
    }

    /// Tabs of a window in sidebar order (container, then type, then position).
    func tabWrappers(in window: ExtensionWindowWrapper) -> [ExtensionTabWrapper] {
        guard let tabManager = window.tabManager else { return [] }
        return tabWrappersByID.values
            .compactMap { wrapper -> (ExtensionTabWrapper, Tab)? in
                guard let tab = wrapper.tab, tab.tabManager === tabManager else { return nil }
                return (wrapper, tab)
            }
            .sorted { lhs, rhs in
                let left = lhs.1
                let right = rhs.1
                if left.container.id != right.container.id {
                    return left.container.id.uuidString < right.container.id.uuidString
                }
                if left.type != right.type {
                    return left.type.rawValue < right.type.rawValue
                }
                return left.order < right.order
            }
            .map(\.0)
    }

    /// Called once a tab has a page that carries the extension controller.
    func tabDidCreatePage(_ tab: Tab) {
        guard tabWrappersByID[tab.id] == nil, let tabManager = tab.tabManager else { return }
        // A window's first pages are created before its view appears and registers it.
        registerWindow(for: tabManager)
        let wrapper = ExtensionTabWrapper(tab: tab, manager: self)
        tabWrappersByID[tab.id] = wrapper
        controller.didOpenTab(wrapper)
        if tabManager.isActive(tab) {
            controller.didActivateTab(wrapper, previousActiveTab: nil)
        }
    }

    func tabWillTearDownPage(_ tab: Tab) {
        guard let wrapper = tabWrappersByID.removeValue(forKey: tab.id) else { return }
        controller.didCloseTab(wrapper, windowIsClosing: false)
    }

    func tabDidActivate(_ tab: Tab, previous: Tab?) {
        guard let wrapper = tabWrapper(for: tab) else { return }
        controller.didActivateTab(wrapper, previousActiveTab: previous.flatMap(tabWrapper(for:)))
    }

    func tabDidChangeProperties(_ tab: Tab) {
        guard let wrapper = tabWrapper(for: tab) else { return }
        controller.didChangeTabProperties([.URL, .title, .loading], for: wrapper)
    }
}

// MARK: - WKWebExtensionControllerDelegate

@available(macOS 15.4, *)
extension ExtensionManager: WKWebExtensionControllerDelegate {
    func webExtensionController(
        _ controller: WKWebExtensionController,
        openWindowsFor extensionContext: WKWebExtensionContext
    ) -> [any WKWebExtensionWindow] {
        orderedWindows
    }

    func webExtensionController(
        _ controller: WKWebExtensionController,
        focusedWindowFor extensionContext: WKWebExtensionContext
    ) -> (any WKWebExtensionWindow)? {
        focusedWindowKey.flatMap { windowWrappers[$0] } ?? orderedWindows.first
    }

    /// `tabs.create`: opens the tab in the requested (or focused) Ora window.
    func webExtensionController(
        _ controller: WKWebExtensionController,
        openNewTabUsing configuration: WKWebExtension.TabConfiguration,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping ((any WKWebExtensionTab)?, (any Error)?) -> Void
    ) {
        let window = (configuration.window as? ExtensionWindowWrapper) ?? orderedWindows.first
        guard let tabManager = window?.tabManager else {
            completionHandler(nil, Self.extensionError(code: 2, "No browser window is open."))
            return
        }

        let historyManager = tabManager.activeTab?.historyManager ?? HistoryManager(
            modelContainer: tabManager.modelContainer,
            modelContext: tabManager.modelContext
        )
        var newTab: Tab?
        if let url = configuration.url, url.host != nil {
            newTab = tabManager.openTab(
                url: url,
                historyManager: historyManager,
                focusAfterOpening: configuration.shouldBeActive,
                isPrivate: false,
                loadSilently: true
            )
        } else if let container = tabManager.activeContainer {
            // `openTab` needs a host; `addTab` handles about:blank and friends (and always activates).
            newTab = if let url = configuration.url {
                tabManager.addTab(url: url, container: container, isPrivate: false)
            } else {
                tabManager.addTab(container: container, isPrivate: false)
            }
        }
        if let newTab, configuration.shouldBePinned {
            tabManager.togglePinTab(newTab)
        }
        completionHandler(newTab.flatMap(tabWrapper(for:)), nil)
    }

    func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissions permissions: Set<WKWebExtension.Permission>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<WKWebExtension.Permission>, Date?) -> Void
    ) {
        // `permissions.request()` for optional permissions.
        let allowed = ExtensionPermissionPrompt.confirmRequest(
            from: extensionContext.webExtension,
            permissions: Set(permissions.map(\.rawValue)),
            hosts: []
        )
        if allowed {
            grantStore.add(permissions: Set(permissions.map(\.rawValue)), for: extensionContext.uniqueIdentifier)
        }
        completionHandler(allowed ? permissions : [], nil)
    }

    func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissionToAccess urls: Set<URL>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<URL>, Date?) -> Void
    ) {
        let allowed = ExtensionPermissionPrompt.confirmRequest(
            from: extensionContext.webExtension,
            permissions: [],
            hosts: Set(urls.compactMap(\.host))
        )
        if allowed {
            grantStore.add(
                matchPatterns: Set(urls.compactMap(ExtensionGrantStore.matchPattern(for:))),
                for: extensionContext.uniqueIdentifier
            )
        }
        completionHandler(allowed ? urls : [], nil)
        removeOverlappingSiteGrantsSoon(in: extensionContext)
    }

    func webExtensionController(
        _ controller: WKWebExtensionController,
        promptForPermissionMatchPatterns matchPatterns: Set<WKWebExtension.MatchPattern>,
        in tab: (any WKWebExtensionTab)?,
        for extensionContext: WKWebExtensionContext,
        completionHandler: @escaping (Set<WKWebExtension.MatchPattern>, Date?) -> Void
    ) {
        let allowed = ExtensionPermissionPrompt.confirmRequest(
            from: extensionContext.webExtension,
            permissions: [],
            hosts: Set(matchPatterns.compactMap(\.host)),
            allHosts: matchPatterns.contains(where: \.matchesAllURLs)
        )
        if allowed {
            grantStore.add(matchPatterns: Set(matchPatterns.map(\.string)), for: extensionContext.uniqueIdentifier)
        }
        completionHandler(allowed ? matchPatterns : [], nil)
        removeOverlappingSiteGrantsSoon(in: extensionContext)
    }

    /// Icon, label or enabled state changed: refresh the toolbar buttons.
    func webExtensionController(
        _ controller: WKWebExtensionController,
        didUpdate action: WKWebExtension.Action,
        forExtensionContext context: WKWebExtensionContext
    ) {
        objectWillChange.send()
    }

    /// Shows the action popup under the toolbar button that triggered it.
    func webExtensionController(
        _ controller: WKWebExtensionController,
        presentActionPopup action: WKWebExtension.Action,
        for context: WKWebExtensionContext,
        completionHandler: @escaping ((any Error)?) -> Void
    ) {
        guard let popover = action.popupPopover,
              let anchor = popupAnchor(for: context)
        else {
            completionHandler(Self.extensionError(code: 3, "No toolbar button to anchor the popup to."))
            return
        }
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        completionHandler(nil)
    }
}
