import Foundation

// Was die einzelnen Claude-Sitzungen gerade tun und worauf Claude wartet. Reine Logik, ohne Touch Bar.

enum Activity { case idle, thinking, tool, waiting, done, failed }

struct Session {
    let id: String
    var activity: Activity = .idle
    var tool = ""
    var file = ""             // nur der Dateiname, nie der Inhalt
    var since: Date           // seit wann dieser Zustand gilt
    var workStart: Date?
    var updated: Date
    var cwd = ""
    var app = ""              // Bundle-ID des Programms, in dem Claude läuft
    var kind = Reaction.werkzeug            // was das laufende Werkzeug tut
    var running: [String: Running] = [:]    // gleichzeitig laufende Werkzeuge
    var helpers: [String: Date] = [:]       // Helfer (Agents), die sich gemeldet haben und noch arbeiten, mit Startzeit
    var flows = WorkflowLog.Count()         // dasselbe für Workflows, aus deren Protokoll
    var planMode = false, thinksHard = false
    var tellsBatches = false  // meldet sich nach jeder ganzen Antwort: Lücken davor heißen, dass Claude noch schreibt
    var failure = Reaction.fehler
    var momentKind: Reaction?               // kurze Reaktion, z. B. "hoppla"
    var momentStart = Date.distantPast, momentEnd = Date.distantPast
    var idleAfterCompact = false
    var transcript = ""       // Gesprächsprotokoll; daraus wird nur der Token-Verbrauch gelesen
    var contextUsed: Int?
    var contextSize: Int?
    var launch: [String: String] = [:]      // Schalter für das Zusammenfassen, mit denen Claude Code gestartet wurde
    var compact: AutoCompact.Rule?
    /// Hier fasst Claude Code von selbst zusammen; nil = gar nicht oder unbekannt.
    var compactAt: Int? { contextSize.flatMap { compact?.point(used: contextUsed, size: $0) } }
    var compactsItself = false
    var steps = Steps()
    var answering = false     // der letzte Schritt vor der Antwort an dich ist getan
    var behind: [Behind] = [], behindSince = Date.distantPast       // was nach der Antwort im Hintergrund weiterläuft, und wann das gemeldet wurde
    var tally = Tally()       // was seit deiner letzten Nachricht zusammengekommen ist

    struct Running { var kind: Reaction, tool: String, file: String, at: Date }
    struct Behind { var id: String, kind: Reaction, since: Date }

    /// Wie viele Agents gerade arbeiten.
    var agentsRunning: Int { flows.running.union(helpers.keys).count }
    /// Auch zwischen zwei Schritten eines Workflows, wenn für einen Moment kein Agent läuft.
    var delegating: Bool { agentsRunning > 0 || flows.open }

    func moment(_ now: Date) -> Reaction? { momentStart <= now && momentEnd > now ? momentKind : nil }

    /// Was noch läuft, obwohl Claude dir schon geantwortet hat. Nach zwei Stunden ohne Neuigkeit gilt es als vergessen,
    /// eine Warteschleife auch dann, wenn Claude inzwischen weitergearbeitet hat: Worauf sie wartet, kommt wohl nicht mehr.
    func leftover(_ now: Date) -> Reaction? {
        if delegating { return .delegiert }
        guard now.timeIntervalSince(behindSince) < Self.forgotten else { return nil }
        return behind.first { $0.kind != .geduldig || now.timeIntervalSince($0.since) < Self.forgotten }?.kind
    }
    private static let forgotten = 2 * 3600.0

