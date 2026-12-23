import Foundation

// Die Karte nach einer längeren Antwort: was in dieser Zeit zusammengekommen ist.

/// Ein Name und darunter ein kurzer Wert, manchmal in zwei Farben.
struct Fact: Equatable {
    enum Ink { case plain, good, bad, gold }
    struct Part: Equatable { var text: String; var ink = Ink.plain }
    var label: String
    var parts: [Part]
    init(_ label: String, _ parts: [Part]) { self.label = label; self.parts = parts }
    init(_ label: String, _ text: String, _ ink: Ink = .plain) { self.init(label, [Part(text: text, ink: ink)]) }
}

struct Card: Equatable {
    var title: String
    var facts: [Fact]

    /// So lange ist die Karte zu sehen.
    static let time = 6.0
    /// Nach einer schnellen Antwort lohnt sie nicht.
    static let least = 20.0

    /// Von wann bis wann sie in diesem Chat zu sehen ist. Erst darf "antwortet" ausreden.
    static func span(_ s: Session) -> (from: Date, to: Date)? {
        guard s.activity == .done, let begin = s.workStart, s.since.timeIntervalSince(begin) >= least else { return nil }
        let from = max(s.since, s.momentEnd)
        return (from, from.addingTimeInterval(time))
    }

    /// `limit`: um so viele Prozentpunkte ist das 5-Stunden-Limit in dieser Zeit gestiegen.
    static func of(_ s: Session, limit: Int?, now: Date) -> Card? {
        guard let span = span(s), now >= span.from, now < span.to, s.leftover(now) == nil else { return nil }
        let say = Language.text, t = s.tally
        var facts: [Fact] = []
        if !t.files.isEmpty { facts.append(Fact(say.files, count(t.files.count))) }
        if t.plus + t.minus > 0 { facts.append(Fact(say.lines, [.init(text: "+" + count(t.plus), ink: .good), .init(text: "−" + count(t.minus), ink: .bad)].filter { $0.text.dropFirst() != "0" })) }
        if let n = t.tests { facts.append(n.failed > 0 ? Fact(say.tests, count(n.failed) + " ✗", .bad) : Fact(say.tests, count(n.passed) + " ✓", .good)) }
        if let limit, limit >= 1 { facts.append(Fact(say.limitWord, "+" + say.percent(limit), .gold)) }
        guard !facts.isEmpty else { return nil }
        return Card(title: say.doneAfter(Words.duration(s.since.timeIntervalSince(s.workStart!))), facts: facts)
    }

    static func count(_ n: Int) -> String { n < 10_000 ? "\(n)" : Gauge.tokens(n) }

    /// Anstieg zwischen zwei Ständen desselben 5-Stunden-Fensters. Was zu lange vor dem Anfang oder vor dem Ende gemessen wurde, zählt nicht.
    /// Macht Claude Pause, wird nur alle 15 Minuten nachgesehen.
    static func rise(from a: PlanLimit.Value?, to b: PlanLimit.Value?, begin: Date, end: Date) -> Int? {
        guard let a, let b, let r = a.resets, let q = b.resets, abs(r.timeIntervalSince(q)) < 120, begin.timeIntervalSince(a.at) < 1000, end.timeIntervalSince(b.at) < 60 else { return nil }
        let n = Int(b.percent.rounded()) - Int(a.percent.rounded())
        return n >= 1 ? n : nil
    }
}

/// Zählt während einer Antwort mit. Gemerkt werden nur Pfade und Anzahlen, nie der Inhalt.
struct Tally: Equatable {
    private(set) var files: Set<String> = []
    private(set) var plus = 0, minus = 0
    private(set) var tests: TestCount?          // der letzte Durchlauf

    mutating func add(_ tool: String, _ input: [String: Any], _ answer: Any?, cwd: String) {
        let a = answer as? [String: Any] ?? [:]
        switch tool {
        case "Edit", "MultiEdit", "Write", "NotebookEdit":
            guard let path = input["file_path"] as? String ?? input["notebook_path"] as? String, touch(path, cwd) else { return }
            let patch = (a["structuredPatch"] as? [[String: Any]] ?? []).flatMap { $0["lines"] as? [String] ?? [] }
            for l in patch { if l.hasPrefix("+") { plus += 1 } else if l.hasPrefix("-") { minus += 1 } }
            if patch.isEmpty, a["type"] as? String == "create", let text = a["content"] as? String { plus += text.split(separator: "\n", omittingEmptySubsequences: false).count - (text.hasSuffix("\n") ? 1 : 0) }
        case "Bash", "PowerShell":
            // Was ein Befehl an Dateien geändert hat, meldet Claude Code manchmal mit.
            if let d = a["bashEditDiff"] as? [String: Any] {
                let changed = d["changedFiles"] as? [String] ?? [], lines = d["changedLines"] as? [[String: Any]] ?? []
                for (i, path) in changed.enumerated() where touch(path, cwd) && lines.count == changed.count {
                    plus += lines[i]["added"] as? Int ?? 0
                    minus += lines[i]["removed"] as? Int ?? 0
                }
                for path in d["createdFiles"] as? [String] ?? [] { _ = touch(path, cwd) }
            }
            if let out = a["stdout"] as? String { test(input, out + "\n" + (a["stderr"] as? String ?? "")) }
        default: break
        }
    }

    /// Schlagen Tests fehl, endet der Befehl mit einem Fehler, und die Ausgabe steht darin.
    mutating func failed(_ input: [String: Any], _ error: String) { test(input, error, broken: true) }

