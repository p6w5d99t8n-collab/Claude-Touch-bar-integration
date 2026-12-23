import Cocoa

// Das kleine Fenster neben der Helligkeit, solange die große Leiste offen ist:
// Bei Ultracode mit laufenden Agents rennen dort bis zu drei kleine Tierchen, sonst zeigt es das Wochenlimit.

/// Die rennenden Agents. Alle rennen nebeneinander nach rechts, und ab und zu überholt einer seinen Vordermann:
/// Er springt auf die nächste Plattform, läuft oben etwas schneller und springt vor dem anderen wieder hinunter.
/// Der Überholte rennt weiter und fällt dabei langsam zurück.
struct Race {
    static let lanes = 3
    /// 14 Agents laufen höchstens gleichzeitig, geteilt durch drei: 1–4 = einer, 5–9 = zwei, ab 10 = drei.
    static func runners(_ agents: Int) -> Int { max(1, min(lanes, Int((Double(agents) * Double(lanes) / Weather.full).rounded(.up)))) }

    /// Je Renner: -1 = noch links draußen, 0 = dabei, 1 = rechts hinausgelaufen.
    private(set) var place: [Double] = [-1, -1, -1]
    private(set) var clock = 0.0
    private var last: Double?
    var empty: Bool { place.allSatisfy { abs($0) == 1 } }

    init() {}
    /// Fester Zustand für Testbilder.
    init(runners n: Int, clock: Double) { place = (0..<Self.lanes).map { $0 < n ? 0 : -1 }; self.clock = clock }

    mutating func advance(to now: Double, runners n: Int, power: CGFloat) {
        let dt = min(max(0, now - (last ?? now)), 0.2)
        last = now
        clock += dt * (1 + 0.5 * Double(power))
        for i in place.indices {
            if i < n {
                if place[i] == 1 { place[i] = -1 }
                place[i] = place[i] < 0 ? min(0, place[i] + dt / 0.9) : max(0, place[i] - dt / 0.9)
            } else if place[i] < 0 { place[i] = max(-1, place[i] - dt / 0.9) } else { place[i] = min(1, place[i] + dt / 0.9) }
        }
    }

    // MARK: Bahn

    static let speed = 38.0                     // so schnell läuft der Boden durch, Punkte pro Sekunde
    static let slots: [Double] = [2, 21, 41]    // linke Kante der Renner: hinten, Mitte, vorn
    static let floor = 27.0, upper = 13.0       // Höhe des Bodens im Bild; so viel höher liegen die Plattformen
    static let width = 10.0, height = 8.0       // ein Renner

    // Sprünge mit fester Schwerkraft: hinauf bis 17 Punkte und auf 13 landen, hinunter mit einem kleinen Hüpfer von 3 Punkten
    private static let pull = 170.0
    static let rise = (2 * 17 / pull).squareRoot() + (2 * (17 - upper) / pull).squareRoot()
    static let drop = (2 * 3 / pull).squareRoot() + (2 * (3 + upper) / pull).squareRoot()

    /// Einmal überholen: Wer auf Platz `lower` läuft, zieht am nächsten vorbei. `order`: wer vorher auf welchem Platz läuft.
    struct Pass {
        var start, top: Double      // Absprung; so lange läuft er oben
        var lower: Int
        var order: [Int]
        var length: Double { Race.rise + top + Race.drop }
        /// Wo der Überholende `s` Sekunden nach dem Absprung ist.
        func x(_ s: Double) -> Double { slots[lower] + (slots[lower + 1] - slots[lower]) * share(s) }
        func share(_ s: Double) -> Double { let k = max(0, min(1, s / length)); return k * k * (3 - 2 * k) }
    }
    /// Sechsmal überholen, abwechselnd hinten und vorn, dann läuft jeder wieder am Anfang. Ungleiche Pausen, damit es nicht im Takt wirkt.
    static let (passes, cycle): ([Pass], Double) = {
        var out: [Pass] = [], t = 0.4, order = [0, 1, 2]
        for (i, (top, rest)) in [(1.5, 0.2), (1.9, 0.7), (1.35, 0.35), (1.6, 0.55), (2.0, 0.15), (1.7, 0.8)].enumerated() {
            out.append(Pass(start: t, top: top, lower: i % 2, order: order))
            t += out[i].length + rest
            order.swapAt(i % 2, i % 2 + 1)
        }
        return (out, t)
    }()