    /// Was das Tier gerade zeigen soll.
    func reaction(_ now: Date) -> Reaction {
        let age = now.timeIntervalSince(since)
        if activity == .waiting {
            if age > 300 { return .huhu }
            if age > 60 { return .ungeduldig }
            return tool == "AskUserQuestion" ? .fragt : tool == "ExitPlanMode" ? .planDa : .darfIch
        }
        if let m = moment(now) { return m }
        switch activity {
        case .waiting: return .darfIch
        case .thinking:
            // Kurzes Zögern gehört noch zum Schritt davor.
            if answering, age > 0.5 { return .antwortet }
            if kind == .tippt, age > 0.5 { return .tippt }
            // Ohne Meldung ist nach einer Weile nicht zu unterscheiden, ob Claude noch denkt oder schon schreibt.
            if age > 25 { return .tueftelt }
            if thinksHard, age > 12 { return .gruebelt }
            return planMode ? .plant : .denkt
        case .tool:
            // Oft hat Claude Code die Zusammenfassung schon vorbereitet: Dann geht es sofort weiter, ohne dass ein Ende gemeldet wird.
            if kind == .verdichtet, compactsItself, age > 20 { return .denkt }
            // Bei langen Schritten bleibt zu sehen, was läuft. Nur wo das niemand weiß, sagt die Dauer mehr.
            guard [.befehl, .werkzeug].contains(kind) else { return kind }
            // Claude Code bricht Befehle spätestens nach 10 Minuten ab.
            return age > 300 ? .schwitzt : age > 120 ? .dauert : kind
        case .done:
            if let r = leftover(now) { return r }
            let took = since.timeIntervalSince(workStart ?? since)
            return took < 20 ? .fertigKurz : took > 300 ? .geschafft : .fertig
        case .failed: return failure
        case .idle: return leftover(now) ?? Leisure.reaction(since: since, now: now)
        }
    }
}

/// Was das Tier in seiner Freizeit macht: meist stehen, ab und zu ein Kunststück, dann einschlafen.
enum Leisure {
    static func reaction(since: Date, now: Date, calendar: Calendar = .current) -> Reaction {
        let age = max(0, now.timeIntervalSince(since)), hour = calendar.component(.hour, from: now)
        let night = hour >= 22 || hour < 6, awake: Double = night ? 60 : 300
        if age > awake { return .schlaeft }
        if age > awake - 12 { return .gaehnt }
        guard age.truncatingRemainder(dividingBy: 40) >= 28 else { return .bereit }
        let acts: [Reaction] = (6..<11).contains(hour) ? [.kaffee, .spaziert, .tanzt, .kaffee, .jongliert] : [.spaziert, .jongliert, .angelt, .tanzt, .kaffee]
        return acts[(Int(age / 40) + Int(since.timeIntervalSince1970)) % acts.count]
    }
}

struct Question: Equatable {
    var text: String
    var options: [String]
    var multi: Bool
}

struct Permission: Equatable {
    enum Kind { case command, webPage, webSearch, readFile, changeFile, tool }
    var kind: Kind
    var text: String          // was genau erlaubt werden soll
    /// Nur wenn `text` wirklich alles ist, worum es geht. Bei Dateiänderungen fehlt z. B. der Inhalt.
    var complete: Bool
    var title: String { Language.text.title(kind) }
}

/// Eine offene Anfrage von Claude. `reply` geht direkt an den wartenden Hook zurück.
final class Ask {
    /// `openOnly`: nur "In Claude öffnen" (Pläne und Fragen, die nicht eindeutig per Taste beantwortbar sind).
    enum Kind { case questions([Question]), permission(Permission), openOnly }
    let id = UUID()
    let session: String
    let agent: String?
    let tool: String
    let input: [String: Any]
    let kind: Kind
    let created: Date
    fileprivate let reply: (Data?) -> Void

    init(session: String, agent: String?, tool: String, input: [String: Any], created: Date, reply: @escaping (Data?) -> Void) {
        self.session = session; self.agent = agent; self.tool = tool; self.input = input
        self.created = created; self.reply = reply
        if tool == "ExitPlanMode" { kind = .openOnly }
        else if tool == "AskUserQuestion" { kind = Self.questions(input).map { .questions($0) } ?? .openOnly }
        else { kind = .permission(Self.permission(tool, input)) }
    }

    /// nil, wenn die Frage nicht eindeutig per Taste beantwortbar ist. Dann bleibt nur "In Claude".
    static func questions(_ input: [String: Any]) -> [Question]? {
        guard let raw = input["questions"] as? [[String: Any]], !raw.isEmpty else { return nil }
        var out: [Question] = []
        for r in raw {
            guard let text = r["question"] as? String, let opts = r["options"] as? [[String: Any]] else { return nil }
            let labels = opts.compactMap { $0["label"] as? String }
            guard !labels.isEmpty, labels.count == opts.count, labels.count <= 6 else { return nil }
            out.append(Question(text: text, options: labels, multi: r["multiSelect"] as? Bool ?? false))
        }
        // Antworten werden nach Fragetext zugeordnet: doppelte Texte wären mehrdeutig.
        return Set(out.map(\.text)).count == out.count ? out : nil
    }