    private mutating func test(_ input: [String: Any], _ output: String, broken: Bool = false) {
        guard let c = input["command"] as? String else { return }
        let real = Classify.command(c) == .testet
        guard real || Classify.command(c, about: input["description"] as? String ?? "") == .testet else { return }
        // Bricht ein Lauf ab, bevor er zählt, gilt auch die alte Zahl nicht mehr. Hinter "| tail" sieht er dabei aus wie gelungen.
        if let n = TestCount(output) { tests = n } else if real || broken { tests = nil }
    }

    /// Dateien zum Wegwerfen zählen nicht.
    private mutating func touch(_ path: String, _ cwd: String) -> Bool {
        let p = ((path.hasPrefix("/") ? path : cwd + "/" + path) as NSString).standardizingPath
        guard !["/tmp/", "/private/tmp/", "/var/folders/", "/private/var/folders/"].contains(where: p.hasPrefix) else { return false }
        files.insert(p)
        return true
    }
}

/// Liest aus der Ausgabe eines Testlaufs, wie viele Tests bestanden und wie viele nicht.
struct TestCount: Equatable {
    var passed: Int, failed: Int

    init(passed: Int, failed: Int) { self.passed = passed; self.failed = failed }

    /// nil, wenn in den letzten Zeilen keine Zahlen in einer bekannten Form stehen.
    init?(_ output: String) {
        var sum = (passed: 0, failed: 0), found = false, last: [String: (Int, Int)] = [:], ran: Int?
        for l in output.suffix(40_000).split(whereSeparator: \.isNewline).suffix(500) where l.utf8.count < 400 {
            let line = l.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
            guard line.contains(where: \.isNumber) || line.contains("--- ") else { continue }
            func n(_ p: String) -> [Int?]? { Self.numbers(p, line) }
            func add(_ p: Int?, _ f: Int?) { sum.passed += p ?? 0; sum.failed += f ?? 0; found = true }
            // Hier zählt nur die letzte Zeile, weil davor Zwischenstände stehen.
            if let m = n(#"Executed (\d+) tests?, with (?:\d+ tests? skipped and )?(\d+) failures?"#) { let f = min(m[0]!, m[1]!); last["xctest"] = (m[0]! - f, f); continue }     // ein Test kann mehrmals scheitern
            if let m = n(#"Tests run: (\d+), Failures: (\d+), Errors: (\d+)"#) { let f = m[1]! + m[2]!; last["maven"] = (m[0]! - f, f); continue }
            if let m = n(#"Test run with (\d+) tests?.* (?:passed|failed) after .*?(?: with (\d+) issues?)?\.?$"#) { let f = min(m[0]!, m[1] ?? 0); add(m[0]! - f, f); continue }
            if let m = n(#"(\d+) examples?, (\d+) failures?"#) { add(m[0]! - m[1]!, m[1]!); continue }
            if let m = n(#"Failed:\s+(\d+), Passed:\s+(\d+)"#) { add(m[1], m[0]); continue }
            if let m = n(#"^OK \((\d+) tests?, "#) { add(m[0], 0); continue }
            if let m = n(#"^Tests: (\d+), Assertions: \d+(?:, Errors: (\d+))?(?:, Failures: (\d+))?"#) { let f = (m[1] ?? 0) + (m[2] ?? 0); add(m[0]! - f, f); continue }
            if let m = n(#"^(?:#|ℹ) pass (\d+)"#) { add(m[0], 0); continue }
            if let m = n(#"^(?:#|ℹ) fail (\d+)"#) { add(0, m[0]); continue }
            // unittest: erst die Anzahl, eine Zeile später das Ergebnis
            if let m = n(#"^Ran (\d+) tests? in "#) { ran = m[0]; continue }
            if let r = ran, let m = n(#"^FAILED \((?:failures=(\d+))?(?:, )?(?:errors=(\d+))?"#) { let f = (m[0] ?? 0) + (m[1] ?? 0); add(r - f, f); ran = nil; continue }
            if line.range(of: #"^\s*--- (PASS|FAIL): "#, options: .regularExpression) != nil { line.contains("--- PASS") ? add(1, 0) : add(0, 1); continue }
            if let m = n(#"(\d+) (?:von|of) (\d+) (?:Prüfungen|Tests|tests|checks) (?:fehlgeschlagen|failed)"#) { add(m[1]! - m[0]!, m[0]); continue }
            if let m = n(#"(\d+) (?:Prüfungen|Tests|tests?|checks?|specs?) (?:bestanden|passed)"#) { add(m[0], 0); continue }
            // jest, vitest, pytest, playwright, mocha, cargo: "2 failed, 214 passed". Ganze Dateien zählen nicht mit.
            guard line.range(of: #"^\s*(Test Suites|Test Files|Snapshots)\b"#, options: .regularExpression) == nil else { continue }
            let p = n(#"(?<![\w.])(\d+) (?:passed|passing)\b"#), f = n(#"(?<![\w.])(\d+) (?:failed|failing)\b"#)
            if p != nil || f != nil { add(p?[0], f?[0]) }
        }
        if let ran { sum.passed += ran; found = true }
        for v in last.values { sum.passed += v.0; sum.failed += v.1; found = true }
        guard found, sum.passed + sum.failed > 0, sum.passed >= 0 else { return nil }
        self.init(passed: sum.passed, failed: sum.failed)
    }

    private static var known: [String: NSRegularExpression] = [:]
    /// Die Zahlen aus den Klammern des Musters; nil, wenn es nicht passt.
    private static func numbers(_ pattern: String, _ s: String) -> [Int?]? {
        let r = known[pattern] ?? (try! NSRegularExpression(pattern: pattern))
        known[pattern] = r
        guard let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        let all = (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { Int(s[$0].prefix(9)) ?? 0 } }
        return all.first! == nil && !pattern.hasPrefix("^FAILED") ? nil : all
    }
}
