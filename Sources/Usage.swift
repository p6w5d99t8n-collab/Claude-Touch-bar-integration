import Foundation
import Security

// Kontext und 5-Stunden-Limit für die große Leiste, Wochenlimit für das kleine Fenster.

/// Eine kleine Anzeige mit Balken: links der Name, rechts der Wert.
struct Gauge: Equatable {
    var label: String
    var value: String
    var part: Double?       // 0…1, nil = unbekannt
    var old = false         // Wert ist nicht mehr frisch
    var mark: Double?       // 0…1: hier fasst Claude Code den Chat von selbst zusammen
    var tint: Tint?         // eigene Farbe; nil = je nach Füllstand
    var ahead: Double?      // so weit käme es bis zum Ende, wenn es so weitergeht; ab 1 reicht es nicht

    static func context(used: Int?, size: Int?, compact: Int? = nil) -> Gauge {
        let say = Language.text
        guard let used else { return Gauge(label: say.context, value: "–", part: nil) }
        guard let size, size > 0 else { return Gauge(label: say.context, value: tokens(used), part: nil) }
        return Gauge(label: say.context, value: tokens(used) + say.outOf + tokens(size), part: min(1, Double(used) / Double(size)),
                     mark: compact.flatMap { $0 > 0 && $0 < size ? Double($0) / Double(size) : nil })
    }

    /// `every`: So oft wird gefragt. Erst wenn eine Antwort deutlich länger ausbleibt, gilt der Wert als alt.
    static func limit(_ v: PlanLimit.Value?, now: Date, every: Double = 0, ahead: Double? = nil, calendar: Calendar = .current) -> Gauge {
        let say = Language.text
        guard let v else { return Gauge(label: say.fiveHours, value: "–", part: nil) }
        let old = now.timeIntervalSince(v.at) > max(20 * 60, every + 5 * 60)
        // Das Fenster ist abgelaufen und beginnt wieder bei null. Ist die Antwort alt, wissen wir nicht, was seitdem war.
        if now >= (v.resets ?? v.at.addingTimeInterval(5 * 3600)) { return Gauge(label: say.fiveHours, value: old ? "–" : say.percent(0), part: old ? nil : 0) }
        let text = say.percent(Int(v.percent.rounded())) + (v.resets.map { say.until(say.clock($0, calendar)) } ?? "")
        return Gauge(label: say.fiveHours, value: text, part: min(1, v.percent / 100), old: old, ahead: old ? nil : ahead)
    }

    static func tokens(_ n: Int) -> String {
        if n >= 999_500 {
            let m = (Double(n) / 100_000).rounded() / 10
            return m == m.rounded() ? "\(Int(m))M" : String(format: "%.1fM", m).replacingOccurrences(of: ".", with: Language.text.decimal)
        }
        return n == 0 ? "0" : "\(max(1, Int((Double(n) / 1000).rounded())))k"
    }
}

/// Ab wann Claude Code einen Chat von selbst zusammenfasst (Auto-Compact). Steht in den Einstellungen von Claude Code:
/// https://code.claude.com/docs/en/settings-reference (autoCompactEnabled, autoCompactWindow, modelSettings).
enum AutoCompact {
    /// So viel Platz lässt Claude Code bis zum Ende des Fensters frei ("Autocompact buffer" in `/context`).
    static let buffer = 33_000

    /// Kleiner geht es nicht: Beim Start zählt weniger als so viel, in den Einstellungen gar nicht.
    static let smallest = 100_000

    /// Wann ein Chat zusammengefasst wird. Die Stelle selbst hängt auch davon ab, wie voll er schon ist.
    struct Rule: Equatable {
        var window: Int?            // nil = das ganze Fenster des Modells
        var isDefault = false       // Vorgabe für das Modell, nicht selbst eingestellt
        var percent: Double?        // schon bei so viel Prozent davon

        /// Anzahl Tokens, bei der zusammengefasst wird.
        func point(used: Int?, size: Int) -> Int? {
            var window = min(size, self.window ?? size)
            // Wer einen Chat fortsetzt, der schon über die Vorgabe hinaus ist, bekommt bis zum nächsten Zusammenfassen das ganze Fenster. Geplante Aufgaben auch:
            // https://code.claude.com/docs/en/model-config#sessions-that-run-past-400k-by-default
            if isDefault, let used, used > window { window = size }
            guard window > 2 * buffer else { return nil }
            return min(window - buffer, percent.map { Int(Double(window) * $0 / 100) } ?? .max)
        }
    }