    /// Linke Kante und Höhe über dem Boden, ohne Herein- und Hinauslaufen.
    static func spot(_ runner: Int, _ t: Double) -> (x: Double, up: Double, air: Bool) {
        let into = t - (t / cycle).rounded(.down) * cycle
        let sway = 0.9 * sin(t * 0.8 + Double(runner) * 2.1)       // keiner hält exakt dasselbe Tempo
        let p = passes.last { $0.start <= into } ?? passes[0], slot = p.order.firstIndex(of: runner)!, s = into - p.start
        if slot == p.lower + 1 { return (slots[slot] + (slots[p.lower] - slots[slot]) * p.share(s) + sway, 0, false) }
        guard slot == p.lower else { return (slots[slot] + sway, 0, false) }
        let x = p.x(s) + sway
        if s <= 0 || s >= p.length { return (x, 0, false) }
        if s < rise { return (x, max(0, (2 * pull * 17).squareRoot() * s - pull * s * s / 2), true) }
        let f = s - rise - p.top
        return f <= 0 ? (x, upper, false) : (x, max(0, upper + (2 * pull * 3).squareRoot() * f - pull * f * f / 2), true)
    }

    func position(_ i: Int, _ t: Double) -> (x: Double, up: Double, air: Bool) {
        var p = Self.spot(i, t)
        let e = place[i]
        p.x += e < 0 ? -e * e * 56 : e * e * 60
        return p
    }

    /// Die Plattformen kommen von rechts: Jede beginnt dort, wo der Überholende landet, und endet, wo er wieder abspringt.
    static func shelves(_ t: Double) -> [ClosedRange<Double>] {
        let turn = (t / cycle).rounded(.down)
        return (-1...1).flatMap { k in passes.map { p in
            let land = (turn + Double(k)) * cycle + p.start + rise, off = land + p.top
            return (p.x(rise) - 3 - speed * (t - land))...(p.x(rise + p.top) + width + 1 - speed * (t - off))
        } }.filter { $0.upperBound > -1 && $0.lowerBound < 56 }
    }

    /// Staub beim Abspringen und Landen: Stelle, Höhe und wie lange es her ist.
    static func dust(_ t: Double) -> [(runner: Int, x: Double, up: Double, ago: Double)] {
        let into = t - (t / cycle).rounded(.down) * cycle
        return passes.flatMap { p in [(0, 0), (rise, upper), (p.length, 0)].map { (runner: p.order[p.lower], x: p.x($0.0), up: $0.1, ago: into - p.start - $0.0) } }.filter { $0.ago >= 0 && $0.ago < 0.3 }
    }

    // MARK: Zeichnen

    private static let still = [".XXXXXXXX.", ".XXXXXXXX.", ".XXXoXXoX.", "XXXXXXXXXX", ".XXXXXXXX.", ".XXXXXXXX."]
    private static let legs = [[".X.X..X.X.", ".X....X..."], [".X.X..X.X.", "...X....X."]], spread = ["X..X..X..X", ".........."]

