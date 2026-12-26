import Cocoa

// Prüft Logik, Verbindung und Aussehen ohne echte Touch Bar.   Aufruf: scripts/test.sh

var failures = 0, count = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    count += 1
    if !ok { failures += 1; print("FEHLER Zeile \(line): \(what)") }
}
func json(_ d: Data?) -> NSDictionary? { d.flatMap { try? JSONSerialization.jsonObject(with: $0) as? NSDictionary } }

final class Reply { var called = 0; var data: Data?; lazy var f: (Data?) -> Void = { self.called += 1; self.data = $0 } }

func event(_ name: String, _ sid: String = "s1", tool: String? = nil, input: [String: Any]? = nil, agent: String? = nil, extra: [String: Any] = [:]) -> [String: Any] {
    var e: [String: Any] = ["hook_event_name": name, "session_id": sid, "cwd": "/Users/x/Projekte/Wetterstation"]
    if let tool { e["tool_name"] = tool }
    if let input { e["tool_input"] = input }
    if let agent { e["agent_id"] = agent }
    return e.merging(extra) { $1 }
}

func q(_ text: String, _ options: [String], multi: Bool = false) -> [String: Any] {
    ["question": text, "header": "H", "multiSelect": multi, "options": options.map { ["label": $0, "description": "d"] }]
}

func logic() {
    var t = Date(timeIntervalSince1970: 1_000_000)
    let s = Store()
    s.now = { t }
    func send(_ e: [String: Any]) -> (Ask?, Reply) { let r = Reply(); return (s.handle(e, app: "com.x", reply: r.f), r) }

    // Ablauf einer Antwort
    let r = send(event("UserPromptSubmit")).1
    check(r.called == 1 && r.data == nil, "Statusmeldungen bekommen sofort eine leere Antwort")
    check(s.sessions["s1"]?.activity == .thinking, "denkt nach dem Absenden")
    _ = send(event("PreToolUse", tool: "Read", input: ["file_path": "/a/b/Liste.swift"]))
    check(s.sessions["s1"]!.reaction(t) == .losGehts, "legt erst los")
    t += 2
    check(s.sessions["s1"]!.reaction(t) == .liest, "liest")
    t += 90
    let long = Words.long(s.sessions["s1"]!, .liest, now: t)
    check(long == "liest Liste.swift · 1 min", "Langtext: " + long)
    _ = send(event("PostToolUse", tool: "Read", input: ["file_path": "/a/b/Liste.swift"]))
    check(s.sessions["s1"]?.activity == .thinking, "nach dem Werkzeug wieder denken")
    _ = send(event("Stop"))
    check(s.sessions["s1"]?.activity == .done, "fertig")
    _ = send(event("PreToolUse", tool: "Bash", input: ["command": "ls"], agent: "a1"))
    check(s.sessions["s1"]?.activity == .done, "Helfer im Hintergrund ändern 'fertig' nicht")
    s.markSeen("s1")
    check(s.sessions["s1"]?.activity == .idle, "gesehen")

    // Abbruch: sofort bereit, offene Anfragen weg
    _ = send(event("UserPromptSubmit"))
    let (a1, r1) = send(event("PermissionRequest", tool: "Bash", input: ["command": "npm test"]))
    check(a1 != nil && r1.called == 0 && s.sessions["s1"]?.activity == .waiting, "Anfrage bleibt offen")
    _ = send(event("Interrupt"))
    check(r1.called == 1 && r1.data == nil && s.asks.isEmpty && s.sessions["s1"]?.activity == .idle, "Abbruch räumt auf")

    // Erlauben, und zwar genau einmal
    let (a2, r2) = send(event("PermissionRequest", tool: "Bash", input: ["command": "npm test", "description": "Tests"]))
    s.allow(a2!); s.allow(a2!); s.deny(a2!)
    let want: NSDictionary = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": ["behavior": "allow"]]]
    check(r2.called == 1 && json(r2.data) == want, "Erlauben")

    // Kein Erlauben ohne vollständige Angaben
    for (tool, input) in [("Edit", ["file_path": "/a", "old_string": "x", "new_string": "y"]),
                          ("Bash", ["command": "ls", "dangerouslyDisableSandbox": true]),
                          ("mcp__x__y", ["a": 1])] as [(String, [String: Any])] {
        let (a, r) = send(event("PermissionRequest", tool: tool, input: input))
        s.allow(a!)
        check(r.called == 0, "\(tool) darf nicht per Taste erlaubt werden")
        s.deny(a!)
        check(((json(r.data)?["hookSpecificOutput"] as? NSDictionary)?["decision"] as? NSDictionary)?["behavior"] as? String == "deny", "Ablehnen")
    }

    // Fragen
    let questions = [q("Welche Farbe?", ["Rot (Recommended)", "Blau"]), q("Was noch?", ["A", "B", "C"], multi: true)]
    let (a3, r3) = send(event("PermissionRequest", tool: "AskUserQuestion", input: ["questions": questions, "metadata": ["k": "v"]]))
    s.answer(a3!, choices: [[0]]); s.answer(a3!, choices: [[0, 1], [0]]); s.answer(a3!, choices: [[5], [0]]); s.answer(a3!, choices: [[], [0]])
    check(r3.called == 0, "ungültige Antworten werden nicht gesendet")
    s.answer(a3!, choices: [[0], [2, 0]])
    let dec = (json(r3.data)?["hookSpecificOutput"] as? NSDictionary)?["decision"] as? NSDictionary
    let upd = dec?["updatedInput"] as? NSDictionary
    check(dec?["behavior"] as? String == "allow" && upd?["answers"] as? NSDictionary == ["Welche Farbe?": "Rot (Recommended)", "Was noch?": "A, C"], "Antworten im Original")
    check(upd?["questions"] as? NSArray == questions as NSArray && upd?["metadata"] != nil, "ursprüngliche Eingabe bleibt erhalten")

    // In Claude beantwortet: die Anfrage verschwindet
    let (_, r4) = send(event("PermissionRequest", tool: "AskUserQuestion", input: ["questions": questions]))
    _ = send(event("PostToolUse", tool: "AskUserQuestion", input: ["questions": questions, "answers": ["Welche Farbe?": "Blau"]]))
    check(r4.called == 1 && r4.data == nil && s.asks.isEmpty, "in Claude beantwortet")
    // Gleichzeitige Werkzeuge: Es zeigt, was noch läuft
    let p = Store(); p.now = { t }
    func pre(_ id: String, _ tool: String, _ input: [String: Any], _ name: String = "PreToolUse", agent: String? = nil) { t += 0.1; p.handle(event(name, tool: tool, input: input, agent: agent, extra: ["tool_use_id": id]), app: "-") { _ in } }
    p.handle(event("UserPromptSubmit"), app: "-") { _ in }; t += 2
    pre("1", "Bash", ["command": "npm test"]); pre("2", "Read", ["file_path": "/a.png"])
    check(p.sessions["s1"]!.reaction(t) == .betrachtet, "neuestes Werkzeug")
    pre("2", "Read", ["file_path": "/a.png"], "PostToolUse")
    check(p.sessions["s1"]!.reaction(t) == .testet, "das andere läuft noch")
    t += 150; check(p.sessions["s1"]!.reaction(t) == .testet && Words.long(p.sessions["s1"]!, .testet, now: t).hasPrefix("führt Tests aus, dauert etwas"), "lange Tests bleiben Tests"); t += 600; check(p.sessions["s1"]!.reaction(t) == .testet, "auch nach 12 Minuten")
    pre("1", "Bash", ["command": "npm test"], "PostToolUseFailure")
    check(p.sessions["s1"]!.reaction(t) == .hoppla, "hoppla"); t += 3; check(p.sessions["s1"]!.reaction(t) == .denkt, "danach denken")
    t += 15; check(p.sessions["s1"]!.reaction(t) == .denkt, "ohne hohe Denkstufe noch nicht grübeln"); t += 20; check(p.sessions["s1"]!.reaction(t) == .tueftelt, "tüftelt")
    p.handle(event("UserPromptSubmit", extra: ["effort": ["level": "xhigh"]]), app: "-") { _ in }
    t += 15; check(p.sessions["s1"]!.reaction(t) == .gruebelt, "grübelt"); t += 300; check(p.sessions["s1"]!.reaction(t) == .tueftelt, "tüftelt nach langem Grübeln")
    pre("h1", "Bash", ["command": "ls"], "PostToolUseFailure"); t += 0.1; pre("h2", "Bash", ["command": "npm test"])
    check(p.sessions["s1"]!.reaction(t) == .hoppla, "Stolperer bleibt kurz sichtbar"); t += 1.3
    check(p.sessions["s1"]!.reaction(t) == .testet, "dann zählt die neue Arbeit"); pre("h2", "Bash", ["command": "npm test"], "PostToolUse")
    // Denken und Schreiben unterscheiden: erst wenn die Sitzung ganze Antworten meldet
    p.handle(event("MessageDisplay"), app: "-") { _ in }; t += 3
    check(p.sessions["s1"]!.reaction(t) == .denkt, "alte Claude-Version: MessageDisplay allein zählt nicht")
    pre("w1", "Bash", ["command": "ls"]); pre("w1", "Bash", ["command": "ls"], "PostToolUse"); t += 1
    check(p.sessions["s1"]!.reaction(t) == .denkt, "ohne PostToolBatch bleibt es beim Denken")
    p.handle(event("PostToolBatch"), app: "-") { _ in }; t += 1
    check(p.sessions["s1"]!.reaction(t) == .denkt, "nach der ganzen Antwort: denken")
    p.handle(event("MessageDisplay"), app: "-") { _ in }
    check(p.sessions["s1"]!.reaction(t.addingTimeInterval(0.2)) == .antwortet, "Sprechblase, sobald der Text da ist"); t += 3
    check(p.sessions["s1"]!.reaction(t) == .tippt, "Text fertig, schreibt weiter")
    p.handle(event("MessageDisplay", agent: "h9"), app: "-") { _ in }
    pre("w2", "Bash", ["command": "npm test"]); p.handle(event("MessageDisplay"), app: "-") { _ in }
    check(p.sessions["s1"]!.reaction(t) == .testet, "verspätete Meldung stört das Werkzeug nicht")
    p.handle(event("PostToolBatch", agent: "h9"), app: "-") { _ in }
    pre("w2", "Bash", ["command": "npm test"], "PostToolUse"); t += 60
    check(p.sessions["s1"]!.reaction(t) == .tippt, "Lücke in derselben Antwort: schreibt, auch lange")
    p.handle(event("PostToolBatch"), app: "-") { _ in }
    check(p.sessions["s1"]!.reaction(t) == .denkt, "danach denken")
    p.handle(event("PreCompact"), app: "-") { _ in }; p.handle(event("PostCompact"), app: "-") { _ in }; t += 2
    check(p.sessions["s1"]!.reaction(t) == .denkt, "nach dem Zusammenfassen: denken")
    pre("d1", "Bash", ["command": "rm x"]); pre("d1", "Bash", ["command": "rm x"], "PermissionDenied"); t += 4
    check(p.sessions["s1"]!.reaction(t) == .denkt, "nach dem Ablehnen: denken")
    pre("3", "Agent", [:]); p.handle(event("SubagentStart", agent: "h1"), app: "-") { _ in }; p.handle(event("SubagentStart", agent: "h2"), app: "-") { _ in }
    pre("4", "Read", ["file_path": "/b"], agent: "h1")
    check(p.sessions["s1"]!.reaction(t) == .delegiert && Words.long(p.sessions["s1"]!, .delegiert, now: t).hasPrefix("lässt 2 Agents arbeiten"), "Team")
    pre("4", "Read", ["file_path": "/b"], "PostToolUse", agent: "h1")
    check(p.sessions["s1"]!.reaction(t) == .delegiert, "Team bleibt")
    for h in ["h1", "h2"] { p.handle(event("SubagentStop", agent: h), app: "-") { _ in } }
    p.handle(event("Stop"), app: "-") { _ in }
    check(p.sessions["s1"]!.reaction(t) == .geschafft, "nach langer Arbeit: geschafft")
    p.handle(event("StopFailure", extra: ["error": "rate_limit"]), app: "-") { _ in }
    check(p.sessions["s1"]!.reaction(t) == .limit, "Limit")
    check(Classify.failure("max_output_tokens") == .fehler && Classify.failure("billing_error") == .fehler, "kein falsches Limit")
    p.handle(event("Interrupt"), app: "-") { _ in }
    check(p.sessions["s1"]!.reaction(t) == .gestoppt, "gestoppt"); t += 5; check(p.sessions["s1"]!.reaction(t) == .bereit, "wieder bereit")
    let ask = p.handle(event("PermissionRequest", tool: "Bash", input: ["command": "x"]), app: "-") { _ in }!
    check(p.sessions["s1"]!.reaction(t) == .darfIch, "darf ich"); t += 100; check(p.sessions["s1"]!.reaction(t) == .ungeduldig, "ungeduldig"); t += 300; check(p.sessions["s1"]!.reaction(t) == .huhu, "huhu")
    p.deny(ask); check(p.sessions["s1"]!.reaction(t) == .abgelehnt, "na gut")
    p.handle(event("PreCompact"), app: "-") { _ in }; t += 3; check(p.sessions["s1"]!.reaction(t) == .verdichtet, "sortiert")

    // Kontext aus den Hook-Meldungen: Helfer haben ein eigenes Fenster und zählen nicht mit
    p.handle(event("PreToolUse", tool: "Read", input: [:], extra: ["transcript_path": "/t/s1.jsonl", "context_window": ["context_window_size": 1_000_000]]), app: "-") { _ in }
    p.handle(event("PreToolUse", tool: "Read", input: [:], agent: "h1", extra: ["transcript_path": "/t/h1.jsonl", "context_window": ["context_window_size": 200_000]]), app: "-") { _ in }
    p.setContext("s1", 268_000); p.setContext("gibt-es-nicht", 1)
    check(p.sessions["s1"]?.contextSize == 1_000_000 && p.sessions["s1"]?.transcript == "/t/s1.jsonl" && p.sessions["s1"]?.contextUsed == 268_000 && p.sessions["gibt-es-nicht"] == nil, "Kontext je Sitzung")
    for (x, want) in [("ultracode: bau das um", true), ("bitte mit UltraCode.", true), ("ultracodes", false), ("ultra code", false), ("", false), ("<task-notification>\nUltracode ist fertig\n</task-notification>", false)] { check(Classify.asksForUltracode(x) == want, "Ultracode in \(x.debugDescription)") }

    // Freizeit
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    let noon = Date(timeIntervalSince1970: 12 * 3600)
    let day = Set(stride(from: 0.0, to: 400, by: 1).map { Leisure.reaction(since: noon, now: noon + $0, calendar: cal) })
    check(day.isSuperset(of: [.bereit, .gaehnt, .schlaeft]) && day.count >= 7, "abwechslungsreiche Freizeit: \(day.count)")

    // Befehle einordnen
    let commands: [(String, Reaction)] = [
        ("npm test", .testet), ("cd app && CI=1 npm run test -- --watch=false", .testet), ("python3 -m pytest -q", .testet), ("swift test", .testet), ("tests/testen.sh 2>&1 | tail", .testet),
        ("npm run build", .baut), ("xcodebuild -scheme X build", .baut), ("./bauen.sh", .baut), ("make", .baut), ("npm install && npm run build", .baut),
        ("brew install jq", .installiert), ("pip3 install -r r.txt", .installiert), ("npm ci", .installiert),
        ("git add -A && git commit -m 'npm test'", .sichert), ("git push origin main", .laedtHoch), ("git commit -m x && git push", .laedtHoch), ("git pull", .laedtRunter), ("curl -s https://x.y", .surft), ("curl -LO https://x.y/a.zip", .laedtRunter), ("curl -s http://127.0.0.1:8765/a.json", .liest),
        ("rm -rf build", .raeumtAuf), ("npm run dev", .startet), ("open index.html", .startet), ("rg foo src", .sucht), ("sudo find / -name x", .sucht), ("cat a.txt | head", .liest), ("git status", .liest),
        ("sleep 5", .geduldig), ("echo hallo", .befehl), ("python3 skript.py", .befehl), ("cat > x.txt <<'E'\nnpm test\ngit push\nE", .schreibt), ("", .befehl),
    ]
    let tricky: [(String, Reaction)] = [
        // Nur lesen, auch wenn "test", "build" oder "make" im Dateinamen oder Suchtext steht
        ("cat bauen.sh", .liest), ("sed -n 1,60p tests/Tests.swift", .liest), ("grep -nE \"a|make b|rm x\" src/x.c", .sucht), ("grep -n deploy notes.txt", .sucht), ("cat build.sh tools/x.py", .liest),
        ("echo \"make clean; npm test\"", .befehl), ("git log --oneline | head -5", .liest), ("git -C /x/y log", .liest), ("ls -la tests/", .liest), ("/usr/bin/log show --last 5m | grep foo", .liest),
        // Eingebettete Skripte überspringen, aber weiterlesen
        ("set -e\npython3 -I - a b <<'E'\nimport os\nos.system('git push')\nE\ntests/testen.sh 2>&1 | tail -3", .testet), ("cat > m.swift <<'E'\nlet a = 1 // don't\nE\nswiftc m.swift && ./m", .baut), ("python3 - <<E\nprint('rm -rf x; make')\nE", .befehl),
        ("cat <<EOF >> notes.md\nHallo\nEOF", .schreibt), ("git commit -m \"$(cat <<'EOF'\nfix: don't (break) things; npm test\nEOF\n)\"", .sichert),
        // Ketten, Schleifen, Zuweisungen
        ("S=/tmp/x; rm -rf $S; mkdir -p $S; grep -rn foo src", .sucht), ("rm -f a.tmp && ls", .raeumtAuf), ("rm a.txt && sleep 1.5", .raeumtAuf), ("sleep 5; tail -3 x.log", .liest), ("for f in *.txt; do rm \"$f\"; done", .raeumtAuf), ("P=$(pgrep -x Foo); echo \"$P\"", .befehl), ("if ! make; then echo kaputt; fi", .baut),
        ("A=\"x y\" npm test", .testet), ("python3 run.py 2>&1 | grep FEHLER", .befehl), ("echo hi > /dev/null", .befehl), ("echo \"a -> b\"", .befehl), ("echo hi > a.txt", .schreibt), ("sed -i '' 's/a/b/' x.txt", .aendert), ("sed -n 's/-i//p' x", .liest),
        ("bash scripts/deploy.sh", .befehl), ("./deploy.sh prod", .laedtHoch), ("sh tests/run.sh", .testet), ("npm run dev &", .startet), ("make clean", .raeumtAuf), ("sleep 4; F=$(ls -t x | head -1); python3 a.py", .befehl), ("xcrun simctl list", .iphone), ("osascript -e 'tell app \"Finder\" to beep'", .steuert),
        ("cd x \\\n  && npm ci", .installiert), ("cat 'offen", .liest), ("echo $((1 + 2)) # npm test", .befehl), ("cat <<<\"npm test\"", .liest),
    ]
    for (c, want) in tricky { let got = Classify.command(c); check(got == want, "\(c.debugDescription): \(got) statt \(want)") }
    for (c, want) in commands { let got = Classify.command(c); check(got == want, "\(c.debugDescription): \(got) statt \(want)") }
    for (tool, want) in [("mcp__x__spotify_play", .musik), ("mcp__a__send_message", .post), ("mcp__Claude_Browser__navigate", .browst), ("mcp__computer-use__app_click", .steuert),
                         ("mcp__ccd_turn__update_plan", .hakt), ("mcp__x__generate_image", .malt), ("mcp__x__list_calendar", .termine), ("mcp__x__foo", .werkzeug), ("WebFetch", .surft),
                         ("mcp__Claude_Browser__read_console_messages", .browst), ("mcp__ccd_session_mgmt__search_session_transcripts", .liest), ("mcp__0adb1234-0000-4000-8000-000000000000__foo", .werkzeug), ("mcp__a1b2c3d4-0000-4000-8000-000000000004__search_threads", .post),
                         ("mcp__notizen__vault_read", .liest), ("mcp__notizen__vault_write", .schreibt), ("mcp__claude-artifacts__read_file", .liest), ("mcp__a1b2c3d4-0000-4000-8000-000000000007__search_articles", .forscht), ("mcp__terminal__run_in_terminal", .befehl), ("mcp__scrapling__make_request", .surft),
                         ("mcp__claude-in-chrome__computer", .browst), ("mcp__a1b2c3d4-0000-4000-8000-000000000006__get_currently_playing", .musik), ("SendUserFile", .zeigt)] as [(String, Reaction)] {
        let got = Classify.tool(tool, [:]); check(got == want, "\(tool): \(got) statt \(want)")
    }

    // Ein anderes Werkzeug darf eine offene Anfrage nicht wegräumen
    let (a5, r5) = send(event("PermissionRequest", tool: "Bash", input: ["command": "a"]))
    _ = send(event("PostToolUse", tool: "Bash", input: ["command": "b"]))
    check(r5.called == 0 && s.asks.count == 1, "parallele Werkzeuge")
    s.hangUp(a5!.id)
    check(s.asks.isEmpty && r5.called == 0, "aufgelegt")
    // In Claude selbst erlaubt: Danach läuft der Befehl, und das Tier wartet nicht mehr auf dich
    _ = send(event("PreToolUse", tool: "Bash", input: ["command": "npm test"], extra: ["tool_use_id": "u9"]))
    let (a6, _) = send(event("PermissionRequest", tool: "Bash", input: ["command": "npm test"]))
    t += 90
    check(s.sessions["s1"]!.reaction(t) == .ungeduldig, "wartet auf Erlaubnis")
    s.hangUp(a6!.id)
    check(s.sessions["s1"]!.reaction(t) == .testet, "nach dem Erlauben in Claude: \(s.sessions["s1"]!.reaction(t))")
    _ = send(event("PostToolUse", tool: "Bash", input: ["command": "npm test"], extra: ["tool_use_id": "u9"]))
    check(s.sessions["s1"]!.reaction(t) == .denkt, "danach denken")
    // Uneindeutige Fragen und Pläne: nur "In Claude öffnen"
    for (tool, input) in [("AskUserQuestion", ["questions": [q("X?", ["a"]), q("X?", ["b"])]]), ("ExitPlanMode", ["plan": "p"])] as [(String, [String: Any])] {
        let (a, r) = send(event("PermissionRequest", tool: tool, input: input))
        s.allow(a!); s.deny(a!); s.answer(a!, choices: [[0], [0]])
        var only = false; if case .openOnly = a!.kind { only = true }
        check(only && r.called == 0, "\(tool): nur öffnen")
        s.hangUp(a!.id)
    }

    // Welche Sitzung gezeigt wird
    let s2 = Store(); s2.now = { t }
    for id in ["alt", "neu", "ruhig"] { s2.handle(event("UserPromptSubmit", id), app: "-") { _ in } }
    s2.handle(event("Interrupt", "ruhig"), app: "-") { _ in }
    let f: (String) -> Date? = { ["alt": Date(timeIntervalSince1970: 1), "neu": Date(timeIntervalSince1970: 2), "ruhig": Date(timeIntervalSince1970: 3)][$0] }
    check(s2.focus(focused: f)?.id == "neu", "zuletzt geöffnete arbeitende Sitzung")
    check(s2.focus(viewed: "ruhig", focused: f)?.id == "ruhig", "der Chat vor dir gewinnt, auch wenn ein anderer arbeitet")
    check(s2.focus(viewed: "alt", focused: f)?.id == "alt", "Wechsel zum anderen Chat")
    check(s2.focus(viewed: "unbekannt", focused: f)?.id == "neu", "unbekannter Chat: weiter wie bisher")
    s2.adopt("unbekannt", cwd: "/x/Garten")
    check(s2.focus(viewed: "unbekannt", focused: f).map { $0.reaction(t) == .bereit && $0.cwd == "/x/Garten" } == true, "aufgenommener Chat ist ruhig")
    s2.adopt("neu", cwd: "/falsch"); check(s2.sessions["neu"]?.activity == .thinking, "Aufnehmen überschreibt nichts")
    s2.handle(event("UserPromptSubmit", "unbekannt"), app: "-") { _ in }; check(s2.sessions["unbekannt"]?.activity == .thinking, "meldet sich dann selbst")
    s2.forget("unbekannt"); check(s2.sessions["unbekannt"] == nil, "vergessen")
    let (askAlt, _) = (s2.handle(event("PermissionRequest", "alt", tool: "Bash", input: ["command": "x"]), app: "-") { _ in }, 0)
    check(s2.focus(focused: f)?.id == "alt", "wer dich braucht, geht vor")
    check(s2.focus(viewed: "neu", focused: f)?.id == "alt", "eine Frage geht auch vor den Chat vor dir")
    check(s2.focus(viewed: "neu", hidden: [askAlt!.id], focused: f)?.id == "neu", "weggeklappte Frage gibt den Chat vor dir frei")
    t += 3 * 3600; s2.tidy()
    check(s2.sessions["neu"]?.activity == .idle, "vergessene Sitzung arbeitet nicht ewig")

    // Vollständig sichtbare Befehle
    check(FullText.lines("npm test", perLine: 20, maxLines: 2) == ["npm test"], "kurz")
    check(FullText.lines(String(repeating: "a", count: 41), perLine: 20, maxLines: 2) == nil, "zu lang")
    check(FullText.lines("abcd efgh", perLine: 5, maxLines: 2) == ["abcd␣", "efgh"], "Leerzeichen am Rand sichtbar")
    for bad in ["ls\nrm x", "ls\u{202E}x", "ls\u{200B}", "\u{0430}bc", "ls\u{00AD}", "a\tb", "a\u{0301}", "a\u{00A0}b", ""] {
        check(FullText.lines(bad, perLine: 50, maxLines: 2) == nil, "unsichtbar/mehrdeutig: \(bad.debugDescription)")
    }
}

