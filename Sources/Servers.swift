import Foundation

// Server, die Claude gestartet hat und die niemand mehr ausgemacht hat.

struct Server: Equatable {
    var id: String
    var session: String
    var cwd: String
    var since: Date
    /// Nur bei Servern der eingebauten Vorschau bekannt. Wird so einer von Hand beendet, meldet das niemand; an seinem Port ist es zu sehen.
    var port: Int?

    /// Ab dann ist er lange genug da, um daran zu erinnern.
    static let long = 3600.0

    /// Kleiner Hinweis neben dem Text: aus dem gezeigten Chat, sonst mit dem Namen des anderen.
    static func hint(_ all: [Server], shown: String?, now: Date, project: (Server) -> String) -> (title: String, rest: String)? {
        let old = all.filter { now.timeIntervalSince($0.since) >= long }.sorted { $0.since < $1.since }
        guard let s = old.first(where: { $0.session == shown }) ?? old.first else { return nil }
        let say = Language.text, hours = Int(now.timeIntervalSince(s.since) / 3600)
        return s.session == shown ? (say.serverRuns, say.since(hours: hours)) : (project(s), say.server(hours: hours))
    }

    /// Antwortet "preview_start", stehen Nummer und Port irgendwo im Text.
    static func preview(_ answer: Any?) -> (id: String, port: Int)? {
        func text(_ o: Any?) -> String {
            switch o {
            case let s as String: return s
            case let a as [Any]: return a.map(text).joined(separator: "\n")
            case let d as [String: Any]: return d["serverId"] != nil ? (try? JSONSerialization.data(withJSONObject: d)).map { String(decoding: $0, as: UTF8.self) } ?? "" : text(d["text"] ?? d["content"])
            default: return ""
            }
        }
        let t = text(answer)
        func value(_ pattern: String) -> String? { t.range(of: pattern, options: .regularExpression).map { String(t[$0]).components(separatedBy: ":").last!.trimmingCharacters(in: CharacterSet(charactersIn: " \"\n")) } }
        guard let id = value(#""serverId"\s*:\s*"[^"]+""#), let port = value(#""port"\s*:\s*\d+"#).flatMap({ Int($0) }), (1...65535).contains(port) else { return nil }
        return (id, port)
    }

    /// Ist der Port auf diesem Mac vergeben? Er wird nur kurz selbst reserviert und sofort wieder freigegeben; eine Verbindung entsteht dabei nicht.
    static func listens(_ port: Int) -> Bool {
        func taken(_ family: Int32, _ bind: (Int32) -> Int32) -> Bool {
            let s = socket(family, SOCK_STREAM, 0)
            guard s >= 0 else { return false }
            defer { close(s) }
            return bind(s) != 0 && errno == EADDRINUSE
        }
        var four = sockaddr_in(), six = sockaddr_in6()
        four.sin_len = UInt8(MemoryLayout<sockaddr_in>.size); four.sin_family = sa_family_t(AF_INET); four.sin_port = in_port_t(port).bigEndian; four.sin_addr.s_addr = in_addr_t(0x7F00_0001).bigEndian
        six.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size); six.sin6_family = sa_family_t(AF_INET6); six.sin6_port = in_port_t(port).bigEndian; six.sin6_addr = in6addr_loopback
        return taken(AF_INET) { s in withUnsafePointer(to: &four) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(s, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } } }
            || taken(AF_INET6) { s in withUnsafePointer(to: &six) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(s, $0, socklen_t(MemoryLayout<sockaddr_in6>.size)) } } }
    }
}