    func draw(_ c: CGContext, _ b: CGRect, power p: CGFloat, look: Look, costume: Costume) {
        let snap = look.pixelated, t = clock
        func px(_ v: Double) -> CGFloat { snap ? CGFloat(v.rounded()) : CGFloat((v * 2).rounded() / 2) }
        func fill(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ k: RGB, _ a: CGFloat = 1) { c.setFillColor(k.cg(a)); c.fill(CGRect(x: px(x), y: px(y), width: CGFloat(w), height: CGFloat(h))) }
        func wrap(_ v: Double, _ m: Double) -> Double { let r = v.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }
        c.saveGState()
        c.clip(to: b)
        c.translateBy(x: b.minX, y: b.minY)
        let w = Double(b.width), far = Self.speed * t

        // Himmel, Sterne und bei vielen Agents Fahrtwind
        c.setFillColor(RGB(0x16062E).mix(RGB(0x3A14A0), p).cg()); c.fill(CGRect(origin: .zero, size: b.size))
        for (i, y) in [3.0, 9, 17, 6, 20, 12].enumerated() { fill(wrap(Double(i) * 11 - far * 0.25, w + 4) - 2, y, 1, 1, RGB(0xB99BFF), 0.55) }
        for (i, y) in [1.0, 11, 22].enumerated() where Double(p) > 0.3 * Double(i) + 0.1 { fill(wrap(Double(i) * 23 - far * 2.6, w + 30) - 12, y, 9, 1, RGB(0xE2D0FF), 0.3 + 0.2 * p) }

        // Boden und obere Etage
        let top = RGB(0xB061FF).mix(RGB(0xD2A6FF), p), brick = RGB(0x4A1BA6).mix(RGB(0x7A2CF0), p), joint = RGB(0x2A0C60)
        fill(0, Self.floor, w, 1, top); fill(0, Self.floor + 1, w, 2, brick)
        for i in 0..<9 { fill(wrap(Double(i) * 8 - far, 72) - 8, Self.floor + 1, 1, 2, joint) }
        let shelf = Self.floor - Self.upper
        for r in Self.shelves(t) {
            let length = r.upperBound - r.lowerBound
            fill(r.lowerBound, shelf, length, 1, top); fill(r.lowerBound, shelf + 1, length, 2, brick)
            for j in 1..<max(2, Int(length / 8) + 1) where Double(j) * 8 < length { fill(r.lowerBound + Double(j) * 8 - 1, shelf + 1, 1, 2, joint) }
        }

        let there = place.indices.filter { abs(place[$0]) < 1 }
        // Der Schweif zeigt, wo der Renner gerade noch war; darum biegt er sich beim Springen mit.
        for i in there {
            let here = position(i, t)
            for k in (1...20).reversed() {
                let ago = Double(k) * 0.03, then = position(i, t - ago), x = min(then.x - Self.speed * ago, here.x - Double(k) * 0.8) + 1
                let y = Self.floor - then.up - 6 + (k > 3 ? sin(t * 14 - Double(k) * 0.8) * 0.7 : 0), a = CGFloat(pow(1 - Double(k) / 21, 0.8))
                fill(x, y, 1.5, 1, RGB(0xF0DDFF), a); fill(x, y + 1, 1.5, 2, RGB(0xC05CFF), a); fill(x, y + 3, 1.5, 1, RGB(0x8A2BFF), a)
            }
        }
        for d in Self.dust(t) where place[d.runner] == 0 {
            let k = d.ago / 0.3
            for (dx, dy) in [(0.0, 0.0), (3, 1), (7, 0)] { fill(d.x + dx - Self.speed * d.ago - k * 2, Self.floor - d.up - 1 - dy - k * 2, 1, 1, RGB(0xE2D0FF), CGFloat(0.8 * (1 - k))) }
        }
        for i in there {
            // Ein Schritt je vier Punkte Weg: Wer überholt, macht schnellere Schritte als der, der zurückfällt.
            let at = position(i, t), step = Int((far + at.x + 100) / 4.2 + Double(i) * 0.6) % 2, bob = at.air || step == 0 ? 0.0 : 1
            var rows = Self.still + (at.air ? Self.spread : Self.legs[step])
            if bob == 1 { rows.remove(at: 7) }
            let y = Self.floor - at.up - Self.height + bob
            func paint(_ dx: Double, _ dy: Double, _ ink: RGB?) {
                for (r, row) in rows.enumerated() {
                    for (n, ch) in row.enumerated() where ch != "." { fill(at.x + Double(n) + dx, y + Double(r) + dy, 1, 1, ink ?? (ch == "o" ? RGB(0x24140F) : RGB(0xE5805A))) }
                }
                if costume == .santa {
                    fill(at.x + 1 + dx, y - 1 + dy, 7, 1, ink ?? RGB(0xFFFFFF)); fill(at.x + 2 + dx, y - 2 + dy, 5, 1, ink ?? RGB(0xCB8BFF)); fill(at.x + 3 + dx, y - 3 + dy, 3, 1, ink ?? RGB(0xCB8BFF)); fill(at.x + dx, y - 2 + dy, 2, 1, ink ?? RGB(0xFFFFFF))
                }
            }
            for (dx, dy) in [(-1.0, 0.0), (1, 0), (0, -1), (0, 1)] { paint(dx, dy, RGB(0x12032E)) }
            paint(0, 0, nil)
        }
        // Der dunkle Rand der Füße soll den Boden nicht anknabbern.
        fill(0, Self.floor, w, 1, top)
        c.restoreGState()
    }
}