    static func permission(_ tool: String, _ input: [String: Any]) -> Permission {
        func text(_ key: String) -> String { input[key] as? String ?? "" }
        // Unbekannte Zusatzangaben (etwa "ohne Sandbox") stünden nicht auf der Leiste: dann kein "Erlauben".
        func only(_ keys: String...) -> Bool { Set(input.keys).isSubset(of: keys) }
        switch tool {
        case "Bash": return Permission(kind: .command, text: text("command"),
                                       complete: only("command", "description", "timeout", "run_in_background"))
        case "WebFetch": return Permission(kind: .webPage, text: text("url"), complete: only("url", "prompt"))
        case "WebSearch": return Permission(kind: .webSearch, text: text("query"), complete: only("query", "mode"))
        case "Read": return Permission(kind: .readFile, text: text("file_path"),
                                       complete: only("file_path", "offset", "limit", "pages"))
        case "Edit", "Write", "MultiEdit", "NotebookEdit":
            let path = text("file_path").isEmpty ? text("notebook_path") : text("file_path")
            return Permission(kind: .changeFile, text: path, complete: false)
        default:
            let name = tool.hasPrefix("mcp__") ? tool.components(separatedBy: "__").dropFirst().joined(separator: " · ") : tool
            return Permission(kind: .tool, text: name, complete: false)
        }
    }
}

/// Alle Zugriffe auf dem Hauptthread.
final class Store {
    private(set) var sessions: [String: Session] = [:]
    private(set) var asks: [Ask] = []
    private(set) var lastGoodbye = Date.distantPast
    private(set) var servers: [Server] = []
    var now: () -> Date = { Date() }

