import Cocoa

// Ultracode ist an: was sich dann in den Szenen und in der Leiste ändert.
// (Die kurze Gitarren-Nummer beim Einschalten steht als `Rock` in BarView.swift.)

extension Stage {
    /// Mützen, Kopfhörer und Verkleidungen.
    static let wear: [Ink: Ink] = [.red: .ultra, .blue: .ultra, .gold: .ultra, .purple: .ultra, .sky: .lilac, .green: .lilac]

    /// Welche Farbe in welcher Szene lila wird. Signalfarben (rotes ✕, grüner Haken, rote Batterie, Stoppschild) bleiben, wie sie sind.
    static let accents: [Reaction: [Ink: Ink]] = [
        // Claude arbeitet
        .denkt: [.white: .lilac, .body: .ultra],
        .gruebelt: [.gold: .ultra, .steel: .lilac],
        .tueftelt: [.white: .lilac, .gold: .ultra, .sky: .ultra],
        .plant: [.wood: .ultra, .green: .ultra, .steel: .lilac],
        .liest: [.red: .ultra, .line: .ultra],
        .betrachtet: [.gold: .lilac, .sky: .violet, .green: .ultra],
        .sucht: [.steel: .ultra, .sky: .lilac, .wood: .violet],
        .schreibt: [.blue: .ultra],
        .tippt: [.blue: .ultra, .steel: .ultra, .dark: .violet],
        .aendert: [.green: .ultra],
        .befehl: [.green: .ultra, .gold: .lilac],
        .testet: [.green: .ultra, .purple: .violet, .pink: .lilac],
        .baut: [.red: .ultra, .wood: .lilac],
        .installiert: [.sky: .ultra, .purple: .ultra, .green: .ultra],
        .sichert: [.blue: .ultra, .green: .violet],
        .laedtHoch: [.red: .ultra, .blue: .violet, .gold: .lilac],
        .laedtRunter: [.red: .ultra, .gold: .ultra],
        .raeumtAuf: [.red: .violet, .gold: .ultra, .grey: .lilac],
        .startet: [.gold: .ultra],
        .surft: [.blue: .violet, .sky: .ultra, .white: .lilac],
        .recherchiert: [.blue: .violet, .green: .ultra],
        .delegiert: [.body: .ultra],
        .browst: [.sky: .ultra, .blue: .ultra, .grey: .ultra],
        .steuert: [.dark: .violet, .red: .ultra, .gold: .ultra],
        .iphone: [.sky: .violet, .blue: .lilac, .purple: .ultra],
        .post: [.red: .ultra, .line: .ultra],
        .musik: [.sky: .ultra, .pink: .lilac],
        .malt: [.red: .ultra, .gold: .pink, .green: .lilac, .blue: .violet],
        .termine: [.red: .ultra],
        .daten: [.sky: .lilac, .gold: .ultra, .green: .pink],
        .werkzeug: [.red: .ultra, .dark: .violet],
        .lernt: [.blue: .violet, .gold: .ultra, .sky: .lilac],
        .geduldig: [.gold: .ultra],
        .verdichtet: [.dark: .ultra, .paper: .lilac],
        .dauert: [.purple: .ultra, .pink: .lilac],
        .schwitzt: [.sky: .lilac, .grey: .ultra],
        .antwortet: [.blue: .ultra],
        .hakt: [.steel: .violet, .green: .ultra],
        .zeigt: [.gold: .ultra, .sky: .lilac, .green: .violet],
        .fotografiert: [.red: .ultra, .sky: .lilac],
        .kopiert: [.sky: .ultra],
        .prueft: [.red: .ultra, .wood: .violet],
        .trainiert: [.blue: .ultra, .gold: .lilac],
        .forscht: [.blue: .violet, .pink: .ultra, .green: .lilac, .gold: .lilac],
        .merkt: [.gold: .ultra, .pink: .lilac, .sky: .pink],
        // Claude braucht dich
        .fragt: [.body: .ultra],
        .darfIch: [.wood: .ultra],
        .planDa: [.blue: .violet, .sky: .ultra],
        .ungeduldig: [.white: .lilac, .red: .ultra],
        .huhu: [.gold: .ultra],
        // Ergebnis
        .losGehts: [.gold: .ultra],
        .klingelt: [.gold: .ultra],
        .fertig: [.red: .ultra, .sky: .lilac, .green: .violet, .purple: .ultra],
        .geschafft: [.pink: .ultra, .sky: .lilac, .wood: .ultra],
        .hoppla: [.gold: .ultra],
        .fehler: [.gold: .ultra],
        .offline: [.gold: .ultra],
        .anmelden: [.gold: .ultra],
        // Freizeit
        .hallo: [.gold: .ultra],
        .tschuess: [.wood: .ultra, .gold: .lilac],
        .spaziert: [.green: .ultra, .gold: .lilac],
        .kaffee: [.wood: .ultra, .grey: .lilac],
        .jongliert: [.red: .ultra, .sky: .lilac, .gold: .pink],
        .angelt: [.blue: .violet, .sky: .ultra, .red: .lilac],
        .tanzt: [.sky: .ultra, .gold: .lilac, .green: .violet],
        .gaehnt: [.sky: .lilac],
        .schlaeft: [.sky: .ultra, .gold: .lilac],
        .gekitzelt: [.red: .ultra, .pink: .lilac],
    ]
}