/// So sieht das Wochenlimit im kleinen Fenster aus.
enum WeekArt: String, CaseIterable {
    case kaffee, ring, becher, tage, herzen, pegel, sanduhr

    var name: String {
        switch self {
        case .kaffee: return "Kaffeetasse, bei Ultracode Energy-Dose"
        case .ring: return "Ring"
        case .becher: return "Becher"
        case .tage: return "Sieben Tage"
        case .herzen: return "Herzen"
        case .pegel: return "Pegel"
        case .sanduhr: return "Sanduhr"
        }
    }
    /// Für die Kacheln im Einstellungsfenster.
    var short: String { self == .kaffee ? "Tasse & Dose" : name }
    static let days = ["MO": "Montag", "DI": "Dienstag", "MI": "Mittwoch", "DO": "Donnerstag", "FR": "Freitag", "SA": "Samstag", "SO": "Sonntag"]
    /// Sekunden bis zum nächsten Bild; nil = steht still.
    var frame: Double? { [.kaffee, .becher, .pegel, .sanduhr].contains(self) ? 1 / 6 : nil }

    // MARK: Pixelschrift

    private static let big: [Character: [String]] = [
        "0": [".XXX.", "XX.XX", "XX.XX", "XX.XX", "XX.XX", "XX.XX", ".XXX."], "1": [".XX.", "XXX.", ".XX.", ".XX.", ".XX.", ".XX.", "XXXX"],
        "2": ["XXXX.", "...XX", "...XX", ".XXX.", "XX...", "XX...", "XXXXX"], "3": ["XXXX.", "...XX", "...XX", ".XXX.", "...XX", "...XX", "XXXX."],
        "4": ["XX.XX", "XX.XX", "XX.XX", "XXXXX", "...XX", "...XX", "...XX"], "5": ["XXXXX", "XX...", "XX...", "XXXX.", "...XX", "...XX", "XXXX."],
        "6": [".XXX.", "XX...", "XX...", "XXXX.", "XX.XX", "XX.XX", ".XXX."], "7": ["XXXXX", "...XX", "...XX", "..XX.", "..XX.", ".XX..", ".XX.."],
        "8": [".XXX.", "XX.XX", "XX.XX", ".XXX.", "XX.XX", "XX.XX", ".XXX."], "9": [".XXX.", "XX.XX", "XX.XX", ".XXXX", "...XX", "...XX", ".XXX."],
        "%": ["XX..X", "XX..X", "...X.", "..X..", ".X...", "X..XX", "X..XX"], "–": [".....", ".....", ".....", "XXXXX", ".....", ".....", "....."],
    ]
    private static let small: [Character: [String]] = [
        "W": ["X...X", "X...X", "X.X.X", "X.X.X", ".X.X."], "O": ["XXX", "X.X", "X.X", "X.X", "XXX"], "C": ["XXX", "X..", "X..", "X..", "XXX"],
        "H": ["X.X", "X.X", "XXX", "X.X", "X.X"], "E": ["XXX", "X..", "XX.", "X..", "XXX"], "B": ["XX.", "X.X", "XX.", "X.X", "XX."],
        "I": ["X", "X", "X", "X", "X"], "S": ["XXX", "X..", "XXX", "..X", "XXX"], "M": ["X...X", "XX.XX", "X.X.X", "X...X", "X...X"],
        "D": ["XX.", "X.X", "X.X", "X.X", "XX."], "F": ["XXX", "X..", "XX.", "X..", "X.."], "R": ["XX.", "X.X", "XX.", "X.X", "X.X"],
        "A": [".X.", "X.X", "XXX", "X.X", "X.X"], "N": ["X..X", "XX.X", "X.XX", "X..X", "X..X"], " ": ["..", "..", "..", "..", ".."],
    ]
    private static func width(_ s: String, _ font: [Character: [String]]) -> CGFloat { s.reduce(-1) { $0 + CGFloat(font[$1]?.first?.count ?? 0) + 1 } }

