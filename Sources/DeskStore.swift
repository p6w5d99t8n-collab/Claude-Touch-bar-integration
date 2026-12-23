import Cocoa

// Was die Claude-App über ihre Code-Sitzungen gespeichert hat: Titel, Ordner und wann du sie zuletzt angesehen hast.
// Wird nur gelesen. Idee aus berni73/touchbar-claude-status (MIT, siehe LICENSES/touchbar-claude-status.txt).

struct DeskSession {
    var localID: String
    var title: String
    var folder: String
    var focused: Date
    var ultracode = false
    var model = ""
    var ids: [String] = []    // Claude-Code-Sitzungen dieses Chats, die aktuelle zuerst
    var archived = false
    var plans = false         // Planmodus ist eingeschaltet

    /// Projektname für die Leiste. Sitzungen ohne eigenen Ordner heißen wie der Chat.
    var project: String {
        let name = (folder as NSString).lastPathComponent
        let scratch = folder.contains("/scratch-workspaces/") || name.hasPrefix("scratch-")
        return scratch || name.isEmpty ? (title.isEmpty ? "Claude" : title) : name
    }
}

final class DeskStore {
    static let bundleID = "com.anthropic.claudefordesktop"

    /// Nach Claude-Code-Sitzungs-ID. Nur auf dem Hauptthread benutzen.
    private(set) var sessions: [String: DeskSession] = [:]

    private let queue = DispatchQueue(label: "touchpet.desk", qos: .utility)
    private var cache: [String: (mtime: Date, ids: [String], session: DeskSession)] = [:]   // nur auf `queue`
    private var lastRefresh = Date.distantPast
    private let root: String

    init(root: String = NSHomeDirectory() + "/Library/Application Support/Claude/claude-code-sessions") { self.root = root }

    /// Meldet Änderungen im Ordner sofort, zum Beispiel wenn du Ultracode einschaltest.
    func watch(_ changed: @escaping () -> Void) {
        onChange = changed
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        guard let s = FSEventStreamCreate(nil, { _, info, _, _, _, _ in Unmanaged<DeskStore>.fromOpaque(info!).takeUnretainedValue().onChange?() },
                                          &context, [root] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.4, 0) else { return }
        FSEventStreamSetDispatchQueue(s, .main)
        FSEventStreamStart(s)
        stream = s
    }
    private var onChange: (() -> Void)?
    private var stream: FSEventStreamRef?

    /// Liest geänderte Dateien neu, höchstens alle 2 Sekunden.
    func refresh(force: Bool = false, then done: @escaping () -> Void) {
        guard force || Date().timeIntervalSince(lastRefresh) > 2 else { return }
        lastRefresh = Date()
        queue.async { [self] in
            let map = read()
            DispatchQueue.main.async { self.sessions = map; done() }
        }
    }

    private func read() -> [String: DeskSession] {
        let fm = FileManager.default
        func list(_ p: String) -> [String] { (try? fm.contentsOfDirectory(atPath: p)) ?? [] }
        var seen = Set<String>()
        for a in list(root) {
            for b in list(root + "/" + a) {
                let dir = root + "/" + a + "/" + b
                for f in list(dir) where f.hasPrefix("local_") && f.hasSuffix(".json") {
                    let path = dir + "/" + f
                    guard let mtime = (try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date else { continue }
                    seen.insert(path)
                    if cache[path]?.mtime == mtime { continue }
                    guard let data = fm.contents(atPath: path),
                          let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                          let id = o["sessionId"] as? String else { continue }
                    let ids = ["cliSessionId", "lastAssistantCliSessionId"].compactMap { o[$0] as? String }
                    let folder = (o["originCwd"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? o["cwd"] as? String ?? ""
                    let ms = (o["lastFocusedAt"] as? NSNumber)?.doubleValue ?? 0
                    cache[path] = (mtime, ids, DeskSession(localID: id, title: o["title"] as? String ?? "", folder: folder,
                                                           focused: Date(timeIntervalSince1970: ms / 1000),
                                                           ultracode: (o["sessionSettings"] as? [String: Any])?["ultracode"] as? Bool ?? false,
                                                           model: o["model"] as? String ?? "", ids: ids, archived: o["isArchived"] as? Bool ?? false,
                                                           plans: o["permissionMode"] as? String == "plan"))
                }
            }
        }
        cache = cache.filter { seen.contains($0.key) }
        var map: [String: DeskSession] = [:]
        // Ein neuer Chat hat vor der ersten Nachricht noch keine Sitzung, darum gilt auch seine eigene Nummer.
        for e in cache.values { for id in e.ids + [e.session.localID] where map[id].map({ $0.focused < e.session.focused }) ?? true { map[id] = e.session } }
        return map
    }

    func project(_ s: Session) -> String {
        if let d = sessions[s.id] { return d.project }
        let name = (s.cwd as NSString).lastPathComponent
        return name.isEmpty || name.hasPrefix("scratch-") ? "Claude" : name
    }

    /// Der Chat, der in der Claude-App zuletzt geöffnet wurde.
    var focusedChat: DeskSession? { sessions.values.max { $0.focused < $1.focused } }

    static var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty }

    static var inFront: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleID }

    /// Holt die Sitzung nach vorn: in der Claude-App genau diesen Chat, sonst das Programm, in dem Claude läuft.
    func open(_ s: Session?) {
        let ws = NSWorkspace.shared
        if let s, let d = sessions[s.id], d.localID.range(of: "^local_[A-Za-z0-9-]+$", options: .regularExpression) != nil,
           let url = URL(string: "claude://code/continue?session=" + d.localID),
           let app = ws.urlForApplication(withBundleIdentifier: Self.bundleID) {
            ws.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        let id = s.map(\.app).flatMap { $0.isEmpty ? nil : $0 } ?? Self.bundleID
        if let app = ws.urlForApplication(withBundleIdentifier: id) { ws.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) }
    }
}