    /// Verarbeitet eine Hook-Meldung. Gibt die neue Anfrage zurück, falls Claude etwas wissen will.
    /// Bei allen anderen Meldungen ist `reply` sofort (leer) beantwortet, damit Claude nie wartet.
    @discardableResult
    func handle(_ e: [String: Any], app: String, reply: @escaping (Data?) -> Void) -> Ask? {
        guard let sid = e["session_id"] as? String, !sid.isEmpty, let event = e["hook_event_name"] as? String else { reply(nil); return nil }
        let t = now()
        let tool = e["tool_name"] as? String ?? ""
        let input = e["tool_input"] as? [String: Any] ?? [:]
        let agent = e["agent_id"] as? String
        var s = sessions[sid] ?? Session(id: sid, since: t, updated: t)
        s.updated = t
        if s.cwd.isEmpty { s.cwd = e["cwd"] as? String ?? "" }
        if app != "-", !app.isEmpty { s.app = app }

        if let m = e["permission_mode"] as? String { s.planMode = m == "plan" }
        if let l = (e["effort"] as? [String: Any])?["level"] as? String { s.thinksHard = ["xhigh", "max"].contains(l) }
        if agent == nil {
            if let p = e["transcript_path"] as? String { s.transcript = p }
            if let n = (e["context_window"] as? [String: Any])?["context_window_size"] as? Int { s.contextSize = n }
            if let l = e[HookServer.launchKey] as? [String: String], s.launch != l { s.launch = l }
        }
        let key = e["tool_use_id"] as? String ?? tool

        func moment(_ r: Reaction, _ seconds: Double) { s.momentKind = r; s.momentStart = t; s.momentEnd = t.addingTimeInterval(seconds) }
        func set(_ a: Activity, tool: String = "", file: String = "", kind: Reaction = .werkzeug) {
            if s.activity != a || s.tool != tool || s.kind != kind { s.since = t }
            s.kind = kind
            if a == .thinking || a == .tool || a == .waiting, s.workStart == nil { s.workStart = t }
            s.activity = a; s.tool = tool; s.file = file
        }
        // Hintergrund-Helfer melden sich auch, wenn Claude selbst schon fertig ist: das ändert den Status nicht mehr.
        let late = agent != nil && (s.activity == .done || s.activity == .idle)
        /// Nach einem Werkzeug: Läuft noch ein anderes? Wartet noch eine Frage?
        func afterTool(_ next: Reaction = .denkt) {
            if let a = asks.last(where: { $0.session == sid }) { set(.waiting, tool: a.tool) }
            else if let r = s.running.values.max(by: { $0.at < $1.at }) { set(.tool, tool: r.tool, file: r.file, kind: r.kind) }
            else { set(.thinking, kind: next) }
        }
        /// Ein Haken in der Liste verdeckt die nächste Arbeit gar nicht, ein Stolperer oder ein Satz an dich nur kurz.
        func hurry() {
            switch s.momentKind {
            case .hallo, .losGehts, .klingelt: break
            case .hakt, .plant: s.momentEnd = min(s.momentEnd, t)
            default: s.momentEnd = min(s.momentEnd, s.momentStart.addingTimeInterval(0.8))
            }
        }
        var new: Ask?
        if let tasks = e["background_tasks"] as? [[String: Any]] {
            // Ein Agent, der gerade aufhört, steht selbst noch als laufend in der Liste.
            let known = Dictionary(s.behind.map { ($0.id, $0.since) }) { a, _ in a }, ids = Set(tasks.compactMap { $0["id"] as? String })
            s.behind = tasks.compactMap { x in
                let id = x["id"] as? String ?? ""
                guard agent == nil || id != agent, let kind = Classify.behind(x) else { return nil }
                return .init(id: id, kind: kind, since: known[id] ?? t)
            }
            s.behindSince = t
            // Wird ein Agent abgebrochen, meldet er kein Ende. Hat Claude geantwortet, läuft nur noch, was in der Liste steht; Agents eines Workflows stehen dort nicht einzeln.
            if event == "Stop", !tasks.contains(where: { ["workflow", "teammate"].contains($0["type"] as? String ?? "") }) { s.helpers = s.helpers.filter { ids.contains($0.key) } }
            let running = tasks.filter(Classify.isServer).compactMap { $0["id"] as? String }
            servers.removeAll { $0.session == sid && $0.port == nil && !running.contains($0.id) }
            for id in running { note(id, sid, s.cwd) }
        }
        if event == "PostToolUse" { watchServers(tool, input, e["tool_response"], sid, s.cwd) }
        // Auch wer seinen Start nicht gemeldet hat, ist da, sobald er etwas tut.
        if let agent, event == "PreToolUse", s.helpers[agent] == nil { s.helpers[agent] = t }

        switch event {
        case "SessionStart":
            if e["source"] as? String != "compact" { set(.idle); s.workStart = nil; s.running = [:]; s.helpers = [:]; s.behind = []; moment(.hallo, 4) }
            // Wird ein Chat fortgesetzt, gilt seine Liste weiter, sobald Claude sie wieder anfasst.
            if e["source"] as? String == "resume" { s.steps.newTask() } else if e["source"] as? String != "compact" { s.steps = Steps() }
        case "UserPromptSubmit" where Classify.isNews(e["prompt"] as? String ?? ""):
            // Etwas im Hintergrund ist fertig. Claude macht von selbst weiter, und die Uhr läuft weiter.
            s.running = [:]; s.answering = false
            if s.workStart == nil { s.tally = Tally() }     // die vorige Antwort ist abgeschlossen
            set(.thinking)
            s.since = t
            moment(.klingelt, 1.7)
        case "UserPromptSubmit":
            s.answering = false
            drop { $0.session == sid }
            // Schreibst du mitten in der Arbeit dazwischen, geht die Liste weiter.
            if [.idle, .done, .failed].contains(s.activity) { s.steps.newTask() }
            s.workStart = t
            s.tally = Tally()
            s.running = [:]
            set(.thinking)
            s.since = t
            moment(.losGehts, 1.7)
        case "PreToolUse":
            // Was Helfer im Einzelnen tun, zeigt das Tier nicht: Es steht für Claude selbst.
            guard agent == nil else {
                if !late, s.activity == .waiting, !asks.contains(where: { $0.session == sid }) { afterTool() }
                break
            }
            if Classify.isAside(tool) {
                if s.running.isEmpty {
                    if s.activity != .thinking { set(.thinking) }
                    s.answering = tool.hasSuffix("wrap_up")
                    // Kommt sofort echte Arbeit hinterher, ist davon nichts zu sehen.
                    if !s.answering, s.momentEnd <= t { s.momentKind = Classify.aside(input); s.momentStart = t.addingTimeInterval(0.3); s.momentEnd = t.addingTimeInterval(1.7) }
                }
                break
            }
            s.answering = false
            let path = input["file_path"] as? String ?? input["notebook_path"] as? String ?? ""
            let kind = Classify.tool(tool, input), file = (path as NSString).lastPathComponent
            if ["AskUserQuestion", "ExitPlanMode"].contains(tool) { set(.waiting, tool: tool); break }
            s.running[key] = .init(kind: kind, tool: tool, file: file, at: t)
            hurry()
            set(.tool, tool: tool, file: file, kind: kind)
        case "PostToolUse", "PostToolUseFailure":
            drop { $0.session == sid && $0.tool == tool && Self.same($0, input) }
            let known = s.running.removeValue(forKey: key) != nil
            // Auch was Helfer ändern, gehört zur Antwort.
            if event == "PostToolUse" { s.tally.add(tool, input, e["tool_response"], cwd: e["cwd"] as? String ?? s.cwd) } else { s.tally.failed(input, e["error"] as? String ?? "") }
            if event == "PostToolUse", agent == nil { s.steps.apply(tool, input, answer: e["tool_response"]) }
            if event == "PostToolUseFailure", agent == nil, e["is_interrupt"] as? Bool != true,
               !Classify.foundNothing(input["command"] as? String ?? "", e["error"] as? String ?? "") { moment(.hoppla, 2.6) }
            // Was im Hintergrund weiterläuft, meldet sich sofort fertig. Zu sehen sein soll es trotzdem kurz.
            if event == "PostToolUse", agent == nil, s.running.isEmpty, input["run_in_background"] as? Bool == true { moment(Classify.tool(tool, input), 1.7) }
            // Die Antwort ist noch nicht zu Ende gemeldet: Claude schreibt schon den nächsten Aufruf.
            if !late, agent == nil || known || s.activity == .waiting { afterTool(s.tellsBatches ? .tippt : .denkt) }
        case "PostToolBatch":
            guard agent == nil else { break }
            s.tellsBatches = true
            if s.activity == .thinking { set(.thinking, kind: .denkt) }
        case "MessageDisplay":
            // Ein Textstück ist fertig, und danach kam noch kein Ende: Claude schreibt weiter.
            guard agent == nil else { break }
            if s.activity == .tool, s.kind == .verdichtet { set(.thinking) }
            if s.tellsBatches, s.activity == .thinking { set(.thinking, kind: .tippt) }
            // Den Text siehst du jetzt in Claude. Früher meldet Claude Code ihn nicht.
            let text = e["delta"] as? String ?? "…"
            if s.activity == .thinking || s.activity == .done && t.timeIntervalSince(s.since) < 1,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { moment(.antwortet, 2.4) }
        case "SubagentStart": if let agent { s.helpers[agent] = t }
        case "SubagentStop": if let agent { s.helpers[agent] = nil }
        case "PreCompact":
            s.idleAfterCompact = s.workStart == nil
            s.compactsItself = e["trigger"] as? String == "auto"
            set(.tool, tool: "Compact", kind: .verdichtet)
        case "PostCompact":
            if s.idleAfterCompact { set(.idle); s.workStart = nil } else { afterTool() }
        case "PermissionRequest":
            let ask = Ask(session: sid, agent: agent, tool: tool, input: input, created: t, reply: reply)
            asks.append(ask)
            set(.waiting, tool: tool)
            new = ask
        case "PermissionDenied":
            s.running[key] = nil
            if !late { moment(.abgelehnt, 2.6); afterTool() }
        case "Notification":
            if e["notification_type"] as? String == "permission_prompt" { set(.waiting, tool: s.tool) }
        case "Stop":
            drop { $0.session == sid }
            s.running = [:]; s.answering = false; s.momentEnd = t
            if !(e["last_assistant_message"] as? String ?? "").isEmpty { moment(.antwortet, 2.2) }
            s.steps.answered()
            set(.done)
        case "StopFailure":
            drop { $0.session == sid }
            s.running = [:]; s.answering = false; s.behind = []; s.momentEnd = t
            s.failure = Classify.failure(e["error"] as? String ?? "")
            set(.failed)
        case "Interrupt":
            drop { $0.session == sid }
            set(.idle); s.workStart = nil; s.running = [:]; s.helpers = [:]; s.behind = []; s.answering = false
            moment(.gestoppt, 4)
        case "SessionEnd":
            drop { $0.session == sid }
            sessions[sid] = nil
            servers.removeAll { $0.session == sid && $0.port == nil }
            lastGoodbye = t
            reply(nil)
            return nil
        default: break
        }
        sessions[sid] = s
        if new == nil { reply(nil) }
        return new
    }

