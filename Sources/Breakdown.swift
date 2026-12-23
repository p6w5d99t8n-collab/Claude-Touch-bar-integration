import Foundation

// Die Aufschlüsselungen hinter den Anzeigen für Kontext und 5-Stunden-Limit. Beide entstehen aus den Protokollen von Claude Code auf
// diesem Mac. Gebraucht werden daraus nur Längen und Token-Zahlen; was in den Gesprächen steht, wird nicht ausgewertet.

/// Farben der Teile. Ohne Farbe ist es der freie Rest.
enum Tint { case clay, sky, gold, violet, teal }

/// Ein Stück der langen Kontext-Leiste.
struct Slice: Equatable {
    var label: String
    var value: String
    var part: Double        // 0…1 der ganzen Leiste
    var tint: Tint?

    /// Aus Gesamtzahl und festen Teilen wird die ganze Leiste. Sie endet dort, wo Claude Code zusammenfasst, sonst am Ende des Fensters.
    /// Ist beides unbekannt, bleibt sie leer: Eine volle Leiste hieße, dass kein Platz mehr ist.
    static func context(used: Int?, size: Int?, compact: Int?, parts: ContextParts?) -> [Slice] {
        let say = Language.text
        guard let used, used > 0 else { return [] }
        let room = compact ?? size, full = Double(max(room ?? used, used))
        func slice(_ label: String, _ n: Int, _ tint: Tint?) -> Slice { Slice(label: label, value: Gauge.tokens(n), part: room == nil ? 0 : Double(n) / full, tint: tint) }
        var out: [Slice] = []
        if let p = parts, p.sum > 0 {
            // Die festen Teile sind aus Längen geschätzt, die Gesamtzahl ist genau: Das Gespräch ist der Rest.
            let k = min(1, Double(used) / Double(p.sum))
            func n(_ x: Int) -> Int { Int(Double(x) * k) }
            let fixed = [slice(say.services, n(p.services), .sky), slice(say.tools, n(p.tools), .gold), slice(say.system, n(p.system), .violet), slice(say.skills, n(p.skills), .teal)]
            out = [slice(say.conversation, max(0, used - [p.services, p.tools, p.system, p.skills].map(n).reduce(0, +)), .clay)] + fixed.filter { $0.value != "0" }
        } else {
            out = [slice(say.occupied, used, .clay)]
        }
        if let room { out.append(slice(say.free, max(0, room - used), nil)) }
        return out
    }
}

/// Was in jedem Chat fest im Kontext liegt, in Tokens.
struct ContextParts: Equatable {
    var system = 0, tools = 0, services = 0, skills = 0
    var sum: Int { system + tools + services + skills }
}

/// Geht große Protokolle Zeile für Zeile durch, ohne sie ganz in den Speicher zu holen.
enum Lines {
    /// Ruft `body` für jede ganze Zeile ab `start` auf, in der eine der Marken steht. Ergebnis: bis wohin gelesen ist.
    /// Mit `since` (ISO 8601) bleiben ältere Zeilen ungelesen liegen, das spart bei langen Chats fast die ganze Arbeit.
    static func each(_ path: String, from start: UInt64, with marks: [String], since: String? = nil, _ body: ([String: Any]) -> Void) -> UInt64 {
        guard let f = FileHandle(forReadingAtPath: path), (try? f.seek(toOffset: start)) != nil else { return start }
        defer { try? f.close() }
        let marks = marks.map { Array($0.utf8) }, since = since.map { Array($0.utf8) }
        var at = start, rest = Data(), more = true
        while more {
            autoreleasepool {
                guard let chunk = try? f.read(upToCount: 4 << 20), !chunk.isEmpty else { more = false; return }
                let known = rest.count
                rest.append(chunk)
                // Eine angefangene Zeile bleibt liegen, bis ihr Ende da ist.
                guard let end = chunk.lastIndex(of: 10).map({ known + ($0 - chunk.startIndex) + 1 }) else { return }
                rest.withUnsafeBytes { raw in
                    var p = raw.baseAddress!
                    let stop = p + end
                    while p < stop, let newline = memchr(p, 10, stop - p) {
                        let n = UnsafeRawPointer(newline) - p
                        if marks.contains(where: { memmem(p, n, $0, $0.count) != nil }), since.map({ recent(p, n, $0) }) ?? true {
                            autoreleasepool { if let o = (try? JSONSerialization.jsonObject(with: Data(bytes: p, count: n))) as? [String: Any] { body(o) } }
                        }
                        p = UnsafeRawPointer(newline) + 1
                    }
                }
                at += UInt64(end)
                rest = Data(rest.dropFirst(end))
            }
        }
        return at
    }

