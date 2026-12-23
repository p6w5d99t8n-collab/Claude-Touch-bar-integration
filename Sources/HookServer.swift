import Foundation

enum Paths {
    /// Privater Ordner der App (nur du darfst hinein).
    static var base: String {
        #if TIERCHEN_TEST
        if let d = getenv("TIERCHEN_DIR") { return String(cString: d) }
        #endif
        return NSHomeDirectory() + "/Library/Application Support/TouchbarTierchen"
    }
}

/// Nimmt Hook-Meldungen über einen privaten Unix-Socket entgegen. Kein Netzwerk: ein Unix-Socket ist nur auf diesem
/// Mac erreichbar, der Ordner gehört nur dir (0700), und jede Gegenstelle muss unter deinem Benutzer laufen.
final class HookServer {
    /// Meldung, Bundle-ID und die Leitung für die Antwort. Wird auf dem Hauptthread aufgerufen.
    typealias Handler = ([String: Any], String, Line) -> Void

    /// Eine offene Leitung zu einem Hook. Nur auf dem Hauptthread benutzen.
    final class Line {
        private var fd: Int32
        private var source: DispatchSourceRead?
        /// Der Hook hat aufgelegt, bevor eine Antwort kam.
        var onHangUp: (() -> Void)?

        fileprivate init(_ fd: Int32) { self.fd = fd }

        func watch() {
            guard fd >= 0, source == nil else { return }
            let s = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
            s.setEventHandler { [weak self] in
                guard let self, self.fd >= 0 else { return }
                var b = [UInt8](repeating: 0, count: 64)
                if recv(self.fd, &b, b.count, MSG_DONTWAIT) == 0 { self.close(); self.onHangUp?() }
            }
            source = s
            s.resume()
        }

        func send(_ data: Data?) {
            guard fd >= 0 else { return }
            if let data { HookServer.writeAll(fd, data) }
            close()
        }

        private func close() {
            guard fd >= 0 else { return }
            let f = fd
            fd = -1
            if let source {
                source.setCancelHandler { Darwin.close(f) }
                source.cancel()
                self.source = nil
            } else { Darwin.close(f) }
        }
        deinit { close() }
    }

    private var lockFD: Int32 = -1
    private var listenFD: Int32 = -1
    private var accepting: DispatchSourceRead?
    private let queue = DispatchQueue(label: "tierchen.hooks", qos: .userInitiated, attributes: .concurrent)
    private static let maxBytes = 32 << 20

    enum Failure: Error { case alreadyRunning, setup(String) }

    func start(_ handler: @escaping Handler) throws {
        let dir = Paths.base
        try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard chmod(dir, 0o700) == 0 else { throw Failure.setup("Ordner nicht geschützt") }

        lockFD = open(dir + "/app.lock", O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard lockFD >= 0, flock(lockFD, LOCK_EX | LOCK_NB) == 0 else { throw Failure.alreadyRunning }

        let path = dir + "/hook.sock"
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let cap = MemoryLayout.size(ofValue: addr.sun_path)
        guard path.utf8.count < cap else { throw Failure.setup("Pfad zu lang") }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: path.utf8) }

        unlink(path)   // Rest eines früheren Laufs; die Sperre oben garantiert, dass ihn niemand mehr benutzt
        listenFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listenFD >= 0 else { throw Failure.setup("socket") }
        _ = fcntl(listenFD, F_SETFD, FD_CLOEXEC)
        let old = umask(0o077)
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listenFD, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        umask(old)
        guard bound == 0, listen(listenFD, 64) == 0 else { throw Failure.setup("bind: \(String(cString: strerror(errno)))") }

        let src = DispatchSource.makeReadSource(fileDescriptor: listenFD, queue: queue)
        src.setEventHandler { [weak self] in self?.accept(handler) }
        src.resume()
        accepting = src
    }

    private func accept(_ handler: @escaping Handler) {
        let fd = Darwin.accept(listenFD, nil, nil)
        guard fd >= 0 else { return }
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        var uid = uid_t(), gid = gid_t(), on: Int32 = 1, tv = timeval(tv_sec: 5, tv_usec: 0)
        guard getpeereid(fd, &uid, &gid) == 0, uid == getuid() else { Darwin.close(fd); return }
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, 4)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        queue.async {
            guard let (app, body) = Self.readMessage(fd),
                  let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else { Darwin.close(fd); return }
            DispatchQueue.main.async { handler(json, app, Line(fd)) }
        }
    }

    /// "<Länge> <Bundle-ID>\n" und dann genau so viele Bytes JSON.
    private static func readMessage(_ fd: Int32) -> (String, Data)? {
        var head = [UInt8](), c: UInt8 = 0
        while read(fd, &c, 1) == 1, c != 10 {
            head.append(c)
            if head.count > 290 { return nil }
        }
        let parts = String(decoding: head, as: UTF8.self).split(separator: " ", maxSplits: 1).map(String.init)
        guard c == 10, parts.count == 2, let len = Int(parts[0]), len > 0, len <= maxBytes else { return nil }
        var body = Data(count: len), got = 0
        while got < len {
            let n = body.withUnsafeMutableBytes { read(fd, $0.baseAddress! + got, len - got) }
            guard n > 0 else { return nil }
            got += n
        }
        return (parts[1], body)
    }

    fileprivate static func writeAll(_ fd: Int32, _ data: Data) {
        data.withUnsafeBytes { raw in
            var off = 0
            while off < raw.count {
                let n = write(fd, raw.baseAddress! + off, raw.count - off)
                guard n > 0 else { return }
                off += n
            }
        }
    }
}
