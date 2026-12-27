import Foundation
@testable import Ora
import Testing

/// A page can empty the video that is floating. Ora then leaves Picture in
/// Picture, because WebKit would otherwise never let the page leave it.
@MainActor
struct PictureInPictureEmptiedVideoTests {
    @Test(arguments: [
        // Emptied, also when the next video only comes later.
        ("video.removeAttribute('src'); video.load();", 1),
        ("video.removeAttribute('src'); video.load(); setTimeout(() => { video.src = '/2.mp4' }, 100);", 1),
        // Straight on to the next video.
        ("video.src = '/2.mp4';", 0),
        ("video.removeAttribute('src'); video.load(); video.src = '/2.mp4';", 0),
        // A video that is not the floating one.
        ("other.removeAttribute('src'); other.load();", 0)
    ])
    func leavesPictureInPictureOnlyWhenTheFloatingVideoIsEmptied(change: String, exits: Int) async throws {
        // The real floating window is replaced by a counter.
        let html = """
        <video id="video" src="/1.mp4"></video><video id="other" src="/1.mp4"></video>
        <script>
        let exits = 0;
        Object.defineProperty(document, 'pictureInPictureElement', { get: () => video });
        document.exitPictureInPicture = () => { exits += 1; return Promise.resolve(); };
        let emptied = 0;
        document.addEventListener('emptied', () => { emptied += 1; }, true);
        \(change)
        setTimeout(() => { document.title = 'emptied ' + (emptied > 0) + ', exits ' + exits; }, 400);
        </script>
        """
        let server = try await LocalPageServer { path in .init(body: path == "/" ? html : "") }
        defer { server.stop() }
        let identifier = UUID()
        let page = BrowserPage(
            profile: BrowserEngineProfile(identifier: identifier, isPrivate: true),
            configuration: .oraDefault(
                userScripts: OraBrowserScripts.userScripts(),
                privacySettings: SettingsStore.shared.privacySettings(for: identifier)
            ),
            delegate: nil
        )
        defer { page.teardown() }

        page.load(URLRequest(url: server.url(path: "/")))
        for _ in 0 ..< 250 where page.title?.hasPrefix("emptied") != true {
            try await Task.sleep(nanoseconds: 20_000_000)
        }

        #expect(page.title == "emptied true, exits \(exits)")
    }
}
