import Cocoa

/// Führt langsam vor, was neu ist: erst ein Schild, dann die Sache selbst. Alle Werte sind erfunden.
/// Was wann zu sehen ist, hängt nur von der Zeit ab. So lässt sich jede Stelle einzeln prüfen.
struct Tour {
    enum Stop: CaseIterable { case start, steps, limit, chats, back, empty, end }

    /// Was die Leiste in einem Augenblick zeigt.
    struct Frame {
        var content: BarView.Content
        var page = BarView.Page.pet
        var ultracode = false
        var steps: [Steps.State] = []
        var gauges: [Gauge] = []
        var slices: [Slice] = []
        var chats: [Chat] = []
        var chatsFrom = 0
        var pause: Date?
        var party = false
    }

    private struct Scene {
        var length: Double
        var frame: (_ t: Double, _ begin: Date) -> Frame
    }

    private let scenes: [Scene]
    private(set) var start: Date
    var length: Double { scenes.reduce(0) { $0 + $1.length } }

    init(start: Date = Date()) {
        self.start = start
        let say = Language.text, names = say.tourChats
        func card(_ s: Stop, _ r: Reaction) -> Scene { Scene(length: 4) { _, _ in Frame(content: .note(say.tour(s).title, say.tour(s).text, r)) } }
        func gauges(_ percent: Double, _ ahead: Double?, _ now: Date) -> [Gauge] {
            [.context(used: 250_000, size: 1_000_000, compact: 367_000), .limit(PlanLimit.Value(percent: percent, resets: now.addingTimeInterval(7200), at: now), now: now, ahead: ahead)]
        }
        func chat(_ r: Reaction, _ file: String = "", since begin: Date, done: Date? = nil) -> BarView.Content {
            var s = Session(id: "vorführung", since: done ?? begin, updated: begin)
            s.activity = done != nil ? .done : r == .denkt ? .thinking : .tool
            s.kind = r
            s.file = file
            s.workStart = begin
            return .status(s, r, project: names[0])
        }
        func steps(_ n: Int, _ now: Int) -> [Steps.State] { (0..<n).map { $0 < now ? .done : $0 == now ? .now : .open } }

        // Die Säule füllt sich alle 3 Sekunden, und der Text daneben ändert sich mit.
        let work: [(Reaction, String)] = [(.liest, "forecast.ts"), (.denkt, ""), (.aendert, "forecast.ts"), (.testet, ""), (.baut, ""), (.sichert, "")], pace = 3.0
        let filling = Scene(length: Double(work.count) * pace + 4) { t, begin in
            let k = Int(t / pace), now = begin.addingTimeInterval(t)
            let content = k < work.count ? chat(work[k].0, work[k].1, since: begin) : chat(.fertig, since: begin, done: begin.addingTimeInterval(Double(work.count) * pace))
            return Frame(content: content, steps: steps(work.count, k), gauges: gauges(40, nil, now))
        }
        func still(_ n: Int, _ now: Int, ultracode: Bool = false) -> Scene {
            Scene(length: 7) { t, begin in Frame(content: chat(.aendert, "forecast.ts", since: begin), ultracode: ultracode, steps: steps(n, now), gauges: gauges(40, nil, begin.addingTimeInterval(t))) }
        }
        // Erst reicht das Limit, dann steigt der Verbrauch, und am Ende reicht es nicht mehr.
        let limit = Scene(length: 20) { t, begin in
            let k = max(0, min(1, (t - 7) / 6))
            return Frame(content: chat(.aendert, "forecast.ts", since: begin), gauges: gauges((40 + 22 * k).rounded(), 0.67 + 0.53 * k, begin.addingTimeInterval(t)))
        }
        let looks: [Reaction] = [.darfIch, .aendert, .fertig, .schlaeft, .schlaeft], order = [1, 0, 2, 3, 4]
        let chats = order.enumerated().map { i, n in Chat(id: "\(n)", session: "", title: names[n], reaction: looks[i], text: looks[i].words.long, needsYou: i == 0, here: n == 0) }
        let choice = Scene(length: 17) { t, begin in Frame(content: chat(.aendert, since: begin), page: .chats, chats: chats, chatsFrom: t < 10 ? 0 : 3) }
        // Hier läuft der echte Wecker der Leiste. Die Vorführung wartet nur, bis er sich meldet.
        let slices = Slice.context(used: 250_000, size: 1_000_000, compact: 367_000, parts: ContextParts(system: 12_000, tools: 16_000, services: 38_000, skills: 9_000))
        let back = Scene(length: 19) { t, begin in Frame(content: chat(.aendert, "forecast.ts", since: begin), page: t < 16 ? .context : .pet, gauges: gauges(40, nil, begin.addingTimeInterval(t)), slices: slices) }
        func pause(_ length: Double, _ left: Double) -> Scene { Scene(length: length) { _, begin in Frame(content: chat(.schlaeft, since: begin), pause: begin.addingTimeInterval(left)) } }
        let party = Scene(length: BarView.partyTime) { _, begin in Frame(content: chat(.tanzt, since: begin), party: true) }

        scenes = [card(.start, .hallo),
                  card(.steps, .zeigt), filling, still(10, 4), still(6, 3, ultracode: true),
                  card(.limit, .zeigt), limit,
                  card(.chats, .zeigt), choice,
                  card(.back, .zeigt), back,
                  card(.empty, .zeigt), pause(7, 2 * 3600 + 13 * 60 + 5), pause(12, 12), party,
                  card(.end, .tschuess)]
    }

    private func current(_ now: Date) -> (scene: Scene, begin: Double)? {
        var from = 0.0
        for s in scenes {
            if now.timeIntervalSince(start) < from + s.length { return (s, from) }
            from += s.length
        }
        return nil
    }

    /// nil = vorbei
    func frame(at now: Date) -> Frame? {
        current(now).map { $0.scene.frame(max(0, now.timeIntervalSince(start) - $0.begin), start.addingTimeInterval($0.begin)) }
    }

    /// Springt zur nächsten Stelle.
    mutating func skip(at now: Date) {
        guard let c = current(now) else { return }
        start = now.addingTimeInterval(-(c.begin + c.scene.length))
    }

    static func show(_ f: Frame, on b: BarView, after old: Frame?) {
        b.count = 1
        b.agents = 0
        b.meadow = nil
        b.ultracode = f.ultracode
        b.gauges = f.gauges
        b.steps = f.steps
        // Nur, wenn sie gebraucht werden: Beim Hinausgleiten soll die alte Seite noch gefüllt sein.
        if f.page == .context { b.slices = f.slices }
        if f.page == .chats { b.chats = f.chats }
        b.pause = f.pause
        b.party = f.party ? b.party ?? CACurrentMediaTime() : nil
        b.show(f.content)
        // Nur beim Wechsel: Dazwischen darf die Leiste von selbst zum Tier zurückkehren.
        if f.page != old?.page { b.page = f.page }
        if b.page == .chats, b.chatsFrom != f.chatsFrom { b.perform(.more) }
    }
}