    /// Diese Schalter gibt man beim Start mit. Sie stehen in keiner Datei, das Hilfsprogramm für die Hooks reicht sie weiter.
    static let switches = ["DISABLE_COMPACT", "DISABLE_AUTO_COMPACT", "CLAUDE_CODE_AUTO_COMPACT_WINDOW", "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE"]

    /// nil = ausgeschaltet oder unbekannt.
    static func rule(model: String, folder: String, launch: [String: String] = [:], home: String = NSHomeDirectory()) -> Rule? {
        let model = model.replacingOccurrences(of: #"\[.*\]$"#, with: "", options: .regularExpression)
        guard !model.isEmpty else { return nil }
        // Die Einstellungen im Ordner des Chats gehen vor.
        var files = [home + "/.claude/settings.json"]
        if folder.hasPrefix("/"), folder != home { files = [folder + "/.claude/settings.local.json", folder + "/.claude/settings.json"] + files }
        let all = files.compactMap { FileManager.default.contents(atPath: $0) }.compactMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        func environment(_ key: String) -> String? { launch[key] ?? all.lazy.compactMap { ($0["env"] as? [String: Any])?[key] }.first.map { "\($0)" } }
        for key in ["DISABLE_COMPACT", "DISABLE_AUTO_COMPACT"] { if let v = environment(key), ["1", "true", "yes", "on"].contains(v.lowercased()) { return nil } }
        if all.lazy.compactMap({ $0["autoCompactEnabled"] as? Bool }).first == false { return nil }

        let percent = environment("CLAUDE_AUTOCOMPACT_PCT_OVERRIDE").flatMap(Double.init).flatMap { (1...100).contains($0) ? $0 : nil }
        let own = all.lazy.compactMap { (($0["modelSettings"] as? [String: Any])?[model] as? [String: Any])?["autoCompactWindow"] ?? $0["autoCompactWindow"] }.first.map { "\($0)" }
        if let n = environment("CLAUDE_CODE_AUTO_COMPACT_WINDOW").flatMap(number) { return Rule(window: max(n, smallest), percent: percent) }
        if let n = own.flatMap(number), n >= smallest { return Rule(window: n, percent: percent) }
        // Mit eigener Prozentangabe gilt sie für das ganze Fenster.
        return Rule(window: percent == nil ? served(model, home: home) : nil, isDefault: true, percent: percent)
    }

    /// "400000", "400k" oder "1m"; "auto" ist keine Zahl.
    static func number(_ s: String) -> Int? {
        let t = s.trimmingCharacters(in: .whitespaces).lowercased(), factor = t.hasSuffix("k") ? 1_000.0 : t.hasSuffix("m") ? 1_000_000 : 1
        guard let n = Double(factor == 1 ? t : String(t.dropLast())), n > 0, n * factor < 1e9 else { return nil }
        return Int(n * factor)
    }

    /// Vorgabe für Modelle ohne eigene Einstellung. Claude Code merkt sie sich in ~/.claude.json; aus der Datei wird nur dieses eine Stück ausgewertet.
    private static func served(_ model: String, home: String) -> Int? {
        guard let d = FileManager.default.contents(atPath: home + "/.claude.json"), let name = d.range(of: Data(#""tengu_glimmering_blanket""#.utf8)),
              let from = d[name.upperBound...].firstIndex(of: UInt8(ascii: "{")) else { return nil }
        var depth = 0
        for i in d[from...].prefix(8_000).indices {
            if d[i] == UInt8(ascii: "{") { depth += 1 } else if d[i] == UInt8(ascii: "}") { depth -= 1 }
            if depth == 0 { return (((try? JSONSerialization.jsonObject(with: d[from...i])) as? [String: Any])?["windows"] as? [String: Any])?[model] as? Int }
        }
        return nil
    }
}

/// Das Wochenlimit.
struct Week: Equatable {
    var part: Double?       // verbraucht, 0…1; nil = unbekannt
    var gone: Double?       // so viel der Woche ist schon um, 0…1
    var until: Int?         // Wochentag, an dem es wieder bei null beginnt; 0 = Sonntag
    var old = false

    init(part: Double? = nil, gone: Double? = nil, until: Int? = nil, old: Bool = false) { self.part = part; self.gone = gone; self.until = until; self.old = old }
    init(_ v: PlanLimit.Value?, now: Date, calendar: Calendar = .current) {
        guard let v, let percent = v.week else { return }
        // In der Woche ändert sich der Wert langsam: erst nach drei Stunden gilt er als alt.
        old = now.timeIntervalSince(v.at) > 3 * 3600
        part = min(1, percent / 100)
        guard let r = v.weekResets else { return }
        if now >= r { part = old ? nil : 0; return }
        gone = max(0, min(1, 1 - r.timeIntervalSince(now) / (7 * 86400)))
        until = calendar.component(.weekday, from: r) - 1
    }
}

/// Liest am Ende des Gesprächsprotokolls, wie viele Tokens zuletzt im Kontext waren. Der Gesprächstext wird nicht ausgewertet.
enum Transcript {
    static let root = NSHomeDirectory() + "/.claude/projects/"

    static func contextTokens(_ path: String, root: String = root) -> Int? {
        guard let p = checked(path, root: root), let f = FileHandle(forReadingAtPath: p) else { return nil }
        defer { try? f.close() }
        guard let end = try? f.seekToEnd() else { return nil }
        // Einzelne Zeilen können groß sein (Bilder): erst wenig lesen, dann bei Bedarf mehr.
        for size in [512 << 10, 4 << 20, 24 << 20] as [UInt64] {
            let from = end > size ? end - size : 0
            guard (try? f.seek(toOffset: from)) != nil, let data = try? f.read(upToCount: Int(end - from)) else { return nil }
            if let n = last(in: data, whole: from == 0) { return n }
            if from == 0 { return nil }
        }
        return nil
    }

    /// Nur Protokolle aus dem Ordner von Claude Code.
    static func checked(_ path: String, root: String = root) -> String? {
        let p = (path as NSString).standardizingPath
        return p.hasPrefix((root as NSString).standardizingPath + "/") && p.hasSuffix(".jsonl") ? p : nil
    }

    /// Das Protokoll einer Sitzung, die sich noch nicht selbst gemeldet hat.
    static func find(_ id: String, root: String = NSHomeDirectory() + "/.claude/projects") -> String? {
        guard UUID(uuidString: id) != nil else { return nil }
        let fm = FileManager.default
        return ((try? fm.contentsOfDirectory(atPath: root)) ?? []).lazy.map { "\(root)/\($0)/\(id).jsonl" }.first(where: fm.fileExists)
    }

    private static let assistant = Data(#""type":"assistant""#.utf8), compacted = Data(#""compact_boundary""#.utf8)

    private static func last(in data: Data, whole: Bool) -> Int? {
        var end = data.endIndex
        while end > data.startIndex {
            let newline = data[..<end].lastIndex(of: 10)
            let start = newline.map { $0 + 1 } ?? data.startIndex
            if newline == nil, !whole { return nil }   // angeschnittene Zeile
            let line = data[start..<end]
            end = newline ?? data.startIndex
            guard line.range(of: assistant) != nil || line.range(of: compacted) != nil,
                  let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], o["isSidechain"] as? Bool != true else { continue }
            if o["subtype"] as? String == "compact_boundary" {
                if let n = (o["compactMetadata"] as? [String: Any])?["postTokens"] as? Int { return n }
            } else if o["type"] as? String == "assistant", let u = (o["message"] as? [String: Any])?["usage"] as? [String: Any] {
                let n = ["input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"].reduce(0) { $0 + (u[$1] as? Int ?? 0) }
                if n > 0 { return n }
            }
        }
        return nil
    }
}

extension PlanLimit.Value {
    /// Die Claude-App speichert nicht, wann die Woche endet: Das bleibt aus der letzten Antwort bekannt, solange es noch stimmt.
    func keepingWeek(of old: PlanLimit.Value?) -> PlanLimit.Value {
        var v = self
        if v.week == nil { v.week = old?.week }
        if v.weekResets == nil, let r = old?.weekResets, r > at { v.weekResets = r }
        return v
    }
}

/// Wie oft nach dem Nutzungslimit gefragt wird. Jede Abfrage kostet gut 3 Sekunden Rechenzeit, und bei sehr vielen lehnt der Server laut
/// https://github.com/anthropics/claude-code/issues/30930 manchmal ab. Deshalb alle 30 Sekunden nur, wenn es sich lohnt.
enum LimitPace: String, CaseIterable {
    case dynamisch, halbe, zwei, fuenf, zehn, fuenfzehn, dreissig, aus
    static let shortest = 30.0
    /// So oft höchstens, nachdem der Server abgelehnt hat.
    static let careful = 120.0

    var minutes: Int? { [.zwei: 2, .fuenf: 5, .zehn: 10, .fuenfzehn: 15, .dreissig: 30][self] }

    /// Sekunden bis zur nächsten Abfrage. `rate`: Prozentpunkte pro Minute; `working`: Claude hat in den letzten 10 Minuten etwas getan; `percent`: So voll ist es schon.
    func seconds(rate: Double?, working: Bool, percent: Double = 0) -> Double {
        if let minutes { return Double(minutes) * 60 }
        if self == .halbe { return working ? Self.shortest : 300 }
        let close = percent >= 90, calm = !working ? 900.0 : close ? 120 : 300
        guard let rate, rate > 0 else { return calm }
        // Etwa bei jedem Prozentpunkt einmal nachsehen, kurz vor Schluss doppelt so oft.
        return min(calm, max(Self.shortest, (close ? 30 : 60) / rate))
    }
}

/// Das 5-Stunden-Limit und das Wochenlimit. Gefragt wird Claude Code selbst mit seinem Befehl `/usage`, in einem eigenen, unsichtbaren Lauf:
/// kein Chat, kein Protokoll, keine Anfrage an ein Modell. Diese App sieht dabei nie Zugangsdaten und geht nicht ins Internet.
/// Suche nach dem Programm nach lamddassds/claude-code-touchbar (MIT, siehe LICENSES/).
final class PlanLimit {
    struct Value: Equatable, Codable { var percent: Double; var resets: Date?; var at: Date; var week: Double? = nil; var weekResets: Date? = nil }

    /// Nur auf dem Hauptthread benutzen.
    private(set) var value: Value?
    private(set) var asked = Date.distantPast
    private(set) var failures = 0
    private(set) var busy = false
    /// Die Messwerte der letzten 50 Minuten. Sie liegen auch in einer Datei: Sonst gäbe es nach jedem Neustart 20 Minuten lang keine Schätzung.
    private(set) var seen: [Value]
    private static let kept = 50 * 60.0
    private let file: String

    init(file: String = Paths.base + "/limit.json", now: Date = Date()) {
        self.file = file
        let old = FileManager.default.contents(atPath: file).flatMap { try? JSONDecoder().decode([Value].self, from: $0) } ?? []
        seen = old.filter { (0...Self.kept).contains(now.timeIntervalSince($0.at)) && $0.percent >= 0 }.sorted { $0.at < $1.at }
    }

    func take(_ new: [Value], now: Date = Date()) {
        var fresh = false
        for v in new where v.at > value?.at ?? .distantPast {
            value = v.keepingWeek(of: value)
            if !seen.contains(where: { $0.at == v.at }) { seen.append(v); fresh = true }
        }
        seen.removeAll { now.timeIntervalSince($0.at) > Self.kept }
        if fresh, let d = try? JSONEncoder().encode(seen) { try? d.write(to: URL(fileURLWithPath: file), options: .atomic) }
    }
    /// So schnell steigt das 5-Stunden-Limit gerade, in Prozentpunkten pro Minute; nil = noch unbekannt.
    var rate: Double? { Self.rate(seen) }
    static func rate(_ seen: [Value]) -> Double? {
        // Gemeldet werden nur ganze Prozent: Erst über ein paar Minuten ergibt das ein ruhiges Tempo.
        guard let new = seen.last, let old = seen.last(where: { new.at.timeIntervalSince($0.at) >= 240 }) ?? seen.first(where: { new.at.timeIntervalSince($0.at) >= 90 }), new.percent >= old.percent else { return nil }
        return (new.percent - old.percent) / (new.at.timeIntervalSince(old.at) / 60)
    }
    /// So voll wäre das 5-Stunden-Limit am Ende des Fensters, 1 = ganz leer gebraucht; nil = noch nicht abzuschätzen.
    var ahead: Double? { value.flatMap { Self.ahead($0, seen) } }
    /// Gerechnet wird mit dem Tempo der letzten 40 Minuten. An 86 früheren Fenstern traf das besser als der Durchschnitt seit Beginn,
    /// und in der ersten Stunde lag jede Schätzung weit daneben.
    static func ahead(_ v: Value, _ seen: [Value]) -> Double? {
        guard let end = v.resets, case let left = end.timeIntervalSince(v.at), left > 0, left <= 4 * 3600,
              let old = seen.first(where: { (1200...2400).contains(v.at.timeIntervalSince($0.at)) && $0.at >= end.addingTimeInterval(-5 * 3600) }), v.percent >= old.percent else { return nil }
        return (v.percent + (v.percent - old.percent) / v.at.timeIntervalSince(old.at) * left) / 100
    }
    private let queue = DispatchQueue(label: "touchpet.limit", qos: .utility)
    private var trust = Trust()     // nur auf `queue`

    private var refused = Date.distantPast
    func wait(_ age: Double) -> Double { Self.wait(age, failures: failures, since: Date().timeIntervalSince(refused)) }
    /// Nach Fehlern wird seltener gefragt, und auch danach bleibt es eine Stunde lang ruhiger, damit der Server nicht gleich wieder ablehnt.
    static func wait(_ age: Double, failures: Int, since: Double) -> Double {
        let age = since < 3600 ? max(age, LimitPace.careful) : age
        return failures < 2 ? age : max(age, min(3600, 150 * pow(2, Double(failures))))
    }

    /// Fragt nach, wenn die letzte Antwort älter als `age` Sekunden ist. `now`: Du hast selbst auf "Jetzt" gedrückt.
    func refresh(olderThan age: Double, ask: Bool, now: Bool = false, then done: @escaping () -> Void) {
        guard !busy, Date().timeIntervalSince(asked) > (now ? 10 : wait(age)) else { return }
        busy = true
        asked = Date()
        queue.async { [self] in
            let fresh = ask ? askClaudeCode() : nil, saved = Self.savedByApp()
            DispatchQueue.main.async {
                self.busy = false
                self.failures = !ask || fresh != nil ? 0 : self.failures + 1
                if self.failures > 0 { self.refused = Date() }
                self.take([saved, fresh].compactMap { $0 })
                done()
            }
        }
    }

    // MARK: Claude Code fragen

    private func askClaudeCode() -> Value? {
        guard let tool = findClaudeCode() else { return nil }
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: tool)
        // Ohne Speichern, ohne Hooks, Einstellungen, Plugins und Zusatzdienste: schnell und ohne Nebenwirkungen.
        p.arguments = ["-p", "/usage", "--no-session-persistence", "--strict-mcp-config", "--setting-sources", "", "--no-chrome",
                       "--settings", #"{"disableAllHooks":true}"#, "--output-format", "text"]
        p.environment = ["HOME": NSHomeDirectory(), "USER": NSUserName(), "PATH": "/usr/bin:/bin", "TMPDIR": NSTemporaryDirectory(), "LANG": "en_US.UTF-8"]
        p.currentDirectoryURL = URL(fileURLWithPath: Paths.base)
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        p.qualityOfService = .utility
        guard (try? p.run()) != nil else { return nil }
        let stop = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 45, execute: stop)
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        stop.cancel()
        guard p.terminationStatus == 0 else { return nil }
        return Self.parse(String(decoding: data.prefix(20_000), as: UTF8.self), at: Date())
    }

    /// "Current session: 29% used · 1h 11m of 5h · resets Dec 22 at 3:10pm (Europe/Berlin)"
    static func parse(_ text: String, at now: Date) -> Value? {
        let lines = text.split(separator: "\n").map(String.init)
        guard let session = lines.first(where: { $0.hasPrefix("Current session:") }) else { return nil }
        func groups(_ pattern: String, in line: String) -> [String]? {
            guard let r = try? NSRegularExpression(pattern: pattern), let m = r.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: line).map { String(line[$0]) } ?? "" }
        }
        func used(_ line: String) -> Double? { groups(#"(\d+(?:\.\d+)?)% used"#, in: line).flatMap { Double($0[0]) } }
        guard let percent = used(session) else { return nil }
        var resets: Date?
        if let g = groups(#"resets .*?(\d{1,2})(?::(\d{2}))?(am|pm) \(([^)]+)\)"#, in: session), let zone = TimeZone(identifier: g[3]), let h = Int(g[0]) {
            // Das Fenster dauert 5 Stunden: gemeint ist die nächste passende Uhrzeit.
            var c = Calendar(identifier: .gregorian)
            c.timeZone = zone
            let next = c.nextDate(after: now, matching: DateComponents(hour: h % 12 + (g[2] == "pm" ? 12 : 0), minute: Int(g[1]) ?? 0, second: 0), matchingPolicy: .nextTime)
            if let next, next.timeIntervalSince(now) <= 5 * 3600 + 120 { resets = next }
        }
        var v = Value(percent: percent, resets: resets, at: now)
        // "Current week (all models): 13% used · day 2 of 7 · resets Dec 28 at 1am (Europe/Berlin)"; Zeilen für einzelne Modelle zählen nicht.
        if let week = lines.first(where: { $0.hasPrefix("Current week (all models):") || $0.hasPrefix("Current week:") }) {
            v.week = used(week)
            let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
            if let g = groups(#"resets ([A-Z][a-z]{2})[a-z]* (\d{1,2})\D*? (\d{1,2})(?::(\d{2}))?(am|pm) \(([^)]+)\)"#, in: week), let m = months.firstIndex(of: g[0]),
               let zone = TimeZone(identifier: g[5]), let day = Int(g[1]), let h = Int(g[2]) {
                var c = Calendar(identifier: .gregorian)
                c.timeZone = zone
                let next = c.nextDate(after: now, matching: DateComponents(month: m + 1, day: day, hour: h % 12 + (g[4] == "pm" ? 12 : 0), minute: Int(g[3]) ?? 0, second: 0), matchingPolicy: .nextTime)
                if let next, next.timeIntervalSince(now) <= 7 * 86400 + 7200 { v.weekResets = next }
            }
        }
        return v
    }

    /// Das mit der Claude-App gelieferte Claude Code (neueste Version), sonst eine eigene Installation.
    private func findClaudeCode() -> String? {
        let fm = FileManager.default, base = NSHomeDirectory() + "/Library/Application Support/Claude/claude-code"
        func numbers(_ s: String) -> [Int] { s.split(separator: ".").compactMap { Int($0) } }
        var all: [String] = []
        for v in ((try? fm.contentsOfDirectory(atPath: base)) ?? []).sorted(by: { numbers($1).lexicographicallyPrecedes(numbers($0)) }) {
            for h in (try? fm.contentsOfDirectory(atPath: base + "/" + v)) ?? [] { all.append("\(base)/\(v)/\(h)/claude.app/Contents/MacOS/claude") }
        }
        all += [NSHomeDirectory() + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
        for path in all where fm.isExecutableFile(atPath: path) {
            let real = (path as NSString).resolvingSymlinksInPath
            if trust.allows(real) { return real }
        }
        return nil
    }

    /// Die Unterschrift zu prüfen kostet mehrere Sekunden Rechenzeit. Deshalb gilt das Ergebnis, solange die Datei nachweislich dieselbe ist.
    struct Trust {
        /// Das Änderungsdatum allein genügt nicht, denn das kann jedes Programm zurückstellen. `changed` setzt nur das System,
        /// bei jedem Schreiben, Umbenennen und Ersetzen.
        struct Stamp: Equatable {
            var path: String, device: dev_t, number: ino_t, size: off_t, changed: Int, nanoseconds: Int
            init?(_ path: String) {
                var s = stat()
                guard stat(path, &s) == 0 else { return nil }
                self.path = path; device = s.st_dev; number = s.st_ino; size = s.st_size
                changed = s.st_ctimespec.tv_sec; nanoseconds = s.st_ctimespec.tv_nsec
            }
        }
        private var known: Stamp?

        mutating func allows(_ path: String, signed: (String) -> Bool = PlanLimit.signedByAnthropic) -> Bool {
            guard let before = Stamp(path) else { return false }
            if known == before { return true }
            // Auch während der Prüfung darf sie niemand ausgetauscht haben.
            guard signed(path), Stamp(path) == before else { return false }
            known = before
            return true
        }
    }

    /// Nur ein unverändertes, von Anthropic signiertes Claude Code wird gestartet.
    static func signedByAnthropic(_ path: String) -> Bool {
        var code: SecStaticCode?, rule: SecRequirement?
        let text = #"anchor apple generic and identifier "com.anthropic.claude-code" and certificate leaf[subject.OU] = "Q6L2SF6YDW""#
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code,
              SecRequirementCreateWithString(text as CFString, [], &rule) == errSecSuccess, let rule else { return false }
        return SecStaticCodeCheckValidity(code, [], rule) == errSecSuccess
    }

    // MARK: Was die Claude-App zuletzt gespeichert hat

    static func savedByApp(_ path: String = NSHomeDirectory() + "/Library/Application Support/Claude/plan-usage-history.json") -> Value? {
        guard let d = FileManager.default.contents(atPath: path), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let s = (o["samples"] as? [[String: Any]])?.last, let t = (s["t"] as? NSNumber)?.doubleValue,
              let u = s["u"] as? [String: Any], let p = (u["fh"] as? NSNumber)?.doubleValue else { return nil }
        return Value(percent: p, resets: nil, at: Date(timeIntervalSince1970: t / 1000), week: (u["sd"] as? NSNumber)?.doubleValue)
    }
}
