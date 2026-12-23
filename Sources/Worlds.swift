import Cocoa

// Winter, Unterwasser, Weltraum und Stadt bei Nacht. Wie die Wiese füllen sie sich mit dem Kontext: der Schnee liegt höher, es kommen
// Fische, Sterne oder Lichter dazu. Plant Claude nur, liegt stattdessen ein Bauplan dahinter.

/// Die Fläche, auf der eine Welt entsteht. Gemalt wird in Kästchen, 20 sind es von oben nach unten.
private struct Plot {
    let c: CGContext, u: CGFloat, left: CGFloat, w: Int, t: Double, p: CGFloat, snap: Bool
    /// Hinter `texts` bleibt es dunkel, hinter `calm` nur ruhig: Dort steht heller Text mit einem dunklen Rand.
    let texts: [ClosedRange<CGFloat>], calm: [ClosedRange<CGFloat>]
    /// Das breiteste freie Stück, für alles, was nur einmal vorkommt.
    let room: (from: CGFloat, to: CGFloat)
    var wide: CGFloat { room.to - room.from }

    private func at(_ x: CGFloat) -> CGFloat { left + (x + 0.5) * u }
    /// 0 hinter Text, der dunkel stehen muss, 1 daneben.
    func open(_ x: CGFloat) -> CGFloat { Backdrop.away(at(x), texts) }
    /// 0 hinter jedem Text, 1 im Freien.
    func free(_ x: CGFloat) -> CGFloat { min(open(x), Backdrop.away(at(x), calm)) }

    /// So weit ist etwas schon da, das erst ab `birth` auftaucht.
    func grown(_ birth: CGFloat, _ pace: CGFloat = 6) -> CGFloat { max(0, min(1, (p - birth) * pace)) }
    func whole(_ v: CGFloat) -> CGFloat { snap ? v.rounded() : v }

    func fill(_ k: RGB, _ r: [CGRect], _ alpha: CGFloat = 1) {
        guard !r.isEmpty, alpha > 0 else { return }
        c.setFillColor(k.cg(alpha))
        c.fill(r)
    }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
    /// Ein Pünktchen: eckig in den Pixel-Stilen, sonst rund.
    func dot(_ x: CGFloat, _ y: CGFloat, _ k: RGB, _ alpha: CGFloat = 1, size: CGFloat = 1) {
        c.setFillColor(k.cg(alpha))
        let r = CGRect(x: whole(x), y: whole(y), width: size, height: size)
        if snap { c.fill(r) } else { c.fillEllipse(in: r) }
    }

    private static let steps = 8
    /// Eine Schicht über die ganze Breite, in jeder Spalte von `top` bis `down`. Hinter dunkel zu haltendem Text in `dark`.
    func layer(_ dark: RGB, _ light: RGB, down: (CGFloat) -> CGFloat = { _ in 20 }, _ top: (Int) -> CGFloat) {
        var out = [[CGRect]](repeating: [], count: Self.steps)
        for i in 0..<w {
            let x = CGFloat(i), y = whole(top(i)), end = whole(down(y)), s = texts.isEmpty ? Self.steps - 1 : Int((open(x) * CGFloat(Self.steps - 1)).rounded())
            guard end > y else { continue }
            // Gleich hohe Nachbarn werden ein Stück: weniger zu malen und keine Fugen.
            if let l = out[s].last, l.maxX == x, l.minY == y, l.maxY == end { out[s][out[s].count - 1].size.width += 1 } else { out[s].append(CGRect(x: x, y: y, width: 1, height: end - y)) }
        }
        c.setShouldAntialias(false)
        for (s, r) in out.enumerated() { fill(dark.mix(light, CGFloat(s) / CGFloat(Self.steps - 1)), r) }
        c.setShouldAntialias(true)
    }

