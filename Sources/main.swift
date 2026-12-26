import Cocoa

// Touch Pet: zeigt auf der Touch Bar, was Claude gerade tut.
// Diese App geht nicht ins Internet, liest keine Tastatureingaben und keine Zugangsdaten und braucht keine Sonderrechte.
// Nur für das 5-Stunden-Limit und das Wochenlimit startet sie kurz Claude Codes eigenen Befehl /usage (abschaltbar in den Einstellungen).

final class AppDelegate: NSObject, NSApplicationDelegate, NSTouchBarDelegate, NSMenuDelegate {
    private let trayID = NSTouchBarItem.Identifier("local.touch-pet.tray")
    private let statusID = NSTouchBarItem.Identifier("local.touch-pet.status")
    private let askID = NSTouchBarItem.Identifier("local.touch-pet.ask")
    private let chooserID = NSTouchBarItem.Identifier("local.touch-pet.chooser")

    private let store = Store()
    private let desk = DeskStore()
    private let server = HookServer()
    private let limit = PlanLimit()

    private let tray = TrayView(frame: NSRect(origin: .zero, size: TrayView.size))
    private var trayItem: NSCustomTouchBarItem!
    private let statusView = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30))
    private let askView = BarView(frame: NSRect(x: 0, y: 0, width: 960, height: 30))
    private let chooserView = ChooserView(frame: NSRect(x: 0, y: 0, width: 960, height: 30))
    private let statusBar = NSTouchBar(), askBar = NSTouchBar(), chooserBar = NSTouchBar()

    private enum Open { case none, status, ask, chooser }
    private var open = Open.none
    private var openUntil = Date.distantPast    // so lange ist die Leiste offen, obwohl sie klein eingestellt ist
    private var choosing = false
    private var shownWatch: NSKeyValueObservation?
    private var misses = 0
    private var hidden: Set<UUID> = []  // mit ✕ weggeklappte Anfragen
    private var shown: Session?         // die Sitzung, die das Tier gerade zeigt
    private var shownKind = Reaction.hallo
    private var shownAt = Date()
    private var shownFromTool = false
    private var tickled = Date.distantPast
    private var rockUntil = Date.distantPast     // Ultracode wurde gerade eingeschaltet
    private var ultra: [String: Bool]?           // letzter bekannter Stand je Chat
    private var lastEvent = Date()
    private let reading = DispatchQueue(label: "touchpet.kontext", qos: .utility)
    private var readAt: [String: Date] = [:], countedAt: [String: Date] = [:], compactAt: [String: Date] = [:]
    private let flows = WorkflowLog()            // nur auf `reading`
    private let taskNews = TaskNews()            // nur auf `reading`
    private let contextLog = ContextLog(), spendingLog = SpendingLog()      // ebenso
    private var contextParts: [String: ContextParts] = [:]
    private var share: (id: String, at: Date, value: SpendingLog.Share)?
    private var emptyUntil: Date?, partyUntil = Date.distantPast    // 5-Stunden-Limit: leer bis, gefeiert bis
    private var partsAt = Date.distantPast, partsFor: String?, sharing = false
    private let weekLog = SpendingLog(), weekReading = DispatchQueue(label: "touchpet.woche", qos: .utility)      // das Protokoll nur auf dieser Warteschlange
    private var weekCosts: (edges: [Date], at: Date, value: [Double])?, weekBusy = false
    private var limitBefore: [String: PlanLimit.Value] = [:]    // Stand, als du die letzte Nachricht abgeschickt hast
    private var chime = Chime()
    private var growth: Date?                    // Vorführung: Die Welt füllt sich von leer bis voll
    private var storm: Date?                     // Vorführung: Ultracode-Welt mit immer mehr Agents
    private var demo: Int?              // läuft gerade die Vorführung?
    private var tour: Tour?, tourFrame: Tour.Frame?, tourTimer: Timer?      // Vorführung der Neuerungen
    private var started = Date()
    private var awake = false           // zu sehen, solange die Claude-App läuft
    private var prompted: (id: String, at: Date)?   // hier hast du zuletzt etwas abgeschickt
    private var pending: Timer?
    private var tick: Timer?
    private var tickCount = 0
    private var menuItem: NSStatusItem!
    private let page = SettingsWindow()

    func applicationDidFinishLaunching(_ n: Notification) {
        guard PrivateTouchBar.available else { fail(Language.text.noTouchBar) }
        do { try server.start { [weak self] in self?.receive($0, $1, $2) } }
        catch HookServer.Failure.alreadyRunning { exit(0) }
        catch { fail(Language.text.noConnection("\(error)")) }

        setUpTouchBar()
        setUpMenu()
        setUpPage()
        applyLook()
        let events = NSWorkspace.shared.notificationCenter
        events.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        events.addObserver(self, selector: #selector(otherAppInFront), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        for n in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            events.addObserver(self, selector: #selector(appsChanged(_:)), name: n, object: nil)
        }
        desk.watch { [weak self] in if self?.awake == true { self?.refreshDesk() } }
        if DeskStore.isRunning { wakeUp() }
    }

    // MARK: Zusammen mit der Claude-App

    @objc private func appsChanged(_ n: Notification) {
        guard (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == DeskStore.bundleID else { return }
        if n.name == NSWorkspace.didLaunchApplicationNotification { wakeUp() } else if !DeskStore.isRunning { goToSleep() }
    }

    @objc private func otherAppInFront() { update() }

    private func wakeUp() {
        guard !awake else { return }
        awake = true
        started = Date()
        lastEvent = started
        Language.twelveHours = Language.usesTwelveHours()
        menuItem.isVisible = true
        PrivateTouchBar.addTrayItem(trayItem)
        PrivateTouchBar.setPresence(trayID, true)
        refreshDesk()
        refreshLimit(olderThan: 60)
        // Beim ersten Mal dauert das Lesen einer ganzen Woche ein paar Sekunden. Später ist der Rückblick dann sofort da.
        DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in if self?.awake == true { self?.refreshWeek() } }
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.everyFiveSeconds() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        tick = t
        update()
    }

    /// Ohne die Claude-App ist nichts zu sehen, und die App tut nichts, bis Claude wieder startet.
    @objc private func goToSleep() {
        guard awake else { return }
        awake = false
        demo = nil
        let cut = tour != nil
        dropTour()
        choosing = false
        store.forgetServers()
        tick?.invalidate()
        pending?.invalidate()
        if open != .none { PrivateTouchBar.minimize(bar(open)) }
        open = .none
        statusView.page = .pet
        PrivateTouchBar.setPresence(trayID, false)
        PrivateTouchBar.removeTrayItem(trayItem)
        menuItem.isVisible = false
        if cut { updateBars(nil, .bereit) }
    }

    private func fail(_ why: String) -> Never {
        FileHandle.standardError.write(Data(("Touch Pet: " + why + "\n").utf8))
        exit(1)
    }

    #if TOUCHPET_LOG
    /// Nur in der Testversion: schreibt mit, was gemeldet und was gezeigt wird.
    static var crowd = ""
    static func log(_ kind: String, _ what: String, _ more: String) {
        print(String(format: "%.2f", Date().timeIntervalSince1970), kind, what, more, separator: "\t")
        fflush(stdout)
    }
    #endif

    // MARK: Meldungen von Claude

    private func receive(_ event: [String: Any], _ app: String, _ line: HookServer.Line) {
        let sid = event["session_id"] as? String ?? "", new = store.sessions[sid] == nil
        let ask = store.handle(event, app: app) { line.send($0) }
        if let ask {
            line.onHangUp = { [weak self] in self?.store.hangUp(ask.id); self?.update() }
            line.watch()
        }
        #if TOUCHPET_LOG
        Self.log("MELDUNG", event["hook_event_name"] as? String ?? "?", [event["tool_name"], sid.prefix(8), event["tool_use_id"], (event["agent_id"] as? String)?.prefix(8), event["notification_type"], (event["prompt"] as? String).map { Classify.isNews($0) ? "neuigkeit" : "von dir" }, (event["background_tasks"] as? [[String: Any]]).map { $0.map { ($0["type"] as? String ?? "?") + ":" + (Classify.behind($0)?.rawValue ?? "-") }.joined(separator: ",") }].map { $0.map { "\($0)" } ?? "" }.joined(separator: "|"))
        #endif
        lastEvent = Date()
        switch event["hook_event_name"] as? String {
        case "UserPromptSubmit":
            prompted = (sid, Date())
            if !Classify.isNews(event["prompt"] as? String ?? "") { limitBefore[sid] = limit.value }
            flash(sid, seconds: 4)
            if Classify.asksForUltracode(event["prompt"] as? String ?? "") { rock() }
        case "Stop", "StopFailure":
            // Bleibt lang genug offen, dass auch die Karte zu Ende gezeigt wird.
            flash(sid, seconds: max(6, store.sessions[sid].flatMap(Card.span)?.to.timeIntervalSinceNow ?? 0))
            // Ging es wegen des Limits nicht weiter, soll die Pause gleich zu sehen sein.
            let stuck = event["hook_event_name"] as? String == "StopFailure" && store.sessions[sid]?.failure == .limit
            if Settings.asksAfterAnswer || stuck { refreshLimit(olderThan: stuck ? 30 : LimitPace.shortest) }
        default: break
        }
        if event["agent_id"] == nil { refreshContext(sid) }
        if event["hook_event_name"] as? String == "SessionStart" ? event["source"] as? String == "resume" : new { refreshSteps(sid) }
        countAgents(sid)
        refreshCompact(sid)
        desk.refresh { [weak self] in self?.update() }
        update()
    }

    /// Liest neu, was die Claude-App gespeichert hat, und bemerkt, wenn du Ultracode einschaltest.
    private func refreshDesk() {
        desk.refresh(force: true) { [weak self] in
            guard let self, self.awake else { return }
            var now: [String: Bool] = [:]
            for d in self.desk.sessions.values { now[d.localID] = d.ultracode }
            if let before = self.ultra, now.contains(where: { $0.value && before[$0.key] != true }) { self.rock() }
            self.ultra = (self.ultra ?? [:]).merging(now) { $1 }
            self.update()
        }
    }

    private func rock() {
        rockUntil = Date().addingTimeInterval(Rock.length)
        openUntil = max(openUntil, rockUntil)
        update()
    }

    private func refreshContext(_ sid: String, last: Bool = false) {
        guard let known = store.sessions[sid]?.transcript else { return }
        // Höchstens alle 2 Sekunden; danach noch einmal, weil das Protokoll etwas verzögert geschrieben wird.
        guard last || Date().timeIntervalSince(readAt[sid] ?? .distantPast) > 2 else { return }
        readAt[sid] = Date()
        reading.async { [weak self] in
            let n = (known.isEmpty ? Transcript.find(sid) : known).flatMap { Transcript.contextTokens($0) }
            DispatchQueue.main.async { if let n { self?.store.setContext(sid, n); self?.update() } }
        }
        if !last { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.refreshContext(sid, last: true) } }
    }

    /// Sieht in den Einstellungen nach, ab wann dieser Chat von selbst zusammengefasst wird; höchstens alle 15 Sekunden.
    private func refreshCompact(_ sid: String) {
        guard let s = store.sessions[sid], let d = desk.sessions[sid], Date().timeIntervalSince(compactAt[sid] ?? .distantPast) > 15 else { return }
        compactAt[sid] = Date()
        reading.async { [weak self] in
            let rule = AutoCompact.rule(model: d.model, folder: s.cwd, launch: s.launch)
            DispatchQueue.main.async {
                guard let self, self.store.sessions[sid]?.compact != rule else { return }
                self.store.setCompact(sid, rule)
                self.update()
            }
        }
    }

    /// Sieht nach, wie viele Agents in diesem Chat arbeiten; höchstens einmal pro Sekunde.
    private func countAgents(_ sid: String) {
        guard let s = store.sessions[sid], Date().timeIntervalSince(countedAt[sid] ?? .distantPast) > 1 else { return }
        countedAt[sid] = Date()
        reading.async { [weak self] in
            guard let self else { return }
            let now = self.flows.count(sid, transcript: s.transcript), gone = self.flows.vanished(s.helpers, sid, transcript: s.transcript)
            DispatchQueue.main.async { if self.store.setAgents(sid, now, vanished: gone) { self.update() } }
        }
    }

    /// Läuft wirklich noch, was nach der Antwort übrig war?
    private func checkBehind() {
        for s in store.sessions.values where [.idle, .done].contains(s.activity) && !s.transcript.isEmpty
            && (s.leftover(Date()) != nil || store.servers.contains { $0.session == s.id && $0.port == nil }) {
            let id = s.id, path = s.transcript, since = s.behindSince
            reading.async { [weak self] in
                guard let ended = self?.taskNews.ended(path, since: since), !ended.isEmpty else { return }
                DispatchQueue.main.async { if self?.store.setEnded(id, ended) == true { self?.update() } }
            }
        }
    }

    private func refreshLimit(olderThan age: Double, now: Bool = false) {
        limit.refresh(olderThan: age, ask: Settings.limitPace != .aus, now: now) { [weak self] in self?.update(); self?.showPage() }
        showPage()
    }

    /// So oft wird gerade nach dem Limit gefragt.
    private var limitEvery: Double { Settings.limitPace.seconds(rate: limit.rate, working: Date().timeIntervalSince(lastEvent) < 600, percent: limit.value?.percent ?? 0) }

    /// Liest die Zahlen für die Aufschlüsselung, die gerade zu sehen ist. Der Kontext beim Antippen sofort, danach höchstens alle 4 Sekunden.
    /// Das Limit wird nur neu verteilt, wenn es eine neue Prozentzahl gibt, dann aber gleich.
    private func refreshParts(now: Bool = false) {
        guard statusView.page != .pet, let s = shown else { return }
        let wantsContext = statusView.page == .context && (now || Date().timeIntervalSince(partsAt) > 4)
        let limits = statusView.page == .limit && !sharing && (share?.id != s.id || share?.at != limit.value?.at) ? limit.value : nil
        guard wantsContext || limits != nil else { return }
        if wantsContext { partsAt = Date() } else { sharing = true }
        let id = s.id, known = s.transcript, chats = Set((desk.sessions[id]?.ids ?? []) + [id])
        // Du hast gerade getippt und wartest darauf: mit Vorrang.
        reading.async(qos: .userInitiated, flags: .enforceQoS) { [weak self] in
            guard let self else { return }
            var parts: ContextParts?, share: SpendingLog.Share?
            if wantsContext { parts = (known.isEmpty ? Transcript.find(id) : Transcript.checked(known)).flatMap(self.contextLog.parts) }
            // Gezählt wird bis zu dem Zeitpunkt, für den die Prozentzahl gilt.
            if let v = limits { share = self.spendingLog.share(chats, from: (v.resets ?? v.at).addingTimeInterval(-5 * 3600), to: v.at) }
            DispatchQueue.main.async {
                if let parts { self.contextParts[id] = parts }
                if let share, let v = limits { self.share = (id, v.at, share); self.sharing = false }
                self.showParts()
                // Inzwischen kann ein anderer Chat vorn sein oder eine neue Prozentzahl da.
                if limits != nil { self.refreshParts() }
            }
        }
    }

    private func showParts() {
        guard statusView.page != .pet, tour == nil else { return }
        statusView.slices = Slice.context(used: shown?.contextUsed, size: shown?.contextSize, compact: shown?.compactAt, parts: shown.flatMap { contextParts[$0.id] })
        statusView.limitParts = Gauge.limitParts(limit.value, share?.id == shown?.id ? share?.value : nil, now: Date(), every: limitEvery, ahead: limit.ahead)
    }

    /// Rechnet aus, was jeder Tag der Woche verbraucht hat; höchstens einmal pro Minute, oder wenn eine neue Woche beginnt.
    private func refreshWeek() {
        var edges = Review.edges(limit.value, now: Date())
        guard !weekBusy else { return }
        if let old = weekCosts, Review.same(old.edges, edges) {
            guard Date().timeIntervalSince(old.at) > 60 else { return }
            edges = old.edges       // sonst läse das Protokoll wegen einer Minute alles neu
        }
        weekBusy = true
        // Du hast gerade getippt und wartest darauf: mit Vorrang.
        weekReading.async(qos: statusView.page == .week ? .userInitiated : .utility, flags: .enforceQoS) { [weak self] in
            guard let self else { return }
            let value = self.weekLog.split(at: edges)
            DispatchQueue.main.async {
                self.weekBusy = false
                self.weekCosts = (edges, Date(), value)
                self.showWeek()
                self.showPage()
            }
        }
    }

    private func showWeek() {
        guard statusView.page == .week, tour == nil else { return }
        // Alte Zahlen gelten nur, wenn sie zu denselben Tagen gehören.
        let edges = Review.edges(limit.value, now: Date()), costs = weekCosts.flatMap { Review.same($0.edges, edges) ? $0.value : nil }
        statusView.review = Review.of(limit.value, costs: costs, now: Date())
        refreshWeek()
    }

    /// Die Auswahl der Chats. `fresh`: gerade geöffnet; danach bleibt die Reihenfolge, wie sie ist.
    private func showChats(fresh: Bool) {
        guard statusView.page == .chats else { return }
        let all = Chat.list(store.sessions, desk.sessions, here: shown?.id, now: Date())
        statusView.chats = fresh ? all : Chat.keepOrder(statusView.chats, all)
    }

    /// Ein Chat, der schon lief, bevor es diese App gab: Seine Liste steht im Protokoll.
    private func refreshSteps(_ sid: String) {
        guard let known = store.sessions[sid]?.transcript else { return }
        reading.async { [weak self] in
            guard let path = known.isEmpty ? Transcript.find(sid) : Transcript.checked(known) else { return }
            let steps = Steps.read(path)
            DispatchQueue.main.async { if !steps.isEmpty { self?.store.setSteps(sid, steps); self?.update() } }
        }
    }

    private func flash(_ sid: String, seconds: Double) {
        guard Settings.flashes, !Settings.expanded, demo == nil, store.focus(viewed: viewed, focused: focusDate)?.id == sid else { return }
        openUntil = Date().addingTimeInterval(seconds)
    }

    private func focusDate(_ id: String) -> Date? { desk.sessions[id]?.focused }

    /// Der Chat, den du gerade vor dir hast. nil, wenn ein anderes Programm vorn ist.
    private var viewed: String? {
        guard DeskStore.inFront else { return nil }
        // Ein ganz neuer Chat steht erst nach ein, zwei Sekunden in den Daten der Claude-App.
        if let p = prompted, desk.sessions[p.id] == nil, Date().timeIntervalSince(p.at) < 10 { return p.id }
        guard let d = desk.focusedChat else { return nil }
        return d.ids.first { store.sessions[$0] != nil } ?? d.ids.first ?? d.localID
    }

    /// Nimmt den Chat vor dir auf, auch wenn er sich noch nie gemeldet hat.
    private func adoptViewed(_ id: String?) {
        guard let id, let d = desk.sessions[id] else { return }
        if d.localID != id { store.forget(d.localID) }
        guard store.sessions[id] == nil else { return }
        store.adopt(id, cwd: d.folder)
        refreshContext(id, last: true)
        refreshSteps(id)
        countAgents(id)
    }

    // MARK: Anzeige

    private func update() {
        pending?.invalidate()
        pending = nil
        guard awake else { return }
        if !store.asks.isEmpty { dropTour() }      // Claude braucht dich, das geht vor
        let front = viewed
        adoptViewed(front)
        let next = store.focus(viewed: front, hidden: hidden, focused: focusDate)

        let now = Date()
        var kind = next?.reaction(now) ?? .bereit
        if next == nil {
            let last = max(started, store.lastGoodbye)
            kind = now.timeIntervalSince(last) < 4 ? (store.lastGoodbye > started ? .tschuess : .hallo) : Leisure.reaction(since: last, now: now)
        }
        // Ist das 5-Stunden-Limit leer, macht das Tier Pause. Arbeitet Claude in irgendeinem Chat trotzdem weiter oder ist gerade fertig, bleibt alles wie sonst.
        let busy = store.busyCount > 0 || next?.activity == .done
        if let e = emptyUntil, now >= e {
            emptyUntil = nil
            // Nach dem Aufwachen des Macs kann das lange her sein.
            if now.timeIntervalSince(e) < 600 { partyUntil = now.addingTimeInterval(BarView.partyTime) }
        }
        if let v = limit.value, let r = v.resets, r > now { emptyUntil = v.percent >= 100 ? r : nil }
        let empty = busy ? nil : emptyUntil
        if empty != nil { kind = .schlaeft }
        if now < partyUntil { kind = .tanzt }
        if now.timeIntervalSince(tickled) < 1.7 { kind = .gekitzelt }
        if now < rockUntil, store.asks.isEmpty { kind = .rockt }

        // Kurze Werkzeuge (oft nur Millisekunden) sollen nicht flackern: mindestens 1,3 s zeigen. Auch nach langen
        // kurz stehen bleiben, denn oft folgt sofort das nächste.
        var fromTool = next?.activity == .tool
        var again = 5.0
        if next?.id == shown?.id, shownFromTool, shownKind.group == .arbeit, next?.activity == .thinking, next?.moment(now) == nil {
            let left = max(1.3 - now.timeIntervalSince(shownAt), 0.4 - now.timeIntervalSince(next?.since ?? now))
            if left > 0 { kind = shownKind; again = left; fromTool = true }
        }
        if let n = next, n.activity == .thinking, n.kind == .tippt, kind != .tippt { again = min(again, max(0.05, 0.5 - now.timeIntervalSince(n.since))) }
        if let start = next?.momentStart, start > now { again = min(again, start.timeIntervalSince(now)) }
        if let end = next?.momentEnd, end > now { again = min(again, end.timeIntervalSince(now)) }
        let span = next.flatMap(Card.span)
        for d in [rockUntil, openUntil, partyUntil, emptyUntil ?? .distantPast, span?.from ?? .distantPast, span?.to ?? .distantPast] where d > now { again = min(again, d.timeIntervalSince(now)) }
        if storm != nil || growth != nil { again = min(again, 0.4) }
        if kind == .gekitzelt { again = min(again, 1.7 - now.timeIntervalSince(tickled)) }
        if [.hallo, .tschuess].contains(kind) { again = min(again, 1) }
        let waiting = store.sessions.values.filter { $0.activity == .waiting }, ahead = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if chime.rings(waiting.map { ($0.id, $0.since, ahead != DeskStore.bundleID && ahead != $0.app) }, now: now), Settings.sounds { Chime.play() }
        for s in waiting where s.since.addingTimeInterval(Chime.delay) > now { again = min(again, s.since.addingTimeInterval(Chime.delay).timeIntervalSince(now)) }
        if again < 5 {
            let t = Timer(timeInterval: again + 0.02, repeats: false) { [weak self] _ in self?.update() }
            RunLoop.main.add(t, forMode: .common)
            pending = t
        }

        if kind != shownKind || next?.id != shown?.id { shownAt = now }
        #if TOUCHPET_LOG
        if kind != shownKind || next?.id != shown?.id { Self.log("ZEIGT", kind.rawValue, [next.map { String($0.id.prefix(8)) } ?? "-", next.map { Words.long($0, kind, now: now) } ?? kind.words.long, front == nil ? "Claude nicht vorn" : "vorn"].joined(separator: "|")) }
        #endif
        shown = next
        shownKind = kind
        shownFromTool = fromTool
        settle()
        guard demo == nil, tour == nil else { return }
        statusView.pause = empty
        statusView.party = now < partyUntil ? statusView.party ?? CACurrentMediaTime() : nil
        let active = next.map { [.thinking, .tool, .waiting].contains($0.activity) } ?? false
        #if TOUCHPET_LOG
        let crowd = "\(next?.agentsRunning ?? 0)|\(next?.delegating ?? false)|\(next?.id.prefix(8) ?? "-")"
        if crowd != Self.crowd { Self.crowd = crowd; Self.log("AGENTS", crowd, "") }
        #endif
        tray.count = max(1, next?.agentsRunning ?? 1)
        tray.others = max(0, store.busyCount - (active ? 1 : 0))
        tray.setReaction(kind)
        updateBars(next, kind)
    }

    private func updateBars(_ s: Session?, _ kind: Reaction) {
        hidden.formIntersection(store.asks.map(\.id))
        if let ask = nextAsk {
            askView.ultracode = desk.sessions[ask.session]?.ultracode ?? false
            askView.agents = store.sessions[ask.session]?.agentsRunning ?? 0
            askView.filled = filled(store.sessions[ask.session])
            askView.world = world
            askView.plans = plans(store.sessions[ask.session])
            askView.show(.ask(ask, project: store.sessions[ask.session].map(desk.project) ?? "Claude"))
        } else {
            askView.show(.none)
        }
        let quiet = Session(id: "", since: Date(), updated: Date())
        statusView.count = max(1, s?.agentsRunning ?? 1)
        let shown = stormAgents
        let growing = growingPart
        statusView.ultracode = shown != nil || (growing == nil && s.map { desk.sessions[$0.id]?.ultracode ?? false } ?? false)
        statusView.filled = growing ?? filled(s)
        tray.filled = statusView.filled
        // Ohne eigene Welt zeigt die Vorführung die Wiese.
        statusView.world = growing != nil && world == .schwarz ? .wiese : world
        tray.world = statusView.world
        statusView.plans = growing == nil && shown == nil && plans(s)
        tray.plans = statusView.plans
        statusView.agents = shown ?? s?.agentsRunning ?? 0
        tray.ultracode = statusView.ultracode
        tray.agents = statusView.agents
        // Bei offener Leiste steht das Tier dort schon groß; das kleine Fenster zeigt dann etwas anderes.
        let team = statusView.ultracode && (shown.map { $0 > 0 } ?? (s?.delegating ?? false))
        tray.inside = open == .none || kind == .rockt ? .animal : team ? .race : .week
        tray.week = Week(limit.value, now: Date())
        statusView.gauges = gauges(s)
        refreshParts(now: s?.id != partsFor)
        partsFor = s?.id
        showParts()
        showChats(fresh: false)
        showWeek()
        let time = Date(), rise = s.flatMap { Card.rise(from: limitBefore[$0.id], to: limit.value, begin: $0.workStart ?? time, end: $0.since) }
        statusView.card = s.flatMap { Card.of($0, limit: rise, now: time) }
        // Solange Claude arbeitet, ist der Platz für Wichtigeres da.
        let rests = s.map { [.idle, .done, .failed].contains($0.activity) && $0.leftover(time) == nil } ?? true
        statusView.server = !rests ? nil : Server.hint(store.servers, shown: s?.id, now: time) { [desk] in desk.sessions[$0.session]?.project ?? desk.project(Session(id: $0.session, since: time, updated: time, cwd: $0.cwd)) }.map { .init(title: $0.title, rest: $0.rest) }
        statusView.askWaits = !hidden.isEmpty
        statusView.steps = s.map { [.thinking, .tool, .waiting, .done].contains($0.activity) ? $0.steps.visible : [] } ?? []
        statusView.show(.status(s ?? quiet, kind, project: s.map(desk.project) ?? "Claude"))
        showPage()
    }

    private func gauges(_ s: Session?) -> [Gauge] {
        [.context(used: s?.contextUsed, size: s?.contextSize, compact: s?.compactAt), .limit(limit.value, now: Date(), every: limitEvery, ahead: limit.ahead)]
    }

    /// Vorführung: 4 Sekunden Ruhe, dann in 14 Sekunden hoch auf 14 Agents, 6 Sekunden Sturm, danach beruhigt es sich.
    private var stormAgents: Int? {
        guard let t = storm.map({ Date().timeIntervalSince($0) }) else { return nil }
        if t > 32 { storm = nil; return nil }
        return t < 4 ? 0 : t < 18 ? Int(t - 3) : t < 24 ? 14 : 0
    }

    /// Was ohne Ultracode hinter dem Tier zu sehen ist.
    private var world: World { page.model.hoverWorld ?? Settings.world }
    private func filled(_ s: Session?) -> CGFloat? {
        world == .schwarz ? nil : Growth.part(used: s?.contextUsed, size: s?.contextSize, compact: s?.compactAt)
    }

    /// Steht der Chat im Planmodus? Während Claude arbeitet, weiß es die Sitzung am besten, sonst der Schalter in der Claude-App.
    private func plans(_ s: Session?) -> Bool {
        guard let s, page.model.hoverWorld == nil else { return false }
        return [.thinking, .tool, .waiting].contains(s.activity) ? s.planMode : desk.sessions[s.id]?.plans ?? s.planMode
    }

    /// Vorführung: in 14 Sekunden von leer bis ganz voll, 5 Sekunden stehen lassen, dann wieder wie im Chat.
    private var growingPart: CGFloat? {
        guard let t = growth.map({ Date().timeIntervalSince($0) }) else { return nil }
        if t > 20 { growth = nil; return nil }
        return CGFloat(max(0, min(1, (t - 1) / 14)))
    }

    private func playGrowth() {
        storm = nil
        growth = Date()
        openUntil = max(openUntil, Date().addingTimeInterval(20))
        update()
    }

    @objc private func playStorm() {
        growth = nil
        storm = Date()
        openUntil = max(openUntil, Date().addingTimeInterval(32))
        update()
    }

    /// Aussehen auf alle Ansichten übertragen.
    private func applyLook() {
        var outfit = Settings.outfit
        if let l = page.model.hoverLook { outfit.look = l }
        for v in [tray, statusView, askView, chooserView] { v.outfit = outfit }
        tray.big = Settings.big
        tray.weekArt = page.model.hoverWeek ?? Settings.weekArt
        chooserView.big = Settings.big
        chooserView.chosen = Settings.look
        askView.rebuild()
        page.translate()
        // Während einer Vorführung und bei geschlossener Claude-App füllt sonst niemand die Anzeigen neu.
        if tour == nil, !statusView.gauges.isEmpty { statusView.gauges = gauges(shown) }
        showParts()
        setIcon()
        showPage()
    }

    @objc private func openChooser() {
        demo = nil
        choosing = true
        chooserView.setReaction(.bereit)
        settle()
    }

    /// Führt alle Reaktionen nacheinander vor.
    @objc private func startDemo() {
        demo = 0
        choosing = false
        statusView.page = .pet
        settle()
        stepDemo()
    }

    private func stepDemo() {
        guard let i = demo else { return }
        guard i < Reaction.allCases.count, open == .status, store.asks.isEmpty else { stopDemo(); return }
        let r = Reaction.allCases[i]
        tray.count = 2; statusView.count = 2; tray.others = 0; tray.inside = .animal
        tray.setReaction(r)
        statusView.pause = nil
        statusView.party = nil
        statusView.card = nil
        statusView.server = nil
        statusView.show(.demo(r))
        showPage()
        demo = i + 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in if self?.demo == i + 1 { self?.stepDemo() } }
    }

    private func stopDemo() {
        guard demo != nil else { return }
        demo = nil
        endShow()
    }

    /// Nach einer Vorführung ist alles wie vorher. Läuft Claude gar nicht, geht die Leiste wieder zu.
    private func endShow() {
        if awake { update(); return }
        if open != .none { present(.none) }
        updateBars(nil, .bereit)        // auch die Vorschau in den Einstellungen
    }

    /// Führt langsam vor, was neu ist.
    private func startTour() {
        demo = nil
        choosing = false
        statusView.page = .pet
        tour = Tour()
        tourFrame = nil
        tray.inside = .week
        statusView.onSkip = { [weak self] in self?.tour?.skip(at: Date()); self?.stepTour() }
        let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in self?.stepTour() }
        RunLoop.main.add(t, forMode: .common)
        tourTimer = t
        settle()
        stepTour()
    }

    private func stepTour() {
        guard let f = tour?.frame(at: Date()), open == .status, store.asks.isEmpty else { stopTour(); return }
        Tour.show(f, on: statusView, after: tourFrame)
        if f.rings, tourFrame?.rings != true { Chime.play() }
        tourFrame = f
        tray.ultracode = false
        if page.isOpen { page.model.preview.mirror(statusView, tray) }
    }

    private func stopTour() {
        guard tour != nil else { return }
        dropTour()
        endShow()
    }

    /// Nur aufräumen. Was danach zu sehen ist, entscheidet, wer das hier aufruft.
    private func dropTour() {
        tourTimer?.invalidate()
        tourTimer = nil
        guard tour != nil else { return }
        tour = nil
        tourFrame = nil
        statusView.onSkip = nil
        statusView.page = .pet
        statusView.pause = nil
        statusView.party = nil
        statusView.card = nil
        statusView.server = nil
    }

    private var nextAsk: Ask? { store.asks.first { !hidden.contains($0.id) } }

    /// Was gerade offen sein soll. Nur hier wird das entschieden.
    private var wanted: Open {
        if nextAsk != nil { return .ask }
        if choosing { return .chooser }
        return Settings.expanded || demo != nil || tour != nil || Date() < openUntil ? .status : .none
    }

    /// Öffnet, wechselt oder schließt die Leiste, falls nötig.
    private func settle() {
        let next = wanted
        if next != open { present(next) }
    }

    private func bar(_ o: Open) -> NSTouchBar { o == .ask ? askBar : o == .chooser ? chooserBar : statusBar }

    private func present(_ which: Open) {
        if open != .none { PrivateTouchBar.minimize(bar(open)) }
        open = which
        misses = 0
        askView.opened()
        statusView.opened()
        if which == .none { statusView.page = .pet }
        // Das kleine Tier bleibt immer angemeldet: macOS hängt die große Leiste daran auf und zeigt sie sonst nicht.
        if which != .none {
            PrivateTouchBar.setPresence(trayID, true)
            PrivateTouchBar.present(bar(which), wide: which != .status, tray: trayID)
        } else {
            // Nach dem Zuklappen kann das Tier aus der Leiste verschwinden: neu anmelden.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, self.awake, self.open == .none else { return }
                PrivateTouchBar.setPresence(self.trayID, true)
            }
        }
    }

    private func trayTapped() {
        // Steht dort die Woche und die Leiste ist offen, geht es zum Rückblick und beim nächsten Tippen zurück.
        if tray.inside == .week, open == .status, statusBar.isVisible, store.asks.isEmpty, demo == nil, tour == nil {
            Settings.expanded = true
            statusView.perform(.show(statusView.page == .week ? .pet : .week))
            return
        }
        let before = open
        hidden = []
        if store.asks.isEmpty { tickled = Date() }
        dropTour()
        statusView.page = .pet
        Settings.expanded = true
        update()
        // Auch wenn die Leiste eigentlich schon offen ist: Wer hier tippt, sieht sie wohl nicht.
        if open == before, open != .none { present(open) }
    }

    /// Links neben der Statusleiste steht ein ✕ von macOS. Es würde die Leiste an dieser App vorbei schließen,
    /// und sie käme nach ein paar Sekunden zurück. Darum bekommt der Knopf hier unsere Aktion.
    private func adoptCloseBox() {
        func button(in v: NSView) -> NSButton? { v as? NSButton ?? v.subviews.compactMap(button).first }
        guard open == .status, let root = statusView.window?.contentView, let b = button(in: root) else { return }
        b.target = self
        b.action = #selector(makeSmall)
    }

    /// ✕ neben der großen Leiste: klein, bis du das Tier wieder antippst.
    @objc private func makeSmall() {
        if demo != nil { stopDemo(); return }
        if tour != nil { stopTour(); return }
        Settings.expanded = false
        openUntil = .distantPast
        rockUntil = .distantPast
        update()
    }

    // MARK: Aufbau

    private func setUpTouchBar() {
        let wide = PrivateTouchBar.width - 44
        for (v, w) in [(statusView, BarView.statusWidth), (askView, wide), (chooserView, wide)] as [(NSView, CGFloat)] {
            v.widthAnchor.constraint(equalToConstant: w).isActive = true
            v.heightAnchor.constraint(equalToConstant: 30).isActive = true
        }
        tray.widthAnchor.constraint(equalToConstant: TrayView.size.width).isActive = true
        tray.onTap = { [weak self] in self?.trayTapped() }
        statusView.onOpen = { [weak self] in
            guard let self else { return }
            // Eine mit ✕ weggeklappte Frage kommt durch Antippen zurück, sonst öffnet sich der Chat.
            if !self.hidden.isEmpty { self.hidden = []; self.update() } else { self.desk.open(self.shown) }
        }
        statusView.onPet = { [weak self] in
            guard let self else { return }
            if self.store.asks.isEmpty { self.tickled = Date() } else { self.hidden = [] }
            self.update()
        }
        statusView.onPage = { [weak self] in
            guard let self, self.tour == nil else { return }
            if self.statusView.page == .limit { self.refreshLimit(olderThan: LimitPace.shortest) }
            self.showParts()
            self.showWeek()
            self.showChats(fresh: true)
            self.refreshParts(now: true)
            self.showPage()
        }
        statusView.onChat = { [weak self] id in
            guard let self, let c = self.statusView.chats.first(where: { $0.id == id }) else { return }
            self.desk.open(self.store.sessions[c.session] ?? Session(id: c.session, since: Date(), updated: Date()))
        }
        chooserView.onClose = { [weak self] in self?.choosing = false; self?.update() }
        chooserView.onPick = { [weak self] l in Settings.look = l; self?.applyLook() }
        chooserView.onBig = { [weak self] in Settings.big.toggle(); self?.applyLook() }
        askView.onOpen = { [weak self] in
            guard let self, let a = self.askView.ask else { return }
            self.hidden.insert(a.id)
            self.desk.open(self.store.sessions[a.session])
            self.update()
        }
        askView.onClose = { [weak self] in
            if let a = self?.askView.ask { self?.hidden.insert(a.id) }
            self?.update()
        }
        askView.onAnswer = { [weak self] a, c in self?.store.answer(a, choices: c); self?.update() }
        askView.onAllow = { [weak self] a in self?.store.allow(a); self?.update() }
        askView.onDeny = { [weak self] a in self?.store.deny(a); self?.update() }

        statusBar.delegate = self
        statusBar.defaultItemIdentifiers = [statusID]
        askBar.delegate = self
        askBar.defaultItemIdentifiers = [askID]
        chooserBar.delegate = self
        chooserBar.defaultItemIdentifiers = [chooserID]

        trayItem = NSCustomTouchBarItem(identifier: trayID)
        trayItem.view = tray
        shownWatch = statusBar.observe(\.isVisible) { [weak self] b, _ in
            guard b.isVisible else { return }
            self?.adoptCloseBox()
            DispatchQueue.main.async { self?.adoptCloseBox() }
        }
        PrivateTouchBar.showCloseBox(true)
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier id: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: id)
        item.view = id == askID ? askView : id == chooserID ? chooserView : statusView
        return item
    }

    @objc private func woke() {
        guard awake else { return }
        PrivateTouchBar.removeTrayItem(trayItem)
        PrivateTouchBar.addTrayItem(trayItem)
        PrivateTouchBar.setPresence(trayID, true)
        if open != .none { present(open) }
    }

    private func everyFiveSeconds() {
        tickCount += 1
        if tickCount % 6 == 0 { PrivateTouchBar.setPresence(trayID, true); store.checkServers() }
        adoptCloseBox()
        // Ist die große Leiste verschwunden, etwa durch eine andere App, kommt sie zurück.
        if open != .none, !bar(open).isVisible {
            misses += 1
            if misses == 2 || misses % 12 == 0 { let n = misses; present(open); misses = n }
        } else { misses = 0 }
        // Nach dem Limit wird nur gefragt, wenn es auch zu sehen ist.
        if open == .status || page.isOpen { refreshLimit(olderThan: limitEvery) }
        for s in store.sessions.values where s.id == shown?.id || s.delegating { countAgents(s.id) }
        if let shown { refreshCompact(shown.id) }
        checkBehind()
        guard store.sessions.values.contains(where: { $0.activity != .idle }) else { update(); return }
        store.tidy()
        desk.refresh { [weak self] in
            guard let self else { return }
            // "Fertig" gilt als gesehen, wenn du den Chat danach geöffnet hast oder er ohnehin vor dir liegt.
            let front = DeskStore.inFront ? self.desk.focusedChat?.localID : nil
            for s in self.store.sessions.values where s.activity == .done || s.activity == .failed {
                let openedLater = (self.focusDate(s.id) ?? .distantPast) > s.since
                let inFront = front != nil && self.desk.sessions[s.id]?.localID == front && Date().timeIntervalSince(s.since) > 15
                if openedLater || inFront { self.store.markSeen(s.id) }
            }
            self.update()
        }
        if open == .status { statusView.needsDisplay = true }
    }

    // MARK: Menü oben am Bildschirm

    private func setUpMenu() {
        menuItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        menuItem.menu = menu
        menuItem.isVisible = false
    }

    private func setIcon() {
        let look = Settings.look
        menuItem?.button?.toolTip = Language.text.appName
        menuItem?.button?.image = NSImage(size: NSSize(width: 22, height: 18), flipped: true) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            Mascot.draw(c, bounds: r, .bereit, t: 0, outfit: Outfit(look: look))
            return true
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let say = Language.text
        let s = shown.map { desk.project($0) + ": " + Words.long($0, shownKind, now: Date()) } ?? say.noSession
        menu.addItem(withTitle: s, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        func item(_ title: String, _ action: Selector, _ key: String = "") { menu.addItem(withTitle: title, action: action, keyEquivalent: key).target = self }
        item(say.openSettings, #selector(openPage), ",")
        item(say.showAgain, #selector(woke))
        menu.addItem(.separator())
        item(say.hide, #selector(goToSleep))
        menu.addItem(withTitle: say.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    // MARK: Einstellungsfenster

    private func setUpPage() {
        page.model.onChange = { [weak self] in
            guard let self else { return }
            if !Settings.expanded { self.openUntil = .distantPast }
            self.applyLook()
            self.update()
            self.refreshLimit(olderThan: self.limitEvery)
        }
        page.model.onRefresh = { [weak self] in self?.refreshLimit(olderThan: 0, now: true) }
        page.model.onShow = { [weak self] what in
            self?.stopTour()       // erst wieder die echten Werte, dann die nächste Vorführung
            switch what {
            case .rock: self?.rock()
            case .storm: self?.playStorm()
            case .growth: self?.playGrowth()
            case .all: self?.startDemo()
            case .news: self?.startTour()
            case .chooser: self?.openChooser()
            case .sound: Chime.play()
            }
        }
    }

    @objc private func openPage() { Language.twelveHours = Language.usesTwelveHours(); page.open(); showPage() }
    /// Wer die App im Finder noch einmal öffnet, sucht vermutlich die Einstellungen.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { openPage(); return false }

    /// Bringt das Einstellungsfenster auf den Stand der Touch Bar.
    private func showPage() {
        guard page.isOpen else { return }
        page.model.sync()
        page.model.preview.mirror(statusView, tray)
        page.model.show(five: .limit(limit.value, now: Date(), every: limitEvery), week: Week(limit.value, now: Date()), note: limitNote, busy: limit.busy, ultra: statusView.ultracode)
    }

    private var limitNote: String {
        let say = Language.text, pace = Settings.limitPace, last = limit.value.map { say.asked(say.clock($0.at)) } ?? say.neverAsked
        if pace == .aus { return last }
        let next = max(Date(), limit.asked.addingTimeInterval(limit.wait(limitEvery)))
        if limit.failures > 0 { return last + say.retry(say.clock(next)) }
        return last + say.nextTime(say.clock(next)) + (pace == .dynamisch ? say.currentPace(limit.wait(limitEvery)) : "")
    }

    func applicationWillTerminate(_ n: Notification) {
        if open != .none { PrivateTouchBar.minimize(bar(open)) }
        PrivateTouchBar.setPresence(trayID, false)
        PrivateTouchBar.removeTrayItem(trayItem)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
