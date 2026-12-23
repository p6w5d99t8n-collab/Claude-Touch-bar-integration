import Cocoa

// Die Wiese: Sie wächst mit dem Kontext. Die anderen Welten stehen in Worlds.swift.

/// Was hinter dem Tier zu sehen ist, solange Ultracode aus ist.
enum World: String, CaseIterable {
    case schwarz, wiese, winter, wasser, weltraum, stadt
}

/// Wie voll eine Welt gerade ist. Sie füllt sich gemächlich; wird der Chat zusammengefasst, ist sie schnell wieder leer.
struct Growth {
    /// 0 = leer, 1 = so voll, wie es geht; bei der Wiese von kahl bis in voller Blüte
    private(set) var part: CGFloat = 0
    private(set) var clock = 0.0
    private var last: Double?

    init() {}
    /// Fester Zustand für Testbilder.
    init(part: CGFloat, clock: Double) { self.part = part; self.clock = clock }

    /// Ganz voll ist sie dort, wo Claude Code den Chat von selbst zusammenfasst, sonst am Ende des Kontexts.
    static func part(used: Int?, size: Int?, compact: Int?) -> CGFloat {
        guard let used, let end = compact.flatMap({ $0 > 0 ? $0 : nil }) ?? size, end > 0 else { return 0 }
        return CGFloat(max(0, min(1, Double(used) / Double(end))))
    }

    mutating func advance(to now: Double, goal: CGFloat) {
        let dt = min(max(0, now - (last ?? now)), 0.5)
        last = now
        clock += dt
        part += (goal - part) * CGFloat(1 - exp(-dt / (goal > part ? 1.6 : 0.6)))
        if abs(goal - part) < 0.003 { part = goal }
    }
    /// Eigene Bilder nur, solange sie wächst oder gemäht wird; sonst weht der Wind im Tempo des Tiers.
    func nextFrame(goal: CGFloat) -> Double? { part == goal ? nil : 1 / 15 }
}

/// Was alle Welten brauchen.
enum Backdrop {
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    /// 0 in einem der Bereiche, 1 ab 14 pt Abstand.
    static func away(_ x: CGFloat, _ from: [ClosedRange<CGFloat>]) -> CGFloat { from.reduce(1) { min($0, max(0, min(1, max($1.lowerBound - x, x - $1.upperBound) / 14))) } }

    /// Das breiteste freie Stück ohne Text und Tier, in Kästchen.
    static func room(_ b: CGRect, home: CGRect, busy: [ClosedRange<CGFloat>]) -> (CGFloat, CGFloat) {
        let u = b.height / 20
        func empty(_ i: Int) -> Bool { let x = b.minX + (CGFloat(i) + 0.5) * u; return away(x, busy) >= 0.9 && (x < home.minX || x > home.maxX) }
        let widest = (0..<Int((b.width / u).rounded(.up))).split { !empty($0) }.max { $0.count < $1.count }
        return widest.map { (CGFloat($0.first!), CGFloat($0.last!)) } ?? (0, 0)
    }

    /// Links und rechts läuft das Bild in Schwarz aus.
    static func edges(_ c: CGContext, width: CGFloat, fade: CGFloat) {
        guard fade > 0 else { return }
        let dark = CGGradient(colorsSpace: space, colors: [RGB(0).cg(), RGB(0).cg(0.62), RGB(0).cg(0.2), RGB(0).cg(0)] as CFArray, locations: [0, 0.35, 0.7, 1])!
        c.drawLinearGradient(dark, start: .zero, end: CGPoint(x: fade, y: 0), options: [])
        c.drawLinearGradient(dark, start: CGPoint(x: width, y: 0), end: CGPoint(x: width - fade, y: 0), options: [])
    }
}