    // MARK: Zeichnen

    func draw(_ c: CGContext, _ b: CGRect, _ week: Week, t: Double, ultra: Bool) {
        c.saveGState()
        defer { c.restoreGState() }
        c.clip(to: b)
        c.translateBy(x: b.minX + ((b.width - 54) / 2).rounded(), y: b.minY)
        let part = CGFloat(week.part ?? 0), value = week.part.map { "\(Int(($0 * 100).rounded()))" } ?? "–"
        // Wie bei den Balken links: ab 75 % gelb, ab 90 % rot; alte Werte sind blass.
        let pale: CGFloat = week.old ? 0.5 : 0
        let main = (part >= 0.9 ? RGB(0xFF5C54) : part >= 0.75 ? RGB(0xF5C543) : ultra ? RGB(0xB061FF) : RGB(0xDD7A57)).mix(RGB(0x55555C), pale)
        let light = main.mix(RGB(0xFFFFFF), 0.5), deep = main.mix(RGB(0), 0.4), empty = ultra ? RGB(0x32205A) : RGB(0x38383D)
        let white = RGB(0xF4F4F4).mix(RGB(0x77777C), pale), soft = ultra ? RGB(0xC9B4F2) : RGB(0xB4B4B8)

        func fill(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ k: RGB, _ a: CGFloat = 1) { if w > 0, h > 0 { c.setFillColor(k.cg(a)); c.fill(CGRect(x: x, y: y, width: w, height: h)) } }
        func write(_ s: String, _ x: CGFloat, _ y: CGFloat, _ k: RGB, _ font: [Character: [String]], scale: CGFloat = 1, shadow: RGB? = nil) {
            for (dx, dy, ink) in (shadow.map { k in [(-1, 0), (1, 0), (0, -1), (0, 1), (1, 1)].map { ($0.0, $0.1, k) } } ?? []) + [(0, 0, k)] as [(CGFloat, CGFloat, RGB)] {
                var at = x
                for ch in s { guard let g = font[ch] else { continue }
                    for (r, row) in g.enumerated() { for (n, on) in row.enumerated() where on == "X" { fill(at + CGFloat(n) * scale + dx, y + CGFloat(r) * scale + dy, scale, scale, ink) } }
                    at += CGFloat(g[0].count + 1) * scale
                }
            }
        }
        /// Zahl und darunter "WOCHE", mittig um `x`.
        func caption(_ x: CGFloat) {
            let s = week.part == nil ? value : value + "%"
            write(s, (x - Self.width(s, Self.big) / 2).rounded(), 7, white, Self.big)
            write("WOCHE", (x - Self.width("WOCHE", Self.small) / 2).rounded(), 18, soft, Self.small)
        }
        /// Oberkante einer Flüssigkeit mit kleinen Wellen.
        func wave(_ x: CGFloat, _ level: CGFloat) -> CGFloat { (level + 0.8 * CGFloat(sin(Double(x) * 0.55 + t * 2.4)) + 0.5 * CGFloat(sin(Double(x) * 0.23 - t * 1.7))).rounded() }

        /// Kaffeetasse im Schnitt, auf einer Untertasse.
        func cup(_ left: CGFloat) {
            let coffee = RGB(0x8E5530).mix(RGB(0x55555C), pale), foam = RGB(0xD9A066).mix(RGB(0x77777C), pale), level = 23 - 14 * left
            func half(_ y: Int) -> CGFloat { y < 18 ? 10 : [9, 9, 8, 7, 6, 5][min(5, y - 18)] }     // halbe Breite, unten rund
            fill(21, 11, 5, 2, white); fill(25, 12, 2, 6, white); fill(20, 17, 6, 2, white)
            for y in 8..<25 {
                let w = half(y), row = CGFloat(y)
                fill(12 - w, row, w * 2, 1, white)
                if y < 23 { fill(14 - w, row, w * 2 - 4, 1, RGB(0x1B1A22)) }
            }
            if left > 0 {
                for x in 4..<20 {
                    let top = max(9, min(22, wave(CGFloat(x), level)))
                    for y in Int(top)..<23 where abs(CGFloat(x) + 0.5 - 12) < half(y) - 2 { fill(CGFloat(x), CGFloat(y), 1, 1, CGFloat(y) == top ? foam : coffee) }
                }
            }
            fill(1, 26, 22, 1, main.mix(RGB(0xDD7A57), 1 - pale)); fill(4, 27, 16, 1, RGB(0xDD7A57).mix(RGB(0), 0.4))
            // Der Dampf wird mit dem Kaffee weniger.
            for i in 0..<3 where left > [0.05, 0.35, 0.65][i] {
                for y in 0..<6 { fill(CGFloat([12, 7, 17][i]) + CGFloat(sin(Double(y) * 1.1 + t * 3 + Double(i) * 2)).rounded(), CGFloat(y), 1, 1, soft, 0.25 + 0.1 * CGFloat(y)) }
            }
        }
        /// Energy-Dose mit Blitz; durch die Wand sieht man, wie viel noch drin ist.
        func can(_ left: CGFloat) {
            let steel = RGB(0xC3CAD6).mix(RGB(0x77777C), pale), shade = RGB(0x7E8696), drink = RGB(0x9A3BFF).mix(RGB(0x55555C), pale), foam = RGB(0xE2C4FF).mix(RGB(0x88888C), pale)
            let level = 26 - 20 * left
            fill(9, 2, 5, 1, shade); fill(7, 3, 11, 1, steel); fill(6, 4, 13, 1, shade)
            fill(5, 5, 15, 21, steel); fill(6, 6, 13, 20, RGB(0x1E0B3C))
            fill(6, 26, 13, 1, shade); fill(7, 27, 11, 1, steel)
            if left > 0 {
                for x in 6..<19 { let y = max(6, min(25, wave(CGFloat(x), level))); fill(CGFloat(x), y, 1, 26 - y, drink); fill(CGFloat(x), y, 1, 1, foam) }
                for i in 0..<5 {
                    let k = CGFloat((t * 0.5 + Double(i) * 0.41).truncatingRemainder(dividingBy: 1)), y = (25 - k * 20 * left).rounded()
                    if y > level + 1 { fill(CGFloat([7, 17, 9, 16, 12][i]), y, 1, 1, foam) }
                }
            }
            fill(7, 7, 1, 17, RGB(0xFFFFFF), 0.28)
            let bolt = ["....XXX", "...XXX.", "..XXX..", ".XXXXXX", "...XXX.", "...XX..", "..XX...", "..X....", ".X....."]
            for (dx, dy, ink) in [(-1, 0, RGB(0x1E0B3C)), (1, 0, RGB(0x1E0B3C)), (0, -1, RGB(0x1E0B3C)), (0, 1, RGB(0x1E0B3C)), (0, 0, RGB(0xFFF3C4).mix(RGB(0x9A9A9E), pale))] as [(CGFloat, CGFloat, RGB)] {
                for (r, row) in bolt.enumerated() { for (n, on) in row.enumerated() where on == "X" { fill(9 + CGFloat(n) + dx, 11 + CGFloat(r) + dy, 1, 1, ink) } }
            }
            // Es sprudelt aus der Öffnung, solange noch etwas drin ist.
            for i in 0..<3 where left > 0.05 { let k = Int(t * 4) + i * 2; fill(CGFloat(15 + (k + i) % 4), CGFloat(2 - k % 3), 1, 1, foam) }
        }

        switch self {
        case .kaffee:
            // Voll am Anfang der Woche, leer am Limit. Darum steht hier, was noch übrig ist; gewarnt wird mit der Farbe der Zahl.
            let left = week.part == nil ? 0 : 1 - part
            if ultra { can(left) } else { cup(left) }
            write("WOCHE", 32, 3, soft, Self.small)
            write("NOCH", 35, 11, soft, Self.small)
            let s = week.part.map { "\(100 - Int(($0 * 100).rounded()))%" } ?? "–"
            write(s, (42 - Self.width(s, Self.big) / 2).rounded(), 19, part >= 0.75 ? main : white, Self.big)

        case .ring:
            // Ein Ring, der sich im Uhrzeigersinn füllt. Der weiße Strich zeigt, wie viel von der Woche schon um ist.
            for y in 0..<28 { for x in 0..<28 {
                let dx = CGFloat(x) - 13.5, dy = CGFloat(y) - 13.5, r = (dx * dx + dy * dy).squareRoot()
                guard r <= 14, r > 9 else { continue }
                var turn = atan2(dx, -dy) / (2 * .pi); if turn < 0 { turn += 1 }
                var ink = turn < part ? (r > 12.6 ? light : r < 10.2 ? deep : main) : empty
                if let g = week.gone { let away = abs(turn - CGFloat(g)); if min(away, 1 - away) * 2 * .pi * r < 0.9 { ink = white } }
                fill(CGFloat(x) + 1, CGFloat(y) + 1, 1, 1, ink)
            } }
            write(value, (15 - Self.width(value, Self.big) / 2).rounded(), 11.5.rounded(), white, Self.big)
            write("WOCHE", 31, week.until == nil ? 12 : 8, soft, Self.small)
            if let day = week.until { let s = "BIS " + day; write(s, (41.5 - Self.width(s, Self.small) / 2).rounded(), 16, white, Self.small) }

        case .becher:
            // Eine Tasse, die sich füllt.
            let level = 26 - 19 * part
            fill(2, 4, 19, 24, white); fill(3, 28, 17, 1, white); fill(21, 9, 5, 2, white); fill(24, 10, 2, 9, white); fill(21, 18, 5, 2, white)
            fill(4, 4, 15, 22, RGB(0x1B1A22))
            if part > 0 { for x in 4..<19 { let y = max(4, min(25, wave(CGFloat(x), level))); fill(CGFloat(x), y, 1, 26 - y, main); fill(CGFloat(x), y, 1, 1, light) } }
            for i in 0..<3 where part > 0.12 {
                let k = CGFloat((t * 0.35 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)), y = (25 - k * 19 * part).rounded()
                if y > level + 2 { fill(CGFloat(6 + i * 5), y, 1, 1, light) }
            }
            for i in 0..<2 where part > 0 { let k = Int(t * 2.5) + i; fill(CGFloat(8 + i * 6 + k % 2), 0, 1, 1, soft, 0.7); fill(CGFloat(9 + i * 6 - k % 2), 2, 1, 1, soft, 0.7) }
            caption(41)

        case .tage:
            // Jede Säule ist ein Tag: Liegt die Füllung hinter dem weißen Pfeil, reicht das Limit gut bis zum Ende der Woche.
            write(week.part == nil ? value : value + "%", 1, 2, white, Self.big)
            write("WOCHE", 32, 3, soft, Self.small)
            for i in 0..<7 {
                let x = CGFloat(i * 8), k = max(0, min(1, part * 7 - CGFloat(i))), wide = (k * 6).rounded()
                fill(x, 12, 6, 12, empty)
                fill(x, 12, k > 0 ? max(1, wide) : 0, 12, main); fill(x, 12, k > 0 ? max(1, wide) : 0, 1, light)
            }
            if let g = week.gone { let x = (CGFloat(g) * 54).rounded(); for (i, w) in [1, 3, 5].enumerated() { fill(max(0, min(53, x)) - CGFloat(w / 2), 26 + CGFloat(i), CGFloat(w), 1, white) } }

        case .herzen:
            // Zehn Leben wie im Spiel: Jedes ist ein Zehntel des Limits.
            let rows = [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."], left = (1 - part) * 10
            write(week.part == nil ? value : value + "%", 1, 1, white, Self.big)
            write("WOCHE", 32, 2, soft, Self.small)
            for i in 0..<10 {
                let x = CGFloat(i % 5) * 11 + 1, y: CGFloat = i < 5 ? 11 : 21, full = week.part == nil ? 0 : (max(0, min(1, left - CGFloat(i))) * 7).rounded()
                for (r, row) in rows.enumerated() { for (n, on) in row.enumerated() where on == "X" { fill(x + CGFloat(n), y + CGFloat(r), 1, 1, CGFloat(n) < full ? (r == 1 && n == 1 ? light : main) : empty) } }
            }

        case .pegel:
            // Das ganze Fenster läuft voll.
            fill(0, 0, 54, 30, empty, 0.55)
            let level = 29 - 28 * part
            if part > 0 {
                for x in 0..<54 { let y = max(0, wave(CGFloat(x) + 20, level - 2)); fill(CGFloat(x), y, 1, 30 - y, deep) }
                for x in 0..<54 { let y = max(0, wave(CGFloat(x), level)); fill(CGFloat(x), y, 1, 30 - y, main.mix(RGB(0), 0.15)); fill(CGFloat(x), y, 1, 1, light) }
            }
            let s = week.part == nil ? value : value + "%", wide = Self.width(s, Self.big) * 2
            if wide <= 50 { write(s, ((54 - wide) / 2).rounded(), 4, white, Self.big, scale: 2, shadow: RGB(0x140A20)) }
            else { write(s, ((54 - Self.width(s, Self.big)) / 2).rounded(), 8, white, Self.big, shadow: RGB(0x140A20)) }
            write("WOCHE", 17, 22, white, Self.small, shadow: RGB(0x140A20))

        case .sanduhr:
            // Oben liegt, was noch übrig ist, unten, was schon verbraucht ist.
            fill(2, 1, 20, 2, white); fill(2, 27, 20, 2, white)
            func half(_ y: Int) -> CGFloat { CGFloat([8, 8, 8, 7, 6, 5, 4, 3, 2, 1, 1, 1][y]) }      // halbe Breite, vom Rand zur Mitte
            func area(_ rows: Range<Int>) -> CGFloat { rows.reduce(0) { $0 + half($1) } }
            let all = area(0..<12)
            for y in 0..<12 {
                let w = half(y), up = CGFloat(3 + y), down = CGFloat(26 - y)
                for r in [up, down] { fill(12 - w - 1, r, 1, 1, soft); fill(12 + w, r, 1, 1, soft); fill(12 - w, r, w * 2, 1, RGB(0x1B1A22)) }
                if week.part != nil {
                    // Oben sinkt die Oberfläche, unten wächst der Haufen, jeweils nach Fläche.
                    if area(y..<12) - w / 2 <= (1 - part) * all, part < 1 { fill(12 - w, up, w * 2, 1, main) }
                    if area(0..<(y + 1)) - w / 2 <= part * all || (y == 0 && part >= 0.01) { fill(12 - w, down, w * 2, 1, main) }
                }
            }
            if week.part != nil, part < 1 { for i in 0..<4 { let y = 15 + (Int(t * 12) + i * 3) % 11; fill(CGFloat(11 + i % 2), CGFloat(y), 1, 1, light) } }
            caption(39)
        }
    }
}
