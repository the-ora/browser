import Foundation
import Network

/// Serves the test pages on 127.0.0.1 and records the requested paths.
final class LocalPageServer: @unchecked Sendable {
    struct Response {
        var body = ""
        var contentType = "text/html"
        var redirect: String?
    }

    private let respond: @Sendable (String) -> Response
    private let listener: NWListener
    private let queue = DispatchQueue(label: "LocalPageServer")
    private var paths: [String] = []

    var requestedPaths: [String] {
        queue.sync { paths }
    }

    init(respond: @escaping @Sendable (String) -> Response) async throws {
        self.respond = respond
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in self?.serve(connection) }
        listener.start(queue: queue)
        for _ in 0 ..< 250 where (listener.port?.rawValue ?? 0) == 0 {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
    }

    func url(path: String) -> URL {
        URL(string: "http://127.0.0.1:\(listener.port?.rawValue ?? 0)\(path)")!
    }

    func stop() {
        listener.cancel()
    }

    private func serve(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
            let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? "/"
            self?.paths.append(path)
            guard let response = self?.respond(path) else { return }
            let redirect = response.redirect.map { "Location: \($0)\r\n" } ?? ""
            let text = "HTTP/1.1 \(response.redirect == nil ? "200 OK" : "302 Found")\r\n\(redirect)"
                + "Content-Type: \(response.contentType)\r\nContent-Length: \(response.body.utf8.count)\r\n"
                + "Connection: close\r\n\r\n\(response.body)"
            connection.send(content: Data(text.utf8), completion: .contentProcessed { _ in connection.cancel() })
        }
    }
}