enum Meadow {
    /// Fester "Zufall" zwischen 0 und 1: Jeder Halm behält seine Höhe, Farbe und Reihenfolge.
    static func hash(_ i: Int, _ salt: Int) -> CGFloat {
        var v = UInt64(truncatingIfNeeded: i &* 83_492_791 ^ salt &* 19_349_663) &+ 0x9E37_79B9_7F4A_7C15
        v = (v ^ (v >> 30)) &* 0xBF58_476D_1CE4_E5B9
        v = (v ^ (v >> 27)) &* 0x94D0_49BB_1331_11EB
        return CGFloat((v ^ (v >> 31)) % 10_000) / 10_000
    }

    private static let steps = 4        // so viele Helligkeiten zwischen "hinter Schrift" und "im Freien"
    /// Von hinten nach vorn: hinter Schrift, im Freien.
    private static let greens: [(RGB, RGB)] = [(RGB(0x0E2813), RGB(0x163E1D)), (RGB(0x143519), RGB(0x21622A)), (RGB(0x173D1C), RGB(0x327C36)), (RGB(0x1B4620), RGB(0x4E9340)), (RGB(0x20502A), RGB(0x77A854))]
    private static let petals = [RGB(0xFFFFFF), RGB(0xFF6A5A), RGB(0xFFD04A), RGB(0xFF9CC6), RGB(0xA9C4FF)]

    /// Höhe der Wiese an Stelle `i`, in Kästchen; das unterste ist der Boden. Halme kommen nacheinander, und jeder wächst dann noch weiter.
    static func height(_ i: Int, _ part: CGFloat, back: Bool = false) -> CGFloat {
        let birth = hash(i, back ? 11 : 1) * 0.55 - 0.12, age = min(1, max(0, (part - birth) * 7))
        guard age > 0 else { return 0 }
        let patch = 0.8 + 0.2 * sin(CGFloat(i) * 0.17 + (back ? 2 : 0)) * sin(CGFloat(i) * 0.061 + 1)
        return 1 + (back ? 15 : 12) * pow(part, 0.65) * (0.4 + 0.6 * hash(i, back ? 12 : 2)) * patch * age
    }

