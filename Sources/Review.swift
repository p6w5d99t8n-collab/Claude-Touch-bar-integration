import Foundation

/// Der Rückblick auf die Woche: ein Balken je Tag und daneben, wie es um das Wochenlimit steht.
struct Review: Equatable {
    struct Day: Equatable {
        var name: String
        /// Höhe im Vergleich zum stärksten Tag, 0…1; nil = kommt noch oder noch nicht gelesen.
        var part: Double?
        var today = false
    }
    var days: [Day] = []
    var facts: [Fact] = []

    /// Die acht Grenzen der sieben Tage. Eine Woche beginnt, wenn das Wochenlimit zurückgesetzt wird; ist das nicht bekannt, sind es die letzten sieben Tage.
    static func edges(_ v: PlanLimit.Value?, now: Date, calendar: Calendar = .current) -> [Date] {
        func add(_ d: Date, _ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: d)! }
        guard var end = v?.weekResets else { return (0...7).map { add(calendar.startOfDay(for: now), $0 - 6) } }
        while end <= now { end = add(end, 7) }
        return (0...7).map { add(end, $0 - 7) }
    }

    /// Dieselben Tage? Claude Code nennt das Ende der Woche mal mit 1:00 und mal mit 0:59 Uhr.
    static func same(_ a: [Date], _ b: [Date]) -> Bool { a.count == b.count && zip(a, b).allSatisfy { abs($0.timeIntervalSince($1)) < 300 } }

    /// `costs`: was jeder Tag laut den Protokollen auf diesem Mac verbraucht hat; nil = wird noch gelesen.
    static func of(_ v: PlanLimit.Value?, costs: [Double]?, now: Date, calendar: Calendar = .current) -> Review {
        let say = Language.text, edges = edges(v, now: now, calendar: calendar), most = costs?.max() ?? 0
        func weekday(_ d: Date) -> Int { calendar.component(.weekday, from: d) - 1 }
        let days = (0..<7).map { i in
            Day(name: say.shortDays[weekday(edges[i])].capitalized, part: edges[i] > now ? nil : costs.map { most > 0 ? $0[i] / most : 0 }, today: edges[i] <= now && now < edges[i + 1])
        }
        let week = Week(v, now: now, calendar: calendar), top = costs.flatMap { c in most > 0 ? c.firstIndex(of: most) : nil }
        var facts = [Fact(say.thisWeek, week.part.map { say.percent(Int(($0 * 100).rounded())) } ?? "–"), Fact(say.busiestDay, top.map { say.days[weekday(edges[$0])] } ?? "–")]
        if v?.weekResets != nil { facts.append(Fact(say.startsOver, say.shortDays[weekday(edges[7])].capitalized + " " + say.clock(edges[7], calendar))) }
        return Review(days: days, facts: facts)
    }
}