/// Wie wild es in der Ultracode-Welt zugeht. Sie hat eine eigene Uhr, die mit der Zahl der Agents schneller läuft; so werden
/// die Wellen fließend schneller, statt bei jedem neuen Agent zu springen.
struct Weather {
    /// 0 = ruhig, 1 = voller Sturm
    private(set) var power: CGFloat = 0
    private(set) var clock = 0.0
    private var last: Double?

    static let full = 14.0      // so viele Agents lässt ein Workflow höchstens gleichzeitig laufen: volle Stärke
    static func power(agents n: Int) -> CGFloat { CGFloat(min(1, Double(max(0, n)) / full)) }
    static func speed(_ p: CGFloat) -> Double { 1 + 6 * Double(p) }

    init() {}
    /// Fester Zustand für Testbilder.
    init(power: CGFloat, clock: Double) { self.power = power; self.clock = clock }

    mutating func advance(to now: Double, agents: Int) {
        let dt = min(max(0, now - (last ?? now)), 0.5), goal = Self.power(agents: agents)
        last = now
        // Zieht zügig auf und beruhigt sich langsamer.
        power += (goal - power) * CGFloat(1 - exp(-dt / (goal > power ? 1.2 : 2.5)))
        if abs(goal - power) < 0.004 { power = goal }
        clock += dt * Self.speed(power)
    }

    /// Sekunden bis zum nächsten nötigen Bild; nil = bei Ruhe reicht das Tempo des Tierchens.
    func nextFrame(agents: Int) -> Double? { power > 0 || agents > 0 ? 1 / Double(12 + 12 * power) : nil }
}

/// Die Welt hinter dem Tierchen, solange Ultracode an ist: lila Wellen mit leuchtendem Kamm, Funken und Blitze.
/// Ohne Agents dunkel und ruhig; je mehr gerade arbeiten, desto heller, schneller und unruhiger.
/// Hinter Text bleibt sie immer dunkel genug, dass er gut lesbar ist.
enum UltraWorld {
    /// Ein Kästchen ist so groß wie ein Pixel des Tierchens in der großen Leiste.
    private static let u: CGFloat = 1.5

    /// Fester "Zufall" zwischen 0 und 1.
    private static func hash(_ i: Int, _ salt: Int) -> CGFloat {
        var v = UInt64(truncatingIfNeeded: i &* 73_856_093 ^ salt &* 19_349_663) &+ 0x9E37_79B9_7F4A_7C15
        v = (v ^ (v >> 30)) &* 0xBF58_476D_1CE4_E5B9
        v = (v ^ (v >> 27)) &* 0x94D0_49BB_1331_11EB
        return CGFloat((v ^ (v >> 31)) % 10_000) / 10_000
    }

    /// Eine Dreieckswelle: Länge und Höhe in Kästchen, `drift` = Kästchen pro Sekunde nach links.
    private struct Wave { var length, height, shift, drift: CGFloat }
    private static let far = [Wave(length: 46, height: 7, shift: 9, drift: 0.8), Wave(length: 19, height: 3.5, shift: 4, drift: -0.5)]
    private static let near = [Wave(length: 31, height: 3.2, shift: 20, drift: -1.4), Wave(length: 13, height: 1.8, shift: 3, drift: 1)]

