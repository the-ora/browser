import Foundation

/// Page script for the Chrome Web Store: turns the store's (disabled, in
/// Safari's user agent) "Add to Chrome" button into "Add to Ora", or adds an
/// "Add to Ora" button when that one can't be found. A click posts only the
/// extension ID to Ora; Ora downloads the extension itself and asks the user
/// before installing it.
enum ChromeWebStoreScript {
    /// Only for normal (non-private) pages on macOS versions that support extensions.
    static func userScripts(isPrivate: Bool) -> [BrowserUserScript] {
        guard #available(macOS 15.4, *), !isPrivate else { return [] }
        return [
            BrowserUserScript(
                name: "ora-chrome-web-store",
                source: source,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
        ]
    }

    /// JavaScript that updates the page after Ora reports how an install went.
    /// `state` is one of `installed`, `failed`, `idle`.
    static func stateUpdate(extensionID: String, state: String) -> String? {
        guard ChromeWebStore.isValidExtensionID(extensionID),
              ["installed", "failed", "idle"].contains(state)
        else {
            return nil
        }
        return "window.__oraWebStore && window.__oraWebStore.setState('\(extensionID)', '\(state)');"
    }

    static let source = #"""
    (function () {
        if (location.hostname !== 'chromewebstore.google.com' || window.top !== window) return;
        if (window.__oraWebStore) return;

        const BUTTON_ID = 'ora-cws-install';
        const ID_PATTERN = /^[a-p]{32}$/;
        // The store's own button, in the languages most people browse it in.
        const STORE_LABELS = [
            'Add to Chrome', 'Remove from Chrome', 'Zu Chrome hinzufügen', 'Ajouter à Chrome',
            'Añadir a Chrome', 'Agregar a Chrome', 'Aggiungi a Chrome', 'Adicionar ao Chrome',
            'Toevoegen aan Chrome', 'Dodaj do Chrome', 'Добавить в Chrome', 'Chrome に追加',
            '添加至 Chrome', '新增至 Chrome', 'Chrome에 추가'
        ];
        const states = {};

        function currentID() {
            const parts = location.pathname.split('/').filter(Boolean);
            if (parts[0] !== 'detail') return null;
            return parts.slice(1, 3).find((part) => ID_PATTERN.test(part)) || null;
        }

        function labelFor(id) {
            switch (states[id]) {
            case 'installing': return 'Adding to Ora…';
            case 'installed': return 'Added to Ora';
            case 'failed': return 'Try Again';
            default: return 'Add to Ora';
            }
        }

        function isStoreLabel(text) {
            const trimmed = (text || '').trim();
            return STORE_LABELS.some((label) => trimmed === label);
        }

        function findStoreButton() {
            const marked = document.querySelector('button[data-ora-install]');
            if (marked) return marked;
            for (const button of document.querySelectorAll('button')) {
                if (button.id !== BUTTON_ID && isStoreLabel(button.textContent)) return button;
            }
            return null;
        }

        function setLabel(button, text) {
            // Keep the store's inner markup (icons, ripple); replace only the text.
            let label = button.querySelector('[data-ora-label]');
            if (!label) {
                label = Array.from(button.querySelectorAll('span'))
                    .find((span) => span.children.length === 0 && isStoreLabel(span.textContent));
                if (label) label.setAttribute('data-ora-label', label.textContent.trim());
            }
            const target = label || button;
            if (target.textContent !== text) target.textContent = text;
        }

        // Off an extension's page: hand the store its button back as it was.
        function releaseStoreButton() {
            const button = document.querySelector('button[data-ora-install]');
            if (!button) return;
            button.removeAttribute('data-ora-install');
            const label = button.querySelector('[data-ora-label]');
            if (label) {
                label.textContent = label.getAttribute('data-ora-label');
                label.removeAttribute('data-ora-label');
            }
        }

        function ownButton() {
            let button = document.getElementById(BUTTON_ID);
            if (button) return button;
            button = document.createElement('button');
            button.id = BUTTON_ID;
            button.type = 'button';
            button.style.cssText = [
                'position:fixed', 'right:24px', 'bottom:24px', 'z-index:2147483647',
                'padding:12px 20px', 'border:0', 'border-radius:20px', 'cursor:pointer',
                'font:600 14px -apple-system,BlinkMacSystemFont,sans-serif',
                'color:#fff', 'background:#0b57d0', 'box-shadow:0 4px 16px rgba(0,0,0,.25)'
            ].join(';');
            document.body.appendChild(button);
            return button;
        }

        function render() {
            const id = currentID();
            const storeButton = id ? findStoreButton() : null;
            const own = document.getElementById(BUTTON_ID);

            if (!id) {
                if (own) own.remove();
                releaseStoreButton();
                return;
            }
            const busy = states[id] === 'installing' || states[id] === 'installed';
            if (storeButton) {
                if (own) own.remove();
                storeButton.setAttribute('data-ora-install', '');
                storeButton.disabled = busy;
                storeButton.removeAttribute('aria-disabled');
                setLabel(storeButton, labelFor(id));
            } else {
                const button = ownButton();
                button.disabled = busy;
                button.style.opacity = busy ? '0.7' : '1';
                if (button.textContent !== labelFor(id)) button.textContent = labelFor(id);
            }
        }

        function requestInstall() {
            const id = currentID();
            if (!id || states[id] === 'installing' || states[id] === 'installed') return;
            states[id] = 'installing';
            render();
            try {
                window.webkit.messageHandlers.chromeWebStore.postMessage({ action: 'install', id: id });
            } catch (error) {
                states[id] = 'failed';
                render();
            }
        }

        // Capture phase, before the store's own click handling sees it.
        window.addEventListener('click', (event) => {
            const target = event.target;
            const button = target && target.closest
                ? target.closest('button[data-ora-install], #' + BUTTON_ID)
                : null;
            if (!button) return;
            event.preventDefault();
            event.stopImmediatePropagation();
            requestInstall();
        }, true);

        let scheduled = false;
        function scheduleRender() {
            if (scheduled) return;
            scheduled = true;
            // A timer, not requestAnimationFrame: that one pauses in background tabs.
            setTimeout(() => {
                scheduled = false;
                render();
            }, 100);
        }
        // The store is a single-page app: re-check as it re-renders and navigates.
        new MutationObserver(scheduleRender).observe(document.documentElement, {
            childList: true, subtree: true, characterData: true,
            attributes: true, attributeFilter: ['disabled']
        });
        window.addEventListener('popstate', scheduleRender);

        window.__oraWebStore = {
            setState(id, state) {
                if (state === 'idle') {
                    delete states[id];
                } else {
                    states[id] = state;
                }
                render();
            }
        };
        render();
    })();
    """#
}
