import Foundation

// Die Auswahl der Chats und die Schritte, an denen Claude gerade arbeitet.

/// Ein Chat in der Auswahl.
struct Chat: Equatable {
    var id: String              // bleibt gleich, auch wenn der Chat eine neue Sitzung beginnt
    var session: String         // damit wird er geöffnet
    var title: String
    var reaction: Reaction
    var text: String            // was er gerade tut
    var needsYou = false, here = false

    /// Alle Chats, die du brauchen könntest: wer auf dich wartet, der gezeigte, wer arbeitet, wer fertig ist, dann die zuletzt geöffneten.
    static func list(_ running: [String: Session], _ desk: [String: DeskSession], here: String?, now: Date, most: Int = 12) -> [Chat] {
        var all: [(chat: Chat, rank: Int, at: Date)] = [], seen = Set<String>()
        func add(_ id: String, _ title: String, _ s: Session?, session: String, here: Bool, at: Date) {
            let r = s?.reaction(now) ?? .schlaeft, rank: Int
            switch s?.activity {
            case .waiting: rank = 0
            case _ where here: rank = 1
            case .thinking, .tool: rank = 2
            case .done, .failed: rank = 3
            default: rank = 4
            }
            all.append((Chat(id: id, session: session, title: title, reaction: r, text: s.map { Words.long($0, r, now: now) } ?? r.words.long, needsYou: rank == 0, here: here), rank, at))
        }
        for d in desk.values where seen.insert(d.localID).inserted {
            let s = d.ids.compactMap { running[$0] }.max { $0.updated < $1.updated } ?? running[d.localID]
            let here = here.map { d.ids.contains($0) || d.localID == $0 } ?? false
            // Archivierte und lange nicht geöffnete Chats stehen nur im Weg.
            guard here || (s.map { $0.activity != .idle } ?? false) || !d.archived && now.timeIntervalSince(d.focused) < 14 * 86400 else { continue }
            add(d.localID, d.title.isEmpty ? d.project : d.title, s, session: s?.id ?? d.localID, here: here, at: d.focused)
        }
        // Claude Code im Terminal kennt die Claude-App nicht.
        for s in running.values where desk[s.id] == nil && (s.activity != .idle || s.id == here) {
            let name = (s.cwd as NSString).lastPathComponent
            add(s.id, name.isEmpty || name.hasPrefix("scratch-") ? "Claude" : name, s, session: s.id, here: s.id == here, at: s.updated)
        }
        return all.sorted { $0.rank != $1.rank ? $0.rank < $1.rank : $0.at != $1.at ? $0.at > $1.at : $0.chat.id < $1.chat.id }.prefix(most).map(\.chat)
    }

    /// Solange die Auswahl offen ist, bleibt jeder Chat an seinem Platz, auch wenn er inzwischen beendet ist. Sonst tippst du auf den falschen.
    static func keepOrder(_ old: [Chat], _ new: [Chat]) -> [Chat] { old.map { o in new.first { $0.id == o.id || $0.session == o.session } ?? o } }
}

/// Claudes Liste für die Aufgabe, an der es gerade sitzt: wie viele Schritte es sind und welche fertig sind. Was darin steht, wird nicht behalten.
struct Steps: Equatable {
    enum State { case open, now, done }
    private var ids: [String] = []      // Nummern der Aufgaben; leer, wenn Claude die Liste immer im Ganzen schickt
    private var states: [State] = []
    private var closesItself = false    // der letzte Schritt gilt mit der Antwort als erledigt
    private var old = false             // du hast etwas Neues geschrieben, und die Liste kam seitdem nicht mehr vor

    var isEmpty: Bool { states.isEmpty }
    /// Ein einzelner Schritt ist keine Liste.
    var visible: [State] { old || states.count < 2 ? [] : states }

    static let tools: Set = ["TodoWrite", "TaskCreate", "TaskUpdate", "mcp__ccd_turn__update_plan"]

    private static func state(_ s: Any?) -> State { s as? String == "completed" ? .done : s as? String == "in_progress" ? .now : .open }