    /// Farbverlauf über die ganze Höhe; in den Pixel-Stilen in Stufen.
    func sky(_ top: RGB, _ bottom: RGB, bands: Int = 5) {
        let width = CGFloat(w), all = CGFloat(bands)
        if snap { for i in 0..<bands { fill(top.mix(bottom, CGFloat(i) / (all - 1)), [box(0, CGFloat(i) * 20 / all, width, 20 / all)]) } }
        else { c.drawLinearGradient(CGGradient(colorsSpace: Backdrop.space, colors: [top.cg(), bottom.cg()] as CFArray, locations: [0, 1])!, start: .zero, end: CGPoint(x: 0, y: 20), options: []) }
    }

    /// Ein kleines Bild aus Zeichen. `dim`: So viel davon verschwindet im Hintergrund `back`.
    func art(_ rows: [String], _ x: CGFloat, _ y: CGFloat, _ inks: [Character: RGB], flip: Bool = false, back: RGB = RGB(0), dim: (CGFloat) -> CGFloat = { _ in 0 }) {
        let x = whole(x), y = whole(y)
        for (j, row) in rows.enumerated() {
            for (i, ch) in (flip ? String(row.reversed()) : row).enumerated() {
                guard let k = inks[ch] else { continue }
                let at = x + CGFloat(i)
                c.setFillColor(k.mix(back, dim(at)).cg())
                c.fill(CGRect(x: at, y: y + CGFloat(j), width: 1, height: 1))
            }
        }
    }
    /// Hinter Text verblasst alles, was dort Unruhe stiften würde, und noch mehr, wo es dunkel bleiben muss.
    func faint(_ most: CGFloat) -> (CGFloat) -> CGFloat { { most * (1 - free($0)) + 0.75 * (1 - most) * (1 - open($0)) } }
    /// Dasselbe für Pünktchen: Von ihnen bleibt hinter Text nur `least` übrig.
    func glimmer(_ x: CGFloat, _ least: CGFloat) -> CGFloat { (least + (1 - least) * free(x)) * (0.4 + 0.6 * open(x)) }
}

enum Scenery {
    private static func hash(_ i: Int, _ salt: Int) -> CGFloat { Meadow.hash(i, salt) }
    /// Sanfte Hügel, etwa -1…1.
    private static func hill(_ i: Int, _ a: Double, _ b: Double) -> CGFloat { CGFloat(sin(Double(i) * 0.033 + a) * 0.6 + sin(Double(i) * 0.089 + b) * 0.4) }

    /// Alles, was hinter dem Tier liegt. Bedeutung der Bereiche wie bei `Meadow.draw`.
    static func draw(_ world: World, _ c: CGContext, _ b: CGRect, _ growth: Growth, look: Look, home: CGRect = .null, texts: [ClosedRange<CGFloat>] = [], calm: [ClosedRange<CGFloat>] = [], alpha: CGFloat = 1, fade: CGFloat = 0) {
        if world == .wiese { Meadow.draw(c, b, growth, look: look, home: home, texts: texts, calm: calm, alpha: alpha, fade: fade); return }
        guard world != .schwarz else { return }
        plot(c, b, growth, look, home, texts, calm, alpha, fade) {
            switch world {
            case .winter: winter($0)
            case .wasser: water($0)
            case .weltraum: space($0)
            default: city($0)
            }
        }
    }

    private static func plot(_ c: CGContext, _ b: CGRect, _ growth: Growth, _ look: Look, _ home: CGRect, _ texts: [ClosedRange<CGFloat>], _ calm: [ClosedRange<CGFloat>], _ alpha: CGFloat, _ fade: CGFloat, _ paint: (Plot) -> Void) {
        guard alpha > 0 else { return }
        let u = b.height / 20, busy = texts + calm
        c.saveGState()
        defer { c.restoreGState() }
        c.setAlpha(alpha)
        c.clip(to: b)
        c.translateBy(x: b.minX, y: b.minY)
        c.scaleBy(x: u, y: u)
        // Erst zusammen fertig malen, dann einblenden: Sonst scheinen die Schichten durcheinander durch.
        if alpha < 1 { c.beginTransparencyLayer(auxiliaryInfo: nil) }
        let room = busy.isEmpty ? (0, 0) : Backdrop.room(b, home: home, busy: busy)
        paint(Plot(c: c, u: u, left: b.minX, w: Int((b.width / u).rounded(.up)), t: growth.clock, p: growth.part, snap: look.pixelated, texts: texts, calm: calm, room: (room.0 + 1, room.1 - 1)))
        if alpha < 1 { c.endTransparencyLayer() }
        Backdrop.edges(c, width: b.width / u, fade: fade / u)
    }