    /// `home`: Hier steht das Tier, davor flattert nichts. `texts`: Bereiche, in denen etwas zu lesen ist; dort ist das Gras dunkel, und es blüht nichts. `calm`: Hier ist das Gras hell, aber auch hier blüht und flattert nichts. `fade`: So breit laufen die Ränder in Schwarz aus.
    static func draw(_ c: CGContext, _ b: CGRect, _ growth: Growth, look: Look, home: CGRect = .null, texts: [ClosedRange<CGFloat>] = [], calm: [ClosedRange<CGFloat>] = [], alpha: CGFloat = 1, fade: CGFloat = 0) {
        guard alpha > 0 else { return }
        let u = b.height / 20, w = Int((b.width / u).rounded(.up)), t = growth.clock, p = growth.part, snap = look.pixelated
        func away(_ x: CGFloat, _ from: [ClosedRange<CGFloat>]) -> CGFloat { Backdrop.away(x + b.minX, from) }
        func open(_ x: CGFloat) -> CGFloat { away(x, texts) }
        let busy = texts + calm
        /// Böen laufen als Welle durch die Wiese; -1…1.
        func wind(_ x: CGFloat) -> CGFloat { CGFloat(sin(t * 1.5 - Double(x) * 0.09) * 0.7 + sin(t * 0.63 - Double(x) * 0.031) * 0.5) }
        c.saveGState()
        defer { c.restoreGState() }
        c.setAlpha(alpha)
        c.clip(to: b)
        c.translateBy(x: b.minX, y: b.minY)
        c.scaleBy(x: u, y: u)

        // Ein wenig Schimmer über dem Boden, damit die Halme nicht im Schwarzen stehen
        c.drawLinearGradient(CGGradient(colorsSpace: Backdrop.space, colors: [RGB(0x1F6B2E).cg(0.1 + 0.3 * p), RGB(0x1F6B2E).cg(0)] as CFArray, locations: [0, 1])!, start: CGPoint(x: 0, y: 20), end: CGPoint(x: 0, y: 14 - 9 * p), options: [])

        // Halme nach Farbe sammeln: So sind es ein paar Füllungen statt Hunderter.
        var rects = [[CGRect]](repeating: [], count: greens.count * steps), blades = [[CGMutablePath]](repeating: [], count: greens.count * steps)
        for back in [true, false] {
            for i in 0..<w {
                let x = CGFloat(i), h = height(i, p, back: back), free = Int((open((x + 0.5) * u) * CGFloat(steps - 1)).rounded())
                let tone = back ? 0 : 1 + Int(hash(i, 3) * 3), lean = wind(x) * min(1, h / 9)
                guard h > 0 else { continue }
                if snap {
                    // Unten gerade, oben neigt sich der Halm um ein Kästchen, hohe bei Böen um zwei.
                    let n = h.rounded(), bend = lean.rounded(), top = max(1, (n * 0.4).rounded()), tip = abs(lean) > 0.85 && n > 7 ? bend * 2 : bend
                    rects[tone * steps + free].append(CGRect(x: x, y: 20 - n + top, width: 1, height: n - top))
                    if top > 1 { rects[tone * steps + free].append(CGRect(x: x + bend, y: 21 - n, width: 1, height: top - 1)) }
                    rects[(back ? 0 : min(greens.count - 1, tone + 1)) * steps + free].append(CGRect(x: x + tip, y: 20 - n, width: 1, height: 1))
                } else {
                    // Kleine Gruppen: Ein einziger Pfad mit Hunderten Halmen zeichnet sich um ein Vielfaches langsamer.
                    if (blades[tone * steps + free].last?.boundingBoxOfPath.width ?? 99) > 12 { blades[tone * steps + free].append(CGMutablePath()) }
                    let path = blades[tone * steps + free].last!, end = CGPoint(x: x + 0.5 + lean * 2.4, y: 20 - h)
                    path.move(to: CGPoint(x: x - 0.35, y: 20))
                    path.addQuadCurve(to: end, control: CGPoint(x: x - 0.1, y: 20 - h * 0.6))
                    path.addQuadCurve(to: CGPoint(x: x + 1.35, y: 20), control: CGPoint(x: x + 1.1, y: 20 - h * 0.6))
                    path.closeSubpath()
                }
            }
        }
        // Der Boden, aus dem alles wächst
        for i in 0..<w { rects[steps + Int((open((CGFloat(i) + 0.5) * u) * CGFloat(steps - 1)).rounded())].append(CGRect(x: CGFloat(i), y: 19, width: 1, height: 1)) }
        for (k, (dark, light)) in greens.enumerated() {
            for s in 0..<steps where !rects[k * steps + s].isEmpty || !blades[k * steps + s].isEmpty {
                c.setFillColor(dark.mix(light, CGFloat(s) / CGFloat(steps - 1)).cg())
                c.fill(rects[k * steps + s])
                for path in blades[k * steps + s] { c.addPath(path); c.fillPath() }
            }
        }

        // Blumen: ab einem Viertel die ersten, jede erst Knospe, dann offen
        for n in 0..<(w / 9) {
            let at = n * 9 + 2 + Int(hash(n, 21) * 6), birth = 0.22 + 0.7 * hash(n, 22), x = CGFloat(at)
            guard p > birth, away((x + 0.5) * u, busy) > 0.75, x > 2, x < CGFloat(w) - 3 else { continue }
            let grown = min(1, (p - birth) * 6), tall = min(16, (max(height(at, p), 3) + 1.5 + 3 * hash(n, 23)) * (0.6 + 0.4 * grown))
            var top = 20 - tall, lean = wind(x) * min(1, tall / 9)
            if snap { top = top.rounded(); lean = lean.rounded() }
            c.setFillColor(greens[2].1.cg())
            c.fill(CGRect(x: x + (snap ? 0 : 0.2), y: top + 1, width: snap ? 1 : 0.6, height: 19 - top))
            let ink = petals[Int(hash(n, 24) * CGFloat(petals.count))], heart = ink.r > 0.99 && ink.g > 0.8 && ink.b < 0.5 ? RGB(0xE08A2E) : RGB(0xFFC83D)
            c.setFillColor(ink.cg())
            if grown < 0.5 { c.fill(CGRect(x: x + lean, y: top, width: 1, height: 1)); continue }
            if snap {
                c.fill([CGRect(x: x + lean - 1, y: top, width: 3, height: 1), CGRect(x: x + lean, y: top - 1, width: 1, height: 3)])
                c.setFillColor(heart.cg()); c.fill(CGRect(x: x + lean, y: top, width: 1, height: 1))
            } else {
                let m = CGPoint(x: x + 0.5 + lean, y: top + 0.5)
                for k in 0..<5 { let a = Double(k) * 2 * .pi / 5 - .pi / 2; c.fillEllipse(in: CGRect(x: m.x + 1.05 * CGFloat(cos(a)) - 0.8, y: m.y + 1.05 * CGFloat(sin(a)) - 0.8, width: 1.6, height: 1.6)) }
                c.setFillColor(heart.cg()); c.fillEllipse(in: CGRect(x: m.x - 0.7, y: m.y - 0.7, width: 1.4, height: 1.4))
            }
        }

        // Schmetterlinge ab der Hälfte, wo zwischen den Texten Platz ist
        let room = busy.isEmpty ? (0, 0) : Backdrop.room(b, home: home, busy: busy), from = room.0 + 4, wide = room.1 - 4 - from
        for (k, (start, ink)) in [(0.45, RGB(0xFFE066)), (0.8, RGB(0x9CC8FF))].enumerated() where p > start && wide > 16 {
            let s = t * 0.35 + Double(k) * 2.4
            var x = from + wide * CGFloat(0.5 + 0.5 * sin(s)), y = 5 + 2.6 * CGFloat(sin(s * 3.1)) + CGFloat(k)
            if snap { x = x.rounded(); y = y.rounded() }
            c.setFillColor(ink.cg())
            let folded = Int(t * 6 + Double(k)) % 2 == 0
            c.fill(folded ? [CGRect(x: x - 1, y: y - 1, width: 1, height: 2), CGRect(x: x + 1, y: y - 1, width: 1, height: 2)] : [CGRect(x: x - 2, y: y - 1, width: 2, height: 2), CGRect(x: x + 1, y: y - 1, width: 2, height: 2), CGRect(x: x - 1, y: y + 1, width: 1, height: 1), CGRect(x: x + 1, y: y + 1, width: 1, height: 1)])
            c.setFillColor(RGB(0x3A2A1C).cg()); c.fill(CGRect(x: x, y: y - 1, width: 1, height: 3))
        }

        Backdrop.edges(c, width: b.width / u, fade: fade / u)
    }

    /// Ein paar kurze Halme vor den Füßen: So steht das Tier in der Wiese statt davor.
    static func front(_ c: CGContext, _ b: CGRect, _ growth: Growth, look: Look, alpha: CGFloat = 1) {
        guard growth.part > 0.12, alpha > 0, look != .retro else { return }
        let u = b.height / 20, w = Int(b.width / u)
        c.saveGState()
        c.setAlpha(alpha)
        for i in 2..<max(3, w - 2) where hash(i, 31) < 0.12 + 0.3 * growth.part {
            let h = (1 + 2.4 * growth.part * hash(i, 32)).rounded()
            c.setFillColor(greens[3 + i % 2].1.cg())
            c.fill(CGRect(x: b.minX + CGFloat(i) * u, y: b.maxY - h * u, width: u, height: h * u))
        }
        c.restoreGState()
    }
}
