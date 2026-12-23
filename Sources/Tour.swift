import Cocoa

/// Führt langsam vor, was neu ist: erst ein Schild, dann die Sache selbst. Alle Werte sind erfunden.
/// Was wann zu sehen ist, hängt nur von der Zeit ab. So lässt sich jede Stelle einzeln prüfen.
struct Tour {
    enum Stop: CaseIterable { case start, worlds, plan, done, week, server, sound, end }

    /// Was die Leiste in einem Augenblick zeigt.
    struct Frame {
        var content: BarView.Content
        var page = BarView.Page.pet
        var world = World.schwarz
        /// So voll ist die Welt, 0…1.
        var filled: CGFloat?
        var plans = false
        var gauges: [Gauge] = []
        var card: Card?
        var server: BarView.ServerHint?
        var review = Review()
        /// Am Anfang dieses Bildes ist der Ton zu hören.
        var rings = false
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
        func sign(_ s: Stop, _ r: Reaction, rings: Bool = false) -> Scene { Scene(length: 4) { _, _ in Frame(content: .note(say.tour(s).title, say.tour(s).text, r), rings: rings) } }
        func gauges(_ context: Double, _ now: Date) -> [Gauge] {
            [.context(used: Int(context * 367_000), size: 1_000_000, compact: 367_000), .limit(PlanLimit.Value(percent: 40, resets: now.addingTimeInterval(7200), at: now), now: now)]
        }
        func chat(_ r: Reaction, _ file: String = "", since begin: Date, done: Date? = nil) -> BarView.Content {
            var s = Session(id: "vorführung", since: done ?? begin, updated: begin)
            s.activity = r.group == .freizeit ? .idle : done != nil ? .done : .tool
            s.kind = r
            s.file = file
            s.workStart = begin
            return .status(s, r, project: names[0])
        }
        // Jede Welt füllt sich in ein paar Sekunden, und die Anzeige für den Kontext läuft mit.
        let worlds = [(World.winter, Reaction.aendert), (.wasser, .liest), (.weltraum, .baut), (.stadt, .testet)].map { w, r in
            Scene(length: 9) { t, begin in
                let k = max(0, min(1, (t - 0.5) / 6))
                return Frame(content: chat(r, r == .aendert || r == .liest ? "forecast.ts" : "", since: begin), world: w, filled: CGFloat(k), gauges: gauges(k, begin.addingTimeInterval(t)))
            }
        }
        let plan = Scene(length: 12) { t, begin in Frame(content: chat(.plant, since: begin), plans: true, gauges: gauges(0.4, begin.addingTimeInterval(t))) }
        let result = Card(title: say.doneAfter(Words.duration(12 * 60)), facts: [Fact(say.files, "8"), Fact(say.lines, [.init(text: "+137", ink: .good), .init(text: "−42", ink: .bad)]), Fact(say.tests, "214 ✓", .good), Fact(say.limitWord, "+" + say.percent(9), .gold)])
        // Vorher und nachher sind Kontext und Limit da, wie im Alltag auch.
        let done = Scene(length: 12) { t, begin in
            Frame(content: chat(t < 9 ? .geschafft : .bereit, since: begin.addingTimeInterval(-720), done: begin), gauges: gauges(0.4, begin.addingTimeInterval(t)), card: (2..<9).contains(t) ? result : nil)
        }
        let week = Scene(length: 14) { t, begin in
            // Mitten in der Woche: vier Tage sind gelaufen, der heutige ist noch jung.
            let now = begin.addingTimeInterval(t), v = PlanLimit.Value(percent: 40, resets: nil, at: now, week: 43, weekResets: begin.addingTimeInterval(2.6 * 86400))
            return Frame(content: chat(.aendert, "forecast.ts", since: begin), page: (1.5..<12.5).contains(t) ? .week : .pet, gauges: gauges(0.4, now), review: .of(v, costs: [3, 8, 5, 6, 2, 0, 0], now: begin))
        }
        let server = Scene(length: 8) { t, begin in Frame(content: chat(.schlaeft, since: begin), gauges: gauges(0.4, begin.addingTimeInterval(t)), server: .init(title: say.serverRuns, rest: say.since(hours: 2))) }

        scenes = [sign(.start, .hallo), sign(.worlds, .zeigt)] + worlds + [sign(.plan, .zeigt), plan, sign(.done, .zeigt), done, sign(.week, .zeigt), week, sign(.server, .zeigt), server,
                  sign(.sound, .klingelt, rings: true), sign(.end, .tschuess)]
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
        b.ultracode = false
        b.steps = []
        b.pause = nil
        b.party = nil
        // Jede Welt fängt leer an, auch wenn die davor gerade voll war.
        if f.world != old?.world { b.startEmpty() }
        b.world = f.world
        b.filled = f.filled
        b.plans = f.plans
        b.gauges = f.gauges
        b.card = f.card
        b.server = f.server
        // Nur, wenn er gebraucht wird: Beim Hinausgleiten soll die alte Seite noch gefüllt sein.
        if f.page == .week { b.review = f.review }
        b.show(f.content)
        if f.page != old?.page { b.page = f.page }
    }
}