    /// Was vor den Füßen liegt. So steht das Tier in der Welt statt davor.
    static func front(_ world: World, _ c: CGContext, _ b: CGRect, _ growth: Growth, look: Look, alpha: CGFloat = 1) {
        if world == .wiese { Meadow.front(c, b, growth, look: look, alpha: alpha); return }
        guard world == .winter || world == .wasser, alpha > 0, look != .retro else { return }
        let u = b.height / 20, p = growth.part, cells = 2..<max(3, Int(b.width / u) - 2)
        c.saveGState()
        c.setAlpha(alpha)
        for i in cells {
            if world == .winter {
                let h = (1 + 2.3 * p + 0.8 * hill(i * 3, 1, 2)).rounded()
                for (k, y, tall) in [(snow.light, h, h), (snow.top, h, 1)] as [(RGB, CGFloat, CGFloat)] where h > 0 { c.setFillColor(k.cg()); c.fill(CGRect(x: b.minX + CGFloat(i) * u, y: b.maxY - y * u, width: u, height: tall * u)) }
            } else if hash(i, 71) < 0.08 + 0.22 * p {
                let h = (1 + 2.4 * p * hash(i, 72)).rounded()
                c.setFillColor(weed[i % weed.count].cg())
                c.fill(CGRect(x: b.minX + CGFloat(i) * u, y: b.maxY - h * u, width: u, height: h * u))
            }
        }
        c.restoreGState()
    }

    // MARK: Winter

    private static let snow = (dark: RGB(0x24364A), light: RGB(0x7E9ABB), top: RGB(0xE4EEF8))
    private static let snowman = ["..kkkk..", "..kkkk..", ".kkkkkk.", "..wwww..", "..ewew..", "..wwoo..", "..wwww..", ".rrrrrr.", ".wwwwrw.", "wwewwwww", "wwwwwwww", "wwewwwww", ".wwwwww."]

    /// Der Schnee wird höher, die Tannen versinken darin, und ab der Hälfte steht ein Schneemann da.
    private static func winter(_ g: Plot) {
        let p = g.p, deep = 1.5 + 6.5 * p
        g.sky(RGB(0x05090F), RGB(0x0C1826).mix(RGB(0x1B3350), p))
        g.layer(RGB(0x111C28), RGB(0x28405C)) { 15.5 - 3 * p + 1.8 * hill($0, 1, 2) }
        for n in 0..<(g.w / 22) {
            let x = CGFloat(n * 22 + 5) + (hash(n, 51) * 12).rounded(), tall = 9 + (hash(n, 52) * 4).rounded(), foot = 19 - (1.2 * p).rounded()
            var y = foot - tall
            while y < foot {
                let row = Int(y - (foot - tall)), half = CGFloat(row % 3) + CGFloat(row / 3) * 0.7
                let white = row % 3 == 2 && hash(n * 31 + row, 53) < 0.25 + 0.75 * p || row == 0
                let k = white ? RGB(0xC6D6E8) : row % 2 == 0 ? RGB(0x2D6049) : RGB(0x244E3C)
                g.fill(k.mix(RGB(0x101B28), g.faint(0.6)(x)), [g.box(x - half.rounded(), y, half.rounded() * 2 + 1, 1)])
                y += 1
            }
        }
        g.layer(snow.dark, snow.light) { 20 - deep - 1.2 * hill($0, 4, 0.5) }
        g.layer(snow.dark.mix(snow.top, 0.12), snow.top, down: { $0 + 1 }) { 20 - deep - 1.2 * hill($0, 4, 0.5) }
        // Von unten nach oben gebaut: Er steht im Schnee, und jede Kugel braucht etwas mehr Kontext.
        let rows = Int((CGFloat(snowman.count) * g.grown(0.45, 3)).rounded())
        if rows > 1, g.wide > 14 {
            let x = (g.room.from + g.wide * 0.62).rounded(), y = (20 - deep - 1.2 * hill(Int(x) + 4, 4, 0.5)).rounded() + 2
            g.art(Array(snowman.suffix(rows)), x, y - CGFloat(rows), ["k": RGB(0x1A1D29), "w": RGB(0xF4F8FC), "e": RGB(0x1A1D29), "o": RGB(0xF08A3C), "r": RGB(0xD9483B)])
        }
        for n in 0..<Int(CGFloat(g.w) * (0.10 + 0.14 * p)) {
            let fall = 1.3 + 1.6 * Double(hash(n, 56)), y = CGFloat((Double(hash(n, 55)) * 22 + g.t * fall).truncatingRemainder(dividingBy: 22)) - 1
            let x = hash(n, 54) * CGFloat(g.w) + 1.5 * CGFloat(sin(g.t * 0.8 + Double(n)))
            g.dot(x, y, RGB(0xE8F0FA), (0.35 + 0.6 * hash(n, 57)) * g.glimmer(x, 0.22))
        }
    }