    /// Der weiche Schein um das Tierchen ändert sich nie: einmal malen und als Bild behalten.
    private struct Key: Hashable { var w, h, home: CGFloat; var hot: Bool }
    private static var glows: [Key: CGImage] = [:]
    private static func glow(_ k: Key) -> CGImage? {
        if let done = glows[k] { return done }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: Int((k.w * 2).rounded(.up)), height: Int((k.h * 2).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: 2, y: 2)
        let colors = k.hot ? [RGB(0x8A33FF).cg(0.75), RGB(0x6420DC).cg(0.62), RGB(0x5A1CD0).cg(0.55)] : [RGB(0x6A25D8).cg(0.5), RGB(0x4A189E).cg(0.26), RGB(0x2A0C60).cg(0.22)]
        let center = CGPoint(x: k.home, y: 0)
        c.drawRadialGradient(CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 0.35, 1])!,
                             startCenter: center, startRadius: 0, endCenter: center, endRadius: k.hot ? 300 : 230, options: [.drawsAfterEndLocation])
        if glows.count > 12 { glows = [:] }
        glows[k] = c.makeImage()
        return glows[k]
    }

    /// `home`: Mitte des Tierchens; von dort geht das Leuchten aus. `texts`: Bereiche (von x bis x), in denen etwas zu lesen ist;
    /// dort bleibt alles Helle gedämpft und kein Blitz schlägt ein. `fade`: so breit laufen der linke und der rechte Rand in Schwarz aus.
    static func draw(_ c: CGContext, _ b: CGRect, _ sky: Weather, look: Look, home: CGFloat, texts: [ClosedRange<CGFloat>] = [], alpha: CGFloat = 1, fade: CGFloat = 0) {
        guard alpha > 0 else { return }
        let snap = look.pixelated, h = b.height / u, w = b.width / u, from = home - b.minX, t = sky.clock, p = sky.power
        c.saveGState()
        c.setAlpha(alpha)
        c.clip(to: b)
        c.translateBy(x: b.minX, y: b.minY)
        func readable(_ x: CGFloat) -> Bool { !texts.contains { $0.contains(b.minX + x) } }
        /// 0 hinter Text, 1 im Freien, dazwischen ein weicher Übergang.
        func open(_ x: CGFloat) -> CGFloat {
            texts.reduce(1) { min($0, max(0, min(1, max($1.lowerBound - b.minX - x, x + b.minX - $1.upperBound) / 14))) }
        }

        // Blitze: ab und zu einer, im Sturm mehrere Quellen und doppelt so groß. Nur dort, wo nichts steht.
        struct Strike { var x, y, size, light: CGFloat }
        var strikes: [Strike] = [], flash: CGFloat = 0
        for track in 0..<3 {
            let strong = track == 0 ? 1 : max(0, min(1, (p - 0.25 * CGFloat(track)) * 5))
            guard strong > 0 else { continue }
            let every = 6.5 + 1.7 * Double(track), at = t + Double(track) * 2.6, n = Int(at / every), since = (at - Double(n) * every) / Weather.speed(p)
            guard since < 0.5 else { continue }
            let size: CGFloat = p > 0.45 && (n + track) % 2 == 0 ? 2 : 1, wide = 5 * u * size
            let spots = stride(from: CGFloat(58), to: b.width - wide - 2, by: 7.5).filter { readable($0 - 3) && readable($0 + wide / 2) && readable($0 + wide + 3) }
            guard !spots.isEmpty else { continue }
            let x = (spots[Int(hash(n, 7 + track) * CGFloat(spots.count))] / u).rounded() * u, y = size == 2 ? 2 * u : (1 + hash(n, 8 + track) * 4).rounded() * u
            strikes.append(Strike(x: x, y: y, size: size, light: strong * (since < 0.12 || (since > 0.24 && since < 0.38) ? 0.9 : 0.35)))
            if track == 0 { flash = CGFloat(max(0, 1 - since / 0.4)) * p }
        }

        // Schein: ruhig, dazu mit der Kraft des Sturms ein heller, der flackert und bei Blitzen aufleuchtet
        let flicker = 1 + 0.12 * CGFloat(sin(t * 1.1) * sin(t * 0.43))
        for (hot, k) in [(false, 1), (true, p * 0.85 * flicker + 0.15 * flash)] as [(Bool, CGFloat)] where k > 0 {
            guard let image = glow(Key(w: b.width, h: b.height, home: from, hot: hot)) else { continue }
            c.saveGState()
            c.setAlpha(alpha * min(1, k))
            c.translateBy(x: 0, y: b.height); c.scaleBy(x: 1, y: -1)
            c.draw(image, in: CGRect(origin: .zero, size: b.size))
            c.restoreGState()
        }

        // Zwei Wellenzüge; im Sturm höher und mit kurzen, schnellen Kabbelwellen
        let step: CGFloat = snap ? 1 : 0.5, columns = Int((w / step).rounded(.up))
        func surface(_ waves: [Wave], base: CGFloat, swell: CGFloat, chop: CGFloat) -> [CGRect] {
            let moving = (waves.map { Wave(length: $0.length, height: $0.height * swell, shift: $0.shift, drift: $0.drift) } + (chop > 0.05 ? [Wave(length: 8, height: chop, shift: 1, drift: -2.6)] : []))
                .map { wave in (wave.length, wave.height, CGFloat((Double(wave.shift) + Double(wave.drift) * t).truncatingRemainder(dividingBy: Double(wave.length))) + wave.length) }
            return (0..<columns).map { i in
                let x = CGFloat(i) * step
                var top = h - base
                for (length, height, shift) in moving {
                    let k = ((x + shift) / length).truncatingRemainder(dividingBy: 1)
                    top -= height * (1 - abs(2 * k - 1))
                }
                if snap { top = top.rounded() }
                return CGRect(x: x * u, y: top * u, width: step * u, height: b.height - top * u)
            }
        }
        c.setFillColor(RGB(0x3F1690).mix(RGB(0x6A1FE6), p).cg(0.65 + 0.2 * p))
        c.fill(surface(far, base: 1, swell: 1 + 0.45 * p, chop: 0))
        let front = surface(near, base: 0, swell: 1 + 0.8 * p, chop: 2.4 * p)
        c.setFillColor(RGB(0x4A1BA6).mix(RGB(0x6E1FF2), p).cg(0.8 + 0.1 * p))
        c.fill(front)

        // Im Freien darf es im Sturm noch heller werden.
        if p > 0.02 {
            for r in front {
                let k = open(r.minX)
                if k > 0 { c.setFillColor(RGB(0xA44BFF).cg(0.55 * p * k)); c.fill(r) }
            }
        }

        // Leuchtender Kamm; Lichtpulse laufen vom Tierchen aus darüber, im Sturm mehrere hintereinander.
        let tail: CGFloat = 51, way = max(from, b.width - from) + 60
        let pulses = (0..<3).compactMap { i -> (CGFloat, CGFloat)? in
            let strong = i == 0 ? 1 : max(0, min(1, p * 4 - CGFloat(i)))
            return strong > 0 ? (CGFloat((t * 0.2 * (1 - 0.45 * Double(p)) + Double(i) / 3).truncatingRemainder(dividingBy: 1)) * way, strong) : nil
        }
        var calm: [CGRect] = []
        for r in front {
            let line = CGRect(x: r.minX, y: r.minY, width: r.width, height: u), away = abs(r.minX - from)
            calm.append(line)
            var light: CGFloat = 0
            for (at, strong) in pulses where at - away >= 0 && at - away < tail { light = max(light, strong * (1 - (at - away) / tail)) }
            let free = open(r.minX), k = max(light * (0.5 - 0.3 * p + (0.5 + 0.3 * p) * free), (0.35 + 0.6 * p) * p * free)
            guard k > 0 else { continue }
            c.setFillColor(RGB(0xB061FF).mix(RGB(0xF0E2FF), light * 0.7 * free).cg(k))
            c.fill(line)
        }
        c.setFillColor(RGB(0xB061FF).cg(0.4 - 0.22 * p)); c.fill(calm)      // hinter Schrift im Sturm zurückhaltender

        // Funken steigen auf, im Sturm immer mehr davon
        let sparks = Int(b.width / 9), dense = 0.38 + 0.62 * p
        for i in 0..<sparks {
            let seen = min(1, (dense - hash(i, 5)) * 10)
            guard seen > 0 else { continue }
            let life = 4.5 + Double(hash(i, 1)) * 4, turn = t / life + Double(hash(i, 2)), round = Int(turn), k = CGFloat(turn - Double(round))
            var x = (CGFloat(i) + hash(i, round &+ 3)) * w / CGFloat(sparks), y = h * (1 - k * 1.05)
            if snap { x = x.rounded(); y = y.rounded() }
            let free = open(x * u)
            c.setFillColor(RGB(i % 3 == 0 ? 0xE2D0FF : 0xB061FF).cg(seen * (0.35 + (0.5 + 0.15 * p) * free) * min(1, k * 5) * min(1, (1 - k) * 2)))
            c.fill(CGRect(x: x * u, y: y * u, width: u, height: u * (p > 0.5 && i % 4 == 0 ? 2 : 1)))
        }

        for s in strikes {
            c.setFillColor(RGB(0xD2AEFF).mix(RGB(0xFFFFFF), p * 0.7).cg(s.light))
            let q = u * s.size
            for (j, row) in Stage.boltRows.enumerated() { for (i, ch) in row.enumerated() where ch == "X" { c.fill(CGRect(x: s.x + CGFloat(i) * q, y: s.y + CGFloat(j) * q, width: q, height: q)) } }
        }

        // An beiden Rändern läuft alles kurz in Schwarz aus. Das Tierchen kommt erst danach darüber und bleibt ganz.
        if fade > 0 {
            let dark = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [RGB(0).cg(), RGB(0).cg(0.62), RGB(0).cg(0.2), RGB(0).cg(0)] as CFArray, locations: [0, 0.35, 0.7, 1])!
            c.drawLinearGradient(dark, start: .zero, end: CGPoint(x: fade, y: 0), options: [])
            c.drawLinearGradient(dark, start: CGPoint(x: b.width, y: 0), end: CGPoint(x: b.width - fade, y: 0), options: [])
        }
        c.restoreGState()
    }
}
