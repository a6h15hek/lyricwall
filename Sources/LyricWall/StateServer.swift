import Foundation
import Network

/// Tiny HTTP server on 127.0.0.1 that the Chrome extension posts the player state to.
final class StateServer {
    /// (method, path, json body) -> json reply. Always called on the main actor.
    var onRequest: (@MainActor (String, String, [String: Any]) -> [String: Any])?
    private var listener: NWListener?

    struct Request {
        let method: String
        let path: String
        let body: Data
    }

    func start(port: Int) {
        guard let p = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return }
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: p)
        do {
            let l = try NWListener(using: params)
            l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
            l.stateUpdateHandler = { state in
                switch state {
                case .ready: NSLog("LyricWall: listening on 127.0.0.1:\(port)")
                case .failed(let err): NSLog("LyricWall: server failed: \(err)")
                default: break
                }
            }
            l.start(queue: .main)
            listener = l
        } catch {
            NSLog("LyricWall: cannot listen on port \(port): \(error)")
        }
    }

    private func isLoopback(_ e: NWEndpoint) -> Bool {
        if case let .hostPort(host, _) = e {
            switch host {
            case .ipv4(let a): return a.isLoopback
            case .ipv6(let a): return a.isLoopback
            case .name(let n, _): return n == "localhost"
            @unknown default: return false
            }
        }
        return false
    }

    private func accept(_ conn: NWConnection) {
        guard isLoopback(conn.endpoint) else { conn.cancel(); return }
        conn.start(queue: .main)
        read(conn, Data())
    }

    private func read(_ conn: NWConnection, _ buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, done, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if let req = StateServer.parse(buf) {
                self.respond(conn, req)
                return
            }
            if done || error != nil || buf.count > 2_000_000 {
                conn.cancel()
                return
            }
            self.read(conn, buf)
        }
    }

    static func parse(_ buf: Data) -> Request? {
        let bytes = [UInt8](buf)
        let sep: [UInt8] = [13, 10, 13, 10]
        guard bytes.count >= 4 else { return nil }
        var headerEnd = -1
        var i = 0
        while i <= bytes.count - 4 {
            if bytes[i] == sep[0] && bytes[i + 1] == sep[1] && bytes[i + 2] == sep[2] && bytes[i + 3] == sep[3] {
                headerEnd = i
                break
            }
            i += 1
        }
        guard headerEnd >= 0,
              let head = String(bytes: bytes[0..<headerEnd], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        let first = (lines.first ?? "").split(separator: " ")
        guard first.count >= 2 else { return nil }
        var length = 0
        for line in lines.dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2,
               parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                length = Int(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0
            }
        }
        let bodyStart = headerEnd + 4
        guard bytes.count - bodyStart >= length else { return nil }
        let body = Data(bytes[bodyStart..<(bodyStart + length)])
        return Request(method: String(first[0]), path: String(first[1]), body: body)
    }

    private func respond(_ conn: NWConnection, _ req: Request) {
        if req.method == "OPTIONS" {
            send(conn, status: 204, body: Data())
            return
        }
        let json = ((try? JSONSerialization.jsonObject(with: req.body)) as? [String: Any]) ?? [:]
        let method = req.method
        let path = req.path
        Task { @MainActor [weak self] in
            guard let self else { conn.cancel(); return }
            var reply = self.onRequest?(method, path, json) ?? [:]
            if !JSONSerialization.isValidJSONObject(reply) { reply = ["ok": false, "error": "invalid json"] }
            let data = (try? JSONSerialization.data(withJSONObject: reply)) ?? Data("{}".utf8)
            self.send(conn, status: 200, body: data)
        }
    }

    private func send(_ conn: NWConnection, status: Int, body: Data) {
        let reason = status == 204 ? "No Content" : "OK"
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        head += "Content-Type: application/json\r\n"
        head += "Access-Control-Allow-Origin: *\r\n"
        head += "Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n"
        head += "Access-Control-Allow-Headers: *\r\n"
        head += "Access-Control-Allow-Private-Network: true\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Connection: close\r\n\r\n"
        var out = Data(head.utf8)
        out.append(body)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }
}