    // MARK: Server

    private func note(_ id: String, _ sid: String, _ cwd: String, port: Int? = nil) {
        // Auf jedem Port läuft nur einer: Der neue löst den alten ab.
        if let port { servers.removeAll { $0.port == port && $0.id != id } }
        if !servers.contains(where: { $0.id == id }) { servers.append(Server(id: id, session: sid, cwd: cwd, since: now(), port: port)) }
    }

    private func watchServers(_ tool: String, _ input: [String: Any], _ answer: Any?, _ sid: String, _ cwd: String) {
        if tool == "Bash", let id = (answer as? [String: Any])?["backgroundTaskId"] as? String {
            if Classify.isServer(["type": "shell", "command": input["command"] ?? "", "description": input["description"] ?? ""]) { note(id, sid, cwd) }
        } else if tool.hasSuffix("__preview_start"), let p = Server.preview(answer) {
            note(p.id, sid, cwd, port: p.port)
        } else if ["TaskStop", "KillShell"].contains(tool) || tool.hasSuffix("__preview_stop") {
            let gone = ["task_id", "shell_id", "serverId"].compactMap { input[$0] as? String }
            servers.removeAll { gone.contains($0.id) }
        }
    }

    /// Vergisst Server, die es nicht mehr gibt. Gerade gestartete dürfen sich noch einrichten.
    func checkServers(_ listens: (Int) -> Bool = Server.listens) {
        servers.removeAll { s in s.port.map { now().timeIntervalSince(s.since) > 60 && !listens($0) } ?? false }
    }
    func forgetServers() { servers = [] }