    /// `answer`: was das Werkzeug zurückgab. Nur dort steht die Nummer einer neuen Aufgabe.
    mutating func apply(_ tool: String, _ input: [String: Any], answer: Any?) {
        guard Self.tools.contains(tool) else { return }
        if tool == "TaskCreate" {
            let told = ((answer as? [String: Any])?["task"] as? [String: Any])?["id"].map { "\($0)" }
                ?? (answer as? String).flatMap { t in t.range(of: #"#\d+"#, options: .regularExpression).map { String(t[$0].dropFirst()) } }
            guard let id = told, !ids.contains(id) || old else { return }
            // Nach einer erledigten Liste oder einer von der anderen Art beginnt eine neue, auch wenn Claude wieder von vorn zählt.
            // Sind noch Aufgaben offen, kommt die neue dazu, wie bei Claude selbst.
            if ids.isEmpty || ids.contains(id) || states.allSatisfy({ $0 == .done }) { self = Steps() }
            old = false
            ids.append(id)
            states.append(.open)
            return
        }
        if tool == "TaskUpdate" {
            guard let id = (input["taskId"] ?? input["task_id"]).map({ "\($0)" }), let i = ids.firstIndex(of: id), let to = (input["status"] ?? input["state"]) as? String else { return }
            old = false
            if to == "deleted" { ids.remove(at: i); states.remove(at: i) } else { states[i] = Self.state(to) }
            return
        }
        if let list = (input["items"] ?? input["todos"]) as? [[String: Any]] {
            ids = []
            states = list.map { Self.state($0["status"]) }
            closesItself = tool != "TodoWrite"
            old = false
            return
        }
        guard !states.isEmpty, closesItself else { return }
        old = false
        if input["advance"] as? Bool == true {
            let i = states.firstIndex(of: .now)
            if let i { states[i] = .done }
            if let next = states.indices.first(where: { states[$0] == .open && $0 > i ?? -1 }) ?? states.firstIndex(of: .open) { states[next] = .now }
        }
        for n in input["done"] as? [Int] ?? [] where states.indices.contains(n - 1) { states[n - 1] = .done }
        if let n = input["start"] as? Int, states.indices.contains(n - 1) {
            for i in states.indices where states[i] == .now { states[i] = .open }
            states[n - 1] = .now
        }
    }

    /// Du hast eine neue Nachricht geschrieben. Ob die Liste dazu noch passt, zeigt sich erst, wenn Claude sie wieder anfasst.
    mutating func newTask() { old = true }
    /// Claude hat geantwortet. Fehlen noch Schritte, wartet es nur auf etwas, und der jetzige ist nicht fertig.
    mutating func answered() { if closesItself, !states.contains(.open) { for i in states.indices where states[i] == .now { states[i] = .done } } }
    /// Dieselbe Liste, aus dem Protokoll nachgelesen. Dort fehlt noch, was gerade erst gemeldet wurde.
    mutating func recover(_ read: Steps, answered done: Bool) {
        guard isEmpty else { return }
        let new = old
        self = read
        if new { newTask() }
        if done { answered() }
    }

    /// Spielt das Protokoll eines Chats nach, der schon lief, bevor diese App gestartet wurde.
    static func read(_ path: String) -> Steps {
        var s = Steps(), waiting: [String: [String: Any]] = [:]
        let names = tools.sorted(), prompts = [#""role":"user","content":""#, #""role":"user","content":[{"type":"text""#]
        _ = Lines.each(path, from: 0, with: names.map { #""name":"\#($0)""# } + [#""toolUseResult":{"task":{"id""#] + prompts) { o in
            guard o["isSidechain"] as? Bool != true, let m = o["message"] as? [String: Any] else { return }
            let parts = m["content"] as? [[String: Any]] ?? []
            if o["type"] as? String == "assistant" {
                for p in parts where p["type"] as? String == "tool_use" {
                    guard let name = p["name"] as? String, tools.contains(name), let input = p["input"] as? [String: Any] else { continue }
                    if name == "TaskCreate" { waiting[p["id"] as? String ?? ""] = input } else { s.apply(name, input, answer: nil) }
                }
            } else if let id = parts.first?["tool_use_id"] as? String {
                if waiting.removeValue(forKey: id) != nil { s.apply("TaskCreate", [:], answer: o["toolUseResult"]) }
            } else if o["type"] as? String == "user", o["isMeta"] as? Bool != true, o["isCompactSummary"] as? Bool != true,
                      !Classify.isNews(m["content"] as? String ?? parts.first?["text"] as? String ?? "") { s.newTask() }
        }
        return s
    }
}