    private static let stamp = Array(#""timestamp":""#.utf8)
    /// Steht in der Zeile irgendein Zeitpunkt ab `since`? In dieser Schreibweise lassen sich Zeiten wie Text vergleichen.
    private static func recent(_ line: UnsafeRawPointer, _ n: Int, _ since: [UInt8]) -> Bool {
        var p = line
        let stop = line + n
        while let hit = memmem(p, stop - p, stamp, stamp.count) {
            p = UnsafeRawPointer(hit) + stamp.count
            guard stop - p >= since.count else { return false }
            if memcmp(p, since, since.count) >= 0 { return true }
        }
        return false
    }

    static func size(_ path: String) -> UInt64 { ((try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? NSNumber)?.uint64Value ?? 0 }
}

/// Woraus der Kontext besteht. Claude Code schreibt beim Start und nach jedem Zusammenfassen ins Protokoll, welchen Systemtext, welche
/// Werkzeuge, Dienste und Skills es mitschickt. Gemessen wird nur, wie lang das jeweils ist. Nur auf einer Queue benutzen.
final class ContextLog {
    /// So viele Zeichen kommen auf ein Token. Verglichen mit der Kontext-Anzeige der Claude-App (Claude Code 2.1.355, Dezember 2026).
    static let system = 3.04, tools = 4.31, serviceTools = 3.55, instructions = 2.96, skills = 3.0

    private struct State {
        var offset: UInt64 = 0
        var system = 0, tools = 0, serviceTools = 0, skills = 0
        var instructions: [String: Int] = [:]
        var renewed = false     // seit dem letzten Zusammenfassen noch keine neuen Anleitungen
    }
    private var states: [String: State] = [:]

    func parts(_ path: String) -> ContextParts? {
        var s = states[path] ?? State()
        if Lines.size(path) < s.offset { s = State() }
        s.offset = Lines.each(path, from: s.offset, with: [#""type":"attachment""#, #""subtype":"compact_boundary""#]) { Self.take($0, &s) }
        states[path] = s
        guard s.system > 0 else { return nil }
        func tokens(_ n: Int, _ each: Double) -> Int { Int((Double(n) / each).rounded()) }
        return ContextParts(system: tokens(s.system, Self.system), tools: tokens(s.tools, Self.tools),
                            services: tokens(s.serviceTools, Self.serviceTools) + tokens(s.instructions.values.reduce(0, +), Self.instructions), skills: tokens(s.skills, Self.skills))
    }

    private static func length(_ s: String) -> Int { s.unicodeScalars.count }

    private static func take(_ line: [String: Any], _ s: inout State) {
        guard line["isSidechain"] as? Bool != true else { return }
        if line["subtype"] as? String == "compact_boundary" { s.renewed = true; return }
        guard line["type"] as? String == "attachment", let a = line["attachment"] as? [String: Any] else { return }
        switch a["type"] as? String {
        case "prompt_snapshot":
            if let texts = a["systemPrompt"] as? [String] { s.system = texts.map(length).reduce(0, +) }
            // Die Werkzeuge stehen nicht in jeder Momentaufnahme.
            if let all = a["tools"] as? [[String: Any]] {
                s.tools = 0; s.serviceTools = 0
                for t in all {
                    let n = (try? JSONSerialization.data(withJSONObject: t, options: .withoutEscapingSlashes)).map { length(String(decoding: $0, as: UTF8.self)) } ?? 0
                    if (t["name"] as? String ?? "").hasPrefix("mcp__") { s.serviceTools += n } else { s.tools += n }
                }
            }
        case "mcp_instructions_delta":
            if s.renewed { s.instructions = [:]; s.renewed = false }
            for name in a["removedNames"] as? [String] ?? [] { s.instructions[name] = nil }
            for (name, text) in zip(a["addedNames"] as? [String] ?? [], a["addedBlocks"] as? [String] ?? []) { s.instructions[name] = length(text) }
        case "skill_listing":
            s.skills = (a["isInitial"] as? Bool == false ? s.skills : 0) + length(a["content"] as? String ?? "")
        default: break
        }
    }
}

/// Wer das 5-Stunden-Limit verbraucht hat. Anthropic nennt nur die Gesamtzahl. Darum wird jede Antwort in den Protokollen nach den Preisen
/// ihres Modells gewichtet und die Gesamtzahl danach aufgeteilt. Das ist eine Schätzung, und andere Geräte fehlen darin. Nur auf einer Queue benutzen.
final class SpendingLog {
    struct Share: Equatable {
        var chat = 0.0, agents = 0.0, others = 0.0
        var sum: Double { chat + agents + others }

        /// Verteilt ganze Prozentpunkte so, dass die Teile zusammen genau `total` ergeben.
        func split(_ total: Int) -> [Int] {
            guard sum > 0 else { return [0, 0, total] }     // auf diesem Mac war nichts, also anderswo
            let exact = [chat, agents, others].map { $0 / sum * Double(total) }
            var out = exact.map { Int($0) }
            for i in exact.indices.sorted(by: { exact[$0] - Double(out[$0]) > exact[$1] - Double(out[$1]) }).prefix(total - out.reduce(0, +)) { out[i] += 1 }
            return out
        }
    }

    private struct Answer { var at: Date; var cost: Double; var side: Bool }
    private struct File { var offset: UInt64 = 0; var answers: [String: Answer] = [:] }
    private var oldest = Date.distantPast
    private var files: [String: File] = [:]
    private let root: String
    init(root: String = Transcript.root) { self.root = (root as NSString).standardizingPath }

    /// `chats`: alle Sitzungen, die zum gezeigten Chat gehören.
    func share(_ chats: Set<String>, from: Date, to: Date) -> Share {
        var out = Share()
        each(from: from, to: to) { a, session, agent in
            if !chats.contains(session) { out.others += a.cost } else if agent || a.side { out.agents += a.cost } else { out.chat += a.cost }
        }
        return out
    }

    /// Was zwischen je zwei Grenzen verbraucht wurde, egal in welchem Chat.
    func split(at edges: [Date]) -> [Double] {
        var out = [Double](repeating: 0, count: edges.count - 1)
        each(from: edges[0], to: edges.last!) { a, _, _ in if let i = edges.lastIndex(where: { $0 <= a.at }), i < out.count { out[i] += a.cost } }
        return out
    }

    private func each(from: Date, to: Date, _ body: (Answer, _ session: String, _ agent: Bool) -> Void) {
        var seen: Set<String> = []
        // Was älter ist, wurde beim letzten Mal übersprungen. Wird es doch gebraucht, geht es von vorn los.
        if from < oldest { files = [:] }
        oldest = from
        let since = String(Self.clock.string(from: from).prefix(19))
        for f in recent(since: from) {
            var file = files[f.path] ?? File()
            if Lines.size(f.path) < file.offset { file = File() }
            file.offset = Lines.each(f.path, from: file.offset, with: [#""type":"assistant""#], since: since) { line in
                guard let (id, a) = Self.answer(line), a.at >= from else { return }
                file.answers[id] = a        // eine Antwort steht oft in mehreren Zeilen, die letzte ist vollständig
            }
            file.answers = file.answers.filter { $0.value.at >= from }
            files[f.path] = file
            // Ein abgezweigter Chat beginnt mit einer Kopie des alten: Jede Antwort zählt nur einmal, und zwar in der älteren Datei.
            for (id, a) in file.answers where a.at <= to && seen.insert(id).inserted { body(a, f.session, f.agent) }
        }
    }

    /// Alle Protokolle, in die seit `since` geschrieben wurde, die ältesten zuerst. Agents haben eigene Dateien neben dem ihres Chats.
    private func recent(since: Date) -> [(path: String, session: String, agent: Bool)] {
        let fm = FileManager.default
        var out: [(path: String, session: String, agent: Bool, born: Date)] = []
        func add(_ path: String, _ session: String, agent: Bool) {
            guard let a = try? fm.attributesOfItem(atPath: path), let changed = a[.modificationDate] as? Date, changed >= since else { return }
            out.append((path, session, agent, a[.creationDate] as? Date ?? changed))
        }
        for project in (try? fm.contentsOfDirectory(atPath: root)) ?? [] {
            for name in (try? fm.contentsOfDirectory(atPath: "\(root)/\(project)")) ?? [] {
                let path = "\(root)/\(project)/\(name)"
                if name.hasSuffix(".jsonl") { add(path, String(name.dropLast(6)), agent: false); continue }
                guard UUID(uuidString: name) != nil, let inside = fm.enumerator(atPath: path + "/subagents") else { continue }
                for case let n as String in inside where n.hasSuffix(".jsonl") { add("\(path)/subagents/\(n)", name, agent: true) }
            }
        }
        return out.sorted { ($0.born, $0.path) < ($1.born, $1.path) }.map { ($0.path, $0.session, $0.agent) }
    }

    private static let clock: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()

    private static func answer(_ line: [String: Any]) -> (String, Answer)? {
        guard line["type"] as? String == "assistant", let m = line["message"] as? [String: Any], let id = m["id"] as? String, let u = m["usage"] as? [String: Any],
              let at = (line["timestamp"] as? String).flatMap(clock.date(from:)) else { return nil }
        return (id, Answer(at: at, cost: cost(u, model: m["model"] as? String ?? ""), side: line["isSidechain"] as? Bool == true))
    }

    static func cost(_ u: [String: Any], model: String) -> Double {
        func n(_ key: String, _ from: [String: Any]) -> Double { (from[key] as? NSNumber)?.doubleValue ?? 0 }
        let p = price(model), written = u["cache_creation"] as? [String: Any]
        let long = written.map { n("ephemeral_1h_input_tokens", $0) } ?? 0, short = max(0, n("cache_creation_input_tokens", u) - long)
        return p.input * (n("input_tokens", u) + 1.25 * short + 2 * long) + p.again * n("cache_read_input_tokens", u) + p.output * n("output_tokens", u)
    }

    /// Dollar je Million Tokens: neu gelesen, noch einmal gelesen, geschrieben. https://platform.claude.com/docs/en/about-claude/pricing (Dezember 2026)
    static func price(_ model: String) -> (input: Double, again: Double, output: Double) {
        guard let r = model.range(of: #"(fable|mythos|opus|sonnet|haiku)-\d+(-\d{1,2}(?!\d))?"#, options: .regularExpression) else { return model.hasPrefix("claude") ? (4, 0.2, 20) : (0, 0, 0) }
        let bits = model[r].split(separator: "-"), version = Double(bits[1])! + (bits.count > 2 ? Double(bits[2])! / 10 : 0)
        switch bits[0] {
        case "fable", "mythos": return version >= 5.2 ? (8, 0.2, 40) : version >= 5.1 ? (10, 0.25, 50) : (10, 1, 50)
        case "opus": return version >= 5.5 ? (4, 0.2, 20) : version >= 4.5 ? (5, 0.5, 25) : (15, 1.5, 75)
        case "sonnet": return version >= 5.5 ? (2, 0.1, 10) : version >= 5 ? (2, 0.2, 10) : (3, 0.3, 15)
        default: return version >= 5.5 ? (0.1, 0.01, 0.5) : (1, 0.1, 5)
        }
    }
}

extension Gauge {
    /// Das Limit wie immer, daneben, wer es verbraucht hat, und die Woche. `share` ist nil, solange noch gelesen wird.
    static func limitParts(_ v: PlanLimit.Value?, _ share: SpendingLog.Share?, now: Date, every: Double = 0, ahead: Double? = nil, calendar: Calendar = .current) -> [Gauge] {
        let say = Language.text, total = Gauge.limit(v, now: now, every: every, ahead: ahead, calendar: calendar), week = Week(v, now: now, calendar: calendar)
        func one(_ label: String, _ n: Int?, _ tint: Tint, old: Bool) -> Gauge {
            Gauge(label: label, value: n.map(say.percent) ?? "–", part: n.map { min(1, Double($0) / 100) }, old: old, tint: tint)
        }
        let points = total.part.flatMap { p in share.map { $0.split(Int((p * 100).rounded())) } }
        let names: [(String, Tint)] = [(say.chat, .clay), (say.agentsLabel, .violet), (say.others, .sky)]
        return [total] + names.enumerated().map { i, x in one(x.0, points?[i], x.1, old: total.old) }
            + [one(say.week, week.part.map { Int(($0 * 100).rounded()) }, .teal, old: week.old)]
    }
}