    private static func same(_ a: Ask, _ input: [String: Any]) -> Bool {
        // Bei Fragen stehen im Ergebnis zusätzlich die Antworten: nur die Fragen vergleichen.
        if a.tool == "AskUserQuestion" { return (a.input["questions"] as? NSArray) == (input["questions"] as? NSArray) }
        return NSDictionary(dictionary: a.input).isEqual(to: input)
    }

    /// Anfragen ohne Entscheidung beenden: Claudes eigener Dialog gilt.
    private func drop(_ match: (Ask) -> Bool) {
        let gone = asks.filter(match)
        asks.removeAll { a in gone.contains { $0 === a } }
        gone.forEach { $0.reply(nil) }
    }

    /// Der wartende Hook ist weg (du hast in Claude geantwortet oder abgebrochen).
    func hangUp(_ id: UUID) {
        guard let a = asks.first(where: { $0.id == id }) else { return }
        asks.removeAll { $0 === a }
        // Du hast in Claude geantwortet: Jetzt läuft das Werkzeug, niemand wartet mehr auf dich.
        if !asks.contains(where: { $0.session == a.session }) { goOn(a.session) }
    }

    /// Nach einer Antwort geht es mit dem laufenden Werkzeug oder mit Nachdenken weiter.
    private func goOn(_ id: String) {
        guard var s = sessions[id], s.activity == .waiting else { return }
        if let r = s.running.values.max(by: { $0.at < $1.at }) { s.activity = .tool; s.tool = r.tool; s.kind = r.kind; s.file = r.file }
        else { s.activity = .thinking; s.tool = "" }
        s.since = now()
        sessions[id] = s
    }

    // MARK: Antworten von der Touch Bar

    func answer(_ ask: Ask, choices: [[Int]]) {
        guard case .questions(let qs) = ask.kind, choices.count == qs.count else { return }
        var answers: [String: String] = [:]
        for (q, c) in zip(qs, choices) {
            guard !c.isEmpty, c.allSatisfy(q.options.indices.contains), q.multi || c.count == 1 else { return }
            answers[q.text] = c.sorted().map { q.options[$0] }.joined(separator: ", ")
        }
        var input = ask.input
        input["answers"] = answers
        finish(ask, ["behavior": "allow", "updatedInput": input])
    }

    func allow(_ ask: Ask) {
        guard case .permission(let p) = ask.kind, p.complete else { return }
        finish(ask, ["behavior": "allow"])
    }

    func deny(_ ask: Ask) {
        guard case .permission = ask.kind else { return }
        finish(ask, ["behavior": "deny", "message": Language.text.denied])
        if var s = sessions[ask.session] {
            s.running = s.running.filter { $0.value.tool != ask.tool }
            s.momentKind = .abgelehnt; s.momentEnd = now().addingTimeInterval(2.6)
            sessions[s.id] = s
        }
    }

    private func finish(_ ask: Ask, _ decision: [String: Any]) {
        guard asks.contains(where: { $0 === ask }) else { return }   // jede Anfrage wird höchstens einmal beantwortet
        asks.removeAll { $0 === ask }
        let out: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
        ask.reply(try? JSONSerialization.data(withJSONObject: out))
        goOn(ask.session)
    }

    // MARK: Aufräumen und Auswahl