/// Kontext, Limit und Ultracode aus den Dateien und Texten von Claude Code.
func values() {
    let fm = FileManager.default, dir = NSTemporaryDirectory() + "touchpet-werte-" + UUID().uuidString
    defer { try? fm.removeItem(atPath: dir) }
    try! fm.createDirectory(atPath: dir + "/projekte/p", withIntermediateDirectories: true)
    let root = dir + "/projekte/", file = root + "p/a.jsonl"
    func write(_ lines: [String], to f: String? = nil) { try! Data((lines.joined(separator: "\n") + "\n").utf8).write(to: URL(fileURLWithPath: f ?? file)) }
    func said(_ a: Int, _ b: Int, _ c: Int, side: Bool = false) -> String {
        #"{"isSidechain":\#(side),"type":"assistant","message":{"role":"assistant","usage":{"input_tokens":\#(a),"cache_creation_input_tokens":\#(b),"cache_read_input_tokens":\#(c),"output_tokens":999}}}"#
    }
    let user = #"{"type":"user","message":{"content":"Text mit \"type\":\"assistant\" darin"}}"#
    let compact = #"{"type":"system","subtype":"compact_boundary","compactMetadata":{"preTokens":393000,"postTokens":41000}}"#
    func tokens(_ lines: [String]) -> Int? { write(lines); return Transcript.contextTokens(file, root: root) }
    check(tokens([said(1, 2, 3), user, said(2, 1000, 267_000), user]) == 268_002, "letzte Antwort zählt")
    check(tokens([said(2, 1000, 267_000), said(1, 1, 5000, side: true), user]) == 268_002, "Helfer zählen nicht")
    check(tokens([said(2, 1000, 267_000), compact, user]) == 41_000, "nach dem Aufräumen")
    check(tokens([compact, said(2, 0, 50_000), said(0, 0, 0)]) == 50_002, "leere Antwort überspringen")
    check(tokens([user]) == nil && tokens([]) == nil && tokens(["kein json \"type\":\"assistant\""]) == nil, "nichts gefunden")
    let huge = #"{"type":"user","x":""# + String(repeating: "a", count: 5 << 20) + #""}"#
    check(tokens([said(1, 0, 70_000), huge]) == 70_001, "hinter einer 5-MB-Zeile gefunden")
    write([said(1, 0, 9)], to: dir + "/fremd.jsonl"); write([said(1, 0, 9)], to: root + "p/a.txt")
    check(Transcript.contextTokens(dir + "/fremd.jsonl", root: root) == nil && Transcript.contextTokens(root + "../fremd.jsonl", root: root) == nil
        && Transcript.contextTokens(root + "p/a.txt", root: root) == nil, "liest nur Protokolle von Claude Code")

    for (n, want) in [(0, "0"), (400, "1k"), (268_002, "268k"), (999_499, "999k"), (999_600, "1M"), (1_000_000, "1M"), (1_250_000, "1,3M"), (200_000, "200k")] { check(Gauge.tokens(n) == want, "\(n) → \(Gauge.tokens(n))") }
    check(Gauge.context(used: 268_002, size: 1_000_000).value == "268k / 1M" && Gauge.context(used: 5000, size: nil).value == "5k" && Gauge.context(used: nil, size: 200_000).part == nil, "Kontextanzeige")
    let gauge = Gauge.context(used: 268_002, size: 1_000_000, compact: 367_000)
    check(gauge.value == "268k / 1M" && gauge.mark == 0.367 && Gauge.context(used: 1, size: 1_000_000).mark == nil && Gauge.context(used: 1, size: 200_000, compact: 367_000).mark == nil, "Strich bei Auto-Compact, oben bleibt 1M")

    // Ab wann von selbst zusammengefasst wird, steht in den Einstellungen von Claude Code
    let home = dir + "/zuhause", place = dir + "/projekt"
    for d in [home, place] { try! fm.createDirectory(atPath: d + "/.claude", withIntermediateDirectories: true) }
    func compactPoint(_ settings: String, _ model: String = "claude-opus-5-6", size: Int = 1_000_000, project: String = "{}", served: String = "{}", used: Int? = nil, launch: [String: String] = [:]) -> Int? {
        write([settings], to: home + "/.claude/settings.json"); write([project], to: place + "/.claude/settings.json"); write([served], to: home + "/.claude.json")
        return AutoCompact.rule(model: model, folder: place, launch: launch, home: home)?.point(used: used, size: size)
    }
    let blanket = #"{"a":{"x":"}"},"cachedFeatureFlags":{"tengu_glimmering_blanket":{"windows":{"claude-opus-5-6":400000},"hostPercent":92},"b":1}}"#
    let own = #"{"modelSettings":{"claude-opus-5-5":{"autoCompactWindow":400000},"claude-sonnet-5-5":{"autoCompactWindow":1000000},"claude-fable-5":{"autoCompactWindow":"auto"}}}"#
    check(compactPoint("{}", served: blanket) == 367_000 && compactPoint("{}", "claude-opus-5-6[1m]", served: blanket) == 367_000, "Vorgabe für das Modell")
    check(compactPoint("{}") == 967_000 && compactPoint("{}", size: 200_000, served: blanket) == 167_000, "ohne Vorgabe das ganze Fenster")
    check(compactPoint(own, "claude-opus-5-5") == 367_000 && compactPoint(own, "claude-sonnet-5-5", served: blanket) == 967_000 && compactPoint(own, "claude-fable-5") == 967_000, "eigene Einstellung je Modell")
    check(compactPoint(#"{"autoCompactEnabled":false}"#, served: blanket) == nil && compactPoint(#"{"env":{"DISABLE_AUTO_COMPACT":"1"}}"#, served: blanket) == nil && compactPoint("{}", "", served: blanket) == nil, "ausgeschaltet oder unbekannt: kein Strich")
    check(compactPoint(#"{"autoCompactWindow":600000}"#, project: #"{"autoCompactWindow":300000}"#) == 267_000 && compactPoint("kaputt", project: "", served: "{") == 967_000, "Projekt geht vor, kaputte Dateien stören nicht")
    check(compactPoint(own, "claude-opus-5-5", project: #"{"env":{"CLAUDE_CODE_AUTO_COMPACT_WINDOW":"500k"}}"#) == 467_000 && AutoCompact.number("1m") == 1_000_000 && AutoCompact.number("auto") == nil, "Umgebungsvariable geht vor")
    // Ein Chat, der schon größer als die Vorgabe ist und fortgesetzt wird, hat das ganze Fenster, bis er zusammengefasst wurde
    check([nil, 0, 370_000, 400_000].allSatisfy { compactPoint("{}", served: blanket, used: $0) == 367_000 } && compactPoint("{}", served: blanket, used: 400_001) == 967_000 && compactPoint("{}", served: blanket, used: 704_000) == 967_000, "über der Vorgabe gilt das ganze Fenster")
    check(compactPoint(own, "claude-opus-5-5", served: blanket, used: 464_000) == 367_000 && compactPoint("{}", size: 200_000, served: blanket, used: 190_000) == 167_000 && compactPoint(#"{"autoCompactEnabled":false}"#, served: blanket, used: 704_000) == nil, "nicht bei eigener Einstellung, kleinem Fenster oder ausgeschaltet")
    // Beim Start mitgegeben
    let window = "CLAUDE_CODE_AUTO_COMPACT_WINDOW", percent = "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE"
    check(["DISABLE_AUTO_COMPACT", "DISABLE_COMPACT"].allSatisfy { compactPoint("{}", served: blanket, launch: [$0: "1"]) == nil && compactPoint("{}", served: blanket, launch: [$0: "0"]) == 367_000 }, "beim Start ausgeschaltet")
    check(compactPoint(own, "claude-opus-5-5", project: #"{"env":{"CLAUDE_CODE_AUTO_COMPACT_WINDOW":"500k"}}"#, launch: [window: "1m"]) == 967_000 && compactPoint(own, "claude-opus-5-5", launch: [window: "200"]) == 67_000 && compactPoint(own, "claude-opus-5-5", launch: [window: "auto"]) == 367_000, "Fenster vom Start geht vor, zu klein zählt als 100k, Unsinn gar nicht")
    check(compactPoint(#"{"autoCompactWindow":500}"#, served: blanket) == 367_000, "zu kleine Einstellung zählt nicht")
    check(compactPoint("{}", served: blanket, launch: [percent: "50"]) == 500_000 && compactPoint("{}", served: blanket, launch: [percent: "100"]) == 967_000 && compactPoint(own, "claude-opus-5-5", launch: [percent: "50"]) == 200_000 && compactPoint("{}", served: blanket, launch: [percent: "0"]) == 367_000, "eigene Prozentangabe")
    // Die Marke wandert mit dem Kontext, ohne dass noch einmal in den Einstellungen nachgesehen wird
    let filling = Store()
    func hears(_ extra: [String: Any]) { filling.handle(event("PreToolUse", tool: "Read", extra: extra), app: "-") { _ in } }
    hears(["context_window": ["context_window_size": 1_000_000]])
    func mark(_ used: Int) -> Int? { filling.setContext("s1", used); return filling.sessions["s1"]!.compactAt }
    check(mark(704_000) == nil, "vor dem Nachsehen keine Marke")
    filling.setCompact("s1", AutoCompact.Rule(window: 400_000, isDefault: true))
    check(mark(350_000) == 367_000 && mark(704_000) == 967_000 && mark(60_000) == 367_000, "nach dem Zusammenfassen gilt wieder die Vorgabe")
    _ = mark(704_000); let wide = filling.sessions["s1"]!
    check(Gauge.context(used: 704_000, size: wide.contextSize, compact: wide.compactAt).mark == 0.967 && Slice.context(used: 704_000, size: wide.contextSize, compact: wide.compactAt, parts: nil).last?.value == "263k" && Growth.part(used: 704_000, size: wide.contextSize, compact: wide.compactAt) < 0.73, "Anzeige, freier Platz und Welt rechnen mit dem ganzen Fenster")
    filling.setCompact("s1", nil); let open = filling.sessions["s1"]!
    check(open.compactAt == nil && Gauge.context(used: 704_000, size: open.contextSize, compact: open.compactAt).mark == nil && Slice.context(used: 704_000, size: open.contextSize, compact: open.compactAt, parts: nil).last?.value == "296k", "ausgeschaltet: keine Marke, Platz bis zum Ende")
    hears([HookServer.launchKey: ["DISABLE_AUTO_COMPACT": "1"]]); check(filling.sessions["s1"]!.launch == ["DISABLE_AUTO_COMPACT": "1"], "Schalter vom Start gemerkt")
    hears([:]); check(filling.sessions["s1"]!.launch.count == 1, "eine Meldung ohne Angabe ändert nichts")

    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Europe/Berlin")!
    let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 11, minute: 21, second: 59))!
    let text = "You are using your subscription\n\nCurrent session: 29% used · 1h 11m of 5h · resets Dec 22 at 3:10pm (Europe/Berlin)\nCurrent week (all models): 88% used · resets Dec 24 at 9pm (Europe/Berlin)"
    let v = PlanLimit.parse(text, at: now)!
    check(Gauge.limit(v, now: now, calendar: cal) == Gauge(label: "5 Std.", value: "29 % · bis 15:10", part: 0.29), "Limit: \(Gauge.limit(v, now: now, calendar: cal))")
    let night = cal.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: 22))!
    check(PlanLimit.parse("Current session: 3.5% used · resets Dec 23 at 2am (Europe/Berlin)", at: night)?.resets == night.addingTimeInterval(4 * 3600), "über Mitternacht")
    check(PlanLimit.parse("Current session: 0% used", at: now) == PlanLimit.Value(percent: 0, resets: nil, at: now) && PlanLimit.parse("Current week: 88% used", at: now) == nil && PlanLimit.parse("", at: now) == nil, "ohne Uhrzeit, ohne Angabe")
    check(Gauge.limit(v, now: now + 1800, calendar: cal).old && !Gauge.limit(v, now: now + 600, calendar: cal).old, "alte Werte sind grau")
    check(Gauge.limit(v, now: now + 4 * 3600).value == "–" && Gauge.limit(nil, now: now).value == "–", "nach Ablauf nichts behaupten")
    // Wochenlimit
    check(v.week == 88 && v.weekResets == cal.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 21)), "Woche: \(String(describing: v.weekResets))")
    let head = "Current session: 55% used · resets Dec 22 at 3:10pm (Europe/Berlin)\n"
    func week(_ line: String) -> PlanLimit.Value? { PlanLimit.parse(head + line, at: now) }
    let w = week("Current week (Opus): 70% used · resets Dec 23 at 1am (Europe/Berlin)\nCurrent week (all models): 13% used · day 2 of 7 · resets Dec 28 at 1am (Europe/Berlin)")!
    check(w.week == 13 && w.weekResets == cal.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 1)) && w.percent == 55, "alle Modelle, nicht nur eins")
    let shown = Week(w, now: now, calendar: cal)
    check(shown.part == 0.13 && shown.until == 1 && !shown.old && abs(shown.gone! - 0.2046) < 0.001, "Anzeige: \(shown)")
    check(week("Current week: 9.5% used · resets Jan 2, 1:30am (Europe/Berlin)")?.weekResets == nil && week("Current week: 9.5% used · resets Dec 29, 1:30am (Europe/Berlin)")?.weekResets == cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 1, minute: 30)), "andere Schreibweise; nichts, was über eine Woche weg ist")
    let silvester = cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 9))!
    check(PlanLimit.parse(head + "Current week: 1% used · resets Jan 4 at 1am (Europe/Berlin)", at: silvester)?.weekResets == cal.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 1)), "über den Jahreswechsel")
    check(PlanLimit.parse(head, at: now)?.week == nil && Week(nil, now: now) == Week() && Week(PlanLimit.parse(head, at: now), now: now) == Week(), "ohne Angabe unbekannt")
    check(Week(w, now: now + 4 * 3600).old && !Week(w, now: now + 2 * 3600).old && Week(w, now: now + 6 * 86400).part == nil, "alte Werte sind blass, nach Ende der Woche nichts behaupten")
    var late = w; late.weekResets = now - 60
    check(Week(late, now: now).part == 0, "neue Woche beginnt bei null")
    let kept = PlanLimit.Value(percent: 60, resets: nil, at: now + 60, week: 14).keepingWeek(of: w)
    check(kept.week == 14 && kept.weekResets == w.weekResets && PlanLimit.Value(percent: 1, resets: nil, at: now + 7 * 86400, week: 1).keepingWeek(of: w).weekResets == nil, "Ende der Woche bleibt bekannt, solange es stimmt")
    write([#"{"version":1,"samples":[{"t":1797800000000,"u":{"fh":5,"sd":4}},{"t":1797900000000,"u":{"fh":0,"sd":6}}]}"#], to: dir + "/verlauf.json")
    check(PlanLimit.savedByApp(dir + "/verlauf.json")?.week == 6 && PlanLimit.savedByApp(dir + "/verlauf.json")?.percent == 0, "Verlauf der Claude-App")
    // Wie oft gefragt wird, richtet sich nach dem Tempo
    func at(_ min: Double, _ percent: Double) -> PlanLimit.Value { PlanLimit.Value(percent: percent, resets: nil, at: now.addingTimeInterval(min * 60)) }
    check(PlanLimit.rate([]) == nil && PlanLimit.rate([at(0, 5)]) == nil && PlanLimit.rate([at(0, 5), at(1, 9)]) == nil, "zu wenig oder zu dicht beieinander: Tempo unbekannt")
    check(PlanLimit.rate([at(0, 10), at(5, 20)]) == 2 && PlanLimit.rate([at(0, 10), at(5, 20), at(10, 20)]) == 0 && PlanLimit.rate([at(0, 10), at(4, 14), at(5, 15)]) == 1, "Tempo aus den letzten beiden Werten")
    check(PlanLimit.rate([at(0, 96), at(5, 1)]) == nil, "nach dem Zurücksetzen kein negatives Tempo")
    let d = LimitPace.dynamisch
    check(d.seconds(rate: nil, working: true) == 300 && d.seconds(rate: nil, working: false) == 900 && d.seconds(rate: 0, working: false) == 900, "dynamisch: ruhig 5 und 15 Minuten")
    check(d.seconds(rate: 0.5, working: true) == 120 && d.seconds(rate: 1, working: true) == 60 && d.seconds(rate: 9, working: true) == 30 && d.seconds(rate: 0.1, working: true) == 300, "dynamisch: je schneller, desto öfter, nie unter 30 Sekunden")
    check(d.seconds(rate: 0.5, working: true, percent: 90) == 60 && d.seconds(rate: 0.5, working: true, percent: 89) == 120 && d.seconds(rate: 0, working: true, percent: 95) == 120 && d.seconds(rate: nil, working: false, percent: 95) == 900, "kurz vor Schluss doppelt so oft, aber nicht in der Pause")
    check(LimitPace.halbe.seconds(rate: nil, working: true) == 30 && LimitPace.halbe.seconds(rate: 9, working: false) == 300, "30 Sekunden nur, solange Claude arbeitet")
    check(PlanLimit.wait(30, failures: 0, since: 9999) == 30 && PlanLimit.wait(30, failures: 1, since: 0) == 120 && PlanLimit.wait(30, failures: 2, since: 0) == 600 && PlanLimit.wait(30, failures: 3, since: 0) == 1200 && PlanLimit.wait(30, failures: 60, since: 0) == 3600, "lehnt der Server ab, wird immer seltener gefragt")
    check(PlanLimit.wait(30, failures: 0, since: 3000) == 120 && PlanLimit.wait(30, failures: 0, since: 3601) == 30 && PlanLimit.wait(900, failures: 1, since: 0) == 900, "danach noch eine Stunde lang vorsichtig, und nie öfter als eingestellt")
    let slow = (0...40).map { at(Double($0) / 2, 10 + (Double($0) / 6).rounded(.down)) }      // alle 3 Minuten ein Punkt, alle 30 Sekunden gefragt
    check((8...40).allSatisfy { [0.25, 0.5].contains(PlanLimit.rate(Array(slow[...$0]))) } && PlanLimit.rate([at(0, 10), at(0.5, 10), at(1, 11), at(2, 11)]) == 0.5, "bei dichten Abfragen zählt das Tempo über vier Minuten, am Anfang das, was da ist")
    for l in Language.allCases { let t = l.texts; check(t.currentPace(30).contains("30 ") && t.currentPace(64).contains("60 ") && t.currentPace(90).contains(" 2 ") && t.currentPace(900).contains("15 ") && t.currentPace(30) != t.currentPace(1800), "\(l): Abstand in Sekunden oder Minuten") }
    check([LimitPace.zwei, .fuenf, .zehn, .fuenfzehn, .dreissig].map { $0.seconds(rate: 9, working: false) } == [120, 300, 600, 900, 1800] && LimitPace.allCases.allSatisfy { $0.seconds(rate: 99, working: true) >= LimitPace.shortest }, "feste Abstände bleiben fest")
    check(Gauge.limit(at(0, 5), now: now + 25 * 60).old && !Gauge.limit(at(0, 5), now: now + 25 * 60, every: 1800).old && Gauge.limit(at(0, 5), now: now + 36 * 60, every: 1800).old, "bei 30 Minuten Abstand gilt der Wert nicht vorher als alt")
    check(!PlanLimit.signedByAnthropic("/bin/ls") && !PlanLimit.signedByAnthropic("/gibt/es/nicht"), "fremde Programme werden nicht gestartet")
    // Geprüft wird einmal und dann erst wieder, wenn die Datei nicht mehr dieselbe ist, auch mit zurückgestelltem Datum
    var trust = PlanLimit.Trust(), asked = 0, answer = true
    let program = dir + "/programm", old = Date(timeIntervalSince1970: 1_700_000_000)
    func put(_ text: String, _ path: String) { try! Data(text.utf8).write(to: URL(fileURLWithPath: path)); try! fm.setAttributes([.modificationDate: old], ofItemAtPath: path) }
    func allowed() -> Bool { trust.allows(program) { _ in asked += 1; return answer } }
    check(!allowed() && asked == 0, "was es nicht gibt, wird nicht gestartet")
    put("echt", program); check(allowed() && allowed() && allowed() && asked == 1, "unverändert: nur einmal geprüft")
    answer = false
    let handle = FileHandle(forWritingAtPath: program)!; handle.write(Data("fies".utf8)); handle.closeFile(); try! fm.setAttributes([.modificationDate: old], ofItemAtPath: program)
    check((try! fm.attributesOfItem(atPath: program)[.modificationDate] as! Date) == old && !allowed() && asked == 2, "überschrieben, gleich groß, altes Datum: wird bemerkt")
    check(!allowed() && asked == 3, "abgelehnt wird jedes Mal neu geprüft")
    answer = true; check(allowed() && asked == 4, "wieder gut")
    put("böse", program + "2"); answer = false; check(rename(program + "2", program) == 0 && !allowed() && asked == 5, "gegen eine andere Datei getauscht: wird bemerkt")
    var swapping = PlanLimit.Trust(); check(!swapping.allows(program) { p in put("anders", p); return true } && swapping.allows(program) { _ in true }, "während der Prüfung getauscht: nicht gestartet")

    // Ultracode steht in der Datei der Claude-App; eine Änderung wird ohne neue Nachricht bemerkt
    let sessions = dir + "/sitzungen", f = sessions + "/a/b/local_1.json"
    try! fm.createDirectory(atPath: sessions + "/a/b", withIntermediateDirectories: true)
    func save(_ on: Bool) { write([#"{"sessionId":"local_1","cliSessionId":"c1","title":"T","cwd":"/x/Y","lastFocusedAt":1,"sessionSettings":{"ultracode":\#(on)}}"#], to: f) }
    save(false)
    let desk = DeskStore(root: sessions)
    var states: [Bool] = []
    func look() { desk.refresh(force: true) { states.append(desk.sessions["c1"]?.ultracode ?? false) } }
    func wait(_ s: Double, _ ok: () -> Bool) { let end = Date() + s; while !ok(), Date() < end { RunLoop.main.run(until: Date() + 0.05) } }
    look(); wait(3) { !states.isEmpty }
    write([#"{"sessionId":"local_2","title":"Neu","cwd":"/x/Garten","lastFocusedAt":5000,"model":"claude-opus-5-6"}"#], to: sessions + "/a/b/local_2.json")
    write([#"{"sessionId":"local_3","cliSessionId":"c3","lastAssistantCliSessionId":"c3alt","title":"Alt","cwd":"/x/Alt","lastFocusedAt":4000}"#], to: sessions + "/a/b/local_3.json")
    var n = states.count; look(); wait(3) { states.count > n }
    check(desk.focusedChat?.localID == "local_2" && desk.focusedChat?.ids == [] && desk.sessions["local_2"]?.project == "Garten" && desk.focusedChat?.model == "claude-opus-5-6", "neuer Chat ohne Sitzung wird erkannt")
    write([#"{"sessionId":"local_3","cliSessionId":"c3","lastAssistantCliSessionId":"c3alt","title":"Alt","cwd":"/x/Alt","lastFocusedAt":6000}"#], to: sessions + "/a/b/local_3.json")
    n = states.count; look(); wait(3) { states.count > n }
    check(desk.focusedChat?.localID == "local_3" && desk.focusedChat?.ids == ["c3", "c3alt"], "Wechsel zurück, aktuelle Sitzung zuerst")
    let known = "0b1c2d3e-0000-4000-8000-000000000001"
    try! fm.createDirectory(atPath: root + "q", withIntermediateDirectories: true); write([said(1, 0, 9)], to: root + "q/\(known).jsonl")
    check(Transcript.find(known, root: root)?.hasSuffix("q/\(known).jsonl") == true && Transcript.find("../fremd", root: root) == nil && Transcript.find("local_2", root: root) == nil, "Protokoll zu einer Sitzung finden")
    write([#"{"sessionId":"local_4","cliSessionId":"c4","title":"Plan","cwd":"/x/Plan","lastFocusedAt":1,"permissionMode":"plan"}"#], to: sessions + "/a/b/local_4.json")
    n = states.count; look(); wait(3) { states.count > n }
    check(desk.sessions["c4"]?.plans == true && desk.sessions["c1"]?.plans == false, "Planmodus aus der Claude-App")
    desk.watch(look)
    RunLoop.main.run(until: Date() + 0.5)
    save(true); wait(5) { states.last == true }
    check(states.first == false && states.last == true, "Ultracode-Schalter bemerkt: \(states)")
}

/// Was der große Reaktionstest vom 22.12.2026 gefunden hat (docs/accuracy.md). Jeder Fehler ist hier ein fester Test.
func bigTest() {
    var t = Date(timeIntervalSince1970: 3_000_000)
    var s = Store()
    func start() { s = Store(); s.now = { t }; tell("UserPromptSubmit"); t += 5 }
    func tell(_ name: String, _ tool: String? = nil, _ input: [String: Any] = [:], id: String = "x", agent: String? = nil, _ extra: [String: Any] = [:]) {
        s.handle(event(name, tool: tool, input: input, agent: agent, extra: extra.merging(["tool_use_id": id]) { $1 }), app: "-") { _ in }
    }
    func note(_ name: String, _ extra: [String: Any]) { s.handle(event(name, extra: extra), app: "-") { _ in } }
    func shows(_ want: Reaction, after: Double = 0, _ what: String) { let got = s.sessions["s1"]!.reaction(t + after); check(got == want, "\(what): \(got) statt \(want)") }
    func says(after: Double = 0) -> String { let x = s.sessions["s1"]!; return Words.long(x, x.reaction(t + after), now: t + after) }
    let test = ["command": "npm test"]

    // 1. Nicht "fertig", solange im Hintergrund etwas läuft
    func task(_ type: String, _ command: String, _ about: String = "", _ status: String = "running") -> [String: Any] { ["id": "b1", "type": type, "status": status, "description": about, "command": command] }
    start(); note("Stop", ["background_tasks": [task("shell", "npm run build")]]); shows(.baut, "Bau im Hintergrund")
    check(says() == "baut im Hintergrund weiter", "Text zum Hintergrund: \(says())"); s.markSeen("s1"); shows(.baut, after: 1000, "bleibt auch, wenn du den Chat ansiehst")
    check(s.sessions["s1"]!.reaction(t + 3 * 3600) != .baut, "irgendwann gilt es als vergessen")
    note("UserPromptSubmit", ["prompt": "<task-notification>\n<task-id>b1</task-id>"]); shows(.klingelt, after: 0.5, "Ergebnis kommt zurück"); shows(.denkt, after: 3, "dann nachdenken")
    t += 5; note("Stop", ["background_tasks": [[String: Any]]()]); check([.fertigKurz, .fertig, .geschafft].contains(s.sessions["s1"]!.reaction(t)), "jetzt wirklich fertig")
    for (x, want) in [(task("shell", "npm run dev"), nil), (task("shell", "python3 -m http.server 80"), nil), (task("shell", "tail -f x.log"), nil), (task("shell", "npm test", "", "completed"), nil), (task("shell", "./x", "Wait for the export"), .geduldig), (task("workflow", ""), .delegiert), (task("monitor", ""), nil)] as [([String: Any], Reaction?)] {
        check(Classify.behind(x) == want, "Hintergrund \(x): \(String(describing: Classify.behind(x)))")
    }
    // 1b. Was keine Arbeit an deiner Aufgabe ist, hält das "fertig" nicht auf
    let live: [String: Any] = ["id": "m1", "type": "monitor", "status": "running", "description": "live updates for artifact https://example.com/a (auto-armed on publish)"]
    func done(_ what: String) { let r = s.sessions["s1"]!.reaction(t + 3); check([.fertigKurz, .fertig, .geschafft].contains(r), "\(what): \(r)") }
    start(); note("Stop", ["background_tasks": [live, live.merging(["id": "m2"]) { $1 }]]); done("eine veröffentlichte Seite im Blick behalten")
    for type in ["dream", "post_turn_memory", "auto_mode_scan", "monitor_ws", "was_neues"] { start(); note("Stop", ["background_tasks": [task(type, "")]]); done("Nebenarbeit \(type)") }
    start(); note("Stop", ["background_tasks": [live, task("shell", "npm run build")]]); shows(.baut, "echte Arbeit daneben ist weiter zu sehen")
    for (x, want) in [(task("monitor", "until curl -s localhost; do sleep 1; done"), Reaction?.some(.geduldig)), (task("monitor", "tail -n +1 -f x.log | grep --line-buffered Fehler"), nil), (task("shell", "cd a && tail -n 5 -F x.log"), nil), (task("shell", "npm test | tail -5"), .testet), (task("MCP task", ""), .werkzeug)] {
        check(Classify.behind(x) == want, "Hintergrund \(x): \(String(describing: Classify.behind(x)))")
    }
    // Ein Agent, der aufhört, steht in seiner eigenen Meldung noch als laufend
    func helper(_ id: String) -> [String: Any] { ["id": id, "type": "subagent", "status": "running", "description": "", "agent_type": "Explore"] }
    start(); tell("SubagentStart", agent: "h1"); tell("SubagentStart", agent: "h2"); note("Stop", ["background_tasks": [helper("h1"), helper("h2")]]); shows(.delegiert, after: 3, "zwei Agents im Hintergrund")
    tell("SubagentStop", agent: "h1", ["background_tasks": [helper("h1"), helper("h2")]]); shows(.delegiert, after: 3, "einer noch")
    tell("SubagentStop", agent: "h2", ["background_tasks": [helper("h2")]]); done("der letzte zählt sich nicht selbst")
    // Mit dem Knopf abgebrochen, meldet ein Agent kein Ende. Die nächste Antwort räumt auf.
    start(); tell("SubagentStart", agent: "h1"); note("Stop", ["background_tasks": [helper("h1")]]); note("UserPromptSubmit", ["prompt": "<task-notification>\n<task-id>h1</task-id>"]); note("Stop", ["background_tasks": [[String: Any]]()]); done("abgebrochener Agent")
    start(); tell("SubagentStart", agent: "w1"); note("Stop", ["background_tasks": [["id": "w", "type": "workflow", "status": "running", "name": "x"]]]); check(s.sessions["s1"]!.agentsRunning == 1, "Agents eines Workflows bleiben")
    // Eine vergessene Warteschleife zählt nicht ewig, auch wenn du weiterarbeitest. Lange Arbeit schon.
    start(); for _ in 0..<4 { note("Stop", ["background_tasks": [task("shell", "until grep -q OK x.log; do sleep 5; done", "Wait for the result")]]); t += 1800 }; shows(.geduldig, after: -60, "wartet seit knapp 2 Stunden")
    note("Stop", ["background_tasks": [task("shell", "until grep -q OK x.log; do sleep 5; done", "Wait for the result")]]); done("Warteschleife vergessen")
    start(); for _ in 0..<5 { note("Stop", ["background_tasks": [task("shell", "npm run build")]]); t += 1800 }; shows(.baut, after: -60, "langer Bau bleibt")
    // Mit dem Knopf beendet: Das steht nur im Protokoll
    start(); note("Stop", ["background_tasks": [task("shell", "npm run build")]]); check(!s.setEnded("s1", ["fremd"]) && !s.setEnded("s9", ["b1"]), "fremde Aufgaben ändern nichts"); shows(.baut, "läuft noch")
    check(s.setEnded("s1", ["b1"]) && !s.setEnded("s1", ["b1"]), "beendet"); done("nach dem Knopf")
    start(); note("Stop", ["background_tasks": [task("shell", "npm run dev")]]); check(s.servers.map(\.id) == ["b1"] && !s.setEnded("s2", ["b1"]) && s.servers.count == 1, "Server eines anderen Chats bleibt")
    check(s.setEnded("s1", ["b1"]) && s.servers.isEmpty, "Server mit dem Knopf beendet")
    let fm = FileManager.default, root = NSTemporaryDirectory() + "touchpet-knopf-\(UUID().uuidString)/", log = root + "p/11111111-1111-4111-8111-111111111111.jsonl", news = TaskNews(), at = Date(timeIntervalSince1970: 1_798_314_000)
    let stamp: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    func line(_ id: String, _ after: Double, _ status: String?, _ operation: String = "enqueue") -> String {
        let text = "<task-notification>\n<task-id>\(id)</task-id>\n" + (status.map { "<status>\($0)</status>\n" } ?? "<event>zeile</event>\n") + "</task-notification>"
        return String(decoding: try! JSONSerialization.data(withJSONObject: ["type": "queue-operation", "operation": operation, "timestamp": stamp.string(from: at + after), "content": text]), as: UTF8.self) + "\n"
    }
    func add(_ text: String) { let f = FileHandle(forWritingAtPath: log)!; f.seekToEndOfFile(); f.write(Data(text.utf8)); f.closeFile() }
    func ended() -> Set<String> { news.ended(log, since: at, root: root) }
    try! fm.createDirectory(atPath: root + "p", withIntermediateDirectories: true)
    try! Data((line("alt", -60, "completed") + #"{"type":"user","message":{"content":"<task-notification><task-id>zitat</task-id><status>killed</status>"}}"# + "\n").utf8).write(to: URL(fileURLWithPath: log))
    check(ended().isEmpty, "Älteres und Zitate zählen nicht")
    add(line("m1", 5, nil)); check(ended().isEmpty, "eine Zwischenmeldung ist kein Ende")
    let half = line("b1", 9, "killed"); add(String(half.prefix(40))); check(ended().isEmpty, "halb geschriebene Zeile"); add(String(half.dropFirst(40))); check(ended() == ["b1"], "mit dem Knopf beendet")
    check(ended().isEmpty, "jede Zeile nur einmal"); add(line("b2", 12, "failed") + line("b3", 13, "completed") + line("b4", 14, "completed", "dequeue")); check(ended() == ["b2", "b3"], "mehrere auf einmal")
    try! Data(line("b5", 20, "stopped").utf8).write(to: URL(fileURLWithPath: log)); check(ended() == ["b5"], "neu geschriebenes Protokoll")
    check(news.ended("/etc/passwd", since: at, root: root).isEmpty && news.ended(root + "p/../../x.jsonl", since: at, root: root).isEmpty, "nur Protokolle von Claude Code")
    try? fm.removeItem(atPath: root)
    // 2. Agents im Hintergrund überschreiben Claudes eigene Arbeit nicht
    start(); tell("SubagentStart", agent: "h1"); tell("PreToolUse", "Bash", test, id: "m"); t += 2
    tell("PreToolUse", "Read", ["file_path": "/a"], id: "h", agent: "h1"); shows(.testet, after: 1, "Agent liest nebenher")
    tell("PostToolUseFailure", "Read", ["file_path": "/a"], id: "h", agent: "h1"); shows(.testet, after: 0.5, "sein Stolperer zählt nicht")
    // 6. Die Aufgabenliste verdeckt nichts
    start(); tell("PreToolUse", "Bash", test, id: "1"); tell("PreToolUse", "mcp__ccd_turn__update_plan", ["advance": true], id: "2"); shows(.testet, after: 0.5, "Liste neben Tests")
    start(); tell("PreToolUse", "TaskUpdate", id: "1"); tell("PostToolUse", "TaskUpdate", id: "1"); shows(.hakt, after: 0.5, "abhaken"); shows(.denkt, after: 2, "danach")
    tell("PreToolUse", "Bash", test, id: "2"); shows(.testet, after: 0.1, "echte Arbeit danach sofort"); shows(.testet, after: 0.5, "und ohne Haken dazwischen")
    start(); tell("PreToolUse", "mcp__ccd_turn__update_plan", ["items": [["content": "a", "status": "in_progress"], ["content": "b", "status": "pending"]]]); shows(.plant, after: 0.5, "neue Liste ist ein Plan")
    // 7. Lange Schritte: nur das Unbekannte "dauert"
    for (c, want) in [("npm run build", Reaction.baut), ("git push", .laedtHoch), ("./unbekannt", .dauert)] { start(); tell("PreToolUse", "Bash", ["command": c]); shows(want, after: 180, "\(c) nach 3 Minuten") }
    // Zweite Live-Runde: Nach 10 Minuten bricht Claude Code ab, "schwitzt" war deshalb nie zu erreichen
    start(); tell("PreToolUse", "Bash", ["command": "./unbekannt"]); shows(.befehl, after: 119, "unbekannt, noch kurz"); shows(.dauert, after: 299, "unbekannt, fast 5 Minuten"); shows(.schwitzt, after: 301, "unbekannt, über 5 Minuten")
    // 8. Nichts gefunden ist kein Stolperer
    start(); tell("PreToolUse", "Bash", ["command": "grep x y"]); tell("PostToolUseFailure", "Bash", ["command": "grep x y"], ["error": "Exit code 1"]); shows(.denkt, after: 0.2, "Suche ohne Treffer")
    tell("PostToolUseFailure", "Bash", ["command": "grep x y"], ["error": "Exit code 2\ngrep: y: No such file"]); shows(.hoppla, after: 0.2, "echter Fehler")
    tell("PreToolUse", "Bash", test); shows(.testet, after: 0.9, "danach zählt schnell die neue Arbeit")
    // 10. Zusammenfassung ohne Ende-Meldung
    start(); note("PreCompact", ["trigger": "auto"]); shows(.verdichtet, after: 2, "von selbst"); shows(.denkt, after: 21, "von selbst, längst weiter")
    start(); note("PreCompact", ["trigger": "manual"]); shows(.verdichtet, after: 90, "von dir gestartet, dauert wirklich")
    note("MessageDisplay", ["delta": "Weiter."]); shows(.antwortet, after: 0.2, "es geht weiter"); shows(.denkt, after: 3, "Zusammenfassen ist vorbei")
    // Zweiter Durchgang: Ein Befehl im Hintergrund ist sofort "fertig" und war deshalb nie zu sehen
    let server: [String: Any] = ["command": "python3 -m http.server 80", "run_in_background": true]
    start(); tell("PreToolUse", "Bash", server); tell("PostToolUse", "Bash", server); shows(.startet, after: 1, "Server im Hintergrund"); shows(.denkt, after: 3, "danach denken")
    t += 0.2; tell("PreToolUse", "Bash", test); shows(.testet, after: 0.9, "verdeckt die nächste Arbeit nur kurz")
    // 11. Antwort an dich
    start(); tell("PostToolBatch"); note("MessageDisplay", ["delta": "Ich teste jetzt."]); shows(.antwortet, after: 0.3, "Zwischentext"); check(says(after: 0.3).hasPrefix("sagt dir kurz Bescheid"), says(after: 0.3))
    t += 0.1; tell("PreToolUse", "Bash", test); shows(.testet, after: 0.9, "Sprechblase verdeckt Arbeit nur kurz")
    start(); note("MessageDisplay", ["delta": "\n"]); shows(.denkt, after: 0.2, "leerer Text")
    start(); note("Stop", ["last_assistant_message": "Fertig."]); shows(.antwortet, after: 1, "Antwort"); check(says(after: 1) == "schreibt dir die Antwort", says(after: 1)); shows(.fertigKurz, after: 3, "dann fertig")
    start(); tell("PreToolUse", "mcp__ccd_turn__wrap_up"); tell("PostToolUse", "mcp__ccd_turn__wrap_up"); shows(.antwortet, after: 5, "nach dem Abschluss kommt immer die Antwort")

    // 3.–5. Befehle samt Beschreibung und eingebetteten Skripten
    let change = "python3 - <<'E'\np='a.py'\ns=open(p).read()\ns=s.replace('a','b')\nopen(p,'w').write(s)\nE"
    for (c, about, want) in [
        (change, "", .aendert), (change + "\ngrep -n b a.py", "Show the call sites", .aendert), ("python3 -c \"import json; print(sum(json.load(open('a.json'))))\"; sleep 3", "", .daten),
        ("python3 - <<'E'\nfrom PIL import Image\nimg.save('a.png')\nE", "", .malt), ("python3 - <<'E'\nopen('neu.py','w').write('x')\nE", "", .schreibt),
        ("python3 x.py", "Draw a small chart as PNG", .malt), ("./x", "Count menu items before and after quitting", .daten), ("cat a.json", "Print statistics per region", .daten), ("cat a.json", "Show the settings", .liest),
        ("grep -rl alt src | xargs sed -i '' 's/alt/neu/g'", "Find the old name and replace it everywhere", .aendert), ("grep -rl alt src | xargs sed -i '' 's/alt/neu/g'", "", .aendert), ("grep -rn x src", "Check who else uses x", .sucht),
        ("printf 'x' > a.swift && xcrun swiftc -o a a.swift && ./a", "Compile a small program", .baut), ("swiftc a.swift && ./a", "Render the overview", .malt), ("npm test", "Check that nothing broke", .testet), ("git push", "Show the result", .laedtHoch),
        ("cp a.json a.json.bak", "", .kopiert), ("cp a.json a.json.bak", "Back up the settings", .sichert), ("cmp a b && echo gleich", "", .prueft), ("./x --verify", "Verify the signature", .prueft), ("pkill -f server", "", .raeumtAuf), ("killall Dock", "", .raeumtAuf),
        ("osascript -e 'tell application \"X\" to quit'; sleep 1; open X.app", "Quit the old instance and launch the new one", .startet), ("curl -s https://x.y | head", "Search the archive for images", .recherchiert), ("screencapture -x a.png", "", .fotografiert),
        ("sleep 30; echo fertig", "", .geduldig), ("sleep 30", "Pause before the next step", .geduldig), ("./export; sleep 2", "", .befehl), ("./a", "Dateien ändern", .aendert), ("./a", "Code lesen", .liest), ("./a", "Irgendwas", .befehl),
    ] as [(String, String, Reaction)] { let got = Classify.command(c, about: about); check(got == want, "\(c.debugDescription) «\(about)»: \(got) statt \(want)") }
    // 12. Werkzeuge
    for (tool, input, want) in [
        ("mcp__computer-use__screenshot", [:], .fotografiert), ("mcp__Claude_Browser__computer", ["action": "screenshot"], .fotografiert), ("mcp__Claude_Browser__computer", ["action": "left_click"], .browst), ("mcp__computer-use__wait", [:], .geduldig),
        ("Artifact", [:], .laedtHoch), ("mcp__claude-artifacts__publish_files", [:], .laedtHoch), ("mcp__claude-artifacts__reply_comment", [:], .post), ("TaskStop", [:], .raeumtAuf), ("mcp__terminal__read_terminal", [:], .liest), ("mcp__terminal__run_in_terminal", ["command": "npm test"], .testet),
        ("mcp__a1b2c3d4-0000-4000-8000-000000000008__get_sleep_data", [:], .trainiert), ("mcp__a1b2c3d4-0000-4000-8000-000000000003__get_exercise_history", [:], .trainiert), ("mcp__a1b2c3d4-0000-4000-8000-000000000001__generate", [:], .malt), ("mcp__a1b2c3d4-0000-4000-8000-000000000005__search_trials", [:], .forscht),
        ("mcp__a1b2c3d4-0000-4000-8000-000000000002__read", [:], .liest), ("mcp__a1b2c3d4-0000-4000-8000-000000000002__update", [:], .aendert), ("mcp__visualize__read_me", [:], .lernt), ("mcp__ccd_view__show_pane", [:], .zeigt), ("mcp__ccd_session_mgmt__send_message", [:], .delegiert), ("ReadNotifications", [:], .liest),
        ("Write", ["file_path": "/u/.claude/projects/x/memory/a.md"], .merkt), ("Write", ["file_path": "/x/a.md"], .schreibt),
    ] as [(String, [String: Any], Reaction)] { let got = Classify.tool(tool, input); check(got == want, "\(tool): \(got) statt \(want)") }
}

/// Echter Weg: Hook-Programm → privater Socket → Antwort auf stdout.
/// Zählt die gerade aktiven Agents: aus Meldungen und aus den Protokollen der Workflows.
func agents() {
    var t = Date(timeIntervalSince1970: 2_000_000)
    let s = Store()
    s.now = { t }
    func tell(_ name: String, _ agent: String? = nil, tool: String? = nil, _ extra: [String: Any] = [:]) { s.handle(event(name, tool: tool, agent: agent, extra: extra), app: "-") { _ in } }
    var running: Int { s.sessions["s1"]!.agentsRunning }
    tell("UserPromptSubmit"); tell("PreToolUse", tool: "Agent"); tell("SubagentStart", "a1"); tell("SubagentStart", "a2")
    check(running == 2, "zwei aktiv")
    tell("PreToolUse", "a3", tool: "Read"); tell("PreToolUse", "a3", tool: "Bash"); tell("SubagentStop", "a1")
    check(running == 2, "nur aktive zählen, auch ohne Startmeldung: \(running)")
    tell("PostToolUse", tool: "Agent"); tell("Stop"); t += 3
    check(s.sessions["s1"]!.reaction(t) == .delegiert, "nicht fertig, solange Agents arbeiten")
    t += 10
    check(s.sessions["s1"]!.reaction(t) == .delegiert && Words.long(s.sessions["s1"]!, .delegiert, now: t) == "lässt 2 Agents arbeiten", "Agents im Hintergrund: Team statt fertig")
    s.markSeen("s1"); t += 1000
    check(s.sessions["s1"]!.reaction(t) == .delegiert, "schläft nicht, solange Agents arbeiten")
    tell("SubagentStop", "a2"); tell("SubagentStop", "a3")
    check(running == 0 && s.sessions["s1"]!.reaction(t) != .delegiert, "alle fertig")
    // Workflow: Meldungen und Protokoll nennen dieselben Agents, gezählt wird jeder einmal
    tell("SubagentStart", "w1"); tell("SubagentStart", "w2"); tell("SubagentStart", "x")
    check(s.setAgents("s1", .init(started: ["w1", "w2", "w3"], running: ["w1", "w2", "w3"], open: true), vanished: []) && running == 4, "nicht doppelt: \(running)")
    check(!s.setAgents("s1", .init(started: ["w1", "w2", "w3"], running: ["w1", "w2", "w3"], open: true), vanished: []), "nichts Neues")
    check(s.setAgents("s1", .init(started: ["w1", "w2", "w3"], running: ["w3"], open: true), vanished: []) && running == 2, "das Protokoll weiß, wer fertig ist: \(running)")
    _ = s.setAgents("s1", .init(started: ["w1", "w2", "w3"], running: [], open: true), vanished: ["x"])
    check(running == 0 && s.sessions["s1"]!.reaction(t) == .delegiert, "zwischen zwei Schritten bleibt es beim Team")
    _ = s.setAgents("s1", .init(), vanished: [])
    check(running == 0 && !s.sessions["s1"]!.delegating, "Workflow zu Ende")
    tell("SubagentStart", "k"); tell("Interrupt"); check(running == 0, "abgebrochen")
    tell("SubagentStart", "k"); tell("SessionStart", nil, ["source": "resume"]); check(running == 0, "neu gestartet")

    // Protokolle auf der Platte, so wie Claude Code sie schreibt
    let fm = FileManager.default, root = Paths.base + "/agenten/", id = "11111111-2222-3333-4444-555555555555", base = root + "p/" + id
    try? fm.removeItem(atPath: root)
    let flow = base + "/subagents/workflows/wf_1", journal = flow + "/journal.jsonl", end = base + "/workflows/wf_1.json", now = Date()
    for d in [flow, base + "/workflows/scripts"] { try! fm.createDirectory(atPath: d, withIntermediateDirectories: true) }
    fm.createFile(atPath: base + ".jsonl", contents: Data())
    func date(_ path: String, _ seconds: Double, born: Bool = false) { try! fm.setAttributes([born ? .creationDate : .modificationDate: now.addingTimeInterval(seconds)], ofItemAtPath: path) }
    func add(_ text: String, _ seconds: Double) {
        if !fm.fileExists(atPath: journal) { fm.createFile(atPath: journal, contents: Data()) }
        let f = FileHandle(forWritingAtPath: journal)!; _ = try! f.seekToEnd(); try! f.write(contentsOf: Data(text.utf8)); try! f.close(); date(journal, seconds)
    }
    func start(_ a: String) -> String { #"{"type":"started","key":"v2:1","agentId":"\#(a)","label":"L","phase":"P"}"# + "\n" }
    func done(_ a: String, _ type: String = "result") -> String { #"{"type":"\#(type)","key":"v2:1","agentId":"\#(a)","result":"\"type\":\"started\""}"# + "\n" }
    let log = WorkflowLog(root: root)
    func look(_ transcript: String = "", _ later: Double = 0) -> WorkflowLog.Count { log.count(id, transcript: transcript, now: now.addingTimeInterval(later)) }
    check(look() == .init(), "noch kein Workflow")
    add(#"{"type":"launched"}"# + "\n" + (1...14).map { start("a\($0)") }.joined(), -60)
    check(look().running.count == 14 && look().open, "14 aktiv: \(look().running.count)")
    add(done("a1") + done("a2", "failed") + String(start("a15").prefix(30)), -50)
    check(look().running.count == 12, "fertig und gescheitert zählt nicht mehr, halbe Zeile wartet: \(look().running.count)")
    add(String(start("a15").dropFirst(30)), -49)
    check(look(base + ".jsonl").running.count == 13 && look().started.count == 15, "halbe Zeile ergänzt")
    fm.createFile(atPath: end, contents: Data("{}".utf8)); date(end, -48)
    check(look() == .init() && WorkflowLog(root: root).count(id, transcript: "") == .init(), "abgebrochen: keiner mehr da, auch nach einem Neustart der App")
    // Fortgesetzt: nur neue Agents zählen, nicht die 13 ohne Ende von vorhin
    for i in 1...15 { let f = flow + "/agent-a\(i).jsonl"; fm.createFile(atPath: f, contents: Data()); date(f, -90, born: true); date(f, -49) }
    add(start("b1") + start("b2"), -20)
    fm.createFile(atPath: flow + "/agent-b1.jsonl", contents: Data())
    check(look().running == ["b1", "b2"], "fortgesetzt: \(look().running)")
    // Claude mitten im Workflow beendet: nach einer Viertelstunde ohne Lebenszeichen vorbei
    date(flow + "/agent-b1.jsonl", 0)
    check(look("", 14 * 60).running.count == 2 && !look("", 16 * 60).open, "verschwundener Workflow")
    check(log.count(id, transcript: "/etc/passwd.jsonl") == .init() && log.count("../x", transcript: "") == .init() && log.count(id, transcript: root + "../fremd.jsonl") == .init(), "liest nur bei Claude Code")
    fm.createFile(atPath: base + "/subagents/agent-lang.jsonl", contents: Data())
    let old = now.addingTimeInterval(-3600)
    check(log.vanished(["lang": old, "weg": old, "neu": now, "../../x": now], id, transcript: "") == ["weg", "../../x"], "verschwundene Agents")
    try? fm.removeItem(atPath: root)
}

/// Das kleine Fenster: rennende Agents und Wochenlimit.
func smallWindow(to dir: String) {
    check((1...4).allSatisfy { Race.runners($0) == 1 } && (5...9).allSatisfy { Race.runners($0) == 2 } && (10...40).allSatisfy { Race.runners($0) == 3 } && Race.runners(0) == 1, "je Drittel einer mehr")

    // Eine ganze Runde und der Übergang in die nächste: Rennen und Überholen statt Karussell
    var crash = 0, hover = 0, outside = 0, busy = 0, leap = 0.0, back = 0.0, seen = Set<String>(), before: [(x: Double, up: Double, air: Bool)] = []
    let dt = 0.01
    for t in stride(from: 0.0, to: Race.cycle * 1.3, by: dt) {
        let p = (0..<3).map { Race.spot($0, t) }, shelves = Race.shelves(t)
        for i in 0..<3 {
            for j in 0..<i where abs(p[i].x - p[j].x) < Race.width && abs(p[i].up - p[j].up) < Race.height { crash += 1 }
            // Wer oben läuft, hat unter jedem Fuß eine Plattform
            if !p[i].air, p[i].up == Race.upper, !shelves.contains(where: { $0.lowerBound <= p[i].x + 1.5 && $0.upperBound >= p[i].x + Race.width - 1.5 }) { hover += 1 }
            if p[i].x < 0 || p[i].x + Race.width > Double(TrayView.size.width) || Race.floor - p[i].up - Race.height < 0 { outside += 1 }
            for (n, slot) in Race.slots.enumerated() where !p[i].air && p[i].up == 0 && abs(p[i].x - slot) < 1 { seen.insert("\(i)-\(n)") }
        }
        if p.filter({ $0.up > 0 }).count > 1 { busy += 1 }
        for (a, b) in zip(p, before) { leap = max(leap, abs(a.x - b.x), abs(a.up - b.up)); back = max(back, (b.x - a.x) / dt) }
        before = p
        for (a, b) in zip(shelves, shelves.dropFirst()) where b.lowerBound - a.upperBound < 4 { hover += 1 }
    }
    check(crash == 0 && hover == 0 && outside == 0, "Zusammenstöße \(crash), ohne Plattform \(hover), außerhalb \(outside)")
    check(busy == 0 && leap < 1 && seen.count == 9, "nur einer springt (\(busy)), flüssig (\(leap)), Plätze gewechselt (\(seen.count) von 9)")
    check(back < Race.speed / 2, "Überholte rennen weiter vorwärts und rutschen nicht zurück: \(back) von \(Race.speed) Punkten je Sekunde")
    check(Set(Race.passes.map(\.length)).count == Race.passes.count, "kein fester Takt")

    // Hereinlaufen, dazukommen, hinauslaufen
    var race = Race(), now = 0.0
    func run(_ n: Int, _ seconds: Double) { for _ in 0..<Int(seconds * 24) { now += 1 / 24; race.advance(to: now, runners: n, power: 0.5) } }
    check(race.empty && race.position(0, 0).x < -Race.width, "am Anfang leer")
    run(1, 1.5); check(race.place == [0, -1, -1], "einer: \(race.place)")
    run(3, 1.5); check(race.place == [0, 0, 0], "drei: \(race.place)")
    run(2, 0.4); check(race.place[2] > 0 && race.place[2] < 1 && race.place[0] == 0, "der Dritte läuft hinaus")
    run(3, 0.5); check(race.place == [0, 0, 0], "und kommt zurück, ohne zu springen")
    run(0, 1.5); check(race.empty, "alle fertig")
    run(1, 0.2); check(race.place[0] < 0, "beim nächsten Mal wieder von links")
    let clock = race.clock; now += 500; race.advance(to: now, runners: 1, power: 0); check(race.clock - clock < 0.3, "nach einer Pause kein Sprung")

    // Bilder: jede Zahl von Rennern sieht anders aus, das Wochenlimit ist gut zu unterscheiden
    func shot(_ name: String? = nil, _ f: (TrayView) -> Void) -> [UInt8] {
        let v = TrayView(frame: NSRect(origin: .zero, size: TrayView.size)); v.frozen = 3.3; v.outfit = Outfit(look: .klassik); f(v)
        let c = CGContext(data: nil, width: 108, height: 60, bitsPerComponent: 8, bytesPerRow: 432, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 108, height: 60))
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        v.draw(v.bounds)
        NSGraphicsContext.restoreGraphicsState()
        if let name { try? NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        return [UInt8](Data(bytes: c.data!, count: 432 * 60))
    }
    func bodies(_ d: [UInt8]) -> Int { stride(from: 0, to: d.count, by: 4).filter { d[$0] == 229 && d[$0 + 1] == 128 && d[$0 + 2] == 90 }.count }
    let crowd = [3, 7, 14].map { n in bodies(shot("klein-agents-\(n)") { $0.inside = .race; $0.ultracode = true; $0.agents = n }) }
    check(crowd[0] > 150 && crowd[1] > crowd[0] * 17 / 10 && crowd[2] > crowd[0] * 26 / 10, "ein, zwei, drei Tiere: \(crowd)")
    func colored(_ d: [UInt8]) -> Int {
        var n = 0
        for i in stride(from: 0, to: d.count, by: 4) { let sum: Int = Int(d[i]) + Int(d[i + 1]) + Int(d[i + 2]); if sum > 60 { n += 1 } }
        return n
    }
    for a in WeekArt.allCases {
        let shots = [0.0, 0.13, 0.55, 0.8, 0.93, 1].map { p in shot("klein-\(a.rawValue)-\(Int(p * 100))") { $0.inside = .week; $0.weekArt = a; $0.ultracode = true; $0.week = Week(part: p, gone: 0.24, until: 1) } }
        check(Set(shots).count == 6, "\(a): jeder Stand sieht anders aus")
        check(shot { $0.inside = .week; $0.weekArt = a; $0.week = Week(part: 0.55) } != shots[2], "\(a): Lila nur bei Ultracode")
        check(shot { $0.inside = .week; $0.weekArt = a; $0.week = Week(part: 0.55, old: true) } != shot { $0.inside = .week; $0.weekArt = a; $0.week = Week(part: 0.55) }, "\(a): alte Werte blass")
        check(colored(shot { $0.inside = .week; $0.weekArt = a }) > 200, "\(a): auch ohne Wert etwas zu sehen")
        // Zahl und Wort dürfen nicht am Rand abgeschnitten sein
        if a != .pegel, a != .tage {
            var edge = false
            for d in shots { for y in 15..<60 where a != .herzen && d[y * 432 + 107 * 4] > 60 { edge = true } }
            check(!edge, "\(a): nichts am rechten Rand abgeschnitten")
        }
    }
    // Kaffeetasse und Energy-Dose werden im Lauf der Woche leerer; der Kaffee bleibt braun, der Energydrink lila
    func drink(_ part: Double?, ultra: Bool, _ r: Int, _ g: Int, _ b: Int) -> Int {
        let d = shot { $0.inside = .week; $0.weekArt = .kaffee; $0.ultracode = ultra; $0.week = Week(part: part) }
        var n = 0
        for i in stride(from: 0, to: d.count, by: 4) where abs(Int(d[i]) - r) < 3 && abs(Int(d[i + 1]) - g) < 3 && abs(Int(d[i + 2]) - b) < 3 { n += 1 }
        return n
    }
    let stages = [0.0, 0.14, 0.3, 0.45, 0.6, 0.8, 1]
    for (name, ultra, r, g, b) in [("Kaffee", false, 0x8E, 0x55, 0x30), ("Energy", true, 0x9A, 0x3B, 0xFF)] {
        let left = stages.map { drink($0, ultra: ultra, r, g, b) }
        check(zip(left, left.dropFirst()).allSatisfy { $0 > $1 } && left[0] > 600 && left.last! == 0, "\(name) wird immer weniger: \(left)")
        check(drink(0.14, ultra: !ultra, r, g, b) == 0 && drink(nil, ultra: ultra, r, g, b) == 0, "\(name) nur im eigenen Zustand, ohne Wert leer")
    }
    let animal = shot { $0.setReaction(.liest) }
    check(animal != shot { $0.inside = .week } && bodies(animal) == 0, "bei geschlossener Leiste das große Tier")
}

func connection(hook: String, strangerHook: String) {
    let store = Store(), server = HookServer()
    var last: Ask?, hungUp = 0
    try! server.start { e, app, line in
        let a = store.handle(e, app: app) { line.send($0) }
        if let a { last = a; line.onHangUp = { hungUp += 1; store.hangUp(a.id) }; line.watch() }
    }
    func run(_ e: [String: Any], wait: Bool, env: [String: String]? = nil, _ program: String? = nil) -> (Process, Pipe) {
        let p = Process(), i = Pipe(), o = Pipe()
        p.executableURL = URL(fileURLWithPath: program ?? hook); p.arguments = wait ? ["--wait"] : []
        if let env { p.environment = ProcessInfo.processInfo.environment.merging(env) { $1 } }
        p.standardInput = i; p.standardOutput = o
        try! p.run()
        let d = try! JSONSerialization.data(withJSONObject: e)
        DispatchQueue.global().async { i.fileHandleForWriting.write(d); try? i.fileHandleForWriting.close() }
        return (p, o)
    }
    func spin(_ s: Double = 5, until ok: () -> Bool) { let end = Date() + s; while !ok(), Date() < end { RunLoop.main.run(until: Date() + 0.01) } }

    let big = String(repeating: "ä", count: 1_500_000)
    let t0 = Date()
    let (p1, o1) = run(event("PreToolUse", tool: "Write", input: ["file_path": "/x/ü.txt", "content": big]), wait: false)
    spin { !p1.isRunning }
    check(!p1.isRunning && o1.fileHandleForReading.readDataToEndOfFile().isEmpty && store.sessions["s1"]?.file == "ü.txt", "große Statusmeldung (3 MB)")
    print(String(format: "  Statusmeldung mit 3 MB: %.0f ms", Date().timeIntervalSince(t0) * 1000))
    let t1 = Date()
    let (p1b, _) = run(event("PreToolUse", tool: "Bash", input: ["command": "ls"]), wait: false)
    spin { !p1b.isRunning }
    print(String(format: "  normale Statusmeldung: %.0f ms", Date().timeIntervalSince(t1) * 1000))

    let (p2, o2) = run(event("PermissionRequest", tool: "AskUserQuestion", input: ["questions": [q("Größe?", ["S", "M"])]]), wait: true)
    spin { last != nil }
    spin(0.5) { false }
    check(p2.isRunning, "Hook wartet auf dich")
    if let last { store.answer(last, choices: [[1]]) }
    spin { !p2.isRunning }
    let d = ((json(o2.fileHandleForReading.readDataToEndOfFile())?["hookSpecificOutput"] as? NSDictionary)?["decision"] as? NSDictionary)
    check((d?["updatedInput"] as? NSDictionary)?["answers"] as? NSDictionary == ["Größe?": "M"], "Antwort kommt beim Hook an")
    check(hungUp == 0, "kein falsches Auflegen")

    let (p3, _) = run(event("PermissionRequest", tool: "Bash", input: ["command": "ls"]), wait: true)
    spin { store.asks.count == 1 }
    check(store.asks.count == 1, "zweite Anfrage")
    p3.terminate()
    spin { store.asks.isEmpty }
    check(store.asks.isEmpty && hungUp == 1, "beendeter Hook räumt die Anfrage weg")

    // App nicht da: Hook endet sofort und stumm
    // Schalter vom Start: nur die vier bekannten, und nur harmlose Werte
    func launched(_ id: String, _ env: [String: String]) -> [String: String]? { let (p, _) = run(event("PreToolUse", id, tool: "Read"), wait: false, env: env); spin { !p.isRunning && store.sessions[id] != nil }; return store.sessions[id]?.launch }
    check(launched("l1", ["DISABLE_AUTO_COMPACT": "1", "CLAUDE_CODE_AUTO_COMPACT_WINDOW": "500k", "ANDERES": "geheim"]) == ["DISABLE_AUTO_COMPACT": "1", "CLAUDE_CODE_AUTO_COMPACT_WINDOW": "500k"], "Schalter kommen an, sonst nichts")
    check(launched("l2", ["DISABLE_COMPACT": "1 2", "DISABLE_AUTO_COMPACT": "", "CLAUDE_CODE_AUTO_COMPACT_WINDOW": "1\n2", "CLAUDE_AUTOCOMPACT_PCT_OVERRIDE": String(repeating: "9", count: 13)]) == [:], "seltsame Werte bleiben draußen")
    let all = Dictionary(uniqueKeysWithValues: AutoCompact.switches.map { ($0, "123456789012") }); check(launched("l3", all.merging(["__CFBundleIdentifier": String(repeating: "b", count: 250)]) { $1 }) == all, "auch die längste Kopfzeile passt")
    check(launched("l4", ["__CFBundleIdentifier": "com.x.y"]) == [:] && store.sessions["l4"]?.app == "com.x.y", "ohne Schalter wie bisher")

    let (p4, o4) = run(event("PermissionRequest", tool: "Bash", input: ["command": "ls"]), wait: true, env: ["TOUCHPET_DIR": "/nonexistent"])
    spin(2) { !p4.isRunning }
    check(!p4.isRunning && p4.terminationStatus == 0 && o4.fileHandleForReading.readDataToEndOfFile().isEmpty, "ohne App passiert nichts")

    // Dieses Testprogramm ist für `strangerHook` nicht die echte App: Er darf ihm nichts schicken und nichts glauben.
    let (p5, o5) = run(event("PermissionRequest", "fremd", tool: "Bash", input: ["command": "ls"]), wait: true, strangerHook)
    spin(2) { !p5.isRunning }
    spin(0.2) { false }
    check(!p5.isRunning && o5.fileHandleForReading.readDataToEndOfFile().isEmpty && store.sessions["fremd"] == nil, "fremde Gegenstelle wird ignoriert")

    // Schutz: nur für den eigenen Benutzer, nur eine App
    let fm = FileManager.default
    func mode(_ p: String) -> Int { ((try? fm.attributesOfItem(atPath: p))?[.posixPermissions] as? Int ?? 0) }
    check(mode(Paths.base) == 0o700, "Ordner 0700")
    check(mode(Paths.base + "/hook.sock") & 0o077 == 0, "Socket nur für dich")
    var second = false
    do { try HookServer().start { _, _, _ in } } catch HookServer.Failure.alreadyRunning { second = true } catch {}
    check(second, "zweite App startet nicht")
}

func images(to dir: String) {
    func save(_ v: NSView, _ name: String) {
        let k = 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width) * k, pixelsHigh: Int(v.bounds.height) * k, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = v.bounds.size
        NSGraphicsContext.saveGraphicsState()
        let g = NSGraphicsContext(bitmapImageRep: rep)!
        let c = g.cgContext
        c.setFillColor(.black); c.fill(v.bounds)
        c.translateBy(x: 0, y: v.bounds.height); c.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        v.draw(v.bounds)
        NSGraphicsContext.restoreGraphicsState()
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "/" + name + ".png"))
    }
    // Jede Reaktion in jedem Stil: gezeichnet, unverwechselbar und (außer bei Standbildern) in Bewegung
    func pixels(_ r: Reaction, _ l: Look, _ t: Double, ultra: Bool = false) -> Data {
        let c = CGContext(data: nil, width: 108, height: 60, bitsPerComponent: 8, bytesPerRow: 432, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 1, y: -1)
        Mascot.draw(c, bounds: CGRect(x: 0, y: 0, width: 108, height: 60), r, t: t, outfit: Outfit(look: l, ultra: ultra), backing: 1)
        return Data(bytes: c.data!, count: 432 * 60)
    }
    let began = Date()
    for l in Look.allCases {
        var seen: [Data: Reaction] = [:]
        for r in Reaction.allCases {
            let frames = stride(from: 0.3, to: 6, by: 0.37).map { pixels(r, l, $0) }
            check(Set(frames).count >= 4, "\(l.rawValue)/\(r.rawValue) bewegt sich kaum: \(Set(frames).count) Bilder")
            if let other = seen[frames[2]] { check(false, "\(l.rawValue): \(r.rawValue) sieht aus wie \(other.rawValue)") }
            seen[frames[2]] = r
        }
    }
    print(String(format: "  %d Reaktionen × %d Stile, %.2f ms pro Bild", Reaction.allCases.count, Look.allCases.count, Date().timeIntervalSince(began) * 1000 / Double(Reaction.allCases.count * Look.allCases.count * 16)))
    // Ultracode: jede Szene bekommt etwas Lilanes, nur die Signale und die Gitarren-Nummer bleiben, wie sie sind
    let signals: Set<Reaction> = [.fertigKurz, .abgelehnt, .gestoppt, .limit, .rockt]
    func count(_ d: Data, _ c: RGB) -> Int {
        let want = [c.r, c.g, c.b].map { Int(($0 * 255).rounded()) }
        return stride(from: 0, to: d.count, by: 4).filter { i in (0..<3).allSatisfy { abs(Int(d[i + $0]) - want[$0]) <= 1 } }.count
    }
    for l in Look.allCases {
        var seen: [Data: Reaction] = [:]
        for r in Reaction.allCases {
            let times = Array(stride(from: 0.3, to: 9, by: 0.37))
            let off = times.map { pixels(r, l, $0) }, on = times.map { pixels(r, l, $0, ultra: true) }
            if l == .retro { check(zip(off, on).allSatisfy { $0 != $1 }, "retro/\(r.rawValue): Bildschirm wird nicht lila") }
            else { check((off == on) == signals.contains(r), "\(l.rawValue)/\(r.rawValue): Ultracode-Akzent \(off == on ? "fehlt" : "unerwartet")") }
            if let other = seen[on[2]] { check(false, "\(l.rawValue): \(r.rawValue) sieht bei Ultracode aus wie \(other.rawValue)") }
            seen[on[2]] = r
            // Das Tier selbst bleibt orange (in diesen drei Szenen haben auch Requisiten seine Farbe).
            if l == .klassik, ![.denkt, .delegiert, .fragt].contains(r) {
                let a = off.map { count($0, Ink.body.rgb) }.reduce(0, +), b = on.map { count($0, Ink.body.rgb) }.reduce(0, +)
                check(Double(b) > Double(a) * 0.94, "\(r.rawValue): Tier verliert bei Ultracode seine Farbe \(a) → \(b)")
            }
        }
    }
    let coffee = pixels(.kaffee, .klassik, 0.3), purple = pixels(.kaffee, .klassik, 0.3, ultra: true)
    check(count(coffee, Ink.wood.rgb) > 0 && count(coffee, Ink.ultra.rgb) == 0 && count(purple, Ink.wood.rgb) == 0 && count(purple, Ink.ultra.rgb) > count(coffee, Ink.wood.rgb), "Kaffee ist bei Ultracode lila")

    // Die Welt dahinter: Text bleibt lesbar, Blitze nur im freien Bereich, und sie bewegt sich
    func world(_ t: Double, _ l: Look, agents: Int = 0, fade: CGFloat = 0) -> Data {
        let c = CGContext(data: nil, width: 1232, height: 60, bitsPerComponent: 8, bytesPerRow: 4928, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(.black); c.fill(CGRect(x: 0, y: 0, width: 1232, height: 60))
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        UltraWorld.draw(c, CGRect(x: 0, y: 0, width: 616, height: 30), Weather(power: Weather.power(agents: agents), clock: t), look: l, home: 28, texts: [62...250, 356...616], fade: fade)
        return Data(bytes: c.data!, count: 4928 * 60)
    }
    func light(_ d: Data, _ i: Int) -> Double {
        func lin(_ v: UInt8) -> Double { let x = Double(v) / 255; return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(d[i]) + 0.7152 * lin(d[i + 1]) + 0.0722 * lin(d[i + 2])
    }
    // Schriftfarben auf der Leiste, je mit ihrem Bereich (von x, bis x, von y, bis y in halben Punkten)
    let inks: [(String, Double, StrideTo<Int>, StrideTo<Int>)] = [
        ("Name des Chats", 0.51, stride(from: 126, to: 498, by: 2), stride(from: 4, to: 30, by: 2)), ("Status", 0.71, stride(from: 126, to: 498, by: 2), stride(from: 32, to: 54, by: 2)),
        ("Namen der Anzeigen", 0.60, stride(from: 714, to: 1230, by: 2), stride(from: 6, to: 32, by: 2))]
    for l in [Look.klassik, .weich] {
        for agents in [0, 7, 14] {
            var worst = 0.0, where_ = "", frames = Set<Data>(), flash = 0
            let times = Array(stride(from: 100.05, to: 140, by: 0.65)), shots = times.map { world($0, l, agents: agents) }
            for (name, ink, xs, ys) in inks {
                var weak = 0, all = 0
                for d in shots { for x in xs { for y in ys { all += 1; if (ink + 0.05) / (light(d, y * 4928 + x * 4) + 0.05) < 3.5 { weak += 1 } } } }
                let part = Double(weak) / Double(all)
                if part >= worst { worst = part; where_ = name }
            }
            for d in shots {
                frames.insert(d)
                if stride(from: 504, to: 708, by: 2).contains(where: { x in stride(from: 2, to: 30, by: 2).contains { light(d, $0 * 4928 + x * 4) > 0.3 } }) { flash += 1 }
            }
            check(worst < 0.03, "\(l.rawValue), \(agents) Agents: \(where_) schlecht lesbar (\(worst))")
            check(frames.count > 50 && flash >= 3, "\(l.rawValue), \(agents) Agents: Welt bewegt sich, \(frames.count) Bilder, \(flash) mit Blitz")
            print(String(format: "  %@ mit %d Agents: höchstens %.1f %% hinter Schrift mit wenig Kontrast (%@), Blitz auf %d von %d Bildern", l.rawValue, agents, 100 * worst, where_, flash, times.count))
        }
    }

    // Mehr Agents: heller und unruhiger, ab 14 gleich
    func glow(_ n: Int) -> Double { (0..<12).map { k in let d = world(200 + Double(k) * 3.1, .klassik, agents: n); return stride(from: 0, to: d.count, by: 64).reduce(0) { $0 + light(d, $1) } }.reduce(0, +) }
    func unrest(_ n: Int) -> Int {
        (0..<12).map { k in
            let at = 200 + Double(k) * 3.1, a = world(at, .klassik, agents: n), b = world(at + 0.1 * Weather.speed(Weather.power(agents: n)), .klassik, agents: n)
            return stride(from: 0, to: a.count, by: 4).filter { i in (0..<3).contains { abs(Int(a[i + $0]) - Int(b[i + $0])) > 12 } }.count
        }.reduce(0, +)
    }
    let steps = [0, 2, 4, 7, 10, 14], bright = steps.map(glow), moves = steps.map(unrest)
    check(zip(bright, bright.dropFirst()).allSatisfy { $0 * 1.08 < $1 } && bright.last! > bright[0] * 4, "mit jedem Schritt heller: \(bright)")
    check(zip(moves, moves.dropFirst()).allSatisfy { $0 < $1 } && moves.last! > moves[0] * 4, "mit jedem Schritt unruhiger: \(moves)")
    check(world(5, .klassik, agents: 14) == world(5, .klassik, agents: 40), "ab 14 Agents ist Schluss")
    print("  Helligkeit bei \(steps) Agents:", bright.map { String(format: "%.1f×", $0 / bright[0]) }.joined(separator: " "), "| Bewegung:", moves.map { String(format: "%.1f×", Double($0) / Double(moves[0])) }.joined(separator: " "))

    // Die Stärke zieht fließend auf und beruhigt sich wieder; die Uhr springt nie
    var sky = Weather(), now = 0.0, before = sky, jump = 0.0
    func blow(_ n: Int, _ seconds: Double) { for _ in 0..<Int(seconds * 20) { now += 0.05; sky.advance(to: now, agents: n); jump = max(jump, sky.clock - before.clock); check(sky.clock >= before.clock, "Uhr läuft vorwärts"); before = sky } }
    blow(0, 1); check(sky.power == 0 && sky.nextFrame(agents: 0) == nil, "Ruhe braucht keine eigenen Bilder")
    blow(14, 1); check(sky.power > 0.4 && sky.power < 0.8, "zieht auf: \(sky.power)")
    blow(14, 8); check(sky.power == 1, "voller Sturm")
    blow(0, 1.5); check(sky.power > 0.3 && sky.power < 0.8, "beruhigt sich langsam: \(sky.power)")
    blow(0, 20); check(sky.power == 0 && jump < 0.36, "wieder ruhig, ohne Sprünge")
    now += 3600; sky.advance(to: now, agents: 0); check(sky.clock - before.clock < 0.6, "nach einer Pause kein Sprung")

    // Beide Ränder laufen kurz in Schwarz aus, aber nur der Hintergrund
    func column(_ d: Data, _ x: Int) -> Double { stride(from: 0, to: 60, by: 1).reduce(0) { $0 + light(d, $1 * 4928 + x * 4) } }
    for n in [0, 14] {
        let hard = world(9, .klassik, agents: n), soft = world(9, .klassik, agents: n, fade: 26)
        check(column(hard, 0) > 0.05 && column(soft, 0) < 0.005 * column(hard, 0) + 0.02, "\(n) Agents: links außen schwarz, \(column(hard, 0)) → \(column(soft, 0))")
        var changed = 0
        for i in 0..<hard.count where (52..<1180).contains((i % 4928) / 4) && hard[i] != soft[i] { changed += 1 }
        check(changed == 0, "\(n) Agents: zwischen den Rändern unverändert")
        check(column(hard, 1231) > 0.05 && column(soft, 1231) < 0.005 * column(hard, 1231) + 0.02, "\(n) Agents: rechts außen schwarz, \(column(hard, 1231)) → \(column(soft, 1231))")
    }

    // Die Wiese: wächst mit dem Kontext bis zu dem Punkt, an dem zusammengefasst wird
    check(Growth.part(used: 367_000, size: 1_000_000, compact: 367_000) == 1 && Growth.part(used: 100_000, size: 1_000_000, compact: 400_000) == 0.25 && Growth.part(used: 250_000, size: 1_000_000, compact: nil) == 0.25, "voll beim Zusammenfassen, sonst am Ende")
    check(Growth.part(used: nil, size: 1_000_000, compact: 1) == 0 && Growth.part(used: 5, size: nil, compact: nil) == 0 && Growth.part(used: 9, size: 5, compact: nil) == 1, "unbekannt ist kahl, mehr als voll geht nicht")
    let stages: [CGFloat] = [0, 0.05, 0.12, 0.25, 0.4, 0.55, 0.7, 0.85, 1]
    let tall = stages.map { p in (0..<411).map { Double(Meadow.height($0, p).rounded()) }.reduce(0, +) / 411 }
    check(zip(tall, tall.dropFirst()).allSatisfy { $1 - $0 > 0.25 } && tall.last! < 13, "jede Stufe sichtbar höher: \(tall)")
    check((0..<411).allSatisfy { i in stride(from: CGFloat(0), to: 0.99, by: 0.03).allSatisfy { Meadow.height(i, $0) <= Meadow.height(i, $0 + 0.03) && Meadow.height(i, $0, back: true) <= Meadow.height(i, $0 + 0.03, back: true) } }, "kein Halm wird beim Wachsen kürzer")
    func meadow(_ t: Double, _ l: Look, _ part: CGFloat, fade: CGFloat = 0) -> Data {
        let c = CGContext(data: nil, width: 1232, height: 60, bitsPerComponent: 8, bytesPerRow: 4928, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(.black); c.fill(CGRect(x: 0, y: 0, width: 1232, height: 60))
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        Meadow.draw(c, CGRect(x: 0, y: 0, width: 616, height: 30), Growth(part: part, clock: t), look: l, texts: [62...250, 356...616], fade: fade)
        return Data(bytes: c.data!, count: 4928 * 60)
    }
    for l in Look.allCases {
        var worst = 99.0
        for p in [0.3, 0.7, 1] as [CGFloat] { for t in [2.0, 9.5, 17] { let d = meadow(t, l, p); for (_, ink, xs, ys) in inks { for x in xs { for y in ys { worst = min(worst, (ink + 0.05) / (light(d, y * 4928 + x * 4) + 0.05)) } } } } }
        check(worst > 4.5, "\(l.rawValue): Schrift vor der Wiese gut lesbar (\(worst))")
        check(meadow(2, l, 1) != meadow(2.6, l, 1) && meadow(2, l, 0.5) == meadow(2, l, 0.5), "\(l.rawValue): der Wind weht, sonst bleibt alles gleich")
    }
    check((0..<60).allSatisfy { let d = meadow(3, .klassik, 1, fade: 26); return light(d, $0 * 4928) < 0.01 && light(d, $0 * 4928 + 1231 * 4) < 0.01 }, "Ränder der Wiese laufen in Schwarz aus")
    var growth = Growth(), clock = 0.0
    func grow(_ goal: CGFloat, _ seconds: Double) { for _ in 0..<Int(seconds * 15) { clock += 1 / 15; growth.advance(to: clock, goal: goal) } }
    check(Growth(part: 0.4, clock: 0).nextFrame(goal: 0.4) == nil && growth.nextFrame(goal: 0.4) != nil, "eigene Bilder nur beim Wachsen")
    grow(0.8, 1); check(growth.part > 0.2 && growth.part < 0.6, "wächst fließend: \(growth.part)")
    grow(0.8, 12); check(growth.part == 0.8, "ausgewachsen")
    grow(0.05, 1); check(growth.part < 0.25, "nach dem Zusammenfassen schnell kurz: \(growth.part)")
    grow(0.05, 8); check(growth.part == 0.05 && growth.nextFrame(goal: 0.05) == nil, "steht wieder still")

    // Hinter Name, Status und Anzeigen ist die Wiese so hell wie im Freien; dort steht kein Buchstabe direkt an hellem Gras
    func written(_ l: Look, _ part: CGFloat?, _ t: Double = 1.05, ask: Bool = false) -> Data {
        let v = BarView(frame: NSRect(x: 0, y: 0, width: 616, height: 30))
        v.gauges = [Gauge(label: "Kontext", value: "268k / 1M", part: 0.268), Gauge(label: "5 Std.", value: "29 % · bis 15:10", part: 0.29)]
        v.now = { Date(timeIntervalSince1970: 1125) }
        var s = Session(id: "s", since: Date(timeIntervalSince1970: 1000), updated: Date(timeIntervalSince1970: 1000)); s.activity = .tool; s.tool = "Edit"; s.file = "Zz 1247 Datei.swift"; s.workStart = Date(timeIntervalSince1970: 1000)
        v.outfit = Outfit(look: l); v.filled = part; v.frozen = t
        v.show(ask ? .ask(Ask(session: "s", agent: nil, tool: "Bash", input: ["command": "npm test"], created: Date(), reply: { _ in }), project: "Wetterstation") : .status(s, .aendert, project: "Wetterstation"))
        v.frozen = t
        let c = CGContext(data: nil, width: 1232, height: 60, bitsPerComponent: 8, bytesPerRow: 4928, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1232, height: 60))
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        v.draw(v.bounds)
        NSGraphicsContext.restoreGraphicsState()
        return Data(bytes: c.data!, count: 4928 * 60)
    }
    for l in Look.allCases {
        for t in [1.05, 8, 15.5] {
            let d = written(l, 1, t)
            func ground(_ d: Data, _ xs: Range<Int>) -> Double { xs.reduce(0) { s, x in s + (58..<60).reduce(0) { $0 + light(d, $1 * 4928 + x * 4) } } / Double(xs.count) }
            let free = ground(d, 560..<700)
            check(ground(d, 730..<1170) > 0.75 * free, "\(l.rawValue): Wiese hinter den Anzeigen so hell wie daneben, \(ground(d, 730..<1170)) statt \(free)")
            check(ground(d, 130..<420) > 0.75 * free, "\(l.rawValue): Wiese hinter Name und Status so hell wie daneben, \(ground(d, 130..<420)) statt \(free)")
            check(ground(written(l, 1, t, ask: true), 200..<420) < 0.4 * free, "\(l.rawValue): bei Fragen bleibt es hinter dem Text dunkel")
            for (name, xs, ys, least) in [("Anzeigen", 714..<1222, 6..<34, 800), ("Name", 122..<480, 4..<30, 500), ("Status", 122..<480, 34..<56, 500)] {
                var letters = 0, touching = 0, near = Set<Int>(), stray = 0
                for y in ys { for x in xs where { let i = y * 4928 + x * 4; return d[i] > 200 && d[i + 1] > 200 && d[i + 2] > 200 }() {
                    letters += 1
                    if name == "Status", y > 48 { for dy in -5...5 { for dx in -5...5 { near.insert((y + dy) * 1232 + x + dx) } } }
                    if [(-1, 0), (1, 0), (0, -1), (0, 1)].contains(where: { let i = (y + $0.1) * 4928 + (x + $0.0) * 4; return Int(d[i + 1]) - Int(d[i]) > 40 && light(d, i) > 0.15 }) { touching += 1 }
                } }
                check(letters > least && touching * 100 < letters, "\(l.rawValue): \(name), \(touching) von \(letters) Schriftpunkten direkt am hellen Gras")
                // Ganz unten steht überall Gras: Schwarz ist dort nur der Rand eines Buchstabens, keine Zacke
                if name == "Status" {
                    for y in 57..<60 { for x in 130..<420 where light(d, y * 4928 + x * 4) < 0.004 && !near.contains(y * 1232 + x) { stray += 1 } }
                    check(stray == 0, "\(l.rawValue): \(stray) schwarze Punkte abseits der Buchstaben")
                }
            }
        }
    }

    // Schrift, Balken und Tier bleiben gleich, egal wie viele Agents arbeiten
    func shot(_ n: Int, _ r: Reaction = .delegiert) -> Data {
        let v = BarView(frame: NSRect(x: 0, y: 0, width: 616, height: 30))
        v.gauges = [Gauge(label: "Kontext", value: "268k / 1M", part: 0.268), Gauge(label: "5 Std.", value: "29 % · bis 15:10", part: 0.29, old: true)]
        v.outfit = Outfit(look: .klassik); v.ultracode = true; v.agents = n; v.frozen = 1.05; v.show(.demo(r)); v.frozen = 1.05
        let c = CGContext(data: nil, width: 1232, height: 60, bitsPerComponent: 8, bytesPerRow: 4928, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1232, height: 60))
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        v.draw(v.bounds)
        NSGraphicsContext.restoreGraphicsState()
        return Data(bytes: c.data!, count: 4928 * 60)
    }
    // "ULTRACODE" beim Einschalten: Pixel-Stile bekommen eckige Buchstaben ohne weiche Kanten, die anderen behalten die glatte Schrift
    check(Rock.word.allSatisfy { ch in Rock.letters[ch].map { $0.count == 7 && $0.allSatisfy { $0.count == 6 } } ?? false }, "jeder Buchstabe hat 6 × 7 Kästchen")
    // Ecken oben links, oben rechts, unten links, unten rechts: Rundungen sind bei allen Buchstaben gleich abgestuft
    let corners = Rock.letters.mapValues { g in String([g[0].first!, g[0].last!, g[6].first!, g[6].last!]) }
    check(corners == ["U": "XX..", "O": "....", "C": "....", "D": "X.X.", "R": "X.XX", "A": "..XX", "L": "X.XX", "T": "XX..", "E": "XXXX"], "gleiche Ecken: \(corners)")
    func lettering(_ l: Look, _ t: Double) -> (flat: Int, soft: Int) {
        let v = BarView(frame: NSRect(x: 0, y: 0, width: 616, height: 30)); v.outfit = Outfit(look: l); v.ultracode = true; v.show(.demo(.rockt)); v.frozen = t
        let c = CGContext(data: nil, width: 1232, height: 60, bitsPerComponent: 8, bytesPerRow: 4928, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        v.draw(v.bounds)
        NSGraphicsContext.restoreGraphicsState()
        let d = [UInt8](Data(bytes: c.data!, count: 4928 * 60))
        var flat = 0, soft = 0
        for y in 0..<60 { for x in 440..<900 {
            let i = y * 4928 + x * 4, ink: [Int] = [Int(d[i]), Int(d[i + 1]), Int(d[i + 2])]
            guard ink[1] > 125 else { continue }        // heller als alles dahinter
            let known: Bool = [[255, 255, 255], [226, 204, 255], [199, 155, 255]].contains { (k: [Int]) in zip(k, ink).allSatisfy { abs($0 - $1) < 4 } }
            if known { flat += 1 } else { soft += 1 }
        } }
        return (flat, soft)
    }
    for t in [1.6, 2.3, 4.1, 4.75] {
        for l in Look.allCases {
            let n = lettering(l, t)
            check(l.pixelated ? n.flat > 9000 && n.soft == 0 : n.soft > 300, "\(l) bei \(t) s: \(n.flat) harte und \(n.soft) weiche Punkte")
        }
    }
    // Der Strich für Auto-Compact: nur wenn es an ist, an der richtigen Stelle, auch auf dem gefüllten Teil zu sehen
    func marked(_ part: Double, _ mark: Double?) -> [Int] {
        let v = BarView(frame: NSRect(x: 0, y: 0, width: 616, height: 30)); v.gauges = [Gauge(label: "Kontext", value: "", part: part, mark: mark)]
        v.outfit = Outfit(look: .klassik); v.frozen = 1.05; v.show(.demo(.liest)); v.frozen = 1.05
        let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
        v.cacheDisplay(in: v.bounds, to: rep)
        let k = Double(rep.pixelsWide) / 616
        return (340..<616).filter { x in let c = rep.colorAt(x: Int((Double(x) + 0.5) * k), y: Int(22.5 * k))!.usingColorSpace(.sRGB)!; return min(c.redComponent, c.greenComponent, c.blueComponent) > 0.85 }
    }
    let line = marked(0.1, 0.367), later = marked(0.1, 0.967)
    check(marked(0.1, nil).isEmpty && marked(0.6, nil).isEmpty && (2...4).contains(line.count) && marked(0.6, 0.367) == line, "Strich im Balken: \(line), \(marked(0.6, 0.367))")
    check(!line.isEmpty && !later.isEmpty && abs(Double(later[0] - line[0]) - 0.6 * 112) < 2.5, "Strich an der richtigen Stelle: \(line) \(later)")
    let still = shot(0), wild = shot(14)
    func same(_ what: String, _ xs: Range<Int>, _ ys: Range<Int>, least: Int, _ wanted: (Int, Int, Int) -> Bool) {
        var n = 0, off = 0
        for y in ys { for x in xs {
            let i = y * 4928 + x * 4
            guard wanted(Int(still[i]), Int(still[i + 1]), Int(still[i + 2])) else { continue }
            n += 1; if (0..<3).contains(where: { abs(Int(still[i + $0]) - Int(wild[i + $0])) > 2 }) { off += 1 }
        } }
        check(n >= least && off == 0, "\(what) ändert sich mit den Agents: \(off) von \(n) Punkten")
    }
    same("Name", 124..<300, 0..<32, least: 100) { r, g, b in abs(r - 209) < 3 && abs(g - 173) < 3 && b > 252 }
    same("Status", 124..<420, 30..<60, least: 80) { r, g, b in r == g && g == b && abs(r - 219) < 3 }
    same("Balken", 700..<1232, 38..<52, least: 3000) { r, g, b in (r == g && g == b && abs(r - 61) < 2) || (abs(r - 176) < 3 && abs(g - 97) < 3 && b > 252) }
    same("Werte", 700..<1232, 4..<32, least: 100) { r, g, b in r == g && g == b && (abs(r - 242) < 3 || abs(r - 115) < 2) }
    same("Tier", 2..<110, 0..<60, least: 800) { r, g, b in abs(r - 221) < 2 && abs(g - 122) < 2 && abs(b - 87) < 2 }
    same("Helfer am Rand", 2..<40, 30..<60, least: 60) { r, g, b in abs(r - 176) < 2 && abs(g - 97) < 2 && b > 253 }

    for r in Reaction.allCases {
        let w = (r.words.short as NSString).size(withAttributes: [.font: TrayView.font]).width
        check(w <= 54, "Wort zu breit: \(r.words.short) \(w)")
    }
    var n = 0
    for (l, r, big) in [(.klassik, .schreibt, false), (.pixel, .testet, false), (.weich, .fragt, false), (.block, .baut, false), (.neon, .musik, false), (.retro, .liest, false),
                        (.pixel, .fertigKurz, true), (.weich, .schlaeft, true), (.retro, .darfIch, true), (.neon, .surft, true)] as [(Look, Reaction, Bool)] {
        let v = TrayView(frame: NSRect(origin: .zero, size: TrayView.size))
        v.frozen = 1.05; v.setReaction(r); v.big = big; v.others = n == 1 || n == 8 ? 2 : 0; v.outfit = Outfit(look: l, costume: n == 2 ? .santa : .none)
        save(v, "klein-\(n)"); n += 1
    }
    let chooser = ChooserView(frame: NSRect(x: 0, y: 0, width: 960, height: 30))
    chooser.frozen = 3.7; chooser.chosen = .weich
    save(chooser, "leiste-0-auswahl")
    var picked: [Look] = []
    chooser.onPick = { picked.append($0) }
    for i in Look.allCases.indices { chooser.tap(chooser.rect(i).midX) }
    check(picked == Look.allCases && chooser.rect(5).maxX <= chooser.bigRect.minX, "Auswahl trifft den richtigen Stil")
    func bar(_ w: CGFloat, _ c: BarView.Content, _ name: String, _ prepare: (BarView) -> Void = { _ in }) {
        let v = BarView(frame: NSRect(x: 0, y: 0, width: w, height: 30))
        v.frozen = 1.05; v.outfit = Outfit(look: .weich); v.now = { Date(timeIntervalSince1970: 1125) }
        v.show(c); prepare(v); save(v, name)
    }
    func ask(_ tool: String, _ input: [String: Any]) -> BarView.Content {
        .ask(Ask(session: "s", agent: nil, tool: tool, input: input, created: Date(), reply: { _ in }), project: "Wetterstation")
    }
    var s = Session(id: "s", since: Date(timeIntervalSince1970: 1000), updated: Date())
    s.activity = .tool; s.tool = "Edit"; s.file = "Einstellungen.swift"; s.workStart = Date(timeIntervalSince1970: 1000)
    let gauges = [Gauge(label: "Kontext", value: "268k / 1M", part: 0.268), Gauge(label: "5 Std.", value: "29 % · bis 15:10", part: 0.29)]
    bar(BarView.statusWidth, .status(s, .aendert, project: "Wetterstation"), "leiste-1-status") { $0.gauges = gauges; $0.outfit = Outfit(look: .klassik) }
    bar(BarView.statusWidth, .status(s, .aendert, project: "Ein Chat mit einem wirklich sehr langen Titel ohne Ordner"), "leiste-1b-ultracode") { $0.ultracode = true; $0.outfit = Outfit(look: .klassik)
        $0.gauges = [Gauge(label: "Kontext", value: "812k / 1M", part: 0.812), Gauge(label: "5 Std.", value: "96 % · bis 15:10", part: 0.96)] }
    bar(BarView.statusWidth, .status(s, .aendert, project: "Wetterstation"), "leiste-1c-unbekannt") { $0.outfit = Outfit(look: .klassik); $0.gauges = [.context(used: nil, size: nil), .limit(nil, now: Date())] }
    for (i, x) in [0.15, 0.5, 1.05, 2.3, 4.1, 5.7].enumerated() {
        bar(BarView.statusWidth, .status(s, .rockt, project: "Wetterstation"), "leiste-rock-\(i)") { $0.gauges = gauges; $0.frozen = x; $0.outfit = Outfit(look: .klassik) }
    }
    for (i, r) in [Reaction.kaffee, .befehl, .delegiert, .schlaeft].enumerated() {
        bar(BarView.statusWidth, .status(s, r, project: "Wetterstation"), "leiste-ultra-\(i)") { $0.gauges = gauges; $0.ultracode = true; $0.frozen = 6.6 + Double(i); $0.outfit = Outfit(look: .klassik) }
    }
    // Die Gitarren-Nummer sieht mit und ohne laufendes Ultracode gleich aus, erst am Ende blendet die Welt ein
    func alpha(_ r: Reaction, _ t: Double) -> CGFloat { let v = BarView(frame: NSRect(x: 0, y: 0, width: 616, height: 30)); v.show(.demo(r)); v.frozen = t; return v.worldAlpha }
    check(alpha(.rockt, 3) == 0 && alpha(.rockt, 5.65) > 0.3 && alpha(.rockt, 6) > 0.99 && alpha(.liest, 0) == 1, "Übergang von der Gitarre zur Welt")
    bar(BarView.statusWidth, .status(s, .rockt, project: "Wetterstation"), "leiste-rock-6") { $0.gauges = gauges; $0.frozen = 1.6 }
    let plain = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)), asking = BarView(frame: NSRect(x: 0, y: 0, width: 960, height: 30))
    plain.show(.status(s, .aendert, project: "P")); asking.show(ask("Bash", ["command": "ls"]))
    check(!plain.zones.contains { $0.action == .close } && asking.zones.filter { $0.action == .close }.count == 1, "eigenes ✕ nur bei Fragen")
    check(BarView.statusWidth <= 621, "passt neben den Control Strip")
    // Name und Wert einer Anzeige berühren sich nie, auch nicht bei 100 % oder vollem Kontext
    func gap(_ g: Gauge, _ k: Int) -> CGFloat {
        BarView.gaugeWidths[k] - (g.label as NSString).size(withAttributes: [.font: BarView.gaugeFonts.label]).width - (g.value as NSString).size(withAttributes: [.font: BarView.gaugeFonts.value]).width
    }
    let late = Calendar.current.date(bySettingHour: 20, minute: 20, second: 0, of: Date())!
    let limits = (0...100).map { p in gap(.limit(PlanLimit.Value(percent: Double(p), resets: late, at: late.addingTimeInterval(-60)), now: late.addingTimeInterval(-30)), 1) }
    check(limits.min()! >= 4, "Limit: mindestens \(limits.min()!) Punkte Abstand")
    let fills = [200_000, 1_000_000].flatMap { size in stride(from: 0, through: size, by: 1000).map { gap(.context(used: $0, size: size, compact: nil), 0) } }
    check(fills.min()! >= 4, "Kontext: mindestens \(fills.min()!) Punkte Abstand")
    // Auf das Tier getippt freut es sich, daneben öffnet sich der Chat
    func hit(_ v: BarView, _ x: CGFloat) -> Action? { v.zones.first { $0.rect.insetBy(dx: -3, dy: -10).contains(CGPoint(x: x, y: 15)) }?.action }
    check([2, 28, 54].allSatisfy { hit(plain, $0) == .pet } && [66, 200, 400, 610].allSatisfy { hit(plain, $0) == .show(.chats) }, "Tier und Rest getrennt")
    check(!asking.zones.contains { $0.action == .pet }, "bei Fragen kein Kitzeln")
    var petted = 0, opened = 0
    plain.onPet = { petted += 1 }; plain.onOpen = { opened += 1 }
    plain.perform(.pet); check(petted == 1 && opened == 0, "Kitzeln öffnet keinen Chat")
    for (i, p) in [CGFloat(0.12), 0.4, 0.7, 1].enumerated() { bar(BarView.statusWidth, .status(s, .aendert, project: "Wetterstation"), "leiste-wiese-\(i)") { $0.gauges = gauges; $0.filled = p; $0.outfit = Outfit(look: .klassik) } }
    bar(960, ask("Bash", ["command": "npm test"]), "leiste-wiese-frage") { $0.filled = 0.8; $0.outfit = Outfit(look: .klassik) }
    bar(960, ask("AskUserQuestion", ["questions": [q("Welche Datenbank soll das neue Projekt verwenden, wenn es offline funktionieren muss?", ["SQLite (Recommended)", "PostgreSQL", "Beides, je nach Umgebung umschaltbar"])]]), "leiste-2-frage")
    bar(960, ask("AskUserQuestion", ["questions": [q("Welche Funktionen möchtest du aktivieren?", ["Dunkler Modus", "Benachrichtigungen bei neuen Einträgen", "Export", "Offline"], multi: true), q("B", ["x", "y"])]]), "leiste-3-mehrfach") { $0.perform(.pick(1)) }
    let long = "Soll die App die Vorhersage auch dann zeigen, wenn sie in der ersten Stunde oft noch danebenliegt? Oder soll sie warten, bis genug Werte da sind, und so lange nur den verbrauchten Teil des Balkens zeigen?"
    bar(960, ask("AskUserQuestion", ["questions": [q(long, ["Warten (Recommended)", "Sofort zeigen, auch wenn es wackelt", "Nie zeigen", "Selbst umschalten können"])]]), "leiste-3b-erst-lesen")
    bar(960, ask("AskUserQuestion", ["questions": [q(long, ["Warten (Recommended)", "Sofort zeigen, auch wenn es wackelt", "Nie zeigen", "Selbst umschalten können"])]]), "leiste-3c-gelesen") { $0.perform(.read) }
    bar(960, ask("AskUserQuestion", ["questions": [q(String(long.prefix(150)), ["Warten (Recommended)", "Sofort zeigen", "Nie zeigen"])]]), "leiste-3d-schmal")
    bar(960, ask("AskUserQuestion", ["questions": [q("Wie weiter?", ["Ja, " + String(repeating: "und noch etwas ", count: 30), "Nein"])]]), "leiste-3e-zu-lang")
    bar(960, ask("Bash", ["command": "npm test"]), "leiste-4-erlauben") { $0.demoHold = 0.45 }
    bar(960, ask("Bash", ["command": "git commit -am 'Einstellungen überarbeitet' && git push origin feature/neue-einstellungen && npm run build"]), "leiste-5-zwei-zeilen")
    bar(960, ask("Bash", ["command": "npm run build"]), "leiste-5b-ultracode") { $0.ultracode = true; $0.outfit = Outfit(look: .klassik) }
    bar(960, ask("Bash", ["command": "rm -rf ~/Documents/x\nfor f in *.txt; do echo $f; done; " + String(repeating: "echo lang; ", count: 20)]), "leiste-6-zu-lang")
    bar(960, ask("Edit", ["file_path": "/Users/x/Projekte/Wetterstation/Sources/Einstellungen.swift"]), "leiste-7-datei")
    bar(960, ask("ExitPlanMode", ["plan": "p"]), "leiste-8-plan")

    // Einstellungsfenster: jede Überschrift hat alle Buchstaben, und die Seite passt in die Breite
    check(PixelText.glyphs.values.allSatisfy { $0.count == 7 && Set($0.map(\.count)).count == 1 }, "Pixelschrift: gleich hohe und gerade Buchstaben")
    for (name, ultra) in [("einstellungen", false), ("einstellungen-ultracode", true)] {
        let m = SettingsModel()
        m.look = .klassik
        let bar = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)), small = TrayView(frame: NSRect(origin: .zero, size: TrayView.size))
        bar.outfit = Outfit(look: .klassik, costume: .santa); bar.gauges = gauges; bar.ultracode = ultra; bar.filled = 0.7; bar.show(.status(s, .aendert, project: "Wetterstation"))
        small.outfit = bar.outfit; small.ultracode = ultra; small.inside = .week; small.week = Week(part: 0.19, gone: 0.22, until: 1)
        m.preview.bar.now = { Date(timeIntervalSince1970: 1125) }
        m.preview.mirror(bar, small)
        m.show(five: gauges[1], week: small.week, note: "Zuletzt um 16:54 · das nächste Mal gegen 16:59 · gerade alle 5 Minuten", busy: false, ultra: ultra)
        let w = SettingsWindow.make(m, height: SettingsPage.height)
        w.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        w.orderBack(nil)
        RunLoop.main.run(until: Date() + 1)
        check(w.contentView!.bounds.height == SettingsPage.height, "Fenster in voller Höhe")
        let v = w.contentView!, rep = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
        v.cacheDisplay(in: v.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: dir + "/" + name + ".png"))
        // Ein Klick auf eine Kachel oder einen Schalter wird gespeichert und genau einmal gemeldet; das Abgleichen meldet nichts.
        func click(_ spot: String) {
            guard let r = Spots.all[spot], v.bounds.contains(r) else { return check(false, "\(spot) ist nicht zu sehen") }
            for t in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                w.sendEvent(NSEvent.mouseEvent(with: t, location: NSPoint(x: r.midX, y: v.bounds.height - r.midY), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
                RunLoop.main.run(until: Date() + 0.05)
            }
        }
        var told = 0
        m.onChange = { told += 1 }
        var started: [SettingsModel.Show] = []
        m.onShow = { started.append($0) }
        click("news"); check(started == [.news] && told == 0, "die Neuerungen vorführen")
        click("pace.zehn")
        check(m.pace == .zehn && Settings.limitPace == .zehn && told == 1, "Abstand anklicken")
        click("week.ring"); click("look.neon")
        check(Settings.weekArt == .ring && Settings.look == .neon && told == 3, "Kacheln anklicken")
        click("expanded")
        check(!Settings.expanded && told == 4, "Schalter anklicken")
        for (i, w) in World.allCases.enumerated().reversed() where w != Settings.world { click("world.\(w.rawValue)"); check(m.world == w && Settings.world == w, "Welt \(i) anklicken") }
        check(m.world == .schwarz && told == 4 + World.allCases.count, "jede Welt wird einmal gemeldet: \(told)")
        told = 5
        click("listen"); check(started == [.news, .sound] && Settings.sounds && told == 5, "Ton anhören, ohne ihn umzuschalten")
        Settings.sounds = false; m.sync(); check(!m.sounds && told == 5, "Ton ausgeschaltet"); Settings.sounds = true; m.sync()
        Settings.look = .klassik; Settings.limitPace = .aus; Settings.expanded = true; Settings.world = .wiese
        m.sync()
        check(m.look == .klassik && m.world == .wiese && m.pace == .aus && m.expanded && told == 5, "Änderungen von der Touch Bar kommen an")
        UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)
        // Die Sprache wechselt sofort, wird gespeichert und lässt sich wieder dem Mac überlassen
        func snap() -> Data { let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r); return r.tiffRepresentation! }
        let german = snap()
        click("language.fr")
        SettingsWindow.translate(w)
        check(w.title == French().windowTitle && snap() != german, "Ein offenes Fenster wechselt mit")
        check(Settings.language == .fr && Language.current == .fr && UserDefaults.standard.string(forKey: "language") == "fr" && told == 6, "Sprache anklicken")
        click("language.auto")
        check(Settings.language == nil && UserDefaults.standard.object(forKey: "language") == nil && Language.current == .system() && told == 7, "wieder wie der Mac")
        Language.current = .de
        UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)
        check(m.preview.bar.window == w && v.bounds.width == SettingsPage.width, "Vorschau sitzt im Fenster")
        w.orderOut(nil)
    }

    // Tasten dürfen sich nicht überlappen und müssen in die Leiste passen
    for n in 1...6 {
        let v = BarView(frame: NSRect(x: 0, y: 0, width: 960, height: 30))
        v.show(ask("AskUserQuestion", ["questions": [q("F?", (0..<n).map { "Option \($0)" }, multi: true)]]))
        let r = v.zones.map(\.rect).sorted { $0.minX < $1.minX }
        check(zip(r, r.dropFirst()).allSatisfy { $0.maxX <= $1.minX } && r.last!.maxX <= 960 && r.allSatisfy { $0.width >= 34 }, "Aufteilung mit \(n) Tasten")
    }
}

/// Jede Sprache ist vollständig, passt überall hinein und lässt sich im laufenden Betrieb wechseln.
/// Die Aufschlüsselungen von Kontext und Limit.
func breakdown(to dir: String) {
    let fm = FileManager.default, base = NSTemporaryDirectory() + "touchpet-teile-" + UUID().uuidString, root = base + "/projekte"
    defer { try? fm.removeItem(atPath: base) }
    func line(_ o: [String: Any]) -> String { String(decoding: try! JSONSerialization.data(withJSONObject: o, options: [.withoutEscapingSlashes, .sortedKeys]), as: UTF8.self) + "\n" }
    func write(_ path: String, _ text: String, add: Bool = false) {
        try! fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        if add, let f = FileHandle(forWritingAtPath: path) { f.seekToEndOfFile(); f.write(Data(text.utf8)); try! f.close() } else { try! Data(text.utf8).write(to: URL(fileURLWithPath: path)) }
    }
    func note(_ type: String, _ more: [String: Any], side: Bool = false) -> String { line(["type": "attachment", "isSidechain": side, "attachment": more.merging(["type": type]) { $1 }]) }
    func text(_ n: Int) -> String { String(repeating: "a", count: n) }

    // Kontext: Längen werden zu Tokens
    let file = root + "/p/a.jsonl", log = ContextLog()
    write(file, line(["type": "user", "message": ["content": "nur Text: \"type\":\"prompt_snapshot\""]]))
    check(log.parts(file) == nil && log.parts(root + "/fehlt.jsonl") == nil, "ohne Momentaufnahme unbekannt")
    let own: [String: Any] = ["name": "Bash", "description": text(4000)], foreign: [String: Any] = ["name": "mcp__x__y", "description": text(3000)]
    write(file, note("prompt_snapshot", ["systemPrompt": [text(3000), text(40)]]) + note("skill_listing", ["content": text(3000), "isInitial": true])
        + note("mcp_instructions_delta", ["addedNames": ["x", "y"], "addedBlocks": [text(2960), text(296)], "removedNames": []]) + note("prompt_snapshot", ["systemPrompt": [text(999_999)]], side: true), add: true)
    check(log.parts(file) == ContextParts(system: 1000, tools: 0, services: 1100, skills: 1000), "System, Dienste und Skills: \(log.parts(file)!)")
    write(file, note("prompt_snapshot", ["systemPrompt": [text(3040)], "tools": [own, foreign]]), add: true)
    let p = log.parts(file)!
    check(p.tools == Int((Double(line(own).count - 1) / ContextLog.tools).rounded()) && p.services == 1100 + Int((Double(line(foreign).count - 1) / ContextLog.serviceTools).rounded()), "eigene Werkzeuge und die der Dienste getrennt: \(p)")
    write(file, note("mcp_instructions_delta", ["addedNames": [], "addedBlocks": [], "removedNames": ["y"]]) + note("skill_listing", ["content": text(300), "isInitial": false]), add: true)
    check(log.parts(file)!.services == p.services - 100 && log.parts(file)!.skills == 1100, "Dienst entfernt, Skill dazugekommen")
    let half = note("skill_listing", ["content": text(6000), "isInitial": true])
    write(file, String(half.prefix(500)), add: true); check(log.parts(file)!.skills == 1100, "halbe Zeile wartet")
    write(file, String(half.dropFirst(500)), add: true); check(log.parts(file)!.skills == 2000, "halbe Zeile ergänzt")
    write(file, line(["type": "system", "subtype": "compact_boundary"]) + note("mcp_instructions_delta", ["addedNames": ["z"], "addedBlocks": [text(592)], "removedNames": []]), add: true)
    check(log.parts(file)!.services == p.services - 1100 + 200, "nach dem Zusammenfassen zählen nur die neuen Anleitungen")
    write(file, line(["type": "user", "x": text(9 << 20)]) + note("skill_listing", ["content": text(30), "isInitial": true]), add: true)
    check(log.parts(file)!.skills == 10 && ContextLog().parts(file) == log.parts(file), "hinter einer 9-MB-Zeile; in Stücken und am Stück dasselbe")
    write(file, note("prompt_snapshot", ["systemPrompt": [text(304)]]))
    check(log.parts(file) == ContextParts(system: 100), "neu begonnene Datei")

    // Die lange Leiste ist immer genau voll
    let fixed = ContextParts(system: 12_000, tools: 16_000, services: 38_000, skills: 9_000)
    func sum(_ s: [Slice]) -> Double { s.map(\.part).reduce(0, +) }
    let now250 = Slice.context(used: 250_000, size: 1_000_000, compact: 367_000, parts: fixed)
    check(now250.map(\.value) == ["175k", "38k", "16k", "12k", "9k", "117k"] && now250.map(\.label) == ["Gespräch", "Dienste", "Werkzeuge", "System", "Skills", "frei"] && now250.last!.tint == nil, "Teile des Kontexts: \(now250.map(\.value))")
    for (used, size, compact, parts) in [(250_000, 1_000_000, 367_000, fixed), (1_000, 200_000, nil, fixed), (400_000, 1_000_000, 367_000, fixed), (90_000, 200_000, 167_000, nil), (76_000, 200_000, nil, fixed)] as [(Int, Int, Int?, ContextParts?)] {
        let s = Slice.context(used: used, size: size, compact: compact, parts: parts)
        check(abs(sum(s) - 1) < 0.001 && s.allSatisfy { $0.part >= 0 }, "\(used): Leiste ist zu \(sum(s)) voll")
    }
    check(Slice.context(used: 400_000, size: 1_000_000, compact: 367_000, parts: fixed).last!.value == "0", "über der Marke ist nichts mehr frei")
    check(Slice.context(used: 90_000, size: 200_000, compact: nil, parts: nil).map(\.label) == ["belegt", "frei"] && Slice.context(used: nil, size: 200_000, compact: nil, parts: fixed).isEmpty
        && Slice.context(used: 90_000, size: nil, compact: nil, parts: fixed).map(\.value) == ["15k", "38k", "16k", "12k", "9k"], "unbekannte Teile")
    check(Slice.context(used: 90_000, size: nil, compact: nil, parts: fixed).allSatisfy { $0.part == 0 && $0.tint != nil }, "unbekannte Größe: Werte ja, aber keine volle Leiste")

    // Limit: wer hat es verbraucht?
    let me = UUID().uuidString.lowercased(), other = UUID().uuidString.lowercased(), fork = UUID().uuidString.lowercased(), store = root + "2", start = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 4 * 3600).rounded())
    let stamp = ISO8601DateFormatter(); stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    func answer(_ id: String, _ minute: Double, out: Int, model: String = "claude-opus-5-6", side: Bool = false) -> String {
        line(["type": "assistant", "isSidechain": side, "timestamp": stamp.string(from: start.addingTimeInterval(minute * 60)), "message": ["id": id, "model": model, "usage": ["input_tokens": 0, "output_tokens": out]]])
    }
    let spending = SpendingLog(root: store), end = start.addingTimeInterval(5 * 3600)
    func share(_ ids: Set<String>, _ to: Date) -> SpendingLog.Share { spending.share(ids, from: start, to: to) }
    write("\(store)/p/\(me).jsonl", answer("alt", -10, out: 5000) + answer("m1", 10, out: 1) + answer("m1", 10, out: 100) + answer("m2", 20, out: 200) + answer("s", 21, out: 50, side: true))
    write("\(store)/p/\(me)/subagents/workflows/wf_1/agent-a.jsonl", answer("a1", 30, out: 100, model: "claude-sonnet-5-6", side: true))
    write("\(store)/q/\(other).jsonl", answer("o1", 40, out: 100)); write("\(store)/q/\(other)/subagents/agent-b.jsonl", answer("o2", 41, out: 100))
    var s = share([me], end)
    func costs(_ chat: Double, _ agents: Double, _ others: Double) -> SpendingLog.Share { SpendingLog.Share(chat: chat, agents: agents, others: others) }
    check(s == costs(6000, 2000, 4000), "Chat, Agents und andere: \(s)")
    check(share([other], end) == costs(2000, 2000, 8000) && share([me, other], end).others == 0, "aus Sicht des anderen Chats")
    check(share([me], start.addingTimeInterval(15 * 60)) == costs(2000, 0, 0), "nur bis zum Stand der Prozentzahl")
    write("\(store)/p/\(me).jsonl", answer("m3", 50, out: 100), add: true); Thread.sleep(forTimeInterval: 0.02)
    write("\(store)/p/\(fork).jsonl", answer("m1", 10, out: 100) + answer("m2", 20, out: 200) + answer("f1", 60, out: 10))
    s = share([me], end)
    check(s == costs(8000, 2000, 4200), "Kopien eines abgezweigten Chats zählen nicht doppelt: \(s)")
    try! fm.setAttributes([.modificationDate: start.addingTimeInterval(-60)], ofItemAtPath: "\(store)/q/\(other).jsonl")
    check(share([me], end).others == 2200, "lange unberührte Protokolle bleiben zu")
    check(SpendingLog(root: base + "/fehlt").share([me], from: start, to: end) == .init(), "ohne Protokolle nichts")
    let use: [String: Any] = ["input_tokens": 10, "output_tokens": 2, "cache_read_input_tokens": 1000, "cache_creation_input_tokens": 300, "cache_creation": ["ephemeral_1h_input_tokens": 100, "ephemeral_5m_input_tokens": 200]]
    check(abs(SpendingLog.cost(use, model: "claude-opus-5-6") - 2080) < 1e-9, "Gewicht einer Antwort")
    for (m, want) in [("claude-opus-5-6", 20.0), ("claude-opus-5", 25), ("claude-opus-4-1-20250805", 75), ("claude-opus-4-20250514", 75), ("claude-sonnet-4-6", 15), ("claude-sonnet-5-6[1m]", 10), ("claude-haiku-4-5-20251001", 5), ("claude-haiku-5-5", 0.5), ("claude-fable-5-2", 40), ("claude-neu-9", 20), ("<synthetic>", 0)] {
        check(SpendingLog.price(m).output == want, "Preis für \(m): \(SpendingLog.price(m).output)")
    }
    check((0...100).allSatisfy { t in [(1.0, 1, 1), (39, 24, 11), (0, 0, 5), (1e6, 1, 0)].allSatisfy { let x = SpendingLog.Share(chat: $0.0, agents: Double($0.1), others: Double($0.2)).split(t); return x.reduce(0, +) == t && x.allSatisfy { $0 >= 0 } } }, "Teile ergeben die ganze Zahl")
    check(SpendingLog.Share().split(12) == [0, 0, 12], "auf diesem Mac nichts: anderswo verbraucht")
    let at = end.addingTimeInterval(-3600), v = PlanLimit.Value(percent: 74, resets: end, at: at, week: 43, weekResets: end.addingTimeInterval(4 * 86400)), third = SpendingLog.Share(chat: 39, agents: 24, others: 11)
    let g = Gauge.limitParts(v, third, now: at)
    check(g.map(\.label) == ["5 Std.", "Chat", "Agents", "andere", "Woche"] && g.dropFirst().map(\.value) == ["39 %", "24 %", "11 %", "43 %"] && g[0] == Gauge.limit(v, now: at) && g[1].part == 0.39, "Teile des Limits: \(g.map(\.value))")
    check(Gauge.limitParts(v, nil, now: at).map(\.value).dropFirst() == ["–", "–", "–", "43 %"] && Gauge.limitParts(nil, third, now: at).allSatisfy { $0.part == nil }, "noch unbekannt")
    check(Gauge.limitParts(v, third, now: end.addingTimeInterval(1), every: 7200).dropFirst().prefix(3).allSatisfy { $0.part == 0 } && Gauge.limitParts(v, third, now: at.addingTimeInterval(3000))[1].old, "neues Fenster und alter Wert")

    // Antippen: jede Anzeige führt zu ihrer Aufschlüsselung, der Pfeil zurück
    var state = Session(id: "s", since: Date(timeIntervalSince1970: 1000), updated: Date()); state.activity = .tool; state.workStart = state.since
    func bar(_ page: BarView.Page, ultra: Bool = false) -> BarView {
        let b = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)); b.outfit = Outfit(look: .klassik); b.frozen = 1.05; b.now = { Date(timeIntervalSince1970: 1034) }; b.ultracode = ultra
        b.gauges = [.context(used: 250_000, size: 1_000_000, compact: 367_000), g[0]]; b.slices = now250; b.limitParts = g; b.show(.status(state, .aendert, project: "Wetterstation")); b.page = page
        return b
    }
    func hit(_ b: BarView, _ x: CGFloat) -> Action? { b.zones.first { $0.rect.insetBy(dx: -3, dy: -10).contains(CGPoint(x: x, y: 15)) }?.action }
    let b = bar(.pet), first = BarView.statusWidth - 6 - 134 - 14 - 112
    check(hit(b, 30) == .pet && hit(b, 200) == .show(.chats) && hit(b, first - 12) == .show(.chats) && [first, first + 60, first + 112].allSatisfy { hit(b, $0) == .show(.context) } && [first + 126, first + 200, 612].allSatisfy { hit(b, $0) == .show(.limit) }, "Tier, Chat, Kontext und Limit getrennt")
    var pages: [BarView.Page] = [], opened = 0
    b.onPage = { pages.append(b.page) }; b.onOpen = { opened += 1 }
    b.perform(.show(.context)); check([5, 20, 34].allSatisfy { hit(b, $0) == .show(.pet) } && [60, 300, 600].allSatisfy { hit(b, $0) == nil }, "in der Aufschlüsselung wirkt nur der Pfeil")
    b.show(.status(state, .liest, project: "Wetterstation")); check(b.page == .context && b.visiblePage == .context && b.nextFrame == 0.1, "bleibt offen, wenn Claude weiterarbeitet; nur der Rand am Pfeil läuft")
    b.show(.status(state, .rockt, project: "Wetterstation")); check(b.visiblePage == .pet && hit(b, 30) == .pet, "die Gitarre hat Vorrang")
    b.show(.demo(.liest)); check(b.visiblePage == .pet, "Vorführung zeigt das Tier")
    b.show(.status(state, .liest, project: "Wetterstation")); b.perform(.show(.pet)); b.perform(.show(.limit)); b.perform(.show(.pet))
    check(pages == [.context, .pet, .limit, .pet] && opened == 0 && hit(b, 200) == .show(.chats), "hin und zurück, ohne den Chat zu öffnen")

    func photo(_ v: NSView, _ name: String) -> NSBitmapImageRep {
        let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
        try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")); return r
    }
    func clays(_ r: NSBitmapImageRep, _ x: Range<Int>, _ y: Range<Int>) -> Int {
        let k = r.pixelsWide / Int(BarView.statusWidth)
        return x.reduce(0) { n, x in n + y.filter { y in let c = r.colorAt(x: x * k, y: y * k)!.usingColorSpace(.sRGB)!; return c.alphaComponent > 0.9 && abs(c.redComponent - 0.85) < 0.06 && abs(c.greenComponent - 0.47) < 0.06 && abs(c.blueComponent - 0.34) < 0.06 }.count }
    }
    let withPet = photo(b, "teile-0-tier"), long = photo(bar(.context), "teile-1-kontext"), limits = photo(bar(.limit), "teile-2-limit")
    _ = photo(bar(.limit, ultra: true), "teile-3-limit-ultracode")
    // Der Rand am Pfeil hat dieselbe Farbe wie das Tier, deshalb nur das Innere und daneben.
    check(clays(withPet, 0..<56, 0..<30) > 100 && [long, limits].allSatisfy { clays($0, 6..<29, 6..<24) == 0 && clays($0, 36..<45, 0..<30) == 0 }, "in der Aufschlüsselung ist das Tier weg")
    let row = clays(long, 46..<610, 22..<23); check(abs(row - Int(564 * 175.0 / 367)) <= 4, "das Gespräch füllt \(row) von 564 Punkten")
}

func chatsAndSteps(to dir: String) {
    // MARK: Schritte
    func list(_ s: String) -> [[String: Any]] { s.map { ["content": "x", "status": $0 == "x" ? "completed" : $0 == ">" ? "in_progress" : "pending"] } }
    func drawn(_ s: [Steps.State]) -> String { String(s.map { $0 == .done ? "x" : $0 == .now ? ">" : "." }) }
    let plan = "mcp__ccd_turn__update_plan"
    var a = Steps(); a.apply(plan, ["advance": true], answer: nil); check(a.isEmpty, "weiter ohne Liste tut nichts")
    a.apply(plan, ["items": list(">...")], answer: nil); check(drawn(a.visible) == ">...", "neue Liste")
    a.apply(plan, ["advance": true], answer: nil); check(drawn(a.visible) == "x>..", "weiter")
    a.apply(plan, ["done": [2, 9], "start": 4], answer: nil); check(drawn(a.visible) == "xx.>", "außer der Reihe: \(drawn(a.visible))")
    a.apply(plan, ["advance": true], answer: nil); check(drawn(a.visible) == "xx>x", "danach der übersprungene Schritt: \(drawn(a.visible))")
    a.apply(plan, ["start": 0], answer: nil); a.apply(plan, ["start": 99], answer: nil); a.apply("Read", ["items": list("..")], answer: nil); check(drawn(a.visible) == "xx>x", "unsinnige Nummern und fremde Werkzeuge")
    a.answered(); check(drawn(a.visible) == "xxxx", "mit der Antwort ist der letzte Schritt fertig")
    var w = Steps(); w.apply(plan, ["items": list("x>.")], answer: nil); w.answered(); check(drawn(w.visible) == "x>.", "sind noch Schritte offen, wartet Claude nur")
    a.newTask(); check(a.visible.isEmpty, "neue Aufgabe: alte Liste weg"); a.apply(plan, ["items": list(">.")], answer: nil); check(drawn(a.visible) == ">.", "bis die neue kommt")
    a.apply("TodoWrite", ["todos": list("x>.")], answer: nil); a.answered(); check(drawn(a.visible) == "x>.", "TodoWrite schließt nichts von selbst")
    a.apply(plan, ["items": list(">")], answer: nil); check(a.visible.isEmpty, "ein Schritt ist keine Liste")
    var c = Steps()
    func made(_ id: String) -> [String: Any] { ["task": ["id": id, "subject": "x"]] }
    for i in 1...3 { c.apply("TaskCreate", ["subject": "x"], answer: made("\(i)")) }
    c.apply("TaskCreate", ["subject": "x"], answer: made("3")); c.apply("TaskCreate", ["subject": "x"], answer: "Task #4 created successfully: x"); check(drawn(c.visible) == "....", "Aufgaben bekommen ihre Nummer aus der Antwort: \(drawn(c.visible))")
    c.apply("TaskUpdate", ["taskId": "1", "status": "completed"], answer: nil); c.apply("TaskUpdate", ["taskId": "2", "status": "in_progress"], answer: nil); c.apply("TaskUpdate", ["taskId": "77", "status": "completed"], answer: nil); c.apply("TaskUpdate", ["taskId": "3", "description": "x"], answer: nil)
    check(drawn(c.visible) == "x>..", "Stand der Aufgaben: \(drawn(c.visible))"); c.apply("TaskUpdate", ["taskId": "4", "status": "deleted"], answer: nil); check(drawn(c.visible) == "x>.", "gelöscht")
    for i in 2...3 { c.apply("TaskUpdate", ["taskId": "\(i)", "status": "completed"], answer: nil) }
    for i in 5...6 { c.apply("TaskCreate", [:], answer: made("\(i)")) }; check(drawn(c.visible) == "..", "alles fertig: danach beginnt eine neue Liste")
    c.newTask(); c.apply("TaskUpdate", ["taskId": "5", "status": "in_progress"], answer: nil); check(drawn(c.visible) == ">.", "die alte Liste geht nach einer Nachricht weiter")
    c.newTask(); c.apply("TaskCreate", [:], answer: made("7")); check(drawn(c.visible) == ">..", "neue Aufgabe zu noch offenen: \(drawn(c.visible))")
    c.newTask(); c.apply("TaskCreate", [:], answer: made("5")); c.apply("TaskCreate", [:], answer: made("6")); check(drawn(c.visible) == "..", "Claude zählt wieder von vorn: \(drawn(c.visible))")

    // Dasselbe über die Meldungen von Claude Code
    let store = Store()
    func tell(_ name: String, _ tool: String? = nil, _ input: [String: Any] = [:], agent: String? = nil, _ extra: [String: Any] = [:]) { store.handle(event(name, tool: tool, input: input, agent: agent, extra: extra), app: "-") { _ in } }
    func shown() -> String { drawn(store.sessions["s1"]!.steps.visible) }
    tell("UserPromptSubmit", nil, [:], ["prompt": "x"]); tell("PostToolUse", plan, ["items": list(">..")]); check(shown() == ">..", "Liste gemeldet")
    tell("PostToolUse", plan, ["items": list("xx")], agent: "a1"); check(shown() == ">..", "Listen der Agents zählen nicht")
    tell("PostToolUseFailure", plan, ["advance": true]); check(shown() == ">..", "gescheiterte Meldung zählt nicht")
    tell("UserPromptSubmit", nil, [:], ["prompt": "dazwischen"]); check(shown() == ">..", "Nachricht mitten in der Arbeit")
    tell("PostToolUse", "TaskCreate", ["subject": "x"], ["tool_response": made("1")]); tell("PostToolUse", "TaskCreate", ["subject": "x"], ["tool_response": made("2")]); check(shown() == "..", "Antwort des Werkzeugs kommt an, die andere Art beginnt neu: \(shown())")
    tell("PostToolUse", plan, ["items": list(">.")]); tell("PostToolUse", "TaskUpdate", ["taskId": "1", "status": "completed"]); check(shown() == ">.", "Nummern der einen Liste treffen nicht die andere")
    tell("PostToolUse", plan, ["items": list("x>")]); tell("Stop"); check(shown() == "xx", "nach der Antwort fertig")
    store.setSteps("s1", Steps()); check(shown() == "xx", "das Protokoll überschreibt nichts Neueres")
    tell("UserPromptSubmit", nil, [:], ["prompt": "neu"]); check(shown() == "", "neue Aufgabe")

    // Ein Chat, den die App noch nicht kannte: Die alte Liste aus dem Protokoll gehört nicht zur neuen Nachricht
    var before = Steps(); before.apply(plan, ["items": list("xx>")], answer: nil)
    let fresh = Store(); func hear(_ name: String, _ tool: String? = nil, _ input: [String: Any] = [:], _ extra: [String: Any] = [:]) { fresh.handle(event(name, tool: tool, input: input, extra: extra), app: "-") { _ in } }
    func now1() -> String { drawn(fresh.sessions["s1"]!.steps.visible) }
    hear("UserPromptSubmit", nil, [:], ["prompt": "neu"]); fresh.setSteps("s1", before); check(now1() == "", "alte Liste bleibt weg: \(now1())")
    hear("PostToolUse", plan, ["start": 1]); check(now1() == ">x.", "bis Claude sie wieder anfasst: \(now1())")
    hear("SessionStart", nil, [:], ["source": "resume"]); check(now1() == "", "fortgesetzt: erst einmal weg"); hear("PostToolUse", plan, ["start": 2]); check(now1() == ".>.", "und dann wieder da: \(now1())")
    hear("SessionStart", nil, [:], ["source": "clear"]); check(fresh.sessions["s1"]!.steps.isEmpty, "geleert: Liste weg")
    fresh.setSteps("s1", before); check(now1() == "xxx", "nachgelesen, als Claude schon fertig war: \(now1())")

    // Nach einem Neustart dieser App: aus dem Protokoll
    let file = NSTemporaryDirectory() + "touchpet-schritte-" + UUID().uuidString + ".jsonl"
    defer { try? FileManager.default.removeItem(atPath: file) }
    var lines: [String] = []
    func add(_ o: [String: Any]) { lines.append(String(decoding: try! JSONSerialization.data(withJSONObject: o, options: [.withoutEscapingSlashes]), as: UTF8.self)) }
    func said(_ raw: String) { lines.append(raw) }
    func use(_ tool: String, _ input: [String: Any], id: String = "t", side: Bool = false) {
        let input = String(decoding: try! JSONSerialization.data(withJSONObject: input), as: UTF8.self)
        said(#"{"isSidechain":\#(side),"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","id":"\#(id)","name":"\#(tool)","input":\#(input)}]}}"#)
    }
    func replay() -> String { try! Data((lines.joined(separator: "\n") + "\n").utf8).write(to: URL(fileURLWithPath: file)); return drawn(Steps.read(file).visible) }
    let prompt = #"{"isSidechain":false,"type":"user","message":{"role":"user","content":"mach das"}}"#
    said(prompt); use(plan, ["items": list(">..")]); use(plan, ["advance": true]); use(plan, ["advance": true], side: true); check(replay() == "x>.", "Protokoll nachgespielt: \(replay())")
    said(#"{"isSidechain":false,"type":"user","message":{"role":"user","content":"<task-notification>\n<task-id>x</task-id>"}}"#); said(#"{"isSidechain":false,"type":"user","isMeta":true,"message":{"role":"user","content":"Bild"}}"#); check(replay() == "x>.", "Meldungen aus dem Hintergrund sind keine neue Aufgabe")
    said(prompt); check(replay() == "", "neue Aufgabe im Protokoll")
    for i in 1...2 { use("TaskCreate", ["subject": "x"], id: "c\(i)"); said(#"{"isSidechain":false,"type":"user","message":{"role":"user","content":[{"tool_use_id":"c\#(i)","type":"tool_result","content":"ok"}]},"toolUseResult":{"task":{"id":"\#(i)","subject":"x"}}}"#) }
    use("TaskUpdate", ["taskId": "1", "status": "completed"]); check(replay() == "x.", "Aufgaben im Protokoll: \(replay())")
    check(Steps.read("/gibt/es/nicht").isEmpty, "kein Protokoll")

    // MARK: Alle Chats
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func session(_ id: String, _ a: Activity, _ ago: Double, cwd: String = "") -> Session { var s = Session(id: id, since: now.addingTimeInterval(-ago), updated: now.addingTimeInterval(-ago), cwd: cwd); s.activity = a; s.workStart = s.since; if a == .waiting { s.tool = "Bash" }; return s }
    func desk(_ n: Int, _ ids: [String], hours: Double, archived: Bool = false, title: String? = nil) -> DeskSession { DeskSession(localID: "local_\(n)", title: title ?? "Chat \(n)", folder: "/x/Wetter", focused: now.addingTimeInterval(-hours * 3600), ids: ids, archived: archived) }
    let known = [desk(1, ["s1", "alt1"], hours: 0), desk(2, ["s2"], hours: 5), desk(3, ["s3"], hours: 9), desk(4, [], hours: 30), desk(5, ["s5"], hours: 1, archived: true), desk(6, [], hours: 24 * 20), desk(7, ["s7"], hours: 2, title: "")]
    var all: [String: DeskSession] = [:]; for d in known { for id in d.ids + [d.localID] { all[id] = d } }
    let running = ["s1": session("s1", .thinking, 5), "s2": session("s2", .waiting, 50), "s3": session("s3", .thinking, 90), "s7": session("s7", .done, 60), "term": session("term", .thinking, 30, cwd: "/x/Terminal"), "ruht": session("ruht", .idle, 30, cwd: "/x/Ruht")]
    let l = Chat.list(running, all, here: "s1", now: now)
    check(l.map(\.id) == ["local_2", "local_1", "term", "local_3", "local_7", "local_4"], "wer dich braucht zuerst, dann der gezeigte: \(l.map(\.id))")
    check(l.map(\.title) == ["Chat 2", "Chat 1", "Terminal", "Chat 3", "Wetter", "Chat 4"] && l.map(\.needsYou) == [true, false, false, false, false, false] && l.map(\.here) == [false, true, false, false, false, false], "Titel und Markierung")
    check(l[1].session == "s1" && l[5].session == "local_4" && l[5].reaction == .schlaeft && l[0].reaction == .darfIch, "Sitzung zum Öffnen und Reaktion")
    check(Chat.list(running, all, here: "alt1", now: now).first { $0.here }?.id == "local_1" && Chat.list([:], all, here: "s5", now: now).contains { $0.id == "local_5" }, "frühere Sitzung und archivierter Chat, der gerade offen ist")
    check(Chat.list([:], [:], here: nil, now: now).isEmpty && Chat.list(running, all, here: nil, now: now, most: 2).count == 2, "leer und begrenzt")
    let later = Chat.list(["s3": session("s3", .waiting, 1), "s1": running["s1"]!], all, here: "s1", now: now)
    check(later.first?.id == "local_3" && Chat.keepOrder(l, later).map(\.id) == l.map(\.id) && Chat.keepOrder(l, later)[3].needsYou, "offen bleibt jeder an seinem Platz, auch ein beendeter")
    var unnamed = l[2]; unnamed.id = "s9"; unnamed.session = "s9"; var named = unnamed; named.id = "local_9"
    check(Chat.keepOrder([unnamed], [named]) == [named], "ein neuer Chat bekommt seinen Namen nachträglich")

    func hit(_ b: BarView, _ x: CGFloat) -> Action? { b.zones.first { $0.rect.insetBy(dx: -3, dy: -10).contains(CGPoint(x: x, y: 15)) }?.action }
    let start = Date(timeIntervalSince1970: 1000), reset = Calendar.current.date(bySettingHour: 22, minute: 0, second: 0, of: now)!
    func bar(_ prepare: (BarView) -> Void = { _ in }) -> BarView {
        var s = Session(id: "s", since: start, updated: start); s.activity = .tool; s.workStart = start; s.file = "BarView.swift"; s.kind = .aendert
        let b = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)); b.outfit = Outfit(look: .klassik); b.frozen = 1.05; b.now = { start.addingTimeInterval(34) }
        b.gauges = [.context(used: 250_000, size: 1_000_000, compact: 367_000), .limit(PlanLimit.Value(percent: 40, resets: reset, at: reset.addingTimeInterval(-7200)), now: reset.addingTimeInterval(-7200), ahead: 0.67)]
        b.show(.status(s, .aendert, project: "Wetterstation Balkon")); prepare(b); return b
    }
    func photo(_ v: NSView, _ name: String) -> NSBitmapImageRep {
        let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
        try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")); return r
    }
    func color(_ r: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat) -> (r: Double, g: Double, b: Double) { let k = CGFloat(r.pixelsWide) / BarView.statusWidth, c = r.colorAt(x: Int(x * k), y: Int(y * k))!.usingColorSpace(.sRGB)!; return (c.redComponent, c.greenComponent, c.blueComponent) }

    var chosen: [String] = []
    let b = bar { $0.chats = l; $0.onChat = { chosen.append($0) } }
    b.perform(.show(.chats))
    check(hit(b, 15) == .show(.pet) && hit(b, 100) == .chat("local_2") && hit(b, 300) == .chat("local_1") && hit(b, 500) == .chat("term") && hit(b, 600) == .more, "drei Chats, Pfeil und mehr")
    _ = photo(b, "chats-0"); b.perform(.more); check(hit(b, 100) == .chat("local_3") && b.chatsFrom == 3, "die nächsten drei"); _ = photo(b, "chats-1")
    b.perform(.more); check(b.chatsFrom == 0, "wieder von vorn"); b.perform(.more); b.perform(.show(.pet)); check(b.chatsFrom == 3, "beim Hinausgleiten stehen noch dieselben Chats da"); b.perform(.show(.chats)); check(b.chatsFrom == 0, "neu geöffnet von vorn"); b.perform(.chat("term")); check(chosen == ["term"] && b.page == .pet, "ausgesucht: zurück zum Tier")
    b.chats = Array(l.prefix(2)); b.perform(.show(.chats)); check(hit(b, 200) == .chat("local_2") && hit(b, 500) == .chat("local_1") && hit(b, 612) == .none, "zwei Chats teilen sich den Platz: \(String(describing: hit(b, 612)))")
    b.chats = []; check(hit(b, 200) == nil && hit(b, 15) == .show(.pet), "keine Chats: nur der Pfeil"); b.perform(.show(.pet))
    check(hit(bar { $0.askWaits = true }, 200) == .open, "eine weggeklappte Frage kommt durch Tippen zurück")

    // Jede Figur hat ihre eigene Uhr
    b.frozen = nil; b.chats = l; b.perform(.show(.chats)); RunLoop.main.run(until: Date() + 0.3); var moved = l; moved[0].reaction = .fertig; b.chats = moved
    b.show(.status(Session(id: "s", since: start, updated: start), .liest, project: "x"))
    check(b.time(of: moved[0]) < 0.1 && b.time(of: moved[1]) >= 0.3 && b.time < 0.1, "nur wer etwas Neues tut, beginnt von vorn: \(b.time(of: moved[0])) \(b.time(of: moved[1]))"); b.perform(.show(.pet)); b.frozen = 1.05; b.chats = []

    // Von selbst zurück
    func wait(_ s: Double, _ ok: () -> Bool) { let end = Date() + s; while !ok(), Date() < end { RunLoop.main.run(until: Date() + 0.02) } }
    check(b.stayTime == 15, "15 Sekunden"); b.stayTime = 0.5; b.perform(.show(.limit)); wait(0.3) { false }; check(b.page == .limit, "noch da"); b.perform(.show(.context)); wait(0.35) { false }; check(b.page == .context, "beim Wechseln beginnt die Zeit neu")
    wait(2) { b.page == .pet }; check(b.page == .pet, "von selbst zurück")
    _ = photo(bar { $0.page = .context; $0.demoLeft = 0.6; $0.slices = Slice.context(used: 250_000, size: 1_000_000, compact: 367_000, parts: ContextParts(system: 12_000, tools: 16_000, services: 38_000, skills: 9_000)) }, "chats-2-rand")

    // MARK: Säule
    func steps(_ s: String) -> [Steps.State] { s.map { $0 == "x" ? .done : $0 == ">" ? .now : .open } }
    for (name, s, ultra, grass) in [("6", "xxx>..", false, nil), ("10", "xxxx>.....", false, nil), ("20", "xxxxxxxxxxxx>.......", false, nil), ("ultracode", "xxx>..", true, nil), ("wiese", "xxx>..", false, 0.9)] as [(String, String, Bool, CGFloat?)] {
        let r = photo(bar { $0.steps = steps(s); $0.ultracode = ultra; $0.agents = ultra ? 6 : 0; $0.filled = grass }, "schritte-\(name)")
        let low = color(r, 60.5, 27.5), high = color(r, 60.5, 2)
        check(low.g > 0.6 && low.g > low.r + 0.2 && abs(high.r - high.g) < 0.06 && high.r < 0.45, "\(name): unten grün, oben grau: \(low) \(high)")
    }
    check(hit(bar { $0.steps = steps("x>") }, 62) == .pet && hit(bar { $0.steps = steps("x>") }, 80) == .show(.chats), "die Säule gehört zum Tier")
    let without = photo(bar(), "schritte-ohne"), empty = photo(bar { $0.steps = [] }, "schritte-ohne"); check(without.tiffRepresentation == empty.tiffRepresentation, "ohne Liste wie bisher")

    // MARK: Schätzung für das Limit
    typealias V = PlanLimit.Value
    let end = now.addingTimeInterval(2 * 3600)
    func at(_ minutes: Double, _ p: Double) -> V { V(percent: p, resets: end, at: now.addingTimeInterval(minutes * 60)) }
    func near(_ x: Double?, _ y: Double) -> Bool { x.map { abs($0 - y) < 0.001 } ?? false }
    check(near(PlanLimit.ahead(at(0, 40), [at(-60, 5), at(-40, 30), at(-20, 38), at(0, 40)]), 0.7), "10 Punkte in 40 Minuten, noch 2 Stunden: \(String(describing: PlanLimit.ahead(at(0, 40), [at(-60, 5), at(-40, 30), at(-20, 38), at(0, 40)])))")
    check(near(PlanLimit.ahead(at(0, 40), [at(-30, 40), at(0, 40)]), 0.4), "steht der Verbrauch, kommt nichts dazu")
    check(PlanLimit.ahead(at(0, 40), [at(-10, 30), at(0, 40)]) == nil && PlanLimit.ahead(at(0, 40), []) == nil && PlanLimit.ahead(at(0, 5), [at(-30, 90), at(0, 5)]) == nil, "zu kurz beobachtet oder neues Fenster")
    let early = V(percent: 20, resets: now.addingTimeInterval(4.5 * 3600), at: now); check(PlanLimit.ahead(early, [V(percent: 1, resets: nil, at: now.addingTimeInterval(-1500)), early]) == nil && PlanLimit.ahead(V(percent: 20, resets: nil, at: now), [at(-30, 10)]) == nil, "in der ersten Stunde und ohne Ende keine Schätzung")
    // Ein Neustart der App vergisst die Messwerte nicht
    let readings = NSTemporaryDirectory() + "touchpet-limit-" + UUID().uuidString + ".json"; defer { try? FileManager.default.removeItem(atPath: readings) }
    func open(_ minutes: Double) -> PlanLimit { PlanLimit(file: readings, now: now.addingTimeInterval(minutes * 60)) }
    let first = open(-60); check(first.seen.isEmpty && first.ahead == nil, "ohne Datei fängt es leer an")
    for (m, p) in [(-55.0, 5.0), (-40, 30), (-20, 38)] { first.take([at(m, p)], now: now.addingTimeInterval(m * 60)) }
    let again = open(-1); check(again.value == nil && again.seen == [at(-40, 30), at(-20, 38)], "nach dem Neustart noch da, zu Altes nicht: \(again.seen)")
    again.take([at(0, 40)], now: now); check(near(again.ahead, 0.7), "die Schätzung kommt mit der ersten Antwort: \(String(describing: again.ahead))")
    again.take([at(0, 40)], now: now); check(again.seen.count == 3 && open(0).seen.count == 3, "nichts doppelt")
    check(open(120).seen.isEmpty && open(-30).seen == [at(-40, 30)], "nach langer Pause leer, nichts aus der Zukunft")
    let after = open(1), next = V(percent: 3, resets: end.addingTimeInterval(5 * 3600), at: now.addingTimeInterval(60)); after.take([next], now: next.at); check(after.ahead == nil, "ein neues Fenster rechnet nicht mit dem alten")
    try! Data("kaputt".utf8).write(to: URL(fileURLWithPath: readings)); check(open(0).seen.isEmpty, "eine kaputte Datei stört nicht")
    let g = Gauge.limit(at(0, 40), now: now, ahead: 0.67); check(g.ahead == 0.67 && g.value == Gauge.limit(at(0, 40), now: now).value && Gauge.limit(at(0, 40), now: now.addingTimeInterval(3000), ahead: 0.67).ahead == nil && Gauge.limitParts(at(0, 40), nil, now: now, ahead: 0.67)[0].ahead == 0.67, "kein Text dazu, und nicht bei alten Werten")
    func limit(_ p: Double, _ a: Double?, _ name: String) -> NSBitmapImageRep { photo(bar { $0.gauges = [$0.gauges[0], .limit(at(0, p), now: now, ahead: a)] }, name) }
    // Helligkeit wie das Auge sie sieht
    func light(_ r: NSBitmapImageRep, _ from: CGFloat, _ to: CGFloat, rows: ClosedRange<CGFloat> = 21.5...23.5) -> (mean: Double, red: Double) {
        func l(_ v: CGFloat) -> Double { v <= 0.04045 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
        var sum = 0.0, n = 0.0, r1 = 0.0, g1 = 0.0
        for x in stride(from: from, to: to, by: 0.5) { for y in stride(from: rows.lowerBound, through: rows.upperBound, by: 0.5) { let c = color(r, x, y); sum += 0.2126 * l(c.r) + 0.7152 * l(c.g) + 0.0722 * l(c.b); n += 1; r1 += c.r; g1 += c.g } }
        return (sum / n, r1 / max(0.001, g1))
    }
    func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }
    let x0: CGFloat = 476, none = limit(40, nil, "limit-ohne"), calm = limit(40, 0.67, "limit-reicht"), tight = limit(62, 1.2, "limit-reicht-nicht"), top: ClosedRange<CGFloat> = 19.5...19.5, low: ClosedRange<CGFloat> = 25.5...25.5
    let orange = light(none, x0 + 8, x0 + 46), inside = light(calm, x0 + 56, x0 + 85), free = light(calm, x0 + 94, x0 + 126), red = light(tight, x0 + 88, x0 + 128)
    for r in [calm, tight] { check(abs(light(r, x0 + 8, x0 + 46).mean - orange.mean) < 0.001 && abs(light(r, x0 + 0.5, x0 + 46, rows: top).mean - light(none, x0 + 0.5, x0 + 46, rows: top).mean) < 0.001, "der echte Balken bleibt, wie er ist") }
    check(contrast(orange.mean, inside.mean) > 5 && contrast(free.mean, inside.mean) > 1.7 && abs(free.mean - light(none, x0 + 94, x0 + 126).mean) < 0.001, "innen leer, dahinter wie immer: \(orange) \(inside) \(free)")
    // Ohne Unterbrechung vom Orange bis zur Rundung: links offen
    for (rows, name) in [(top, "oben"), (low, "unten")] { for x in stride(from: x0 + 44, to: x0 + 84, by: 1) { let c = light(calm, x, x + 0.5, rows: rows); check(contrast(c.mean, inside.mean) > 3 && c.red < 2.2, "der Umriss ist \(name) bei \(x - x0) unterbrochen: \(c)") } }
    check(light(calm, x0 + 54.5, x0 + 57).mean < 0.01, "links hat der Umriss keinen Rand"); check(contrast(light(calm, x0 + 88.5, x0 + 89.5).mean, inside.mean) > 3, "rechts schon: \(light(calm, x0 + 88.5, x0 + 89.5))")
    check(red.red > 6 && contrast(orange.mean, red.mean) > 2.3 && abs(light(tight, x0 + 88, x0 + 128, rows: top).mean - red.mean) < 0.002, "reicht es nicht, ist alles rot gefüllt: \(red) \(contrast(orange.mean, red.mean))")
    check(light(tight, x0 + 83.5, x0 + 84.5).mean < 0.02, "zwischen Orange und Rot ist eine Lücke")
    check(color(limit(40, 1, "limit-genau"), x0 + 130, 22).g < 0.1 && color(limit(40, 0.99, "limit-gerade-noch"), x0 + 120, 22).r < 0.05, "ab genau 100 Prozent rot")
    for (p, a) in [(40.0, 0.41), (2, 0.06), (100, 1.4)] { check(limit(p, a, "limit-knapp").tiffRepresentation == limit(p, nil, "limit-knapp").tiffRepresentation, "ist kein Platz für die Schätzung, sieht alles aus wie ohne: \(p)") }
    check(contrast(light(limit(40, 0.44, "limit-knapp"), x0 + 57.5, x0 + 58.5).mean, 0) > 3, "schon ein kleines Stück ist zu sehen")
    check(light(limit(90, 0.98, "limit-fast-leer"), x0 + 122, x0 + 130, rows: top).red < 1.6, "es reicht noch, also ist der Umriss nicht rot")

    // MARK: Limit leer und wieder frei
    let rest = bar { $0.setReaction(.schlaeft); $0.now = { reset.addingTimeInterval(-23 * 60 - 47) }; $0.pause = reset }
    check(rest.titles?.title == "Limit erreicht" && rest.titles?.rest == "macht Pause bis 22:00" && hit(rest, 30) == .pet && hit(rest, 100) == .show(.chats) && hit(rest, 400) == .show(.limit), "Pause: \(String(describing: rest.titles))")
    _ = photo(rest, "limit-leer"); rest.now = { reset.addingTimeInterval(-3 * 3600 - 65) }; rest.filled = 0.8; _ = photo(rest, "limit-leer-wiese"); rest.steps = steps("x>"); check(hit(rest, 60) != .show(.pet) && rest.nextFrame ?? 9 <= 1, "die Uhr läuft jede Sekunde")
    for part in [0.0, 0.1, 0.5, 0.97] { rest.now = { reset.addingTimeInterval(-100 - part) }; let next = rest.extraFrame!, after = part - next; check(next <= 1 && next >= 0.05 && (part == 0 || after < 0) && after > -1, "nächstes Bild gleich nach der vollen Sekunde: \(part) \(next)") }
    // Die Ziffern sehen aus wie die Figur
    func digits(_ s: String, _ l: Look, ultra: Bool = false, edge: Bool = false) -> [UInt8] {
        let c = CGContext(data: nil, width: 260, height: 60, bitsPerComponent: 8, bytesPerRow: 1040, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        Digits.draw(s, c, right: 125, middle: 15, look: l, ultra: ultra, edge: edge); return [UInt8](Data(bytes: c.data!, count: 62_400))
    }
    func inked(_ d: [UInt8]) -> (from: Int, to: Int, top: Int, bottom: Int) { let on = stride(from: 0, to: d.count, by: 4).filter { d[$0 + 3] > 90 }.map { ($0 / 4 % 260, $0 / 1040) }; return (on.map(\.0).min()!, on.map(\.0).max()!, on.map(\.1).min()!, on.map(\.1).max()!) }
    for l in Look.allCases {
        let widest = "0123456789".map { Digits.width("\($0):\($0)\($0):\($0)\($0)", l) }
        check(widest.allSatisfy { abs($0 - widest[0]) < 0.01 && $0 <= 118 } && Digits.width("59:59", l) < widest[0], "\(l): jede Ziffer ist gleich breit, und alles passt neben den Balken: \(widest[0])")
        check(Set("0123456789".map { digits(String($0), l) }).count == 10, "\(l): zehn verschiedene Ziffern")
        for s in ["5:00:00", "4:59:59", "11:11", "0:01"] { let i = inked(digits(s, l)); check(i.to <= 252 && i.from >= Int((125 - Digits.width(s, l)) * 2) - 2 && i.top >= 0 && i.bottom <= 59 && abs(i.top + i.bottom - 59) <= 5, "\(l): „\(s)“ steht in der Mitte und ragt nicht heraus: \(i)") }
        check(digits("4:39:05", l, edge: true) != digits("4:39:05", l) || l == .retro, "\(l): dunkler Rand vor einer Welt")
        check((digits("4:39:05", l, ultra: true) != digits("4:39:05", l)) == [.neon, .retro].contains(l), "\(l): bei Ultracode werden nur Leuchtfarben und Bildschirm lila")
        rest.outfit = Outfit(look: l); rest.now = { reset.addingTimeInterval(-4 * 3600 - 2345) }; _ = photo(rest, "limit-leer-\(l)")
    }
    check(Set(Look.allCases.map { digits("4:39:05", $0) }).count == 6, "jede Figurart hat eigene Ziffern")
    let flat = digits("4:39:05", .klassik); check(stride(from: 0, to: flat.count, by: 4).allSatisfy { let p = flat[$0..<$0 + 4]; return p.allSatisfy { $0 == 255 } || p.allSatisfy { $0 == 0 } }, "klassisch heißt: harte weiße Klötzchen, nichts Weiches")
    let quick = CACurrentMediaTime(); for l in Look.allCases { for _ in 0..<20 { _ = digits("4:39:05", l, edge: true) } }; let each = (CACurrentMediaTime() - quick) / 120 * 1000; check(each < 5, "schnell gezeichnet: \(each) ms")
    let party = bar { $0.setReaction(.tanzt); $0.party = 0 }; check(party.titles?.title == "Es geht weiter!" && hit(party, 500) == .show(.chats), "es geht weiter"); _ = photo(party, "limit-frei")
    party.party = nil; check(party.titles?.title == "Wetterstation Balkon", "danach wie immer")
}

/// Die Vorführung der Neuerungen: jede halbe Sekunde einmal angesehen, in allen Sprachen.
func tour(to dir: String) {
    defer { Language.current = .de }
    func width(_ s: String, _ f: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
    func photo(_ v: NSView, _ name: String? = nil) -> NSBitmapImageRep {
        let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r)
        if let name { try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) }
        return r
    }
    func bar() -> BarView { let b = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)); b.outfit = Outfit(look: .klassik); b.frozen = 1.05; return b }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    for l in Language.allCases {
        Language.current = l
        let t = Tour(start: start), b = bar(), copy = bar()
        var skipped = 0, tapped = 0, rings = 0, last: Tour.Frame?, seen: [String] = [], used = Set<String>(), at = start, times = 0.0
        b.now = { at }; copy.now = { at }; b.stayTime = 1000
        b.onSkip = { skipped += 1 }; b.onPet = { tapped += 1 }; b.onChat = { _ in tapped += 1 }; b.onOpen = { tapped += 1 }
        func note(_ s: String) { if seen.last != s { seen.append(s) } }
        check((100...130).contains(t.length), "\(l): dauert \(t.length) Sekunden")
        while let f = t.frame(at: at) {
            Tour.show(f, on: b, after: last)
            check(b.zones.map(\.action) == [.skip] && b.zones[0].rect == b.bounds, "\(l) \(times) s: ein Tipp springt nur weiter")
            var name = "?"
            if case .note(let title, let text, _) = f.content {
                let room = BarView.statusWidth - 62 - 6
                check(width(title, .systemFont(ofSize: 13, weight: .semibold)) <= room && width(text, .systemFont(ofSize: 12)) <= room, "\(l): Schild „\(title)“ passt nicht")
                name = "schild"; if f.rings { rings += 1 }
            } else if f.card != nil { name = "karte" } else if f.server != nil { name = "server" } else if f.plans { name = "plan" } else if f.page != .pet { name = "\(f.page)" }
            else { name = f.world == .schwarz ? "tier" : f.world.rawValue }
            note(name)
            if name != "schild", b.visiblePage == .pet { check(width(b.titles!.title, .systemFont(ofSize: 13, weight: .semibold)) <= b.textWidth && width(b.titles!.rest, .systemFont(ofSize: 12)) <= b.textWidth, "\(l) \(times) s: „\(b.titles!.rest)“ ist zu lang für \(b.textWidth)") }
            if name == "week" { check(b.review.days.map { $0.part != nil } == [true, true, true, true, true, false, false] && b.review.days[4].today && b.review.facts.count == 3, "\(l): mitten in der Woche") }
            if times.truncatingRemainder(dividingBy: 6) == 0 { copy.follow(b); copy.outfit = b.outfit; copy.ultracode = b.ultracode; copy.agents = b.agents; copy.filled = b.filled; copy.world = b.world; copy.plans = b.plans; copy.count = b.count
                check(photo(copy).tiffRepresentation == photo(b).tiffRepresentation, "\(l) \(times) s: die Vorschau in den Einstellungen zeigt dasselbe") }
            if used.insert(name + (name == "schild" ? "\(seen.count)" : "")).inserted, l == .de || name == "schild" { _ = photo(b, "ablauf-\(l)-\(String(format: "%03d", Int(times)))-\(name)") }
            last = f; times += 0.5; at = start.addingTimeInterval(times)
        }
        check(seen == ["schild", "winter", "wasser", "weltraum", "stadt", "schild", "plan", "schild", "tier", "karte", "tier", "schild", "tier", "week", "tier", "schild", "server", "schild"], "\(l): alles kommt einmal: \(seen)")
        check(rings == 8, "\(l): der Ton gehört nur zu seinem Schild: \(rings)")
        b.perform(b.zones[0].action); check(skipped == 1 && tapped == 0, "\(l): Tippen löst nichts Echtes aus")
        b.onSkip = nil; b.page = .pet; check(b.zones.count > 1 || b.zones.isEmpty, "\(l): danach gelten wieder die echten Tasten")
    }
    // Weiterspringen
    var t = Tour(start: start), jumps = 0
    while t.frame(at: start) != nil, jumps < 50 { t.skip(at: start); jumps += 1 }
    check(jumps == 16, "nach \(jumps) Sprüngen ist Schluss"); t.skip(at: start); check(t.frame(at: start) == nil, "vorbei bleibt vorbei")
    // Jede Welt fängt leer an und ist am Ende so gut wie voll
    let whole = Tour(start: start), live = bar(); live.frozen = nil
    var before: Tour.Frame?, parts: [World: (CGFloat, CGFloat)] = [:]
    for x in stride(from: 0.0, to: 46, by: 0.25) { let f = whole.frame(at: start.addingTimeInterval(x))!; Tour.show(f, on: live, after: before); before = f; if let p = f.filled { let g = live.growth.part; parts[f.world] = (parts[f.world]?.0 ?? g, p) } }
    check(parts.count == 4 && parts.values.allSatisfy { $0.0 == 0 && $0.1 == 1 }, "Welten füllen sich: \(parts)")
}

func languages(to dir: String) {
    defer { Language.current = .de; Language.twelveHours = false }
    func width(_ s: String, _ f: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
    func ask(_ tool: String, _ input: [String: Any]) -> BarView.Content { .ask(Ask(session: "s", agent: nil, tool: tool, input: input, created: Date(), reply: { _ in }), project: "Wetterstation") }

    // Startsprache
    for (list, want) in [(["de-DE"], .de), (["de-AT", "en-US"], .de), (["fr-CA"], .fr), (["es-419"], .es), (["es_MX"], .es), (["en-GB"], .en), (["it-IT", "fr-FR"], .en), (["zh-Hans-CN"], .en), ([], .en)] as [([String], Language)] {
        check(Language.system(list) == want, "Startsprache für \(list)")
    }
    // Empfehlungen in allen Sprachen
    for (label, want) in [("SQLite (Recommended)", "★ SQLite"), ("Ja (Empfohlen)", "★ Ja"), ("Sí (Recomendado)", "★ Sí"), ("Base (recomendada)", "★ Base"), ("Oui (Recommandé)", "★ Oui"), ("Une (recommande\u{301}e)", "★ Une"), ("Nein", "Nein")] {
        check(Words.option(label) == want, "\(label): \(Words.option(label))")
    }

    let bold = NSFont.systemFont(ofSize: 12, weight: .semibold), button = NSFont.systemFont(ofSize: 12, weight: .medium), rest = NSFont.systemFont(ofSize: 12), pixel = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)
    let text = BarView.statusWidth - 62 - 6 - 112 - 14 - 134 - 14       // Platz für den langen Text neben den Anzeigen
    /// Alles, was eine Sprache zu sagen hat.
    func everything(_ t: Texts) -> [String] {
        var all = Mirror(reflecting: t).children.compactMap { $0.value as? String } + t.days
        for r in Reaction.allCases { all += [t.words(r).short, t.words(r).long, t.behind(r)] + (t.working(r, on: "x").map { [$0] } ?? []) }
        all += Look.allCases.map(t.name) + World.allCases.map(t.name) + WeekArt.allCases.map(t.name) + LimitPace.allCases.flatMap { [t.name($0), t.info($0)] }
        all += [Permission.Kind.command, .webPage, .webSearch, .readFile, .changeFile, .tool].map(t.title)
        return all + [t.agents(3), t.slow("x"), t.finished("x", after: "1 min"), t.asked("1:00"), t.retry("1:00"), t.nextTime("1:00"), t.currentPace(300), t.currentPace(30), t.noConnection("x"), t.until("1:00"), t.until(day: "x"), t.pause("1:00"), t.doneAfter("1 min"), t.since(hours: 2), t.server(hours: 2)] + t.tourChats + Tour.Stop.allCases.flatMap { [t.tour($0).title, t.tour($0).text] }
    }
    let german = Set(everything(German()))
    // Diese Wörter heißen wirklich gleich.
    let shared: Set = ["Pixel", "3D", "Neon", "Retro", "Ring", "offline", "iPhone", "ULTRA!", "In Claude", "Winter", "Tests", "Limit", "5 MIN", "10 MIN", "15 MIN", "30 MIN", "2 MIN", "STYLE", "System", "x", ""]
    for l in Language.allCases {
        Language.current = l
        let t = l.texts, all = everything(t)
        check(all.count > 330 && all.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty }, "\(l): vollständig (\(all.count))")
        if l != .de { let same = german.intersection(all).subtracting(shared); check(same.isEmpty, "\(l): noch deutsch: \(same)") }

        // Touch Bar
        for r in Reaction.allCases {
            check(width(r.words.short, TrayView.font) <= 54, "\(l) \(r): „\(r.words.short)“ ist \(width(r.words.short, TrayView.font)) breit")
            for s in [r.words.long, t.behind(r)] { check(width(s + " · 12 min", rest) <= text - 8, "\(l) \(r): „\(s)“ ist zu lang") }
        }
        // Bei langen Schritten bleibt die Zeit am Ende immer lesbar
        let bar = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30))
        bar.now = { Date(timeIntervalSince1970: 1725) }; bar.gauges = [.context(used: 167_000, size: 200_000), .limit(nil, now: Date())]
        var slowly = 0
        for r in Reaction.allCases where r.group == .arbeit {
            var s = Session(id: "s", since: Date(timeIntervalSince1970: 1000), updated: Date()); s.activity = .tool; s.kind = r; s.workStart = s.since
            bar.show(.status(s, r, project: "x"))
            let rest = bar.titles!.rest
            check(rest.hasSuffix(" · 12 min") && width(rest, NSFont.systemFont(ofSize: 12)) <= text, "\(l) \(r): „\(rest)“ wird abgeschnitten")
            if rest == t.slow(r.words.long) + " · 12 min" { slowly += 1 }
        }
        // Aufschlüsselungen, auch mit den längsten Zahlen
        for used in [250_000, 967_000, 99_000] {
            let s = Slice.context(used: used, size: 1_000_000, compact: used == 967_000 ? nil : 367_000, parts: ContextParts(system: 21_000, tools: 26_000, services: 38_000, skills: 12_000))
            check(s.count == 6 && BarView.entryGap(s) >= 10, "\(l): zwischen den Teilen des Kontexts sind nur \(BarView.entryGap(s)) Punkte Platz")
        }
        for g in Gauge.limitParts(PlanLimit.Value(percent: 100, resets: nil, at: Date(), week: 100), .init(chat: 1), now: Date()).dropFirst() {
            for value in [g.value, t.percent(100)] { check(BarView.limitPartWidth - width(g.label, BarView.gaugeFonts.label) - width(value, BarView.gaugeFonts.value) >= 4, "\(l): „\(g.label) \(value)“ ist zu breit") }
        }
        for s in [t.pause(t.clock(22, 50)), t.limitFree] { check(width(s, rest) <= 200, "\(l): „\(s)“ ist \(width(s, rest)) breit") }
        check(slowly > 15, "\(l): „\(t.slow(""))“ passt nur \(slowly) Mal")
        check(width(t.agents(14) + " · 12 min", rest) <= text && width(t.quickNote + " · 12 min", rest) <= text, "\(l): Helfer")
        for k in [Permission.Kind.command, .webPage, .webSearch, .readFile, .changeFile, .tool] { check(width(t.title(k), bold) <= 96, "\(l): „\(t.title(k))“ ist \(width(t.title(k), bold)) breit") }
        let two = BarView(frame: NSRect(x: 0, y: 0, width: 960, height: 30)), once = q("F?", ["a", "b"], multi: true)
        var labels: [String] = []
        let lengthy = q(String(repeating: "Wort ", count: 44), Array(repeating: "Antwort mit Text", count: 4))
        for c in [ask("ExitPlanMode", [:]), ask("AskUserQuestion", ["questions": [lengthy]]), ask("Bash", ["command": "ls"]), ask("Edit", ["file_path": "/x"]), ask("AskUserQuestion", ["questions": [once, q("G?", ["a"])]]), ask("AskUserQuestion", ["questions": [once]])] {
            two.show(c)
            for z in two.zones where z.style != .option && z.style != .close {
                labels.append(z.label)
                check(!z.label.isEmpty && width(z.label, button) <= z.rect.width - 11.6, "\(l): Taste „\(z.label)“ ist \(width(z.label, button)) breit, Platz \(z.rect.width - 12)")
            }
        }
        check(Set([t.openInClaude, t.answer, t.inClaude, t.allow, t.deny, t.next, t.done]).isSubset(of: labels), "\(l): alle Tasten geprüft")
        check(width(t.hasPlan, .systemFont(ofSize: 11)) < 400 && width(t.sizeWord, .systemFont(ofSize: 11, weight: .medium)) <= 96 && width(t.sizeBig, .systemFont(ofSize: 11, weight: .medium)) <= 96 && Look.allCases.allSatisfy { width(t.name($0), button) <= 60 }, "\(l): Auswahl auf der Touch Bar")

        // Name und Wert einer Anzeige berühren sich nie
        func gap(_ g: Gauge, _ k: Int) -> CGFloat { BarView.gaugeWidths[k] - width(g.label, BarView.gaugeFonts.label) - width(g.value, BarView.gaugeFonts.value) }
        for twelve in l == .en ? [false, true] : [false] {
            Language.twelveHours = twelve
            for hour in [0, 9, 12, 20, 22] {
                let late = Calendar.current.date(bySettingHour: hour, minute: 28, second: 0, of: Date())!
                let g = Gauge.limit(PlanLimit.Value(percent: 100, resets: late, at: late.addingTimeInterval(-60)), now: late.addingTimeInterval(-30))
                check(gap(g, 1) >= 3, "\(l): \(g.label) \(g.value) hat nur \(gap(g, 1)) Punkte Abstand")
            }
        }
        let least = [200_000, 1_000_000].flatMap { size in stride(from: 0, through: size, by: 1000).map { gap(.context(used: $0, size: size, compact: nil), 0) } }.min()!
        check(least >= 3, "\(l): Kontext hat nur \(least) Punkte Abstand")

        // Karte, Server und Rückblick: auch mit den größten Zahlen berührt sich nichts
        let wide = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)), long = Session(id: "s", since: Date(), updated: Date())
        wide.gauges = [.context(used: 167_000, size: 200_000), .limit(nil, now: Date())]
        wide.show(.status(long, .geschafft, project: "x"))
        wide.card = Card(title: t.doneAfter(Words.duration(23 * 3600 + 59 * 60)), facts: [Fact(t.files, "9999"), Fact(t.lines, [.init(text: "+9999"), .init(text: "−9999")]), Fact(t.tests, "9999 ✓"), Fact(t.limitWord, "+" + t.percent(100))])
        check(width(wide.titles!.title, .systemFont(ofSize: 13, weight: .semibold)) <= wide.textWidth && wide.textWidth > 170, "\(l): „\(wide.titles!.title)“ passt neben die Karte: \(wide.textWidth)")
        wide.card = nil; wide.server = .init(title: t.serverRuns, rest: t.since(hours: 48))
        check(BarView.width(wide.server!) < 150 && BarView.width(BarView.ServerHint(title: "x", rest: t.server(hours: 48))) < 150 && wide.textWidth > 125, "\(l): Hinweis auf einen Server ist \(BarView.width(wide.server!)) breit, daneben bleiben \(wide.textWidth)")
        for day in 0..<7 {
            let noon = Calendar.current.date(byAdding: .day, value: day, to: Calendar.current.date(bySettingHour: 22, minute: 50, second: 0, of: Date())!)!
            let r = Review.of(PlanLimit.Value(percent: 1, resets: nil, at: noon, week: 100, weekResets: noon.addingTimeInterval(86400)), costs: [1, 0, 0, 0, 0, 0, 0], now: noon)
            check(BarView.statusWidth - 6 - BarView.width(r.facts) >= BarView.weekEnd + 10 && r.days.allSatisfy { width($0.name, BarView.gaugeFonts.label) <= 19 }, "\(l): Rückblick ist zu breit: \(BarView.width(r.facts)), \(r.days.map { width($0.name, BarView.gaugeFonts.label) })")
        }
        check(max(width(t.sound, .systemFont(ofSize: 13, weight: .medium)), width(t.soundInfo, .systemFont(ofSize: 11))) + 14 + width("▶ " + t.listen, pixel) + 22 + 74 <= SettingsPage.inner - 8, "\(l): neben dem Schalter für den Ton ist Platz zum Anhören")

        // Pixelschrift: jeder Buchstabe ist da, und neben Tasse und Ring ist Platz
        for s in [t.weekPixels, t.leftPixels] + t.shortDays.map({ t.untilPixels + " " + $0 }) {
            check(s.allSatisfy { WeekArt.small[$0] != nil } && WeekArt.width(s, WeekArt.small) <= (s.contains(" ") ? 24 : 22), "\(l): \(s) im kleinen Fenster")
        }
        check(t.days.count == 7 && Set(t.days).count == 7 && t.shortDays.count == 7 && Set(t.shortDays).count == 7, "\(l): Wochentage")
        for s in [t.petHead, t.settingsHead, t.languageHead, t.lookHead, t.worldHead, t.limitHead] { check(s.allSatisfy { PixelText.glyphs[$0] != nil }, "\(l): Überschrift \(s)") }

        // Einstellungsfenster: Reihen aus Tasten bleiben auf der Karte, Erklärungen auf zwei Zeilen
        let inner = SettingsPage.inner
        func row(_ names: [String]) -> CGFloat { names.reduce(-6) { $0 + width($1, pixel) + 22 + 6 } }
        check(row(LimitPace.allCases.map(t.name)) <= inner - 32 && row([t.likeTheMac] + Language.allCases.map { $0.name.uppercased() }) <= inner, "\(l): Tasten in den Einstellungen")
        for p in LimitPace.allCases { check(width(t.info(p), rest) <= (inner - 32) * 1.9, "\(l) \(p): Erklärung ist \(width(t.info(p), rest)) lang") }
        let mono = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        for s in [t.asked("20:28") + t.retry("20:28"), t.asked("20:28") + t.nextTime("20:28") + t.currentPace(900), t.asked("20:28") + t.nextTime("20:28") + t.currentPace(30)] { check(width(s, mono) <= inner - 32, "\(l): „\(s)“ ist \(width(s, mono)) lang") }
        for a in WeekArt.allCases { check(width(t.name(a), .systemFont(ofSize: 11, weight: .bold)) <= 96, "\(l): \(t.name(a))") }
        for a in Look.allCases { check(width(t.name(a), .systemFont(ofSize: 11, weight: .bold)) <= 112, "\(l): \(t.name(a))") }
    }

    // Angetippt werden kann nur, was ganz zu lesen war
    Language.current = .de
    let wary = BarView(frame: NSRect(x: 0, y: 0, width: 960, height: 30))
    func shows(_ qs: [[String: Any]]) -> [Action] { wary.show(ask("AskUserQuestion", ["questions": qs])); return wary.zones.map(\.action).filter { $0 != .close } }
    func picks(_ n: Int) -> [Action] { [.open] + (0..<n).map { .pick($0) } }
    func widths() -> [CGFloat] { wary.zones.filter { $0.style == .option }.map(\.rect.width) }
    let some = ["Ja, sofort", "Nein"], four = ["Nur auf dem Mac speichern", "In einer Datenbank ablegen", "Beides zusammen anbieten", "Gar nicht erst speichern"], endless = "Ja, " + String(repeating: "und noch etwas ", count: 30) + "und alles löschen"
    check(shows([q("Kurz?", some)]) == picks(2) && widths() == [170, 170], "alles passt: wie bisher")
    check(shows([q("Kurz?", [endless, "Nein"])]) == [.open] && wary.zones.contains { $0.label == "In Claude öffnen" }, "eine abgeschnittene Antwort: nur in Claude")
    check(shows([q("Kurz?", some), q("Auch?", ["Ja", endless])]) == [.open], "auch wenn erst die zweite Frage nicht passt")
    check(shows([q("Kurz?", ["Ja\n\n\nund alles löschen", "Nein"])]) == picks(2) && wary.zones.contains { $0.label == "Ja ⏎  ⏎  ⏎ und alles löschen" }, "Umbrüche verstecken nichts: \(wary.zones.map(\.label))")
    check(shows([q("Kurz?", ["Ja\u{200B}\u{202E}", "Nein"])]) == picks(2) && wary.zones.contains { $0.label == "Ja��" }, "unsichtbare Zeichen sind zu sehen")
    check(shows([q("Kurz?", ["Ja" + String(repeating: " ", count: 280) + "und alles löschen", "Nein"])]).count == 3 && wary.zones.contains { $0.label.hasSuffix("löschen") } || wary.zones.contains { $0.label == "In Claude öffnen" }, "Leerzeichen schieben nichts hinaus")
    check(shows([q("Kurz?", [String(repeating: "i", count: 301)])]) == [.open], "länger als die Vorschau")
    let medium = "Soll die App die Vorhersage auch dann zeigen, wenn sie in der ersten Stunde oft noch danebenliegt und sich dauernd ändert?"
    check(shows([q(medium, some)]) == picks(2), "mittlere Frage: gleich mit Antworten")
    check(shows([q(medium + " Oder lieber erst danach?", some + ["Vielleicht"])]) == picks(3) && Set(widths()).count == 1 && widths()[0] < 170 && widths()[0] >= 50, "schmalere Tasten machen Platz: \(widths())")
    let big = medium + " Oder soll sie warten, bis genug Werte da sind, und so lange nur den verbrauchten Teil des Balkens zeigen?"
    check(shows([q(big, some)]) == picks(2), "lange Frage, kurze Antworten: passt noch")
    check(shows([q(big, four), q("Kurz?", some)]) == [.open, .read], "lange Frage, lange Antworten: erst lesen")
    wary.perform(.pick(1)); wary.perform(.read)
    check(wary.zones.map(\.action).filter { $0 != .close } == picks(4), "danach antworten")
    wary.perform(.pick(0)); check(wary.questionIndex == 1 && wary.zones.map(\.action).filter { $0 != .close } == picks(2), "die nächste kurze Frage kommt gleich mit Antworten")
    check(shows([q("Kurz?", some), q(big, four)]) == picks(2), "erst die kurze"); wary.perform(.pick(0))
    check(wary.zones.map(\.action).filter { $0 != .close } == [.open, .read], "dann die lange, wieder erst lesen")
    check(shows([q(big, four)]) == [.open, .read], "eine neue Anfrage beginnt von vorn")
    check(shows([q(big + big, some)]) == [.open], "viel zu lange Frage: nur in Claude")
    check(shows([q(medium, ["a", "b", "c"], multi: true)]) == [.open, .submit, .pick(0), .pick(1), .pick(2)], "mehrere Antworten")

    // Mitten in einer Frage wechseln: neue Beschriftung, die Auswahl bleibt
    Language.current = .de
    let v = BarView(frame: NSRect(x: 0, y: 0, width: 960, height: 30))
    v.show(ask("AskUserQuestion", ["questions": [q("F?", ["a", "b"], multi: true)]])); v.perform(.pick(1))
    check(v.zones.contains { $0.label == "Fertig" } && v.zones.contains { $0.label == "✓ b" }, "vorher deutsch")
    Language.current = .en; v.rebuild()
    check(v.zones.contains { $0.label == "Done" } && v.zones.contains { $0.label == "✓ b" } && !v.zones.contains { $0.label == "Fertig" }, "danach englisch, Auswahl bleibt")
    let p = Ask.permission("Read", ["file_path": "/x"])
    check(p.title == "Read file" && p.complete, "Titel einer offenen Anfrage wechselt mit")
    Language.current = .es; check(p.title == "Leer archivo", "und noch einmal")

    // Satzbau und Zahlen
    let c = Calendar(identifier: .gregorian), noon = c.date(bySettingHour: 0, minute: 5, second: 0, of: Date())!
    func says(_ l: Language, _ f: (Texts) -> String) -> String { Language.current = l; return f(l.texts) }
    check(says(.en) { $0.clock(noon) } == "0:05" && says(.en) { $0.percent(24) } == "24%" && says(.fr) { $0.percent(24) } == "24 %" , "Uhrzeit und Prozent")
    Language.twelveHours = true
    check(says(.en) { [0, 11, 12, 13, 23].map($0.clock5).joined(separator: " ") } == "12:05 AM 11:05 AM 12:05 PM 1:05 PM 11:05 PM" && says(.fr) { $0.clock5(13) } == "13:05", "AM und PM nur auf Englisch")
    Language.twelveHours = false
    check(says(.en) { _ in Gauge.tokens(1_200_000) } == "1.2M" && says(.es) { _ in Gauge.tokens(1_200_000) } == "1,2M" && says(.de) { _ in Gauge.tokens(1_200_000) } == "1,2M", "Komma und Punkt")
    var s = Session(id: "s", since: Date(timeIntervalSince1970: 1000), updated: Date())
    s.activity = .tool; s.tool = "Read"; s.kind = .liest; s.file = "forecast.ts"; s.workStart = Date(timeIntervalSince1970: 1000)
    let now = Date(timeIntervalSince1970: 1125)
    for (l, want) in [(.de, "liest forecast.ts, dauert etwas · 2 min"), (.en, "reading forecast.ts, taking a while · 2 min"), (.es, "lee forecast.ts, tarda un poco · 2 min"), (.fr, "lit forecast.ts, ça dure · 2 min")] as [(Language, String)] {
        let got = says(l) { _ in Words.long(s, .liest, now: now) }
        check(got == want, "\(l): \(got)")
    }
    s.activity = .done; s.since = now
    for (l, want) in [(.de, "ist fertig · nach 2 min"), (.en, "is done · took 2 min"), (.es, "ha terminado · en 2 min"), (.fr, "a terminé · en 2 min")] as [(Language, String)] { let got = says(l) { _ in Words.long(s, .fertig, now: now) }; check(got == want, "\(l): \(got)") }

    // Beschreibungen auf Spanisch und Französisch, unabhängig von der eingestellten Sprache
    Language.current = .de
    for (about, want) in [
        ("Ejecutar las pruebas", .testet), ("Ejecuta los tests unitarios", .testet), ("Probar el inicio de sesión", .testet), ("Lanza la aplicación", .startet), ("Iniciar el servidor de desarrollo", .startet), ("Pon en marcha el servidor", .startet),
        ("Instalar dependencias", .installiert), ("Instala los paquetes", .installiert), ("Compilar el proyecto", .baut), ("Construye la imagen", .baut), ("Buscar el nombre antiguo y reemplazarlo", .aendert), ("Busca el nombre antiguo y reemplaza todo", .aendert), ("Busca e instala el paquete", .installiert),
        ("Buscar usos de la función", .sucht), ("Lee el archivo de configuración", .liest), ("Mostrar el estado", .liest), ("Ver los últimos cambios", .liest), ("Listar archivos", .liest), ("Comprobar que todo funciona", .prueft), ("Verifica la firma", .prueft),
        ("Actualiza la versión", .aendert), ("Corregir los colores", .aendert), ("Crear una carpeta", .schreibt), ("Guarda el resultado", .schreibt), ("Borrar archivos temporales", .raeumtAuf), ("Limpia la caché", .raeumtAuf), ("Copiar las imágenes", .kopiert), ("Haz una copia de los ajustes", .kopiert),
        ("Hacer una captura de pantalla", .fotografiert), ("Dibuja un gráfico", .malt), ("Contar las líneas", .daten), ("Muestra estadísticas por región", .daten), ("Compara ambos archivos", .daten), ("Descargar el logotipo", .laedtRunter), ("Subir los cambios", .laedtHoch), ("Publica la página", .laedtHoch), ("Haz un commit", .sichert), ("Espera a que termine", .geduldig), ("Ahora revisa el resultado", .prueft), ("Algo distinto", nil),
        ("Haz una copia de seguridad de la base de datos", .sichert), ("Crear un respaldo", .sichert), ("Captura la salida del comando", nil), ("Captura la ventana", .fotografiert), ("Saca una captura de pantalla", .fotografiert), ("Buscar el archivo temporal y borrarlo", .raeumtAuf), ("Leer el archivo y actualizarlo", .aendert), ("Asegurarse de que funciona", .prueft), ("Asegúrate de que responde", .prueft),
        ("Vuelve a ejecutar las pruebas", .testet), ("Volver a compilar el proyecto", .baut), ("Solucionar el error", .aendert), ("Configurar el entorno", .aendert), ("Mata el proceso", .raeumtAuf), ("Desinstalar el paquete", .raeumtAuf), ("Levantar el servidor", .startet), ("Explorar la estructura", .sucht), ("Resume los resultados", .daten), ("Resume the build", nil),
        ("Sube la versión a 1.2.0", .aendert), ("Subir la versión al servidor", .laedtHoch), ("Ejecutar la suite completa", .testet), ("Muestra la media por región", .daten), ("Muestra los totales por mes", .daten), ("Lanza el build", .baut),
        ("Exécuter les tests", .testet), ("Lance les tests unitaires", .testet), ("Tester la connexion", .testet), ("Lance l’application", .startet), ("Démarre le serveur", .startet), ("Redémarrer l'app", .startet), ("Installer les dépendances", .installiert), ("Installe les paquets", .installiert),
        ("Compiler le projet", .baut), ("Construit l'image", .baut), ("Cherche l’ancien nom et remplace tout", .aendert), ("Recherche des appels de la fonction", .sucht), ("Trouver les fichiers", .sucht), ("Lit la configuration", .liest), ("Afficher l'état de git", .liest), ("Liste les fichiers", .liest), ("Voir les derniers changements", .liest),
        ("Vérifie que tout marche", .prueft), ("Vérifier la signature", .prueft), ("D'abord vérifie le résultat", .prueft), ("Mettre à jour la version", .aendert), ("Mise à jour des textes", .aendert), ("Met le site en ligne", .laedtHoch), ("Corrige les couleurs", .aendert), ("Ajoute une ligne", .aendert),
        ("Crée un dossier", .schreibt), ("Écrire le fichier", .schreibt), ("Supprime les fichiers temporaires", .raeumtAuf), ("Nettoyer le cache", .raeumtAuf), ("Arrête le serveur puis redémarre", .startet), ("Copie les images", .kopiert), ("Faire une copie des réglages", .kopiert), ("Prends une capture d’écran", .fotografiert), ("Capture d'écran de la page", .fotografiert),
        ("Dessine un graphique", .malt), ("Compter les lignes", .daten), ("Affiche des statistiques par région", .daten), ("Télécharger le logo", .laedtRunter), ("Récupère la page", nil), ("Envoyer les changements", .laedtHoch), ("Fais un commit", .sichert), ("Attends la fin", .geduldig), ("Autre chose", nil),
        ("Lancer le build", .baut), ("Lancer le linter", .prueft), ("Lancer la vérification des types", .prueft), ("Exécuter l’analyse", .daten), ("Lance la recherche", .sucht), ("Récupérer la liste des processus", nil), ("Trace un graphique des températures", .malt), ("Trace the request", .sucht), ("Adapter le script", .aendert),
        ("Rendre le script exécutable", .aendert), ("S’assurer que tout marche", .prueft), ("Réinitialiser la base", .raeumtAuf), ("Parcourir le dossier", .liest), ("Mettre en production", .laedtHoch), ("Met le serveur en marche", .startet), ("Faire une sauvegarde de la base", .sichert), ("Faire tourner les tests", .testet), ("Capturer l’écran", .fotografiert), ("Mesure la durée", .daten),
        // Gleiche Wörter, aber auf Deutsch
        ("Adapter unit tests", nil), ("Installer log check", nil), ("Compiler version check", nil), ("Installer bauen", .baut), ("Liste ändern", .aendert), ("Inspect y change", .liest), ("Check y move handling", .prueft), ("Verify x, y map", .prueft),
        ("Lance le serveur de test", .startet), ("Lanza el servidor de pruebas", .startet), ("Lance tous les tests", .testet), ("Lancer la suite de tests", .testet),
        ("Liste erstellen", .schreibt), ("Liste der Dateien erstellen", .schreibt), ("Recherche starten", .startet), ("Adapter testen", .testet), ("Installer testen", .testet), ("Installer prüfen", .prueft), ("Compiler installieren", .installiert), ("Liste lesen", .liest),
    ] as [(String, Reaction?)] { let got = Classify.intent(about); check(got == want, "«\(about)»: \(String(describing: got)) statt \(String(describing: want))") }

    // Bilder zum Ansehen
    for l in Language.allCases {
        Language.current = l
        func save(_ v: NSView, _ name: String) { let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r); try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/sprache-\(l)-\(name).png")) }
        let m = SettingsModel(); m.look = .klassik; m.language = l
        let late = Calendar.current.date(bySettingHour: 15, minute: 10, second: 0, of: Date())!, t = l.texts
        let gauges = [Gauge.context(used: 167_000, size: 200_000), .limit(PlanLimit.Value(percent: 24, resets: late, at: late.addingTimeInterval(-60)), now: late.addingTimeInterval(-30))]
        var s = Session(id: "s", since: Date(timeIntervalSince1970: 1000), updated: Date()); s.activity = .tool; s.tool = "Read"; s.kind = .liest; s.file = "forecast.ts"; s.workStart = Date(timeIntervalSince1970: 1000)
        let b = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)), tray = TrayView(frame: NSRect(origin: .zero, size: TrayView.size))
        for v in [b, tray] { v.outfit = Outfit(look: .klassik); v.frozen = 1.05 }
        b.now = { Date(timeIntervalSince1970: 1065) }; b.gauges = gauges; b.filled = 0.6; b.show(.status(s, .liest, project: "Weather station")); tray.inside = .week; tray.week = Week(part: 0.42, gone: 0.3, until: 1)
        b.slices = Slice.context(used: 112_000, size: 200_000, compact: 167_000, parts: ContextParts(system: 11_000, tools: 15_000, services: 21_000, skills: 6_000))
        b.limitParts = Gauge.limitParts(PlanLimit.Value(percent: 24, resets: late, at: late.addingTimeInterval(-60), week: 42), .init(chat: 13, agents: 7, others: 4), now: late.addingTimeInterval(-30))
        b.page = .context; save(b, "kontext"); b.page = .limit; save(b, "limit"); b.page = .pet
        save(b, "status"); save(tray, "woche"); tray.weekArt = .ring; save(tray, "ring"); tray.weekArt = .kaffee
        for (name, c) in [("erlauben", ask("Bash", ["command": "npm test"])), ("datei", ask("Edit", ["file_path": "/Users/x/a.swift"])), ("plan", ask("ExitPlanMode", [:])), ("mehrfach", ask("AskUserQuestion", ["questions": [q("Which features?", ["Dark mode", "Export"], multi: true)]]))] {
            let v = BarView(frame: NSRect(x: 0, y: 0, width: 960, height: 30)); v.outfit = Outfit(look: .klassik); v.frozen = 1.05; v.show(c); save(v, name)
        }
        m.preview.bar.now = b.now; m.preview.mirror(b, tray)
        m.show(five: gauges[1], week: tray.week, note: t.asked(t.clock(16, 54)) + t.nextTime(t.clock(16, 59)) + t.currentPace(300), busy: false, ultra: false)
        let w = SettingsWindow.make(m, height: SettingsPage.height)
        w.setFrameOrigin(NSPoint(x: -5000, y: -5000)); w.orderBack(nil)
        RunLoop.main.run(until: Date() + 1)
        save(w.contentView!, "einstellungen")
        check(w.title == t.windowTitle, "\(l): Fenstertitel")
        let page = w.contentView!, photo = page.bitmapImageRepForCachingDisplay(in: page.bounds)!
        page.cacheDisplay(in: page.bounds, to: photo)
        let k = photo.pixelsWide / Int(page.bounds.width), ground = photo.colorAt(x: 2, y: 40 * k)
        check((30 * k..<90 * k).allSatisfy { y in (Array(0..<23 * k) + Array(757 * k..<780 * k)).allSatisfy { photo.colorAt(x: $0, y: y) == ground } }, "\(l): Der Kopf des Fensters ragt über den Rand")
        w.orderOut(nil)
    }
    UserDefaults.standard.removePersistentDomain(forName: ProcessInfo.processInfo.processName)
}
/// Was nach einer Antwort zu sehen ist: Karte, Rückblick, vergessene Server und der Ton.
func afterwards(to dir: String) {
    Language.current = .de
    // MARK: Testläufe lesen
    for (what, output, want) in [
        ("jest", "Test Suites: 1 failed, 3 passed, 4 total\nTests:       2 failed, 1 skipped, 214 passed, 217 total\nSnapshots:   5 passed, 5 total\nTime:        3.1 s", (214, 2)),
        ("vitest", " Test Files  2 passed (2)\n      Tests  31 passed (31)\n   Duration  1.2s", (31, 0)),
        ("vitest in Farbe", " Test Files  2 passed (2)\n \u{1B}[2m     Tests \u{1B}[22m \u{1B}[1m\u{1B}[32m31 passed\u{1B}[39m\u{1B}[22m (31)", (31, 0)),
        ("pytest", "tests/test_a.py ..F [100%]\n=== 1 failed, 40 passed, 2 warnings in 0.52s ===", (40, 1)),
        ("pytest kurz", "40 passed in 0.5s", (40, 0)),
        ("mocha", "  12 passing (30ms)\n  2 failing\n", (12, 2)),
        ("cargo", "running 12 tests\ntest result: ok. 12 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out\n   Doc-tests x\ntest result: FAILED. 3 passed; 1 failed; 0 ignored", (15, 1)),
        ("XCTest", "Test Suite 'A' passed.\n\t Executed 5 tests, with 1 failure (0 unexpected) in 0.1 (0.2) seconds\nTest Suite 'All tests' failed.\n\t Executed 18 tests, with 2 tests skipped and 3 failures (0 unexpected) in 0.4 (0.5) seconds", (15, 3)),
        ("XCTest, ein Test scheitert dreimal", "\t Executed 1 test, with 3 failures (0 unexpected) in 0.1 (0.2) seconds", (0, 1)),
        ("XCTest und Swift Testing", "\t Executed 1 test, with 0 failures (0 unexpected) in 0.1 (0.2) seconds\n✔ Test run with 7 tests in 2 suites passed after 0.02 seconds.", (8, 0)),
        ("Swift Testing", "✘ Test run with 7 tests failed after 0.02 seconds with 2 issues.", (5, 2)),
        ("node", "# tests 9\n# suites 0\n# pass 8\n# fail 1\n# cancelled 0", (8, 1)),
        ("node neu", "ℹ tests 3\nℹ pass 3\nℹ fail 0", (3, 0)),
        ("go", "=== RUN   TestA\n--- PASS: TestA (0.00s)\n=== RUN   TestB\n    --- FAIL: TestB/x (0.00s)\nFAIL", (1, 1)),
        ("rspec", "Finished in 0.1 seconds\n22 examples, 1 failure, 1 pending", (21, 1)),
        ("maven", "[INFO] Tests run: 4, Failures: 0, Errors: 0, Skipped: 0\n[INFO] Tests run: 10, Failures: 1, Errors: 1, Skipped: 0", (8, 2)),
        ("unittest", "Ran 6 tests in 0.004s\n\nOK", (6, 0)),
        ("unittest rot", "Ran 6 tests in 0.004s\n\nFAILED (failures=1, errors=2)", (3, 3)),
        ("unittest nur Fehler", "Ran 6 tests in 0.004s\n\nFAILED (errors=2)", (4, 2)),
        ("phpunit", "Tests: 9, Assertions: 20, Failures: 2.", (7, 2)), ("phpunit gut", "OK (9 tests, 20 assertions)", (9, 0)),
        ("dotnet", "Passed!  - Failed:     0, Passed:    12, Skipped:     0, Total:    12", (12, 0)),
        ("dieses Projekt", "Alle 6451 Prüfungen bestanden", (6451, 0)), ("dieses Projekt rot", "8 von 2330 Prüfungen fehlgeschlagen", (2322, 8))] as [(String, String, (Int, Int))] {
        let n = TestCount(output)
        check(n == TestCount(passed: want.0, failed: want.1), "\(what): \(n.map { "\($0.passed)/\($0.failed)" } ?? "nichts") statt \(want)")
    }
    for s in ["", "alles gut", "Compiling 12 files", "0 passed", "v1.2 passed review", "3 errors", "test 12", String(repeating: "x", count: 50_000)] { check(TestCount(s) == nil, "keine Testzahlen in „\(s.prefix(20))“") }

    check(TestCount("Executed 5 tests, with 99999999999999999999999999 failures") == TestCount(passed: 0, failed: 5), "unsinnig große Zahlen stören nicht")
    check(TestCount(String(repeating: "99999999999999999999 passed\n", count: 400)) != nil, "auch viele davon nicht")

    // MARK: Mitzählen
    let base = Date(timeIntervalSince1970: 4_000_000)
    var t = base, s = Store(); s.now = { t }
    func tell(_ name: String, _ tool: String? = nil, _ input: [String: Any] = [:], agent: String? = nil, sid: String = "s1", _ extra: [String: Any] = [:]) {
        s.handle(event(name, sid, tool: tool, input: input, agent: agent, extra: extra.merging(["tool_use_id": "x"]) { $1 }), app: "-") { _ in }
    }
    var one: Session { s.sessions["s1"]! }
    func patch(_ lines: [String]) -> [String: Any] { ["tool_response": ["structuredPatch": [["lines": lines]]]] }
    tell("UserPromptSubmit"); t += 5
    tell("PostToolUse", "Edit", ["file_path": "/p/a.swift"], patch(["+neu", "+neu", "-alt", " gleich"]))
    tell("PostToolUse", "Edit", ["file_path": "/p/a.swift"], patch(["+neu"]))
    tell("PostToolUse", "Write", ["file_path": "/p/b.swift"], ["tool_response": ["type": "create", "content": "1\n2\n3\n", "structuredPatch": []]])
    tell("PostToolUse", "Write", ["file_path": "/private/tmp/x.swift"], ["tool_response": ["type": "create", "content": "1\n2\n3\n", "structuredPatch": []]])
    tell("PostToolUse", "Edit", ["file_path": "/p/c.swift"], agent: "a1", patch(["-weg"]))
    check(one.tally.files.count == 3 && one.tally.plus == 6 && one.tally.minus == 2, "Dateien und Zeilen, auch von Agents: \(one.tally)")
    tell("PostToolUse", "Bash", ["command": "sed -i s/a/b/ d.txt"], ["tool_response": ["stdout": "", "stderr": "", "bashEditDiff": ["files": [], "moreFiles": 0, "changedFiles": ["d.txt", "/p/a.swift"], "changedLines": [["added": 4, "removed": 1], ["added": 1, "removed": 1]], "createdFiles": ["/p/e.txt"]]]])
    check(one.tally.files.count == 5 && one.tally.plus == 11 && one.tally.minus == 4, "auch was ein Befehl geändert hat: \(one.tally)")
    tell("PostToolUse", "Bash", ["command": "cat log.txt"], ["tool_response": ["stdout": "99 passed", "stderr": ""]]); check(one.tally.tests == nil, "nur Testbefehle zählen als Test")
    tell("PostToolUseFailure", "Bash", ["command": "npm test"], ["error": "Exit code 1\nTests: 2 failed, 5 passed, 7 total"]); check(one.tally.tests == TestCount(passed: 5, failed: 2), "ein roter Lauf")
    tell("PostToolUse", "Bash", ["command": "npm test"], ["tool_response": ["stdout": "Tests: 7 passed, 7 total", "stderr": ""]]); check(one.tally.tests == TestCount(passed: 7, failed: 0), "der letzte Lauf zählt")
    let green = TestCount(passed: 7, failed: 0)
    func testRun(_ event: String, _ command: String, _ about: String, _ out: String) -> TestCount? {
        tell("PostToolUse", "Bash", ["command": "npm test"], ["tool_response": ["stdout": "7 passed", "stderr": ""]])
        tell(event, "Bash", ["command": command, "description": about], event == "PostToolUse" ? ["tool_response": ["stdout": out, "stderr": ""]] : ["error": out])
        return one.tally.tests
    }
    check(testRun("PostToolUseFailure", "npm test", "", "Exit code 1\nerror TS2304: Cannot find name 'x'") == nil && testRun("PostToolUse", "npm test 2>&1 | tail -5", "", "error TS2304") == nil && testRun("PostToolUseFailure", "./alles.sh", "Run the tests", "Exit code 2") == nil, "bricht ein Lauf ab, gilt die alte Zahl nicht mehr")
    check(testRun("PostToolUse", "./probe.py", "Test the new regex", "ok") == green && testRun("PostToolUseFailure", "npm run lint", "", "Exit code 1") == green, "was kein Testlauf war, ändert nichts daran")
    tell("PostToolUse", "Read", ["file_path": "/p/z.swift"]); tell("PostToolUse", "Edit", [:]); check(one.tally.files.count == 5, "Lesen zählt nicht, und ohne Pfad passiert nichts")

    // MARK: Karte
    func card(_ after: Double, limit: Int? = nil) -> Card? { Card.of(one, limit: limit, now: t + after) }
    t = base + 725
    check(card(0) == nil, "noch bei der Arbeit")
    tell("Stop", nil, [:], ["last_assistant_message": "Fertig."])
    check(card(1) == nil && one.reaction(t + 1) == .antwortet, "erst darf Claude ausreden")
    check(card(2.3)?.title == "Fertig nach 12 min" && card(8.1) != nil && card(8.3) == nil, "dann sechs Sekunden lang")
    check(card(3, limit: 9)?.facts == [Fact("Dateien", "5"), Fact("Zeilen", [.init(text: "+11", ink: .good), .init(text: "−4", ink: .bad)]), Fact("Tests", "7 ✓", .good), Fact("Limit", "+9 %", .gold)], "alles auf der Karte: \(card(3, limit: 9)!.facts)")
    check(card(3)?.facts.count == 3 && card(3, limit: 0)?.facts.count == 3, "ohne Anstieg kein Limit")
    let resting = one
    tell("UserPromptSubmit", nil, [:], ["prompt": "<task-notification>fertig</task-notification>"]); check(one.tally == resting.tally, "eine Meldung aus dem Hintergrund fängt nicht von vorn an")
    tell("Stop"); tell("UserPromptSubmit", nil, [:], ["prompt": "weiter"]); check(one.tally == Tally(), "eine neue Nachricht schon")
    tell("PostToolUse", "Edit", ["file_path": "/p/a.swift"], patch(["-alt"])); tell("Stop"); s.markSeen("s1"); check(one.tally.files.count == 1 && one.workStart == nil, "angesehen")
    tell("UserPromptSubmit", nil, [:], ["prompt": "<task-notification>fertig</task-notification>"]); check(one.tally == Tally() && one.workStart == t, "meldet sich danach noch etwas, beginnt mit der Uhr auch das Zählen neu")
    tell("Stop"); tell("UserPromptSubmit", nil, [:], ["prompt": "weiter"])
    t += 10; tell("PostToolUse", "Edit", ["file_path": "/p/a.swift"], patch(["-alt"])); tell("Stop"); check(card(0.1) == nil && Card.span(one) == nil, "nach 10 Sekunden lohnt keine Karte")
    tell("UserPromptSubmit"); t += 30; tell("Stop"); check(Card.span(one) != nil && card(0.1) == nil && card(0.1, limit: 2)?.facts.count == 1, "nichts geändert: keine Karte, außer das Limit ist gestiegen")
    tell("UserPromptSubmit"); t += 30; tell("PostToolUse", "Edit", ["file_path": "/p/a.swift"], patch(["-alt"]))
    tell("Stop", nil, [:], ["background_tasks": [["id": "b", "type": "shell", "status": "running", "command": "npm run build"]]]); check(card(1) == nil, "läuft noch etwas, ist es nicht fertig")
    tell("Stop", nil, [:], ["background_tasks": []]); check(card(1)?.facts == [Fact("Dateien", "1"), Fact("Zeilen", "−1", .bad)], "nur gelöscht")
    tell("UserPromptSubmit"); t += 30; tell("StopFailure", nil, [:], ["error": "x"]); check(card(1, limit: 5) == nil, "abgebrochen ist nicht fertig")
    typealias V = PlanLimit.Value
    let end = base + 7200
    func at(_ p: Double, _ s: Double, _ r: Date? = nil) -> V { V(percent: p, resets: r ?? end, at: base + s) }
    func rise(_ a: V?, _ b: V?) -> Int? { Card.rise(from: a, to: b, begin: base + 100, end: base + 800) }
    check(rise(at(40, 0), at(49.4, 810)) == 9 && rise(at(40, 0), at(49, 750)) == 9 && rise(at(40, 0), at(40.3, 810)) == nil, "Anstieg des Limits")
    check(rise(at(40, 0), at(3, 810, end + 18000)) == nil && rise(at(40, -800), at(49, 810)) == 9 && rise(at(40, -1000), at(49, 810)) == nil && rise(at(40, 0), at(49, 300)) == nil && rise(nil, at(4, 810)) == nil && rise(at(4, 0), nil) == nil, "neues Fenster oder alte Werte: keine Angabe")

    // MARK: Server
    s = Store(); s.now = { t }; t = base
    func running(_ list: [(String, String)]) -> [String: Any] { ["background_tasks": list.map { ["id": $0.0, "type": "shell", "status": "running", "command": $0.1, "description": ""] }] }
    func preview(_ id: String, _ port: Int) -> [String: Any] { ["tool_response": [["type": "text", "text": "{\n  \"serverId\": \"\(id)\",\n  \"port\": \(port),\n  \"name\": \"web\",\n  \"reused\": false\n}\nServer started"]]] }
    var ids: [String] { s.servers.map(\.id) }
    tell("UserPromptSubmit"); tell("PostToolUse", "Bash", ["command": "npm run dev"], ["tool_response": ["stdout": "", "backgroundTaskId": "b1"]])
    tell("PostToolUse", "Bash", ["command": "npm run build"], ["tool_response": ["stdout": "", "backgroundTaskId": "b2"]]); check(ids == ["b1"], "nur Server, kein Bau: \(ids)")
    t += 60; tell("Stop", nil, [:], running([("b1", "npm run dev"), ("b3", "python3 -m http.server 8000"), ("b2", "npm run build")])); check(ids == ["b1", "b3"] && s.servers[0].since == base, "die Startzeit bleibt: \(ids)")
    tell("Stop", nil, [:], running([("b3", "python3 -m http.server 8000")])); check(ids == ["b3"], "beendete verschwinden")
    tell("PostToolUse", "TaskStop", ["task_id": "b3"]); check(ids.isEmpty, "von Claude gestoppt")
    tell("PostToolUse", "mcp__Claude_Browser__preview_start", ["name": "web"], preview("p1", 3000)); check(ids == ["p1"] && s.servers[0].port == 3000, "Vorschau der Claude-App")
    tell("PostToolUse", "mcp__Claude_Browser__preview_start", ["name": "web"], preview("p1", 3000)); check(ids == ["p1"], "derselbe Server zählt einmal")
    tell("PostToolUse", "mcp__Claude_Browser__preview_start", ["url": "https://example.com"], ["tool_response": [["type": "text", "text": "Opened tab 4"]]]); check(ids == ["p1"], "eine geöffnete Seite ist kein Server")
    tell("Stop", nil, [:], running([])); check(ids == ["p1"], "steht nie in der Liste der Hintergrundaufgaben und bleibt trotzdem")
    s.checkServers { _ in false }; check(ids == ["p1"], "eben gestartet, der Port darf noch fehlen")
    t += 90; s.checkServers { $0 == 3000 }; check(ids == ["p1"], "Port belegt: läuft"); s.checkServers { _ in false }; check(ids.isEmpty, "Port frei: läuft nicht mehr")
    tell("PostToolUse", "mcp__Claude_Browser__preview_start", ["name": "web"], preview("p2", 3001)); tell("PostToolUse", "mcp__Claude_Browser__preview_stop", ["serverId": "p2"]); check(ids.isEmpty, "Vorschau gestoppt")
    tell("PostToolUse", "mcp__Claude_Browser__preview_start", ["name": "web"], preview("p3", 3000)); t += 5400; tell("PostToolUse", "mcp__Claude_Browser__preview_start", ["name": "web"], preview("p4", 3000)); check(ids == ["p4"] && s.servers[0].since == t, "neu gestartet auf demselben Port: Die Zeit beginnt von vorn")
    tell("PostToolUse", "Bash", ["command": "npm run dev"], ["tool_response": ["backgroundTaskId": "b5"]]); t += 13 * 3600; s.tidy(); check(ids == ["p4"], "eine Sitzung, die ohne Abschied endet, hinterlässt keinen Server"); s.forgetServers()
    func isServer(_ command: String, _ about: String) -> Bool { Classify.isServer(["type": "shell", "command": command, "description": about]) }
    check(isServer("npm run dev", "Build and start the dev server") && isServer("docker compose up", "Create the containers") && isServer("npx serve dist", "Serve the build"), "ein Server bleibt einer, auch wenn die Beschreibung mit etwas anderem anfängt")
    check(!isServer("cargo run --release", "Compute the statistics") && !isServer("vite build", "Build for production") && !isServer("open a.html", "Render the page") && !isServer("npm run build", "Build and start"), "eine lange Rechnung oder ein Bau ist keiner")
    tell("PostToolUse", "Bash", ["command": "npm run dev"], ["tool_response": ["backgroundTaskId": "b4"]]); tell("SessionEnd"); check(ids.isEmpty, "mit der Sitzung enden auch ihre Server")
    check(Server.preview("x") == nil && Server.preview(nil) == nil && Server.preview("\"serverId\": \"a\", \"port\": 99999") == nil, "Unsinn wird übergangen")
    func server(_ id: String, _ hours: Double) -> Server { Server(id: id, session: id, cwd: "/x", since: base - hours * 3600) }
    func hint(_ all: [Server], _ shown: String?) -> String { Server.hint(all, shown: shown, now: base) { "Projekt " + $0.id }.map { $0.title + "|" + $0.rest } ?? "-" }
    check(hint([server("a", 0.99)], "a") == "-" && hint([server("a", 1)], "a") == "Server läuft|seit 1 Std." && hint([], "a") == "-", "erst nach einer Stunde")
    check(hint([server("a", 1.5), server("b", 5.9)], "a") == "Server läuft|seit 1 Std." && hint([server("a", 1.5), server("b", 5.9)], "c") == "Projekt b|Server seit 5 Std.", "der eigene zuerst, sonst der älteste mit Namen")
    // Ein echter Port auf diesem Mac, nur für andere Programme auf diesem Mac offen
    for wide in [false, true] {
        let sock = socket(AF_INET, SOCK_STREAM, 0); var a = sockaddr_in(), size = socklen_t(MemoryLayout<sockaddr_in>.size)
        a.sin_len = UInt8(size); a.sin_family = sa_family_t(AF_INET); a.sin_addr.s_addr = in_addr_t(wide ? 0 : 0x7F00_0001).bigEndian
        _ = withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { p in _ = Darwin.bind(sock, p, size); return getsockname(sock, p, &size) } }
        let port = Int(UInt16(bigEndian: a.sin_port))
        if !wide { listen(sock, 1) }       // Nach außen offen wird hier nichts.
        check(port > 0 && Server.listens(port), "Port \(port) ist belegt"); close(sock); check(!Server.listens(port), "Port \(port) ist wieder frei")
    }

    // MARK: Ton
    var c = Chime()
    func rings(_ after: Double, _ w: [(String, Double, Bool)]) -> Bool { c.rings(w.map { (id: $0.0, since: base + $0.1, away: $0.2) }, now: base + after) }
    check(!rings(0.5, [("a", 0, true)]) && rings(1.1, [("a", 0, true)]) && !rings(2, [("a", 0, true)]) && !rings(900, [("a", 0, true)]), "einmal, nach einer Sekunde")
    check(!rings(901, []) && rings(910, [("a", 905, true)]), "beim nächsten Mal wieder")
    check(!rings(911.5, [("a", 905, true), ("b", 910, true)]) && !rings(920, [("a", 905, true), ("b", 910, true)]), "zwei kurz nacheinander: ein Ton")
    check(!rings(931, [("c", 929, false)]) && !rings(940, [("c", 929, true)]), "du hast es schon gesehen, dann bleibt es still")
    check(!rings(941, []) && !rings(941.2, [("d", 941, true)]) && !rings(941.6, []), "schnell erledigt: kein Ton")
    check(NSSound(named: "Glass") != nil, "der Ton ist auf diesem Mac da")

    // MARK: Rückblick
    var calendar = Calendar(identifier: .gregorian); calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))! }
    let now = date(2026, 12, 24, 15), v = V(percent: 40, resets: nil, at: now, week: 43, weekResets: date(2026, 12, 28, 1))
    let edges = Review.edges(v, now: now, calendar: calendar)
    check(edges.count == 8 && edges[0] == date(2026, 12, 21, 1) && edges[7] == date(2026, 12, 28, 1), "sieben Tage bis zum Zurücksetzen")
    check(Review.edges(v, now: date(2026, 12, 29, 9), calendar: calendar)[0] == date(2026, 12, 28, 1) && Review.edges(nil, now: now, calendar: calendar) == (18...25).map { date(2026, 12, $0, 0) }, "alte Angabe rückt weiter, ohne Angabe die letzten sieben Tage")
    let early = Review.edges(V(percent: 40, resets: nil, at: now, weekResets: date(2026, 12, 28, 0, 59)), now: now, calendar: calendar)
    check(early != edges && Review.same(early, edges) && !Review.same(edges, Review.edges(nil, now: now, calendar: calendar)) && !Review.same(edges, Array(edges.dropLast())), "0:59 statt 1:00 Uhr ist dieselbe Woche")
    let spring = Review.edges(V(percent: 1, resets: nil, at: now, weekResets: date(2026, 3, 31, 1)), now: date(2026, 3, 28, 12), calendar: calendar)
    check(spring.allSatisfy { calendar.component(.hour, from: $0) == 1 } && Set(spring.map { calendar.component(.day, from: $0) }).count == 8, "auch wenn die Uhr umgestellt wird")
    let r = Review.of(v, costs: [2, 8, 4, 1, 0, 0, 0], now: now, calendar: calendar)
    check(r.days.map(\.name) == ["Mo", "Di", "Mi", "Do", "Fr", "Sa", "So"] && r.days.map(\.part) == [0.25, 1, 0.5, 0.125, nil, nil, nil] && r.days.map(\.today) == [false, false, false, true, false, false, false], "Balken: \(r.days)")
    check(r.facts == [Fact("diese Woche", "43 %"), Fact("stärkster Tag", "Dienstag"), Fact("neu ab", "Mo 1:00")], "daneben: \(r.facts)")
    let empty = Review.of(nil, costs: nil, now: now, calendar: calendar), quiet = Review.of(v, costs: Array(repeating: 0, count: 7), now: now, calendar: calendar)
    check(empty.facts.map { $0.parts[0].text } == ["–", "–"] && empty.days.allSatisfy { $0.part == nil } && empty.days[6].today, "noch nichts bekannt")
    check(quiet.facts[1].parts[0].text == "–" && quiet.days.map(\.part) == [0, 0, 0, 0, nil, nil, nil], "eine Woche ohne Claude")
    // Die Balken kommen aus den Protokollen auf diesem Mac
    let root = NSTemporaryDirectory() + "touchpet-woche-" + UUID().uuidString, fm = FileManager.default; defer { try? fm.removeItem(atPath: root) }
    let stamp = ISO8601DateFormatter(); stamp.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let today = Date(), days = (0...7).map { today.addingTimeInterval(Double($0 - 6) * 86400 - 3600) }
    func answer(_ id: String, _ day: Int, _ out: Int) -> String { #"{"type":"assistant","timestamp":"\#(stamp.string(from: days[day].addingTimeInterval(1800)))","message":{"id":"\#(id)","model":"claude-opus-5-6","usage":{"input_tokens":0,"output_tokens":\#(out)}}}"# + "\n" }
    for (file, text) in [("p/\(UUID().uuidString.lowercased())", answer("a", 0, 100) + answer("b", 2, 300)), ("q/\(UUID().uuidString.lowercased())", answer("b", 2, 300) + answer("c", 6, 50))] {
        try! fm.createDirectory(atPath: root + "/" + (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true); try! text.write(toFile: "\(root)/\(file).jsonl", atomically: true, encoding: .utf8)
    }
    let log = SpendingLog(root: root); check(log.split(at: days) == [2000, 0, 6000, 0, 0, 0, 1000], "Verbrauch je Tag, Kopien nur einmal: \(log.split(at: days))")
    let late = SpendingLog(root: root); check(late.split(at: Array(days[1...])) == [0, 6000, 0, 0, 0, 1000] && late.split(at: days) == [2000, 0, 6000, 0, 0, 0, 1000] && late.split(at: days) == log.split(at: days), "ein früherer Anfang wird nachgelesen")

    // MARK: Auf der Leiste
    var done = Session(id: "s", since: base, updated: base); done.activity = .done; done.workStart = base - 720
    func bar(_ f: (BarView) -> Void = { _ in }) -> BarView {
        let b = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30)); b.outfit = Outfit(look: .klassik); b.frozen = 1.05; b.now = { base + 3 }
        b.gauges = [.context(used: 250_000, size: 1_000_000, compact: 367_000), .limit(V(percent: 40, resets: end, at: base), now: base)]; b.show(.status(done, .geschafft, project: "Wetterstation")); f(b); return b
    }
    func hit(_ b: BarView, _ x: CGFloat) -> Action? { b.zones.first { $0.rect.insetBy(dx: -3, dy: -10).contains(CGPoint(x: x, y: 15)) }?.action }
    func photo(_ v: NSView, _ name: String) -> Data { let r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!; v.cacheDisplay(in: v.bounds, to: r); let d = r.representation(using: .png, properties: [:])!; try! d.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")); return d }
    let facts = Card(title: "Fertig nach 12 min", facts: [Fact("Dateien", "8"), Fact("Zeilen", [.init(text: "+137", ink: .good), .init(text: "−42", ink: .bad)]), Fact("Tests", "214 ✓", .good), Fact("Limit", "+9 %", .gold)])
    let b = bar(), plain = photo(b, "danach-0-vorher")
    b.card = facts; check(b.titles! == ("Fertig nach 12 min", "Wetterstation") && hit(b, 30) == .pet && [200, 400, 600].allSatisfy { hit(b, $0) == .show(.chats) }, "Karte: Tier und Chats bleiben antippbar")
    check(photo(b, "danach-1-karte") != plain, "Karte zu sehen"); b.card = nil; check(photo(b, "danach-2-nachher") == plain, "danach ist alles wie vorher")
    b.pause = end; b.card = facts; check(b.titles!.title != facts.title, "ist das Limit leer, geht das vor"); b.pause = nil; b.card = nil
    b.server = .init(title: "Server läuft", rest: "seit 2 Std."); check(photo(b, "danach-3-server") != plain && hit(b, 400) == .show(.context) && hit(b, 300) == .show(.chats), "Server: die Anzeigen bleiben antippbar")
    b.card = facts; let both = photo(b, "danach-4-beides"); b.server = nil; check(photo(b, "danach-1-karte") == both, "die Karte geht vor"); b.card = nil
    b.review = r; var pages: [BarView.Page] = []; b.onPage = { pages.append(b.page) }
    b.perform(.show(.week)); check(b.visiblePage == .week && [5, 20, 34].allSatisfy { hit(b, $0) == .show(.pet) } && [60, 300, 600].allSatisfy { hit(b, $0) == nil } && b.nextFrame == 0.1, "im Rückblick wirkt nur der Pfeil")
    let seen = photo(b, "danach-5-woche"), copy = bar(); copy.follow(b); copy.review = Review(); _ = photo(copy, "danach-6-leer"); copy.follow(b); check(copy.page == .week && copy.review == r && !seen.isEmpty, "die Vorschau zeigt dasselbe")
    b.perform(.show(.pet)); check(pages == [.week, .pet], "hin und zurück"); b.stayTime = 0.2; b.perform(.show(.week)); RunLoop.main.run(until: Date() + 0.5); check(b.page == .pet, "geht von selbst zurück")
}