    // MARK: Unter Wasser

    private static let weed = [RGB(0x1F7A50), RGB(0x2F9A60), RGB(0x176043)]
    private static let fish = ["..ff.t", ".fffft", "efffft", "..ff.t"], scales = [RGB(0xF2934C), RGB(0xF4C84E), RGB(0xEA6F9C), RGB(0x74CBEF), RGB(0xB48CF0)]
    private static let boat = ["....yy.......", "....yy.......", "..yyyyyyyy..k", ".yybbybbyyyyk", ".yybbybbyyyy.", "..yyyyyyyyy.k"]

    /// Erst Sand und ein Fisch, dann immer mehr Fische, Pflanzen und Korallen; ganz am Ende taucht ein U-Boot auf.
    private static func water(_ g: Plot) {
        let p = g.p, deep = RGB(0x0B4366), sand = { (i: Int) -> CGFloat in 18 - 0.8 * hill(i, 2, 1) }
        g.sky(RGB(0x052238), deep)
        if !g.texts.isEmpty { g.layer(RGB(0x04121E), deep) { _ in 0 } }
        for i in 0..<g.w where sin(Double(i) * 0.31 + g.t * 1.1) + sin(Double(i) * 0.13 - g.t * 0.7) > 0.9 { g.fill(RGB(0x1D6E98), [g.box(CGFloat(i), 0, 1, 1)], g.open(CGFloat(i))) }
        // Pflanzen wiegen sich; unten sind sie fest.
        for i in stride(from: 1, to: g.w - 1, by: 2) {
            let birth = hash(i, 61) * 1.5 - 0.12, tall = (g.grown(birth, 5) * (3 + 9 * hash(i, 62) * (0.5 + 0.5 * p))).rounded(), foot = g.whole(sand(i)) + 1
            guard tall > 0 else { continue }
            let k = weed[Int(hash(i, 63) * 3)].mix(RGB(0x04121E), g.faint(0.45)(CGFloat(i)))
            g.fill(k, (0..<Int(tall)).map { j in g.box(CGFloat(i) + g.whole(CGFloat(sin(g.t * 1.2 + Double(i) * 0.4 - Double(j) * 0.7)) * CGFloat(j) / 9), foot - CGFloat(j) - 1, 1, 1) })
        }
        for n in 0..<(g.w / 26) where g.grown(0.25 + 0.6 * hash(n, 65)) > 0 {
            let x = CGFloat(n * 26 + 4) + (hash(n, 66) * 16).rounded(), foot = g.whole(sand(Int(x))) + 1, k = [RGB(0xE0667F), RGB(0xE8925A), RGB(0xA974E0)][n % 3]
            g.art(["X...X", "X.X.X", "XXX.X", ".XXXX", "..X.."].suffix(Int((5 * g.grown(0.25 + 0.6 * hash(n, 65))).rounded(.up))), x, foot - (5 * g.grown(0.25 + 0.6 * hash(n, 65))).rounded(.up), ["X": k], back: RGB(0x0A2C44), dim: g.faint(0.6))
        }
        g.layer(RGB(0x29251B), RGB(0x8F7D55)) { sand($0) }
        g.layer(RGB(0x322D20), RGB(0xCDB680), down: { $0 + 1 }) { sand($0) }
        for n in 0..<Int(CGFloat(g.w) * (0.03 + 0.07 * p)) {
            let x = hash(n, 67) * CGFloat(g.w), y = 18 - CGFloat((Double(hash(n, 68)) * 20 + g.t * (2 + 2 * Double(hash(n, 69)))).truncatingRemainder(dividingBy: 20))
            g.dot(x + 0.8 * CGFloat(sin(g.t * 2 + Double(n))), y, RGB(0x8FD0F0), 0.55 * g.glimmer(x, 0.3))
        }
        // Fische schwimmen über die ganze Breite, jeder in seinem Tempo; hinter Text sind sie nur Schatten.
        for n in 0..<8 where p >= CGFloat(n) * 0.12 {
            let way = Double(g.w) + 24, left = n % 2 == 0, pace = 2.5 + 3.5 * Double(hash(n, 73)), gone = (Double(hash(n, 74)) * way + g.t * pace).truncatingRemainder(dividingBy: way) - 12
            let x = CGFloat(left ? Double(g.w) - gone : gone), y = 2 + 10 * hash(n, 75) + CGFloat(sin(g.t * 1.3 + Double(n) * 2)), k = scales[n % scales.count]
            let rows = Int(g.t * 4 + Double(n)) % 2 == 0 ? fish : fish.map { String($0.dropLast()) + "." }
            g.art(rows, x - 3, y, ["f": k, "t": k.mix(RGB(0x052238), 0.3), "e": RGB(0x101820)], flip: !left, back: RGB(0x0A3654), dim: g.faint(0.72))
        }
        if g.grown(0.8) > 0, g.wide > 22 {
            let s = g.t * 0.22, x = g.room.from + (g.wide - 13) * CGFloat(0.5 + 0.5 * sin(s)), y = 20 - 15 * g.grown(0.8)
            g.art(boat, x, y + CGFloat(sin(g.t * 0.9)), ["y": RGB(0xF2C230), "b": RGB(0x9ADCF5), "k": RGB(0xC98F1E)], flip: cos(s) > 0)
        }
    }