    /// Vergessene Sitzungen (abgestürzt, Mac neu gestartet) sollen nicht ewig "arbeiten".
    func tidy() {
        let t = now()
        for (id, s) in sessions {
            let age = t.timeIntervalSince(s.updated)
            if age > 12 * 3600 { sessions[id] = nil; servers.removeAll { $0.session == id && $0.port == nil }; continue }
            let limit: Double = s.activity == .tool ? 2 * 3600 : 30 * 60
            if [.thinking, .tool].contains(s.activity) ? age > limit : [.done, .failed].contains(s.activity) && age > 15 * 60 { rest(id) }
        }
    }

    /// "Fertig" verschwindet, sobald du die Sitzung angesehen hast.
    func markSeen(_ id: String) {
        guard let s = sessions[id], [.done, .failed].contains(s.activity) else { return }
        rest(id)
    }

    func setContext(_ id: String, _ tokens: Int) { sessions[id]?.contextUsed = tokens }
    func setCompact(_ id: String, _ rule: AutoCompact.Rule?) { sessions[id]?.compact = rule }
    /// Was Claude inzwischen selbst gemeldet hat, ist neuer.
    func setSteps(_ id: String, _ steps: Steps) { if let s = sessions[id] { sessions[id]!.steps.recover(steps, answered: ![.thinking, .tool, .waiting].contains(s.activity)) } }

    /// Neuer Stand aus den Protokollen. Über Agents eines Workflows weiß das Protokoll am besten Bescheid. Gibt zurück, ob sich etwas geändert hat.
    func setAgents(_ id: String, _ flows: WorkflowLog.Count, vanished: Set<String>) -> Bool {
        guard var s = sessions[id] else { return false }
        let ended = s.flows.started.union(flows.started).subtracting(flows.running).union(vanished).intersection(s.helpers.keys)
        guard flows != s.flows || !ended.isEmpty else { return false }
        for agent in ended { s.helpers[agent] = nil }
        s.flows = flows
        sessions[id] = s
        return true
    }

    /// Diese Hintergrundaufgaben sind zu Ende, ohne dass Claude dazu etwas gemeldet hat. Gibt zurück, ob sich etwas geändert hat.
    func setEnded(_ id: String, _ tasks: Set<String>) -> Bool {
        let before = servers.count
        servers.removeAll { $0.session == id && tasks.contains($0.id) }
        guard var s = sessions[id], s.behind.contains(where: { tasks.contains($0.id) }) || !tasks.isDisjoint(with: s.helpers.keys) else { return servers.count != before }
        s.behind.removeAll { tasks.contains($0.id) }
        s.helpers = s.helpers.filter { !tasks.contains($0.key) }
        sessions[id] = s
        return true
    }

    private func rest(_ id: String) {
        sessions[id]!.activity = .idle
        sessions[id]!.workStart = nil
        sessions[id]!.running = [:]
        sessions[id]!.since = now()
    }

    /// Ein Chat, den du ansiehst, der sich aber noch nicht gemeldet hat: vorerst ruhig.
    func adopt(_ id: String, cwd: String) {
        guard sessions[id] == nil else { return }
        sessions[id] = Session(id: id, since: now(), updated: now(), cwd: cwd)
    }
    func forget(_ id: String) { sessions[id] = nil }

    /// Welche Sitzung die Leiste zeigt: zuerst eine offene Frage (außer weggeklappten, `hidden`), dann der Chat, den du gerade ansiehst (`viewed`).
    /// Bist du woanders: wer dich braucht, dann wer arbeitet, dann wer fertig ist. Innerhalb einer Gruppe gewinnt
    /// die zuletzt geöffnete (`focused`: Zeitpunkt aus der Claude-App).
    func focus(viewed: String? = nil, hidden: Set<UUID> = [], focused: (String) -> Date?) -> Session? {
        if let a = asks.first(where: { !hidden.contains($0.id) }), let s = sessions[a.session] { return s }
        if let v = viewed, let s = sessions[v] { return s }
        func rank(_ s: Session) -> Int {
            switch s.activity {
            case .waiting: return 4
            case .thinking, .tool: return 3
            case .failed, .done: return 2
            case .idle: return 1
            }
        }
        return sessions.values.max {
            let (a, b) = (rank($0), rank($1))
            if a != b { return a < b }
            return (focused($0.id) ?? $0.updated) < (focused($1.id) ?? $1.updated)
        }
    }