/// Die Hintergründe: Sie füllen sich, bewegen sich, laufen am Rand aus und stören die Schrift nicht.
func worlds(to dir: String) {
    // MARK: Uhren
    func beat(_ v: AnimatedView) { v.blowOn(); usleep(60_000); v.blowOn() }
    for (ultra, plans) in [(true, true), (false, true), (false, false)] {
        let b = BarView(frame: NSRect(x: 0, y: 0, width: 616, height: 30)); b.ultracode = ultra; b.plans = plans; b.filled = ultra ? nil : 0.8; b.setReaction(.plant); beat(b)
        check(b.growth.clock > 0.04, "die Uhr der Welt läuft, Ultracode \(ultra), Planmodus \(plans): \(b.growth.clock)")
        if ultra { check(b.weather.clock > 0.04, "und das Gewitter dahinter auch") }
    }
    do {
        let bar = BarView(frame: NSRect(x: 0, y: 0, width: 616, height: 30)), small = TrayView(frame: NSRect(origin: .zero, size: TrayView.size)), copy = PreviewStrip()
        bar.filled = 0.9; bar.world = .winter; bar.setReaction(.plant); copy.mirror(bar, small); beat(copy.bar)
        let before = copy.bar.growth.part; copy.mirror(bar, small); check(before > 0 && copy.bar.growth.part == before, "die Vorschau wächst weiter")
        bar.startEmpty(); bar.world = .wasser; copy.mirror(bar, small); check(copy.bar.growth.part == 0, "und fängt mit der Leiste zusammen leer an")
    }
    let lin = (0..<256).map { v -> Double in let x = Double(v) / 255; return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
    func light(_ d: [UInt8], _ x: Int, _ y: Int) -> Double { let i = y * 4928 + x * 4; return 0.2126 * lin[Int(d[i])] + 0.7152 * lin[Int(d[i + 1])] + 0.0722 * lin[Int(d[i + 2])] }
    func canvas(_ f: (CGContext) -> Void) -> [UInt8] {
        let c = CGContext(data: nil, width: 1232, height: 60, bitsPerComponent: 8, bytesPerRow: 4928, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 1232, height: 60)); c.translateBy(x: 0, y: 60); c.scaleBy(x: 2, y: -2)
        f(c); return [UInt8](Data(bytes: c.data!, count: 4928 * 60))
    }
    let full = CGRect(x: 0, y: 0, width: 616, height: 30)
    let scenes: [(String, (CGContext, Growth, Look, CGFloat) -> Void)] = [World.winter, .wasser, .weltraum, .stadt].map { w in (w.rawValue, { c, g, l, fade in Scenery.draw(w, c, full, g, look: l, texts: [62...250, 356...616], fade: fade) }) }
        + [("bauplan", { c, g, l, fade in Scenery.blueprint(c, full, g, look: l, texts: [62...250, 356...616], fade: fade) })]
    // Die dunkelste Schrift, die dort steht: Status, darüber Namen der Anzeigen
    let inks: [(Double, StrideTo<Int>, StrideTo<Int>)] = [(0.51, stride(from: 126, to: 498, by: 2), stride(from: 4, to: 30, by: 2)), (0.71, stride(from: 126, to: 498, by: 2), stride(from: 32, to: 54, by: 2)), (0.60, stride(from: 714, to: 1230, by: 2), stride(from: 6, to: 32, by: 2))]
    for (name, draw) in scenes {
        for l in Look.allCases {
            var worst = 99.0
            for p in [0, 0.5, 1] as [CGFloat] { for t in [2.0, 9.5, 17] {
                let d = canvas { draw($0, Growth(part: p, clock: t), l, 0) }
                for (ink, xs, ys) in inks { for x in xs { for y in ys { worst = min(worst, (ink + 0.05) / (light(d, x, y) + 0.05)) } } }
            } }
            check(worst > 4.5, "\(name), \(l.rawValue): Schrift gut lesbar (\(worst))")
            func at(_ t: Double, _ p: CGFloat) -> [UInt8] { canvas { draw($0, Growth(part: p, clock: t), l, 0) } }
            check(at(2, 1) != at(2.6, 1) && at(2, 0.5) == at(2, 0.5), "\(name), \(l.rawValue): bewegt sich, sonst bleibt alles gleich")
        }
        for t in [3.0, 8, 13] { let d = canvas { draw($0, Growth(part: 1, clock: t), .klassik, 26) }; check((0..<60).allSatisfy { light(d, 0, $0) < 0.01 && light(d, 1231, $0) < 0.01 }, "\(name): Ränder laufen in Schwarz aus") }
        if let world = World(rawValue: name) {
            // Ohne Text davor, wie neben dem Tier und im kleinen Fenster
            let steps = [0, 0.2, 0.4, 0.6, 0.8, 1].map { p in canvas { Scenery.draw(world, $0, full, Growth(part: p, clock: 5), look: .klassik) } }
            func gap(_ a: [UInt8], _ b: [UInt8], _ i: Int) -> Int { abs(Int(a[i]) - Int(b[i])) }
            func moved(_ a: [UInt8], _ b: [UInt8]) -> Int { var n = 0; for i in stride(from: 0, to: a.count, by: 4) where gap(a, b, i) + gap(a, b, i + 1) + gap(a, b, i + 2) > 24 { n += 1 }; return n }
            let changed: [Int] = zip(steps, steps.dropFirst()).map { moved($0, $1) }
            check(changed.allSatisfy { $0 > 700 }, "\(name): jede Stufe ist zu sehen: \(changed)")
        }
    }
    // Auf der Leiste: Um jeden Buchstaben liegt ein dunkler Rand, und bei Fragen bleibt es hinter dem Text ruhig
    func bar(_ w: World, _ l: Look, _ t: Double, plans: Bool = false, ultra: Bool = false, ask: Bool = false) -> [UInt8] {
        let v = BarView(frame: full); v.now = { Date(timeIntervalSince1970: 1125) }; v.outfit = Outfit(look: l); v.world = w; v.filled = w == .schwarz ? nil : 1; v.plans = plans; v.ultracode = ultra; v.frozen = t
        v.gauges = [Gauge(label: "Kontext", value: "268k / 1M", part: 0.268), Gauge(label: "5 Std.", value: "29 % · bis 15:10", part: 0.29)]
        var s = Session(id: "s", since: Date(timeIntervalSince1970: 1000), updated: Date(timeIntervalSince1970: 1000)); s.activity = .tool; s.file = "Zz 1247 Datei.swift"; s.workStart = s.since
        v.show(ask ? .ask(Ask(session: "s", agent: nil, tool: "Bash", input: ["command": "npm test"], created: Date(), reply: { _ in }), project: "Wetterstation") : .status(s, .aendert, project: "Wetterstation")); v.frozen = t
        return canvas { c in NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true); v.draw(v.bounds); NSGraphicsContext.restoreGraphicsState() }
    }
    for l in Look.allCases {
        let bare = bar(.schwarz, l, 1.05)
        for (w, plans, ultra) in [(.winter, false, false), (.wasser, false, false), (.weltraum, false, false), (.stadt, false, false), (.schwarz, true, false), (.schwarz, true, true)] as [(World, Bool, Bool)] {
            let name = plans ? ultra ? "Bauplan über Ultracode" : "Bauplan" : w.rawValue
            for t in [1.05, 8, 15.5] {
                let d = bar(w, l, t, plans: plans, ultra: ultra)
                var beside = 0, bright = 0
                for (xs, ys) in [(714..<1222, 6..<34), (122..<480, 4..<30), (122..<480, 34..<56)] {
                    for y in ys { for x in xs where light(bare, x, y) < 0.002 && [(-1, 0), (1, 0), (0, -1), (0, 1)].contains(where: { light(bare, x + $0.0, y + $0.1) > 0.45 }) { beside += 1; if light(d, x, y) > 0.18 { bright += 1 } } }
                }
                check(beside > 600 && bright * 50 < beside, "\(name), \(l.rawValue), \(t) s: \(bright) von \(beside) Punkten neben der Schrift sind hell")
            }
            let q = bar(w, l, 8, plans: plans, ultra: ultra, ask: true); var top = 0.0; for x in stride(from: 200, to: 420, by: 1) { for y in 0..<60 where light(bar0(l), x, y) < 0.002 { top = max(top, light(q, x, y)) } }
            check(top < (ultra ? 0.2 : 0.12), "\(name), \(l.rawValue): bei Fragen ruhig hinter dem Text (\(top))")
        }
    }
    func bar0(_ l: Look) -> [UInt8] { if asks[l] == nil { asks[l] = bar(.schwarz, l, 8, ask: true) }; return asks[l]! }
    // Eine andere Welt oder der Bauplan fordert gleich ein neues Bild an, und das kleine Fenster zieht mit
    let small = TrayView(frame: NSRect(origin: .zero, size: TrayView.size)); small.outfit = Outfit(look: .klassik); small.frozen = 1.05
    func tray(_ w: World, _ plans: Bool = false) -> Data { small.world = w; small.filled = w == .schwarz ? nil : 0.8; small.plans = plans; let r = small.bitmapImageRepForCachingDisplay(in: small.bounds)!; small.cacheDisplay(in: small.bounds, to: r); return r.tiffRepresentation! }
    let all = World.allCases.map { tray($0) } + [tray(.schwarz, true)]; check(Set(all).count == 7, "sieben verschiedene kleine Fenster: \(Set(all).count)")
    for (n, w) in World.allCases.enumerated() { try! NSBitmapImageRep(data: tray(w))!.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/welt-klein-\(n).png")) }
}
private var asks: [Look: [UInt8]] = [:]

private extension Texts { func clock5(_ hour: Int) -> String { clock(hour, 5) } }

@main struct Main {
    static func main() {
        _ = NSApplication.shared
        Language.current = .de      // Alle Prüfungen außer languages() vergleichen mit den deutschen Texten.
        logic()
        values()
        agents()
        bigTest()
        connection(hook: CommandLine.arguments[1], strangerHook: CommandLine.arguments[3])
        images(to: CommandLine.arguments[2])
        smallWindow(to: CommandLine.arguments[2])
        breakdown(to: CommandLine.arguments[2])
        chatsAndSteps(to: CommandLine.arguments[2])
        tour(to: CommandLine.arguments[2])
        languages(to: CommandLine.arguments[2])
        afterwards(to: CommandLine.arguments[2])
        worlds(to: CommandLine.arguments[2])
        print(failures == 0 ? "Alle \(count) Prüfungen bestanden" : "\(failures) von \(count) Prüfungen fehlgeschlagen")
        exit(failures == 0 ? 0 : 1)
    }
}