    // MARK: Weltraum

    /// Immer mehr Sterne, dann ein Planet nach dem anderen; ganz am Ende kommt Besuch.
    private static func space(_ g: Plot) {
        let p = g.p, ground = { (i: Int) -> CGFloat in 17.6 - 1.1 * hill(i, 3, 2) }
        g.sky(RGB(0x04040C), RGB(0x0D0B22).mix(RGB(0x1E1640), p))
        if !g.texts.isEmpty { g.layer(RGB(0x05050C), RGB(0x0D0B22).mix(RGB(0x1E1640), p)) { _ in 0 } }
        // Ein Sternnebel, der breiter wird. Der Rand ist ausgefranst.
        for (k, size, salt) in [(RGB(0x21184A), CGFloat(13), 89), (RGB(0x34235F), 7, 90)] {
            g.layer(RGB(0x05050C), k, down: { $0 + size * p }) { 7.5 - size * p / 2 + 2.5 * hill($0, 5, 1) + 1.6 * hash($0 / 2, salt) }
        }
        for n in 0..<Int(CGFloat(g.w) * (0.10 + 0.40 * p)) {
            let x = (hash(n, 81) * CGFloat(g.w)).rounded(.down), y = (hash(n, 82) * 17).rounded(.down), twinkle = 0.7 + 0.3 * CGFloat(sin(g.t * (0.6 + 1.6 * Double(hash(n, 83))) + Double(n)))
            g.dot(x, y, [RGB(0xFFFFFF), RGB(0xBFC6FF), RGB(0xFFE2B8)][n % 3], (0.3 + 0.7 * hash(n, 84)) * twinkle * g.glimmer(x, 0.16), size: g.snap ? 1 : 0.8 + 0.4 * hash(n, 85))
        }
        /// Kugel mit Streifen und Schatten, wo Platz ist. `part`: Stelle im freien Stück.
        func planet(_ part: CGFloat, _ y: CGFloat, _ size: CGFloat, _ birth: CGFloat, _ a: RGB, _ b: RGB, ring: RGB? = nil) {
            let r = size * g.grown(birth, 4), x = g.room.from + g.wide * part
            guard r > 0.8, g.wide > 24 else { return }
            for j in Int((-r).rounded(.down))...Int(r.rounded(.up)) {
                let half = (r * r - CGFloat(j * j)).squareRoot()
                guard half.isFinite, half >= 0.5 else { continue }
                let l = g.whole(half), k = (j + 40) % 3 == 0 ? b : a
                g.fill(k, [g.box(x - l, y + CGFloat(j), 2 * l, 1)])
                g.fill(RGB(0x0A0818), [g.box(x + l * 0.4, y + CGFloat(j), l * 0.6, 1)], 0.35)
            }
            if let ring { g.fill(ring, [g.box(x - (r * 1.8).rounded(), y, (r * 0.75).rounded(), 1), g.box(x - (r * 1.1).rounded(), y + 1, (r * 2.2).rounded(), 1), g.box(x + (r * 1.05).rounded(), y, (r * 0.75).rounded(), 1)]) }
        }
        planet(0.34, 7, 4.6, 0.22, RGB(0xDD925F), RGB(0xB5673F), ring: RGB(0xEBD0A8))
        planet(0.74, 5, 3, 0.45, RGB(0x5FA4E0), RGB(0x4FA86A))
        planet(0.94, 11, 2, 0.62, RGB(0xD0605A), RGB(0xA24540))
        // Alle paar Sekunden eine Sternschnuppe
        let every = 7.0, since = g.t.truncatingRemainder(dividingBy: every), n = Int(g.t / every)
        if since < 0.7, g.wide > 24 {
            let x = g.room.from + g.wide * (0.15 + 0.5 * hash(n, 86)) + CGFloat(since) * 22, y = 1 + CGFloat(since) * 9
            for k in 0..<5 { g.dot(x - CGFloat(k) * 2, y - CGFloat(k) * 0.8, RGB(0xFFFFFF).mix(RGB(0x6F78D0), CGFloat(k) / 4), 1 - CGFloat(k) * 0.18) }
        }
        if g.grown(0.82) > 0, g.wide > 24 {
            let x = g.room.from + (g.wide - 11) * CGFloat(0.5 + 0.5 * sin(g.t * 0.3)), y = -7 + 9 * g.grown(0.82) + CGFloat(sin(g.t * 1.7))
            let lamp = Int(g.t * 3) % 2 == 0
            g.art(["...ggggg...", "..ggggggg..", "sssssssssss", ".l.m.l.m.l."], x, y, ["g": RGB(0x9BE8C8), "s": RGB(0xB9BFD6), "l": lamp ? RGB(0xFFD75A) : RGB(0xE0564C), "m": lamp ? RGB(0xE0564C) : RGB(0xFFD75A)])
        }
        g.layer(RGB(0x1D1C28), RGB(0x64617A)) { ground($0) }
        g.layer(RGB(0x242331), RGB(0x9592AA), down: { $0 + 1 }) { ground($0) }
        for n in 0..<(g.w / 17) { let x = CGFloat(n * 17) + (hash(n, 87) * 12).rounded(); g.fill(RGB(0x4A4760).mix(RGB(0x1A1924), 1 - g.open(x)), [g.box(x, 19, 3 + (hash(n, 88) * 3).rounded(), 1)]) }
    }