    var busyCount: Int { sessions.values.filter { [.thinking, .tool, .waiting].contains($0.activity) }.count }
}

// MARK: - Texte

enum Words {
    /// `fits`: Ist kein Platz für "dauert etwas", fällt das weg. Die Zeit dahinter sagt es auch.
    static func long(_ s: Session, _ r: Reaction, now: Date, fits: (String) -> Bool = { _ in true }) -> String {
        let took = s.workStart.map { duration((s.activity == .done ? s.since : now).timeIntervalSince($0)) }, say = Language.text
        switch r {
        case .fertigKurz, .fertig, .geschafft: return took.map { say.finished(r.words.long, after: $0) } ?? r.words.long
        case .fragt, .darfIch, .planDa, .ungeduldig, .huhu: return r.words.long
        default: break
        }
        let helpers = s.agentsRunning
        guard [.thinking, .tool].contains(s.activity) else {
            if r == .delegiert, helpers > 1 { return say.agents(helpers) }
            return s.moment(now) == nil && r == s.leftover(now) ? say.behind(r) : r.words.long
        }
        let time = took.map { " · " + $0 } ?? ""
        var text = s.file.isEmpty ? r.words.long : say.working(r, on: s.file) ?? r.words.long
        if r == .delegiert, helpers > 1 { text = say.agents(helpers) }
        if r == .antwortet, !s.answering { text = say.quickNote }
        if s.activity == .tool, r == s.kind, now.timeIntervalSince(s.since) > 120, ![.delegiert, .geduldig].contains(r) {
            let more = say.slow(text) + time
            if fits(more) { return more }
        }
        return text + time
    }

    static func duration(_ seconds: Double) -> String {
        let s = Int(max(0, seconds))
        if s < 60 { return "\(s) s" }
        if s < 3600 { return "\(s / 60) min" }
        return "\(s / 3600) h \(s % 3600 / 60) min"
    }

    /// "(Recommended)" gehört nicht auf eine kleine Taste; ein Stern sagt dasselbe. Zurückgeschickt wird immer das Original.
    static func option(_ label: String) -> String {
        let low = label.lowercased()
        for tag in ["(recommended)", "(empfohlen)", "(recomendado)", "(recomendada)", "(recommandé)", "(recommandée)"] where low.hasSuffix(tag) {
            return "★ " + label.dropLast(tag.count).trimmingCharacters(in: .whitespaces)
        }
        return label
    }
}

/// Prüft, ob ein Befehl vollständig und unmissverständlich auf die Leiste passt. Nur dann gibt es "Erlauben".
enum FullText {
    static func lines(_ s: String, perLine: Int, maxLines: Int) -> [String]? {
        guard perLine > 1, !s.isEmpty, s.unicodeScalars.allSatisfy(plain) else { return nil }
        let chars = Array(s)
        guard chars.count == s.unicodeScalars.count, chars.count <= perLine * maxLines else { return nil }
        return stride(from: 0, to: chars.count, by: perLine).map { from in
            var line = Array(chars[from..<min(from + perLine, chars.count)])
            // Ein Leerzeichen am Zeilenrand wäre unsichtbar, macht aber z. B. aus "rm -r x/" ein "rm -r x /".
            if line.last == " " { line[line.count - 1] = "␣" }
            if line.first == " " { line[0] = "␣" }
            return String(line)
        }
    }

    /// Sichtbare Zeichen gleicher Breite: ASCII und lateinische Buchstaben. Keine Umbrüche, Steuer- oder
    /// unsichtbaren Zeichen und keine ähnlich aussehenden Buchstaben aus anderen Schriften.
    private static func plain(_ u: Unicode.Scalar) -> Bool {
        (0x20...0x7E).contains(u.value) || ((0xA1...0x17F).contains(u.value) && u.value != 0xAD)
    }

    private static let longest = 300
    /// Steht in der Vorschau der ganze Text?
    static func previewsAll(_ s: String) -> Bool { s.unicodeScalars.count <= longest }

    /// Einzeilige Vorschau für alles andere; Umbrüche und unsichtbare Zeichen werden sichtbar ersetzt.
    static func preview(_ s: String) -> String {
        var out = ""
        for u in s.unicodeScalars.prefix(longest) {
            if u == "\n" || u == "\r" { out += " ⏎ " }
            else if u.properties.generalCategory == .control || u.properties.generalCategory == .format { out += "�" }
            else { out.unicodeScalars.append(u) }
        }
        return out
    }
}