    // MARK: Stadt bei Nacht

    /// In den Häusern geht ein Licht nach dem anderen an, und auf der Straße wird es voller.
    private static func city(_ g: Plot) {
        let p = g.p
        g.sky(RGB(0x05060F), RGB(0x10132B).mix(RGB(0x2B2350), p))
        if !g.texts.isEmpty { g.layer(RGB(0x05060E), RGB(0x10132B).mix(RGB(0x2B2350), p)) { _ in 0 } }
        for n in 0..<(g.w / 9) { let x = hash(n, 91) * CGFloat(g.w); g.dot(x, hash(n, 92) * 9, RGB(0xC9CEF0), 0.45 * (0.2 + 0.8 * g.free(x))) }
        if g.wide > 24 { g.art(["..mmm", ".mmm.", "mmm..", "mmm..", ".mmm.", "..mmm"], g.room.to - 9, 1, ["m": RGB(0xF7E8BC)]) }
        g.layer(RGB(0x0B0D18), RGB(0x1C2143)) { i in let n = i / 7; return 12 - (hash(n, 93) * 5).rounded() }
        // Häuser von links nach rechts, jedes mit eigener Breite, Höhe und Farbe
        var x = 0, n = 0
        while x < g.w {
            let wide = 6 + Int(hash(n, 94) * 6), tall = 5 + Int(hash(n, 95) * 8), middle = CGFloat(x) + CGFloat(wide) / 2, wall = (hash(n, 96) > 0.5 ? RGB(0x2B3466) : RGB(0x373F78))
            let dark = 1 - g.open(middle)
            g.c.setShouldAntialias(false)
            g.fill(wall.mix(RGB(0x0D101E), dark), [g.box(CGFloat(x), CGFloat(19 - tall), CGFloat(wide), CGFloat(tall))])
            g.c.setShouldAntialias(true)
            if tall > 9, n % 2 == 0 { g.fill(RGB(0x373F78).mix(RGB(0x0D101E), dark), [g.box(CGFloat(x + wide / 2), CGFloat(17 - tall), 1, 2)]) }
            for wy in stride(from: 20 - tall, to: 18, by: 2) {
                for wx in stride(from: x + 1, to: x + wide - 1, by: 2) {
                    let id = wx * 64 + wy, birth = hash(id, 97) * 0.96
                    // Ab und zu geht jemand schlafen und jemand anderes steht auf.
                    let on = p > birth && hash(id + Int(g.t / 9 + Double(hash(id, 98))) * 7919, 99) > 0.08
                    let k = on ? (hash(id, 100) > 0.3 ? RGB(0xF4C552) : RGB(0xF0935A)) : wall.mix(RGB(0x141833), 0.45)
                    g.fill(k.mix(wall, g.faint(on ? 0.62 : 0)(CGFloat(wx))).mix(RGB(0x0D101E), dark * 0.85), [g.box(CGFloat(wx), CGFloat(wy), 1, 1)])
                }
            }
            x += wide + (hash(n, 101) > 0.7 ? 1 : 0)
            n += 1
        }
        g.fill(RGB(0x12141F), [g.box(0, 19, CGFloat(g.w), 1)])
        for n in 0..<Int(CGFloat(g.w) * (0.01 + 0.05 * p)) {
            let right = n % 2 == 0, way = Double(g.w) + 8, gone = (Double(hash(n, 102)) * way + g.t * (5 + 5 * Double(hash(n, 103)))).truncatingRemainder(dividingBy: way) - 4, x = g.whole(CGFloat(right ? gone : Double(g.w) - gone))
            g.fill(RGB(0xFFF1C2), [g.box(x, 19, 1, 1)], 0.25 + 0.75 * g.open(x))
            g.fill(RGB(0xD8453C), [g.box(x + (right ? -2 : 2), 19, 1, 1)], 0.25 + 0.75 * g.open(x))
        }
        if g.grown(0.7) > 0, g.wide > 24 {
            let x = g.room.from + (g.wide - 16) * CGFloat((g.t / 14).truncatingRemainder(dividingBy: 1))
            g.fill(RGB(0xB9BFD6), [g.box(g.whole(x), 3, 4, 1), g.box(g.whole(x), 2, 1, 1), g.box(g.whole(x) + 1, 4, 1, 1)], g.grown(0.7))
            if Int(g.t * 2) % 2 == 0 { g.fill(RGB(0xFF5A4E), [g.box(g.whole(x) - 1, 3, 1, 1)]) }
        }
    }

    // MARK: Bauplan

    private static let house = [(0, 8, 0, 18), (0, 18, 18, 18), (18, 18, 18, 8), (18, 8, 9, 2), (9, 2, 0, 8), (7, 18, 7, 12), (7, 12, 11, 12), (11, 12, 11, 18)] as [(CGFloat, CGFloat, CGFloat, CGFloat)]

    /// Kästchenpapier für den Planmodus, in Blau. `ultra`: Bei Ultracode bleibt die lila Welt, und nur die Linien liegen darüber.
    static func blueprint(_ c: CGContext, _ b: CGRect, _ growth: Growth, look: Look, home: CGRect = .null, texts: [ClosedRange<CGFloat>] = [], calm: [ClosedRange<CGFloat>] = [], ultra: Bool = false, alpha: CGFloat = 1, fade: CGFloat = 0) {
        plot(c, b, growth, look, home, texts, calm, alpha, fade) { g in
            if !ultra {
                g.sky(RGB(0x0C2C63), RGB(0x0E3474))
                if !g.texts.isEmpty { g.layer(RGB(0x071833), RGB(0x0E3474)) { _ in 0 } }
            }
            let thin = ultra ? RGB(0xB98CFF) : RGB(0x4C86DC), thick = ultra ? RGB(0xDCC4FF) : RGB(0x86B4F5)
            c.setShouldAntialias(false)
            // Eine Linie ist einen Bildpunkt der Touch Bar breit, sonst wird aus dem Papier ein Gitter.
            let line = 0.5 / g.u
            for i in stride(from: 2, to: g.w, by: 4) {
                let major = (i / 4) % 4 == 0, x = CGFloat(i)
                g.fill(major ? thick : thin, [g.box(x, 0, line, 20)], (major ? 0.5 : 0.32) * (0.35 + 0.65 * g.free(x)))
            }
            for y in stride(from: CGFloat(2), to: 20, by: 4) {
                for (from, to, k) in runs(g) { g.fill(y == 10 ? thick : thin, [g.box(from, y, to - from, line)], (y == 10 ? 0.5 : 0.32) * (0.35 + 0.65 * k)) }
            }
            c.setShouldAntialias(true)
            guard g.wide > 30 else { return }
            // Im freien Stück entsteht Strich für Strich ein Haus.
            let whole = 9.0, now = g.t.truncatingRemainder(dividingBy: 14), x0 = (g.room.from + g.wide / 2 - 9).rounded()
            c.setStrokeColor(RGB(0xF1F6FF).cg(now > 12.5 ? CGFloat((14 - now) / 1.5) : 1))
            c.setLineWidth(0.8)
            c.setLineCap(.round)
            for (i, l) in house.enumerated() {
                let part = CGFloat(max(0, min(1, now / whole * Double(house.count) - Double(i))))
                guard part > 0 else { break }
                c.move(to: CGPoint(x: x0 + l.0, y: l.1))
                c.addLine(to: CGPoint(x: x0 + l.0 + (l.2 - l.0) * part, y: l.1 + (l.3 - l.1) * part))
                c.strokePath()
            }
        }
    }

    /// Waagerechte Stücke gleicher Helligkeit.
    private static func runs(_ g: Plot) -> [(CGFloat, CGFloat, CGFloat)] {
        var out: [(CGFloat, CGFloat, CGFloat)] = []
        for i in 0..<g.w {
            let k = (g.free(CGFloat(i)) * 4).rounded() / 4
            if let l = out.last, l.2 == k { out[out.count - 1].1 = CGFloat(i + 1) } else { out.append((CGFloat(i), CGFloat(i + 1), k)) }
        }
        return out
    }
}
