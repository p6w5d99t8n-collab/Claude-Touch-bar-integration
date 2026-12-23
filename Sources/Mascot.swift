import Cocoa

// Das Tierchen und alle seine Szenen. Jede Szene ist nur einmal beschrieben und funktioniert in jedem Stil.

/// Verkleidung je nach Jahreszeit; Arbeitshüte haben Vorrang.
enum Costume: String { case none, santa, sunglasses, pumpkin, party

    static func forDate(_ d: Date) -> Costume {
        let c = Calendar.current.dateComponents([.month, .day], from: d)
        switch (c.month!, c.day!) {
        case (12, 1...26): return .santa
        case (12, 31), (1, 1): return .party
        case (10, 24...31): return .pumpkin
        case (6...8, _): return .sunglasses
        default: return .none
        }
    }
}

struct Pose {
    enum Eyes { case open, closed, happy, wide, half, focused, dizzy, sad }
    enum Mouth { case none, smile, open, flat, sad, yawn }
    enum Arm { case rest, up, out, wave(CGFloat), to(CGFloat, CGFloat) }
    enum Legs { case stand, walk(Double), sit, jump }
    enum Hat { case none, hardhat, beret, grad, nightcap, headphones, glasses, headband }

    var x: CGFloat = 0, y: CGFloat = 0
    var squash: CGFloat = 0, lean: CGFloat = 0
    var eyes = Eyes.open, gx: CGFloat = 0, gy: CGFloat = 0
    var mouth = Mouth.none, blush = false
    var l = Arm.rest, r = Arm.rest
    var legs = Legs.stand
    var hat = Hat.none
}

struct Stage {
    let p: Pen
    let t: Double
    let costume: Costume
    /// Zahl der Helfer in der Team-Szene.
    let count: Int
    /// Ultracode ist an: lila Akzente in jeder Szene.
    var ultra = false

    // Zeit-Helfer
    func osc(_ period: Double, _ phase: Double = 0) -> CGFloat { CGFloat(sin((t / period + phase) * 2 * .pi)) }
    func ph(_ period: Double, _ phase: Double = 0) -> CGFloat { let v = (t / period + phase).truncatingRemainder(dividingBy: 1); return CGFloat(v < 0 ? v + 1 : v) }
    func step(_ period: Double, _ n: Int, _ phase: Double = 0) -> Int { min(n - 1, Int(ph(period, phase) * CGFloat(n))) }
    func ease(_ x: CGFloat) -> CGFloat { let v = min(1, max(0, x)); return v * v * (3 - 2 * v) }

    // MARK: Das Tierchen

    func clawd(_ h: Pose) {
        // Das Tierchen selbst behält seine Farbe, nur was es trägt wird bei Ultracode lila.
        let props = p.swap
        p.swap = ultra ? Self.wear : [:]
        defer { p.swap = props }
        let foot = 20 + h.y
        var drop: CGFloat = 0
        if case .sit = h.legs { drop = 2 }
        // Atmen: der Körper sinkt ganz leicht zusammen.
        let breath: CGFloat = h.squash != 0 ? 0 : (osc(2.6) > 0.2 ? 0.55 : 0)
        let sq = h.squash + breath
        let top = foot - 13 + drop + sq

        p.at(h.x, 0) {
            let legX: [CGFloat] = [-6, -3, 1, 4]
            for (i, x) in legX.enumerated() {
                switch h.legs {
                case .stand: p.box(x, foot - 4, 2, 4, .body, r: 0.8)
                case .walk(let phase):
                    let a = CGFloat(sin(phase * 2 * .pi + (i % 2 == 0 ? 0 : .pi)))
                    p.box(x + a * 0.6, foot - 4, 2, 4 - max(0, a) * 1.4, .body, r: 0.8)
                case .sit: p.box(x + (i < 2 ? -0.6 : 0.6), foot - 2, 2, 2, .body, r: 0.8)
                case .jump: p.box(x, foot - 4, 2, 2.6 + (i % 2 == 0 ? 0 : 0.8), .body, r: 0.8)
                }
            }
            p.lean(h.lean, foot: foot - 3) {
                arm(h.l, side: -1, top: top, front: false); arm(h.r, side: 1, top: top, front: false)
                p.box(-7, top, 14, 10 - sq, .body, r: 3.6)
                face(h, top)
                hat(h.hat, top)
                arm(h.l, side: -1, top: top, front: true); arm(h.r, side: 1, top: top, front: true)
            }
        }
    }

    private func arm(_ a: Pose.Arm, side s: CGFloat, top: CGFloat, front: Bool) {
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ hh: CGFloat) { p.box(s > 0 ? x : -x - w, y, w, hh, .body, r: 0.9) }
        switch a {
        case .rest: if !front { box(6, top + 3.5, 3, 3) }
        case .up: if !front { box(6.4, top - 2, 2.4, 6) }
        case .out: if !front { box(6, top + 3, 5, 2.6) }
        case .wave(let k): if !front { p.line(s * 7, top + 4.5, s * (9.4 + k * 1.3), top - 1, 2.2, .body) }
        case .to(let x, let y): if front { p.line(s * 6.8, top + 5, x, y, 2.1, .body) }
        }
    }

    private func face(_ h: Pose, _ top: CGFloat) {
        let look = p.look, gx = h.gx, gy = h.gy
        var eyes = h.eyes
        // Blinzeln
        if case .open = eyes, t.truncatingRemainder(dividingBy: 3.4) > 3.22 { eyes = .closed }
        let y = top + 3 + gy
        for (i, x0) in ([-4, 2] as [CGFloat]).enumerated() {
            let x = x0 + gx
            switch eyes {
            case .open, .sad:
                let hh: CGFloat = look == .klassik ? 2 : 3
                p.dot(x, y, 2, hh, .eye)
                if look == .pixel { p.dot(x, y, 1, 1, .white) }
                if look == .weich || look == .block { p.dot(x + 0.3, y + 0.3, 0.85, 1, .white) }
                if case .sad = eyes { p.line(i == 0 ? x - 0.5 : x + 2.3, y - 0.2, i == 0 ? x + 2 : x - 0.2, y - 1.3, 0.8, .eye) }
            case .wide:
                p.dot(x - 0.5, y - 0.5, 3, 4, .eye)
                if look != .klassik && look != .retro && look != .neon { p.dot(x, y, 1, 1, .white) }
            case .closed: p.dot(x - 0.4, y + 1.2, 2.8, 0.9, .eye)
            case .half: p.dot(x, y + 1, 2, 1.8, .eye); p.dot(x - 0.4, y + 0.4, 2.8, 0.8, .eye)
            case .focused: p.dot(x, y + 0.7, 2, 1.7, .eye); p.line(i == 0 ? x - 0.5 : x + 2.3, y - 1, i == 0 ? x + 2 : x - 0.2, y - 0.2, 0.8, .eye)
            case .happy:
                if look.pixelated { p.dot(x, y + 1, 1, 1, .eye); p.dot(x + 1, y, 1, 1, .eye); p.dot(x + 2, y + 1, 1, 1, .eye) }
                else { p.line(x - 0.3, y + 1.7, x + 1, y + 0.3, 0.85, .eye); p.line(x + 1, y + 0.3, x + 2.3, y + 1.7, 0.85, .eye) }
            case .dizzy: p.sign("x", x - 0.5, y, look.pixelated ? 3 : 2.6, .eye)
            }
        }
        if h.blush, look != .klassik, look != .retro { p.dot(-6, top + 6, 1.8, 1, .pink, alpha: 0.85); p.dot(4.2, top + 6, 1.8, 1, .pink, alpha: 0.85) }
        let m = top + 6.4
        switch h.mouth {
        case .none: break
        case .smile:
            if look.pixelated { p.dot(-1 + gx, m + 1, 2, 1, .eye); p.dot(-2 + gx, m, 1, 1, .eye); p.dot(1 + gx, m, 1, 1, .eye) }
            else { p.line(-1.4 + gx, m, -0.4 + gx, m + 0.8, 0.6, .eye); p.line(-0.4 + gx, m + 0.8, 0.5 + gx, m + 0.8, 0.6, .eye); p.line(0.5 + gx, m + 0.8, 1.5 + gx, m, 0.6, .eye) }
        case .open: p.dot(-1 + gx, m, 2, 1.8, .eye)
        case .yawn: p.dot(-1.5, m - 0.6, 3, 3, .eye)
        case .flat: p.dot(-1 + gx, m + 0.5, 2, 0.7, .eye)
        case .sad:
            if look.pixelated { p.dot(-1, m, 2, 1, .eye); p.dot(-2, m + 1, 1, 1, .eye); p.dot(1, m + 1, 1, 1, .eye) }
            else { p.line(-1.4, m + 1, -0.4, m + 0.2, 0.6, .eye); p.line(-0.4, m + 0.2, 0.5, m + 0.2, 0.6, .eye); p.line(0.5, m + 0.2, 1.5, m + 1, 0.6, .eye) }
        }
    }

    private func hat(_ hat: Pose.Hat, _ top: CGFloat) {
        func glasses(_ ink: Ink) {
            for x in [-5, 1] as [CGFloat] {
                p.dot(x, top + 2, 4, 0.8, ink); p.dot(x, top + 6.2, 4, 0.8, ink); p.dot(x, top + 2, 0.8, 5, ink); p.dot(x + 3.2, top + 2, 0.8, 5, ink)
            }
            p.dot(-1, top + 3, 2, 0.8, ink)
        }
        switch hat {
        case .hardhat:
            p.box(-5.5, top - 3, 11, 3.5, .gold, r: 2.4); p.box(-8, top - 0.6, 16, 1.4, .gold, r: 0.6); p.dot(-1, top - 3.6, 2, 3, .paper)
        case .beret: p.oval(-8, top - 3.2, 14, 4.4, .purple); p.dot(-2, top - 4, 1, 1.4, .purple)
        case .grad:
            p.box(-4, top - 1.6, 8, 2, .dark); p.poly([(-8, top - 2.6), (0, top - 5), (8, top - 2.6), (0, top - 0.4)], .dark)
            p.line(0, top - 2.7, 6, top - 2, 0.7, .gold); p.dot(5.6, top - 2, 1, 3, .gold)
        case .nightcap:
            p.poly([(-6, top), (5, top), (8, top - 3), (2, top - 5)], .blue); p.box(-6.5, top - 1, 12, 1.6, .white, r: 0.8); pompom(7, top - 4)
        case .headphones:
            p.box(-6.5, top - 1.6, 13, 1.4, .dark, r: 0.7); p.box(-8, top - 1, 1.4, 4, .dark, r: 0.6); p.box(6.6, top - 1, 1.4, 4, .dark, r: 0.6)
            p.box(-9.5, top + 1.6, 3, 5, .red, r: 1); p.box(6.5, top + 1.6, 3, 5, .red, r: 1)
        case .glasses: glasses(.paper)
        case .headband: p.dot(-7, top + 0.8, 14, 1.6, .red); p.dot(6, top + 1.4, 3, 1, .red)
        case .none: break
        }
        switch costume {
        case .none: return
        case .santa:
            switch hat { case .none, .glasses: break; default: return }
            p.poly([(-5.5, top - 0.5), (5, top - 0.5), (7.5, top - 2.8), (3, top - 5.6), (-2, top - 4)], .red)
            p.box(-6.5, top - 1.2, 13, 1.9, .white, r: 0.9); pompom(6.6, top - 3.6)
        case .party:
            guard case .none = hat else { return }
            p.poly([(-3.5, top), (3.5, top), (0, top - 6)], .purple); p.dot(-1.6, top - 2, 1, 1, .gold); p.dot(0.6, top - 3, 1, 1, .sky); p.oval(-1, top - 7, 2, 2, .gold)
        case .pumpkin:
            guard case .none = hat else { return }
            p.box(-5, top - 4, 10, 4, .gold, r: 2); p.dot(-0.7, top - 5.2, 1.5, 1.6, .green)
        case .sunglasses:
            guard case .none = hat else { return }
            if p.look == .neon { p.box(-5.6, top + 2.2, 5, 3.4, .sky, r: 1); p.box(0.7, top + 2.2, 5, 3.4, .sky, r: 1); return }
            p.dot(-5.4, top + 2.4, 4.8, 3, .eye); p.dot(0.8, top + 2.4, 4.8, 3, .eye); p.dot(-1, top + 2.6, 2, 0.9, .eye); p.dot(-4.6, top + 2.9, 1.2, 0.8, .sky); p.dot(1.6, top + 2.9, 1.2, 0.8, .sky)
        }
    }

    // MARK: Requisiten

    static let boltRows = ["..XXX", ".XXX.", ".XX..", "XXXXX", "..XX.", ".XX..", ".X...", "X...."]

    /// Blitz mit der Spitze unten links; `flip` spiegelt ihn.
    func bolt(_ x: CGFloat, _ y: CGFloat, _ i: Ink, flip: Bool = false) {
        if p.look.pixelated {
            let rows = Self.boltRows
            p.bitmap(x, y, flip ? rows.map { String($0.reversed()) } : rows, i)
        } else {
            let pts: [(CGFloat, CGFloat)] = [(1, 0), (4.4, 0), (2.6, 3.4), (5, 3.4), (0.4, 9), (2, 4.8), (0, 4.8)]
            p.poly(pts.map { (x + (flip ? 5 - $0.0 : $0.0), y + $0.1) }, i)
        }
    }

    /// Gezackte Gitarre für die Pixelstile, von Hand gesetzt; (x, y) ist die linke obere Ecke.
    func pixelGuitar(_ x: CGFloat, _ y: CGFloat) {
        let rows = ["............................X..",
                    "..........................XXXX.",
                    ".........................XXXXXX",
                    ".......................nnnXXXX.",
                    "..XX.................nnn...XX..",
                    "..XXXX.............nnn.........",
                    "..XXXXXXX........nnnn..........",
                    "...XXXXXXXXXX..nnn.X...........",
                    "....oXXXXXXXXnnnXXXX...........",
                    "......oXXXXnnnXXXXo............",
                    "......XXXnnXXXXXXo.............",
                    "....XXWWXXXXXXXo...............",
                    "..XXXXWWXXXooo.................",
                    ".XXXXXXooo....................."]
        for (i, ch) in [(.ultra, "X"), (.violet, "o"), (.lilac, "n"), (.white, "W")] as [(Ink, Character)] { p.bitmap(x, y, rows, i, ink: ch) }
    }

    /// Lila E-Gitarre in V-Form; (x, y) ist die Mitte des Korpus, der Hals zeigt nach rechts oben.
    func guitar(_ x: CGFloat, _ y: CGFloat, _ deg: CGFloat) {
        let q = turn(x, y, deg)
        func l(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ w: CGFloat, _ i: Ink) { let a = q(x1, y1), b = q(x2, y2); p.line(a.0, a.1, b.0, b.1, w, i) }
        l(2, 0, 18, 0, p.look.pixelated ? 1.6 : 1.5, .violet)
        p.poly([q(17.4, -1.4), q(21.4, -2.6), q(20.4, 0), q(21.4, 1.6), q(17.4, 1.2)], .ultra)
        p.poly([q(4.4, -1.6), q(-6, -6), q(-7.4, -3.2), q(-2.6, 0), q(-7.4, 3.2), q(-6, 6), q(4.4, 1.6)], .ultra)
        l(-1, -1, -1, 1, 0.8, .white); l(1.6, -1, 1.6, 1, 0.8, .white)
    }

    func pompom(_ x: CGFloat, _ y: CGFloat) { if p.look.pixelated { p.dot(x, y, 3, 3, .white) } else { p.oval(x, y, 2.6, 2.6, .white) } }

    /// Dreht Punkte um (x, y).
    func turn(_ x: CGFloat, _ y: CGFloat, _ deg: CGFloat) -> (CGFloat, CGFloat) -> (CGFloat, CGFloat) {
        let a = deg * .pi / 180
        return { (x + $0 * cos(a) - $1 * sin(a), y + $0 * sin(a) + $1 * cos(a)) }
    }

    func magnifier(_ x: CGFloat, _ y: CGFloat) {
        p.line(x + 4, y + 4, x + 6.5, y + 6.8, 1.7, .wood); p.oval(x - 1, y - 1, 6, 6, .steel); p.oval(x, y, 4, 4, .sky)
        p.dot(x + 0.9, y + 0.8, 1, 1, .white)
    }
    func pencil(_ x: CGFloat, _ y: CGFloat) {
        p.line(x + 0.7, y - 1.2, x + 3.2, y - 5.2, 1.7, .gold); p.dot(x - 0.2, y - 0.9, 1, 1, .dark); p.dot(x + 3, y - 6.4, 1.5, 1.5, .pink)
    }
    func puff(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ i: Ink = .white) { if s > 0.5 { p.oval(x - s / 2, y - s / 2, s, s, i) } }
    func star(_ x: CGFloat, _ y: CGFloat, _ i: Ink) { p.dot(x - 0.4, y - 1.4, 0.9, 2.9, i); p.dot(x - 1.4, y - 0.4, 2.9, 0.9, i) }
    func mini(_ x: CGFloat, _ y: CGFloat, _ hop: CGFloat) {
        let b = 20 + y - max(0, hop) * 2
        p.dot(x - 2, b - 1.5, 1, 1.5, .body); p.dot(x + 1, b - 1.5, 1, 1.5, .body)
        p.box(x - 3, b - 6, 6, 5, .body, r: 1.6); p.dot(x - 2, b - 4.6, 1, 1.5, .eye); p.dot(x + 1, b - 4.6, 1, 1.5, .eye)
    }
    func paper(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { p.box(x, y, w, h, .paper, r: 0.7) }
    func bubble(_ x: CGFloat, _ y: CGFloat, _ ch: Character, _ i: Ink) {
        p.poly([(x + 1, y + 6), (x + 4, y + 6), (x, y + 9.4)], .white); p.box(x, y, 9, 7.4, .white, r: 2.4)
        p.sign(ch, x + (p.look.pixelated ? (ch == "!" ? 4 : 3) : (ch == "!" ? 3.7 : 2.8)), y + 1, 5, i)
    }
    func confetti(_ spread: CGFloat = 16) {
        let colors: [Ink] = [.red, .gold, .sky, .green, .pink, .purple]
        for i in 0..<14 {
            let a = Double(i) * 2.4, u = ph(1.9, Double(i) * 0.137)
            let x = CGFloat(cos(a)) * spread * (0.35 + u * 0.65), y = 8 - 13 * u * CGFloat(0.6 + 0.4 * abs(sin(a))) + 22 * u * u
            p.dot(x, y, 1.1, 1.1, colors[i % 6])
        }
    }
    func firework(_ x: CGFloat, _ y: CGFloat, _ i: Ink, _ phase: Double) {
        let u = ph(1.6, phase)
        guard u < 0.75 else { return }
        for k in 0..<8 {
            let a = Double(k) * .pi / 4, d = 1 + 5 * ease(u / 0.75)
            p.dot(x + CGFloat(cos(a)) * d - 0.5, y + CGFloat(sin(a)) * d - 0.5 + u * 1.5, 1, 1, k % 2 == 0 ? i : .gold)
        }
    }
    func rocket(_ x: CGFloat, _ y: CGFloat) {
        p.poly([(x - 1.6, y + 3), (x - 3.4, y + 6.4), (x - 1.6, y + 6)], .red); p.poly([(x + 1.6, y + 3), (x + 3.4, y + 6.4), (x + 1.6, y + 6)], .red)
        p.box(x - 2, y, 4, 6.5, .white, r: 1.4); p.poly([(x - 2, y + 0.4), (x + 2, y + 0.4), (x, y - 3)], .red); p.dot(x - 0.9, y + 1.6, 1.9, 1.9, .blue)
        let f: CGFloat = step(0.2, 2) == 0 ? 3 : 4.4
        p.poly([(x - 1.4, y + 6.6), (x + 1.4, y + 6.6), (x, y + 6.6 + f)], .gold)
    }
    func gear(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ i: Ink, _ speed: Double) {
        for k in 0..<6 {
            let a = Double(k) * .pi / 3 + t * speed
            p.dot(x + CGFloat(cos(a)) * r - 0.8, y + CGFloat(sin(a)) * r - 0.8, 1.6, 1.6, i)
        }
        p.oval(x - r, y - r, r * 2, r * 2, i); p.dot(x - 0.8, y - 0.8, 1.6, 1.6, .black)
    }
    func mug(_ x: CGFloat, _ y: CGFloat) {
        p.dot(x + 4, y + 1, 2, 0.9, .white); p.dot(x + 5.2, y + 1, 0.9, 3, .white); p.dot(x + 4, y + 3.2, 2, 0.9, .white)
        p.box(x, y, 4.6, 5, .white, r: 0.9)
        guard ultra else { return p.dot(x + 0.6, y + 0.5, 3.4, 0.9, .wood) }
        // Ultracode-Kaffee: randvoll und läuft an der Tasse herunter
        p.dot(x, y - 0.6, 4.6, 1.8, .wood); p.dot(x + 1, y + 1, 1, 1 + 2 * ph(4, 0.2), .wood); p.dot(x + 3, y + 1, 1, 1, .wood)
    }
    func steam(_ x: CGFloat, _ y: CGFloat) {
        for i in 0..<2 { let u = ph(1.5, Double(i) * 0.5); p.dot(x + CGFloat(i) * 2 + CGFloat(sin(Double(u) * 6)) * 0.7, y - u * 5, 0.9, 1.6 * (1 - u) + 0.3, .grey, alpha: 1 - u * 0.7) }
    }

    // MARK: Die Szenen

    func draw(_ r: Reaction) {
        var h = Pose()
        h.blush = true
        if ultra { p.swap = Self.accents[r] ?? [:] }
        switch r {

        // Claude arbeitet
        case .denkt:
            h.lean = osc(3.2) * 0.5; h.gx = osc(3.2); h.gy = -1
            clawd(h)
            let k = step(2.4, 5)
            if k >= 1 { p.oval(8.6, 6, 1.8, 1.8, .white) }
            if k >= 2 { p.oval(10.2, 4, 2.4, 2.2, .white) }
            if k >= 3 {
                p.box(10, -0.4, 8, 4.6, .white, r: 2.3)
                for i in 0..<3 { p.dot(11.4 + CGFloat(i) * 2, 1.4, 1.1, 1.1, .body, alpha: step(0.9, 3) == i ? 1 : 0.45) }
            }
        case .gruebelt:
            h.gy = -1; h.gx = 1; h.mouth = .flat; h.r = .to(3.6, 16.6); h.lean = 0.5
            clawd(h)
            gear(13, 5, 2.6, .gold, 1.4); gear(16, 10, 1.7, .steel, -2)
        case .tueftelt:
            h.eyes = .focused; h.mouth = .flat; h.x = osc(0.22) * 0.5
            for i in 0..<3 { let u = ph(1.2, Double(i) * 0.33); puff(CGFloat(i - 1) * 4.5 + osc(1, Double(i) * 0.3), 6 - u * 7, 3.4 * (1 - u * 0.6)) }
            clawd(h)
            p.sign("!", 12, 3 + osc(0.5) * 0.6, 5, .gold); p.sign("?", -14, 5 - osc(0.5) * 0.6, 5, .sky)
        case .plant:
            h.gx = 1; h.r = .to(9, 14); h.mouth = .smile
            clawd(h)
            p.box(8.6, 5, 9, 13, .wood, r: 1); paper(9.6, 6.6, 7, 10.4); p.box(11.4, 4, 3.4, 2, .steel, r: 0.6)
            let k = step(3, 4)
            for i in 0..<3 { let y = 8.4 + CGFloat(i) * 2.8; p.dot(12.6, y, 3.2, 0.9, .line); p.dot(10.4, y - 0.2, 1.4, 1.4, k > i ? .green : .steel) }
            let u = ph(3) * 4 - CGFloat(k), row = 8.8 + CGFloat(min(k, 2)) * 2.8
            p.line(11.4 + u * 3, row, 13.8 + u * 3, row - 3.4, 1.3, .gold)
        case .liest:
            h.hat = .glasses; h.gy = 0.6; h.gx = CGFloat(step(1.8, 3)) - 1; h.l = .to(-6.4, 16); h.r = .to(6.4, 16)
            clawd(h)
            p.box(-7.6, 13.6, 15.2, 6, .red, r: 0.8); paper(-7, 12.8, 6.8, 6); paper(0.2, 12.8, 6.8, 6)
            for i in 0..<3 { let y = 14 + CGFloat(i) * 1.6; p.dot(-6, y, 4.6, 0.7, .line); p.dot(1.4, y, i == 2 ? 3 : 4.6, 0.7, .line) }
            let u = ph(1.8); if u > 0.8 { p.poly([(0, 18.6), (0, 12.6), (6 - (u - 0.8) * 60, 10.6), (6 - (u - 0.8) * 60, 16.6)], .white) }
        case .betrachtet:
            h.eyes = .wide; h.gx = 1; h.mouth = .open; h.r = .to(9, 13)
            clawd(h)
            p.box(8, 3.4, 10, 9.6, .gold, r: 0.8); p.box(9.2, 4.6, 7.6, 7.2, .sky, r: 0.3)
            p.poly([(9.6, 11.6), (12.2, 7.6), (14.2, 11.6)], .green); p.poly([(12.6, 11.6), (14.8, 9), (16.6, 11.6)], .green); p.dot(14.4, 5.4, 1.6, 1.6, .gold)
            if step(1.6, 4) == 0 { star(8.4, 3.4, .white) }
        case .sucht:
            let mx = 9 + osc(2.4) * 2.6, my = 7.5 + osc(1.2) * 1.6
            h.gx = 1; h.gy = osc(1.2) * 0.8; h.lean = 0.6 + osc(2.4) * 0.4; h.r = .to(mx + 4, my + 7)
            clawd(h); magnifier(mx, my)
        case .schreibt:
            let u = ph(2.8), row = min(3, Int(u * 4)), inRow = u * 4 - CGFloat(row)
            h.gx = 1; h.gy = 1; h.mouth = .smile
            paper(8.4, 6.4, 9.2, 13.2)
            for i in 0...row { p.dot(9.8, 8.6 + CGFloat(i) * 2.6, i == row ? max(0.5, inRow * 6) : (i == 1 ? 4.6 : 6), 0.9, .blue) }
            let px = 9.8 + inRow * 6, py = 9.4 + CGFloat(row) * 2.6
            h.r = .to(px + 1, py - 1.6)
            clawd(h); pencil(px, py)
        case .tippt:
            let k = step(0.32, 2), u = ph(2.6), row = min(2, Int(u * 3))
            h.gx = 1; h.gy = 1; h.mouth = .smile; h.r = .to(9.8, 13.6 + CGFloat(k) * 1.4)
            paper(9.6, 3.4, 7.4, 9)
            for i in 0...row { p.dot(10.8, 9.8 - CGFloat(row - i) * 2.2, i == row ? max(0.6, (u * 3 - CGFloat(row)) * 5) : 5, 0.9, .blue) }
            p.box(8.6, 11.6, 9.4, 2.2, .dark, r: 0.8)
            clawd(h)
            p.box(8.2, 13.8, 10.4, 5.2, .steel, r: 1)
            for i in 0..<4 { p.dot(9.4 + CGFloat(i) * 2.2, (i + k) % 2 == 0 ? 15 : 15.6, 1.3, 1.3, .white); p.dot(9.4 + CGFloat(i) * 2.2, 17.2, 1.3, 0.9, .dark) }
        case .aendert:
            let u = ph(2.6)
            h.gx = 1; h.r = .to(10, 13); h.eyes = .open
            paper(8.4, 5.4, 9.4, 14.2)
            p.dot(9.8, 7.4, 6, 0.9, .line); p.dot(9.8, 16.6, 5, 0.9, .line)
            p.dot(9.8, 10, u < 0.5 ? 6.4 * (1 - ease(u * 2.4 - 0.2)) + 0.4 : 0.4, 1.4, .red)
            if u > 0.45 { p.dot(9.8, 13, 6.4 * ease((u - 0.45) * 3), 1.4, .green) }
            clawd(h); pencil(u < 0.5 ? 15 - u * 10 : 10 + min(1, (u - 0.45) * 3) * 5.4, u < 0.5 ? 11 : 14)
        case .befehl:
            h.gx = 1; h.gy = 1; h.r = .to(9.6, 15.4 + CGFloat(step(0.3, 2)) * 1.4)
            p.box(8.4, 6, 9.4, 9.6, .dark, r: 1); p.box(9.4, 7, 7.4, 7.4, .black, r: 0.4)
            let k = step(2, 4)
            for i in 0..<3 where i <= k { p.dot(11.6, 8.2 + CGFloat(i) * 2, i == k ? 1.6 : [4, 3, 4.4][i], 0.9, i == 1 ? .gold : .green) }
            for i in 0..<3 where i <= k { p.dot(10, 8.2 + CGFloat(i) * 2, 0.9, 0.9, .white) }
            clawd(h); p.box(4, 17, 14, 2.4, .steel, r: 0.8)
        case .testet:
            let liquid: Ink = [.green, .purple, .pink][step(3.6, 3)]
            h.gx = 1; h.eyes = step(3.6, 3) == 2 ? .wide : .open; h.r = .to(9.4, 13); h.hat = .glasses
            clawd(h)
            p.poly([(11.4, 7), (14.4, 7), (17.8, 18), (8, 18)], .steel)
            p.poly([(10.6, 11), (15.2, 11), (16.9, 17.2), (8.9, 17.2)], liquid); p.box(11, 4.6, 3.8, 2.8, .steel, r: 0.5)
            for i in 0..<3 { let u = ph(1.3, Double(i) * 0.33); p.dot(12 + CGFloat(i % 2) * 1.4 + osc(0.8, Double(i) * 0.4) * 0.5, 4 - u * 5, 1.2, 1.2, liquid, alpha: 1 - u * 0.5) }
            p.dot(11.6, 13 - osc(0.7), 1, 1, .white); p.dot(13.6, 14.4 + osc(0.7), 1, 1, .white)
        case .baut:
            let u = ph(0.7), a: CGFloat = u < 0.6 ? -55 * ease(u / 0.6) : -55 + 100 * min(1, (u - 0.6) / 0.16)
            h.hat = .hardhat; h.gx = 1; h.r = .to(9, 11); h.eyes = .open; h.lean = u > 0.6 ? 0.5 : -0.2
            let n = 1 + step(4.2, 6)
            for i in 0..<n { let row = i / 2; p.box(9.4 + CGFloat(i % 2) * 4.4 + (row % 2 == 1 ? 0.8 : 0), 18 - CGFloat(row) * 2.2, 4, 2, i % 2 == 0 ? .red : .wood, r: 0.4) }
            clawd(h)
            let q = turn(9, 10.4, a); p.line(q(0, 1).0, q(0, 1).1, q(0, -5).0, q(0, -5).1, 1.2, .wood); p.line(q(-2, -6).0, q(-2, -6).1, q(2.4, -6).0, q(2.4, -6).1, 2.8, .steel)
            if u > 0.72 && u < 0.9 { star(15, 9, .gold); p.dot(17, 11, 1, 1, .gold) }
        case .installiert:
            let u = ph(1.7)
            h.gx = 1; h.gy = u < 0.5 ? -1 : 0.6; h.r = .to(9, 13); h.mouth = .smile
            clawd(h)
            let y = -5 + 18 * ease(u * 1.4)
            p.box(11, y, 4, 4, [.sky, .purple, .green][Int(t / 1.7) % 3], r: 0.6); p.dot(12.6, y, 0.8, 4, .white)
            p.poly([(8.4, 12.6), (6.8, 10.6), (9.6, 11.6)], .wood); p.poly([(17.6, 12.6), (18.4, 10.6), (16.4, 11.6)], .wood)
            p.box(8.4, 12.6, 9.4, 7.2, .wood, r: 0.6); p.dot(12.2, 14, 1.8, 3, .paper)
        case .sichert:
            let u = ph(2.2), b = u < 0.3 ? -3 * (1 - ease(u / 0.3)) : 0
            h.gx = 1; h.r = .to(9, 14); h.eyes = u > 0.5 ? .happy : .open; h.mouth = .smile
            clawd(h)
            p.box(8.4, 7 + b, 9.4, 9.6, .blue, r: 0.8); p.box(10.4, 7 + b, 5, 3.4, .steel, r: 0.3); p.dot(13.4, 7.6 + b, 1.1, 2, .dark); paper(10, 12 + b, 6.2, 4.6)
            if u > 0.45 { p.sign("v", 10.4, 12, 4, .green) } else { p.dot(11, 13.4 + b, 4, 0.8, .line) }
        case .laedtHoch:
            let u = ph(2.4), y = u < 0.2 ? 11 + osc(0.1) * 0.3 : 11 - 26 * ease((u - 0.2) / 0.8) * ease((u - 0.2) / 0.8)
            h.gx = 1; h.gy = u < 0.25 ? 0 : -1; h.r = .up; h.mouth = .open; h.eyes = u > 0.3 ? .wide : .open
            for i in 0..<4 where u > 0.12 { puff(9.5 + CGFloat(i) * 2.2, 18.6 - CGFloat(i % 2), 3.6 * (1 - u) + 0.6, .steel) }
            clawd(h); rocket(13, y)
        case .laedtRunter:
            let u = ph(2.6), y = -8 + 20 * ease(u * 1.15), sw = osc(1.3) * 1.2
            h.gx = 1; h.gy = u < 0.6 ? -1 : 0; h.r = .to(10, 15); h.l = .out; h.eyes = u > 0.85 ? .happy : .open
            clawd(h)
            p.line(9.4 + sw, y, 11.6 + sw, y + 4, 0.6, .paper); p.line(16.6 + sw, y, 14.4 + sw, y + 4, 0.6, .paper)
            p.poly([(8.4 + sw, y), (10 + sw, y - 3.4), (13 + sw, y - 4.6), (16 + sw, y - 3.4), (17.6 + sw, y)], .red); p.dot(12 + sw, y - 4, 2, 4, .white)
            p.box(10.8 + sw, y + 4, 4.6, 4, .wood, r: 0.5); p.dot(12.6 + sw, y + 4, 1, 4, .gold)
        case .raeumtAuf:
            let s = osc(0.9)
            h.lean = s * 0.8; h.gx = 1; h.gy = 1; h.r = .to(10 + s, 12)
            for i in 0..<3 { let u = ph(0.9, Double(i) * 0.2); puff(14 + u * 5, 19 - u * 4 - CGFloat(i), 2.4 * (1 - u) + 0.5, .grey) }
            clawd(h)
            let q = turn(11, 11, -22 * s); p.line(q(0, -7).0, q(0, -7).1, q(0, 4).0, q(0, 4).1, 1.1, .wood); p.poly([q(-2, 4.6), q(2, 4.6), q(3.2, 9), q(-3.2, 9)], .gold); p.line(q(-1.8, 4.6).0, q(-1.8, 4.6).1, q(1.8, 4.6).0, q(1.8, 4.6).1, 1.4, .red)
        case .startet:
            let on = ph(1.8) > 0.35
            h.gx = 1; h.gy = on ? -1 : 0; h.r = .to(9.6, on ? 14 : 12.4); h.eyes = on ? .wide : .open; h.mouth = on ? .open : .none
            clawd(h)
            p.line(10, on ? 13.4 : 11.4, 10, 8, 0.7, .line)
            p.oval(9.6, 1.6, 6.8, 6.8, on ? .gold : .dark); p.box(11.4, 7.8, 3.2, 2.6, .steel, r: 0.5)
            if on { for a in [-150, -100, -50, 0, 35] as [CGFloat] { let r = a * .pi / 180; p.dot(13 + cos(r) * 5 - 0.5, 5 + sin(r) * 5 - 0.5, 1.1, 1.1, .gold) } }
        case .surft:
            h.y = -4 + osc(1.6) * 0.9; h.lean = osc(1.6, 0.25) * 0.9; h.l = .out; h.r = .out; h.mouth = .smile; h.eyes = .happy; h.legs = .stand
            clawd(h)
            p.line(-11, 16.6 + osc(1.6) * 0.9 - osc(1.6, 0.25) * 0.8, 11, 16.6 + osc(1.6) * 0.9 + osc(1.6, 0.25) * 0.8, 1.8, .gold)
            p.water(-28, 28) { 18.2 + 0.9 * sin($0 * 0.42 + CGFloat(t) * 3.9) }
            for i in 0..<3 { p.dot(-15 + CGFloat(i) * 13 - ph(1.6) * 4, 16 - CGFloat(i % 2), 1.2, 1.2, .white) }
        case .recherchiert:
            h.gx = 1; h.lean = 0.4; h.r = .to(9, 13)
            clawd(h)
            p.box(11, 16, 4, 3.6, .wood, r: 0.6); p.box(9.4, 18.4, 7.2, 1.5, .wood, r: 0.5); p.oval(8, 5, 10, 10, .blue)
            p.c.saveGState(); p.c.addEllipse(in: CGRect(x: 8.5, y: 5.5, width: 9, height: 9)); p.c.clip()
            for k in 0..<2 { let x = 8 + ph(4, Double(k) * 0.5) * 20 - 7; p.dot(x, 6, 4.4, 3, .green); p.dot(x + 1.4, 9, 3, 3, .green); p.dot(x + 6, 7.4, 2.4, 4, .green) }
            p.c.restoreGState()
        case .delegiert:
            h.l = .up; h.r = .wave(osc(0.6)); h.mouth = .open; h.gx = osc(2)
            let n = max(1, min(4, count)), xs: [CGFloat] = [13.4, -13.4, 19.5, -19.5]
            for i in 0..<n { mini(xs[i], 0, osc(0.6, Double(i) * 0.3)) }
            clawd(h)
        case .browst:
            let u = ph(2.4), cx = 10 + 4 * ease(u * 1.6), cy = 9 + 4 * ease(u * 1.6)
            h.gx = 1; h.r = .to(8.6, 14)
            clawd(h)
            p.box(7.8, 4, 10.4, 12, .paper, r: 1); p.box(7.8, 4, 10.4, 2.6, .grey, r: 0.8)
            for (i, k) in ([.red, .gold, .green] as [Ink]).enumerated() { p.dot(8.8 + CGFloat(i) * 1.7, 4.7, 1, 1, k) }
            p.box(9.2, 8, 4, 3, .sky, r: 0.3); p.dot(14, 8.2, 3, 0.8, .line); p.dot(14, 10, 2.4, 0.8, .line); p.box(12.6, 12.2, 4.4, 2.2, u > 0.65 && u < 0.8 ? .green : .blue, r: 0.6)
            p.poly([(cx, cy), (cx, cy + 4.4), (cx + 1.2, cy + 3.3), (cx + 3.1, cy + 3.1)], .dark)
        case .steuert:
            let s = osc(1.1)
            h.lean = s * 0.8; h.eyes = .focused; h.l = .to(-4.5, 15.6); h.r = .to(4.5, 15.6)
            clawd(h)
            p.box(-7 + s, 13.4, 14, 5.4, .dark, r: 2.4); p.dot(-5 + s, 15.4, 3, 1, .steel); p.dot(-4 + s, 14.4, 1, 3, .steel)
            p.dot(3 + s, 15.6, 1.2, 1.2, step(0.4, 2) == 0 ? .red : .white); p.dot(4.6 + s, 14.4, 1.2, 1.2, step(0.4, 2) == 1 ? .gold : .white)
        case .iphone:
            let k = step(2, 4)
            h.gx = 1; h.r = .to(9.4, 11 + (k == 2 ? 0.8 : 0)); h.mouth = .smile
            clawd(h)
            p.box(9.4, 3, 8, 15, .dark, r: 1.8); p.box(10.4, 4.6, 6, 11.4, .sky, r: 0.6); p.dot(12.4, 4.6, 2, 0.8, .dark)
            let icons: [Ink] = [.red, .gold, .green, .purple, .blue, .pink]
            for i in 0..<6 { p.dot(11.1 + CGFloat(i % 2) * 2.7, 6.8 + CGFloat(i / 2) * 2.8, 1.9, 1.9, icons[i], alpha: k == 2 && i == 2 ? 0.4 : 1) }
        case .post:
            let y = 6.5 + osc(1.3) * 1.4
            h.gx = 1; h.r = .wave(osc(0.65)); h.mouth = .smile
            clawd(h)
            p.line(5.5 + 3, y + 1, 4.6 + 2, y + 1, 0.7, .grey)
            p.box(9, y, 9, 6.6, .paper, r: 0.7); p.line(9.4, y + 0.6, 13.5, y + 3.8, 0.8, .line); p.line(17.6, y + 0.6, 13.5, y + 3.8, 0.8, .line); p.oval(12.3, y + 2.6, 2.4, 2.4, .red)
        case .musik:
            let b = abs(osc(1))
            h.hat = .headphones; h.eyes = .happy; h.y = -b * 1.4; h.lean = osc(2) * 0.8; h.mouth = .smile
            clawd(h)
            for i in 0..<2 { let u = ph(2, Double(i) * 0.5), s: CGFloat = i == 0 ? 1 : -1; p.sign(i == 0 ? "♪" : "♫", s * 12 - 2 + osc(1, Double(i) * 0.4), 9 - u * 9, 5, i == 0 ? .sky : .pink) }
        case .malt:
            let u = ph(3), k = Int(u * 4), cols: [Ink] = [.red, .gold, .green, .blue]
            h.hat = .beret; h.gx = 1; h.r = .to(10 + osc(0.6) * 1.4, 10)
            p.line(10.4, 14, 8.8, 20, 0.9, .wood); p.line(15.6, 14, 17.2, 20, 0.9, .wood); paper(8, 3, 10, 11)
            for i in 0..<4 where i <= k { p.dot(9.4, 4.8 + CGFloat(i) * 2.2, i == k ? 1 + 6 * (u * 4 - CGFloat(k)) : 7, 1.5, cols[i]) }
            clawd(h)
            p.oval(-16, 11.4, 8, 5.4, .wood); for i in 0..<4 { p.dot(-14.8 + CGFloat(i) * 1.6, 12.6 + CGFloat(i % 2) * 1.4, 1.1, 1.1, cols[i]) }
            p.line(10.4 + osc(0.6) * 1.4, 9.4, 12.4 + osc(0.6) * 1.4, 6.4 + CGFloat(k), 0.9, .wood)
        case .termine:
            let k = step(3, 6)
            h.gx = 1; h.r = .to(9, 13)
            clawd(h)
            paper(8.2, 5, 9.8, 12); p.box(8.2, 5, 9.8, 3.2, .red, r: 0.7); p.dot(10, 3.8, 1, 2.4, .steel); p.dot(15, 3.8, 1, 2.4, .steel)
            for i in 0..<6 { p.dot(9.6 + CGFloat(i % 3) * 2.6, 10 + CGFloat(i / 3) * 3, 1.7, 1.7, i == k ? .red : .steel) }
        case .daten:
            h.gx = 1; h.r = .to(8.4, 10); h.mouth = .smile
            clawd(h)
            for (i, k) in ([.sky, .gold, .green] as [Ink]).enumerated() { let v = 6.4 + CGFloat(i) * 2.6 + osc(2.2, Double(i) * 0.22) * 2.4; p.box(9 + CGFloat(i) * 3.1, 20 - v, 2.4, v, k, r: 0.5) }
        case .werkzeug:
            let y = 7 + osc(1.6) * 1
            h.gx = 1; h.r = .to(9, 13)
            clawd(h)
            p.at(13, y, rot: p.look.pixelated ? 0 : 24 + osc(1.6, 0.2) * 16) { p.dot(-1, -1, 2, 6, .steel); p.dot(-2.6, -5, 1.6, 3.6, .steel); p.dot(1, -5, 1.6, 3.6, .steel); p.dot(-2.6, -2.4, 5.2, 1.8, .steel) }
            p.dot(11, 11.8, 4, 0.9, .dark); p.dot(11, 11.8, 0.9, 2, .dark); p.dot(14.2, 11.8, 0.9, 2, .dark); p.box(8, 13.4, 10, 6.4, .red, r: 0.9); p.dot(8, 15.6, 10, 0.9, .dark); p.dot(12.2, 15, 1.7, 2, .gold)
        case .lernt:
            h.hat = .grad; h.y = 0; h.gy = 0.8; h.l = .to(-5, 16.4); h.r = .to(5, 16.4); h.mouth = .smile
            clawd(h)
            p.box(-5, 14, 10, 5.4, .blue, r: 0.7); p.dot(-3.4, 15.4, 6.8, 0.9, .gold); p.dot(-3.4, 17, 4, 0.8, .paper)
            for i in 0..<3 { let u = ph(2, Double(i) * 0.33); star(([12, -13, 15] as [CGFloat])[i], 12 - u * 10, i == 1 ? .sky : .gold) }
        case .geduldig:
            let u = ph(4.4), flip = u > 0.9 ? (u - 0.9) * 1800 : 0, s = min(1, u / 0.86)
            h.legs = .sit; h.gx = 1; h.mouth = .flat; h.eyes = .open
            clawd(h)
            p.at(13, 11.4, rot: flip) {
                p.poly([(-3, -5), (3, -5), (0, 0)], .steel); p.poly([(0, 0), (3, 5), (-3, 5)], .steel)
                let a = 3 * (1 - s); if a > 0.4 { p.poly([(-a * 0.8, -0.8 - a), (a * 0.8, -0.8 - a), (0, -0.4)], .gold) }
                p.dot(-2.4 * max(0.3, s), 4.6 - 3 * s, 4.8 * max(0.3, s), 3 * s, .gold); if s < 1 { p.dot(-0.4, 0, 0.8, 4, .gold) }
                p.box(-4, -6.4, 8, 1.6, .wood, r: 0.5); p.box(-4, 4.8, 8, 1.6, .wood, r: 0.5)
            }
        case .verdichtet:
            let u = ph(1.5), d = 5.5 * ease(u < 0.6 ? u / 0.6 : (1 - u) / 0.4)
            h.gx = 1; h.r = .to(9, 5 + d); h.eyes = u > 0.3 && u < 0.7 ? .focused : .open
            for i in 0..<4 {
                if p.look.pixelated { p.dot(9 + CGFloat(i % 2), 19 - CGFloat(i) * (d > 2.5 ? 2 : 3), 8, 1, .paper) }
                else { let gap = 2.9 - d * 0.36; paper(9.2 + CGFloat(i % 2) * 0.6, 18.4 - CGFloat(i) * gap, 8, 1.4) }
            }
            p.box(8.2, 4.6 + d, 10, 2, .dark, r: 0.5); p.line(13.2, 0, 13.2, 4.6 + d, 1.6, .steel)
            clawd(h)
        case .dauert:
            let x = 14 - ph(8) * 2.6
            h.gx = 1; h.eyes = .half; h.mouth = .flat
            clawd(h)
            p.box(x - 3.4, 18, 7.4, 1.8, .gold, r: 0.8); p.dot(x - 3.4, 15, 1, 3.4, .gold); p.dot(x - 1.9, 15.4, 0.9, 3, .gold); p.oval(x - 1, 13.4, 5.4, 5.4, .purple); p.dot(x + 1, 15.4, 1.6, 1.4, .pink)
            for i in 0..<3 where step(2.4, 4) > i { p.dot(9.6 + CGFloat(i) * 2.4, 6, 1.4, 1.4, .paper) }
        case .schwitzt:
            h.hat = .headband; h.legs = .walk(t * 2.6); h.y = -abs(osc(0.4)) * 0.8; h.eyes = .focused; h.mouth = .open; h.lean = 0.6; h.l = .to(-9, 14 + osc(0.4) * 2); h.r = .to(9, 14 - osc(0.4) * 2)
            clawd(h)
            for i in 0..<3 { let u = ph(0.9, Double(i) * 0.33); p.dot(-8 - u * 6, 6 + CGFloat(i) * 2.4 + u * u * 5, 1.1, 1.7, .sky) }
            for i in 0..<2 { p.dot(-16 + CGFloat(i) * 2 - ph(0.4) * 2, 17.4 + CGFloat(i), 4, 0.7, .grey, alpha: 0.7) }

        case .antwortet:
            let u = ph(3), row = min(2, Int(u * 3.4))
            h.l = .wave(osc(1.2)); h.gx = 1; h.mouth = step(0.46, 2) == 0 ? .open : .smile
            clawd(h)
            p.poly([(9.4, 8.6), (13, 8.6), (7.4, 13.4)], .white)
            if p.look.pixelated { p.dot(9, 0, 8, 10, .white); p.dot(8, 1, 10, 8, .white) } else { p.box(8, 0.2, 10, 9.8, .white, r: 2.4) }
            for i in 0...row { p.dot(10, 2 + CGFloat(i) * 2.4, i == row ? max(0.6, min(1, u * 3.4 - CGFloat(row)) * 6) : i == 1 ? 4 : 6, 1, .blue) }
        case .hakt:
            let u = ph(1.7), k = ease(CGFloat(u) / 0.3)
            h.gx = 1; h.r = .to(9, 13 - k * 2); h.eyes = k > 0.9 ? .happy : .open; h.mouth = .smile
            clawd(h)
            p.box(8.4, 6.6, 9.4, 9.4, .steel, r: 1.2); p.box(9.8, 8, 6.6, 6.6, .paper, r: 0.5)
            if k > 0.25 { p.line(10.6, 10.6, 12.8, 13.2, 2, .green) }
            if k > 0.6 { p.line(12.8, 13.2, 12.8 + 5.4 * k, 13.2 - 9 * k, 2, .green) }
        case .zeigt:
            let y = -abs(osc(1.8)) * 1.6
            h.eyes = .happy; h.y = y; h.l = .to(-8.4, 15 + y); h.r = .to(8.4, 15 + y)
            clawd(h)
            p.box(-9, 13 + y, 18, 8, .gold, r: 0.9); p.box(-8, 14 + y, 16, 6, .sky, r: 0.4)
            p.poly([(-7, 20 + y), (-3, 16 + y), (1, 20 + y)], .green); p.poly([(-1, 20 + y), (3, 17 + y), (6.6, 20 + y)], .green); p.dot(5, 15 + y, 2, 2, .white)
            for i in 0..<2 where step(1.2, 2) == i { star(i == 0 ? -13 : 13, i == 0 ? 8 : 5, .gold); star(i == 0 ? 14 : -14, 14, .white) }
        case .fotografiert:
            let u = ph(1.6), flash = u < 0.16
            h.gx = 1; h.eyes = flash ? .happy : .focused; h.r = .to(8.8, 13); h.l = .out
            clawd(h)
            if flash { for a in stride(from: 0.0, to: 360, by: 45) { let q = turn(15.6, 4.2, CGFloat(a)); p.line(q(1.6, 0).0, q(1.6, 0).1, q(4.6, 0).0, q(4.6, 0).1, 1, .white) }; p.oval(13.8, 2.4, 3.6, 3.6, .white) }
            p.box(14, 5.4, 3.4, 2.4, flash ? .white : .grey, r: 0.4); p.box(8, 7.2, 10.4, 8.2, .steel, r: 1.2); p.dot(8, 9, 10.4, 1.2, .red)
            p.oval(9.8, 8.4, 6.2, 6.2, .dark); p.oval(11, 9.6, 3.8, 3.8, .sky); p.dot(11.8, 10.2, 1, 1, .white)
        case .kopiert:
            let u = ph(2), k = ease(CGFloat(u) / 0.6)
            h.gx = 1; h.gy = k * 0.8; h.r = .to(9 + k * 2, 11 + k * 3); h.mouth = .smile
            clawd(h)
            func sheet(_ x: CGFloat, _ y: CGFloat, _ i: Ink) { p.box(x, y, 6.6, 9.4, i, r: 0.7); for n in 0..<3 { p.dot(x + 1.3, y + 2 + CGFloat(n) * 2.2, n == 1 ? 3 : 4.4, 0.9, i == .paper ? .line : .white) } }
            sheet(7.8, 1.4, .paper); sheet(7.8 + k * 3.4, 1.4 + k * 8.2, .sky)
        case .prueft:
            let u = CGFloat(ph(2.2)), down = u < 0.3 ? ease(u / 0.3) : 1 - ease((u - 0.36) / 0.2), y = 1 + down * 6.4
            h.gx = 1; h.gy = 0.6; h.r = .to(10.4, y + 2.4); h.eyes = u > 0.55 ? .happy : .focused; h.mouth = u > 0.55 ? .smile : .flat
            paper(8, 9.6, 10.2, 10)
            p.dot(9.4, 11, 5, 0.8, .line)
            if u > 0.36 { p.line(10.2, 15.2, 12.2, 17.4, 1.7, .green); p.line(12.2, 17.4, 16, 12.8, 1.7, .green) }
            clawd(h)
            let x: CGFloat = u > 0.36 ? 13 + 2 * ease((u - 0.36) / 0.3) : 13
            p.box(x - 2, y - 1.6, 4, 2.6, .red, r: 1.2); p.dot(x - 1, y + 0.8, 2, 3, .red); p.box(x - 3.2, y + 3.4, 6.4, 2.2, .wood, r: 0.5)
        case .trainiert:
            let u = osc(1.7), y = 3.4 - u * 2.4
            h.hat = .headband; h.eyes = u > 0 ? .focused : .open; h.mouth = u > 0 ? .open : .flat; h.squash = u < 0 ? -u * 1.2 + 0.01 : 0.01
            h.l = .to(-9, y + 1); h.r = .to(9, y + 1)
            clawd(h)
            p.line(-14, y, 14, y, 1.2, .steel)
            for s in [-1, 1] as [CGFloat] { p.box(s * 13 - 1, y - 4, 2, 8, .blue, r: 0.6); p.box(s * 15.6 - 0.9, y - 2.8, 1.8, 5.6, .gold, r: 0.6) }
            if u > 0.6 { p.dot(-10.6, 9, 1.1, 1.7, .sky); p.dot(10, 10, 1.1, 1.7, .sky) }
        case .forscht:
            let u = osc(2.4)
            h.gx = 1; h.lean = 0.7; h.eyes = .focused; h.r = .to(9, 14.6)
            clawd(h)
            p.box(8.6, 18, 9.8, 1.9, .steel, r: 0.7); p.line(16.6, 18, 16.6, 9.4, 1.8, .steel); p.line(16.6, 9.4, 13.6, 7.6, 1.8, .steel)
            p.line(9.8, 3.4, 13.2, 11.6, 3.2, .blue); p.line(9, 1.8, 9.8, 3.4, 2, .gold); p.box(9.6, 14.6, 7, 1.4, .grey, r: 0.4)
            p.dot(12.4 + u * 0.6, 13.2, 2, 1.2, .pink)
            for i in 0..<3 { let v = ph(2.6, Double(i) * 0.33); puff(-13 + CGFloat(i % 2) * 3 + osc(2, Double(i) * 0.3) * 0.6, 14 - v * 13, 2.8 * (1 - v * 0.4), ([.pink, .green, .sky] as [Ink])[i]) }
        case .merkt:
            let u = CGFloat(ph(2.8)), k = ease(u / 0.35), x = 6 + 6.6 * k, y = 15 - 4 * k
            h.gx = 1; h.r = .to(k < 1 || u < 0.5 ? x + 0.6 : 9, k < 1 || u < 0.5 ? y + 3 : 13); h.eyes = u > 0.5 ? .happy : .open; h.mouth = .smile
            clawd(h)
            func note(_ x: CGFloat, _ y: CGFloat, _ i: Ink) { p.box(x, y, 5.4, 5.4, i, r: 0.3); p.dot(x + 1, y + 1.4, 3.4, 0.8, .dark); p.dot(x + 1, y + 3.2, 2.2, 0.8, .dark) }
            note(7, 0.6, .pink); note(12.6, 2.6, .sky); note(x, y, .gold)
            if u > 0.36 && u < 0.6 { star(17.4, 18, .white); star(8.6, 9, .white) }

        // Claude braucht dich
        case .rockt:
            let hit = 1 - ph(0.5), sway = osc(1), flat = p.look.pixelated
            for i in 0..<18 {
                let v = abs(CGFloat(sin(Double(i) * 2.3 + t * 5.5))) * (0.55 + 0.45 * hit), hh = 2 + v * 11
                p.dot(-27 + CGFloat(i) * 3, 20 - hh, 2, hh, .violet, alpha: flat ? 0.5 : 0.7)
            }
            h.y = -hit * 1.6; h.eyes = .happy; h.mouth = hit > 0.5 ? .open : .smile
            if flat {
                // Tierchen in der Mitte, die gezackte Gitarre quer davor.
                if ph(0.5) < 0.55 { bolt(13, 11, .ultra); star(step(1, 2) == 0 ? 11 : 15, 2, .white) }
                p.sign(step(3, 2) == 0 ? "♪" : "♫", -17 + osc(1), 7 - ph(1.5) * 9, 5, .pink)
                let y = h.y.rounded()
                h.lean = sway * 0.6; h.r = .to(8, 12 + h.y); h.l = .rest
                clawd(h)
                pixelGuitar(-13, 6 + y)
                p.dot(6, 11 + y, 3, 2, .body); p.dot(-4 + CGFloat(step(0.25, 2)), 14 + y + CGFloat(step(0.25, 2)), 3, 2, .body)
                return
            }
            if ph(0.5) < 0.55 { bolt(12.5, 11, .ultra); star(step(1, 2) == 0 ? 11 : 15, 3, .white) }
            p.sign(step(3, 2) == 0 ? "♪" : "♫", -16.5 + osc(1), 8 - ph(1.5) * 9, 5, .pink)
            h.lean = sway; h.r = .to(8.6, 12.4 + h.y); h.l = .to(-5, 17 + h.y)
            clawd(h)
            guitar(-2.6 + sway * 0.5, 17.2 + h.y, -28 + sway * 2)
            p.box(7.4 + sway * 0.4, 11 + h.y, 2.4, 2.4, .body, r: 1); p.box(-3, 15.4 + h.y + osc(0.25) * 1.2, 2.4, 2.4, .body, r: 1)
        case .fragt:
            h.r = .wave(osc(0.8)); h.eyes = .wide; h.mouth = .open; h.y = -max(0, osc(0.8)) * 1.2
            clawd(h); bubble(9, 0.4 + osc(1.2) * 0.5, "?", .body)
        case .darfIch:
            let y = osc(1.4) * 0.6
            h.gx = 1; h.eyes = .wide; h.r = .to(10.4, 13.4 + y)
            clawd(h)
            p.line(13, 9 + y, 13, 18 + y, 1.3, .wood); p.box(8.6, 1 + y, 9, 9, .gold, r: 1.6); p.sign("!", p.look.pixelated ? 12 : 12.3, 3 + y, 5, .eye)
        case .planDa:
            let y = osc(1.2) * 0.7
            h.l = .up; h.r = .up; h.eyes = .happy; h.mouth = .smile; h.y = 1.6; h.squash = 0.8
            clawd(h)
            p.box(-9, 0.2 + y, 18, 6.4, .blue, r: 0.8); p.oval(-10.4, 0 + y, 2.6, 7, .sky); p.oval(7.8, 0 + y, 2.6, 7, .sky)
            p.dot(-6, 1.8 + y, 5, 0.8, .white); p.dot(-6, 3.6 + y, 3, 0.8, .white); p.dot(1, 1.8 + y, 4, 3, .white); p.dot(2, 2.6 + y, 2, 1.4, .blue)
        case .ungeduldig:
            h.eyes = .half; h.gx = 1; h.mouth = .flat; h.legs = .walk(step(0.5, 2) == 0 ? 0 : 0.25)
            clawd(h)
            p.oval(8, 3, 10, 10, .white)
            let a = t * 1.6; p.line(13, 8, 13 + CGFloat(sin(a)) * 3.2, 8 - CGFloat(cos(a)) * 3.2, 0.9, .red); p.line(13, 8, 13 + CGFloat(sin(a / 12)) * 2.2, 8 - CGFloat(cos(a / 12)) * 2.2, 1.1, .eye)
        case .huhu:
            h.y = -abs(osc(0.9)) * 3.2; h.legs = h.y < -1 ? .jump : .stand; h.l = .wave(osc(0.45)); h.r = .wave(-osc(0.45)); h.eyes = .wide; h.mouth = .open
            clawd(h)
            p.sign("!", 13.4, 4 + osc(0.9), 5, .gold); p.sign("!", -15.4, 4 - osc(0.9), 5, .gold)

        // Ergebnis
        case .losGehts:
            h.r = .to(4.6, 8.4 + h.y); h.eyes = .happy; h.mouth = .smile; h.y = -max(0, osc(0.8)) * 2; h.legs = h.y < -0.6 ? .jump : .stand
            clawd(h)
            for i in 0..<3 { p.dot(-12 - CGFloat(i) - ph(0.5) * 3, 9 + CGFloat(i) * 3, 4, 0.9, .gold) }
        case .klingelt:
            let u = ph(0.85), ring = u < 0.55, sh = ring ? osc(0.11) * 0.5 : 0
            h.gx = 1; h.eyes = .wide; h.mouth = .open; h.r = .to(11.6, ring ? 8.6 : 6.4); h.y = ring ? -0.8 : 0
            clawd(h)
            p.box(10.8 + sh, 7.6, 2, 3, .steel, r: 0.8); p.box(7.4, 16.6, 9, 3, .steel, r: 0.8)
            p.poly([(8, 17), (8, 13.6), (9.4, 11), (11.8, 9.8), (14.2, 11), (15.8, 13.6), (15.8, 17)].map { ($0.0 + sh, $0.1) }, .gold); p.dot(9.6 + sh, 12.6, 1.2, 2, .white)
            if ring { for (x, y, x2, y2) in [(16, 9.6, 17.6, 7.8), (16.8, 13, 18.4, 13), (14, 8, 14.6, 5.8)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] { p.line(x, y, x2, y2, 1, .gold) } }
        case .fertigKurz:
            let k = ease(CGFloat(min(1, t.truncatingRemainder(dividingBy: 3) / 0.35)))
            h.eyes = .happy; h.mouth = .smile; h.squash = max(0, osc(1.2)) * 1.4 + 0.01
            clawd(h)
            p.oval(12.6 - 5 * k, 7 - 5 * k, 10 * k, 10 * k, .green); if k > 0.8 { p.sign("v", 10, p.look.pixelated ? 5 : 4.6, 5, .white) }
        case .fertig:
            h.y = -abs(osc(1.1)) * 4; h.legs = h.y < -1 ? .jump : .stand; h.l = .up; h.r = .up; h.eyes = .happy; h.mouth = .open; if h.y > -0.4 { h.squash = 1.2 }
            confetti(); clawd(h)
        case .geschafft:
            firework(-13, 5, .pink, 0); firework(-9, 9, .sky, 0.5)
            h.y = -abs(osc(1.2)) * 2.4; h.legs = h.y < -1 ? .jump : .stand; h.l = .up; h.r = .to(9.6, 11.6 + h.y); h.eyes = .happy; h.mouth = .open
            clawd(h)
            let y = 3.6 + h.y
            p.box(8.6, y + 0.4, 2, 0.9, .gold); p.dot(8.6, y + 0.4, 0.9, 3, .gold); p.dot(16.4, y + 0.4, 1.4, 0.9, .gold); p.dot(17, y + 0.4, 0.9, 3, .gold)
            p.box(10, y, 6.6, 5.4, .gold, r: 2.2); p.box(12.3, y + 5, 2, 2.4, .gold, r: 0.3); p.box(10.2, y + 7, 6.2, 1.8, .wood, r: 0.4); star(13.3, y + 2.6, .white)
        case .hoppla:
            h.lean = 1.6 + osc(0.7) * 0.4; h.eyes = .dizzy; h.mouth = .open; h.l = .out; h.r = .out; h.y = 0
            clawd(h)
            for i in 0..<3 { let a = t * 4 + Double(i) * 2.1; star(4 + CGFloat(cos(a)) * 8, 3.4 + CGFloat(sin(a)) * 1.8, .gold) }
        case .abgelehnt:
            h.x = osc(0.5) * 1.4; h.eyes = .closed; h.mouth = .flat
            clawd(h)
            p.oval(8.6, 2, 9, 9, .red); p.sign("X", 10.6, 4, 5, .white)
        case .gestoppt:
            let sway = osc(1.4) * 0.9
            h.r = .to(10, 12 + sway * 0.6); h.gx = [1, 1, 0, -1][step(3.2, 4)]; h.mouth = .flat; h.squash = osc(1.4, 0.25) * 0.5
            clawd(h)
            let y = 1 + sway
            p.line(13.4, 9 + y, 13.4, 19.6, 1.3, .steel); p.poly([(11, y), (15.8, y), (18, y + 2.4), (18, y + 7), (15.8, y + 9.4), (11, y + 9.4), (8.8, y + 7), (8.8, y + 2.4)], .red); p.dot(10.4, y + 3.6, 6, 2.2, .white)
        case .fehler:
            h.eyes = .sad; h.mouth = .sad; h.y = 0; h.squash = 1.4; h.blush = false
            for i in 0..<5 { let u = ph(0.9, Double(i) * 0.23); p.dot(-9 + CGFloat(i) * 4.6, 5 + u * 14, 0.8, 2, .sky, alpha: 0.9) }
            clawd(h)
            p.oval(-9, 0, 8, 6, .grey); p.oval(-3, -1.6, 9, 7.6, .grey); p.oval(3, 0.4, 7, 5.6, .grey)
            if step(1.8, 6) < 2, p.look.pixelated { p.bitmap(11, 6, ["..XXX", ".XXX.", ".XX..", "XXXXX", "..XX.", ".XX..", ".X...", "X...."], .gold) }
            else if step(1.8, 6) < 2 { p.poly([(11, 4.6), (14.4, 4.6), (12.6, 8.4), (15, 8.4), (10.4, 15), (12, 10), (10, 10)], .gold) }
        case .limit:
            h.legs = .sit; h.eyes = .half; h.mouth = .sad; h.gx = 1; h.blush = false
            clawd(h)
            p.dot(16.4, 9, 1.4, 3, .steel); p.box(7.6, 7, 9, 7, .steel, r: 1); p.box(8.6, 8, 7, 5, .black, r: 0.4); if step(1.2, 2) == 0 { p.dot(9.4, 9, 1.8, 3, .red) }
        case .offline:
            h.eyes = .sad; h.gx = 1; h.mouth = .flat; h.blush = false
            clawd(h)
            p.line(7, 18.4, 10, 18.4, 1, .dark); p.line(10, 18.4, 10, 13, 1, .dark); p.box(8.4, 9, 3.4, 4, .dark, r: 0.7); p.dot(8.8, 7, 0.9, 2, .steel); p.dot(10.6, 7, 0.9, 2, .steel)
            p.box(12.6, 1, 5.4, 6, .paper, r: 1); p.dot(13.8, 3.2, 0.9, 1.8, .dark); p.dot(15.8, 3.2, 0.9, 1.8, .dark)
            if step(1, 3) == 0 { star(12, 6.6 + 1.6, .gold) }
        case .anmelden:
            let y = osc(1.8) * 0.8
            h.gx = 1; h.r = .to(9.4, 13); h.mouth = .flat
            clawd(h)
            p.oval(9.4, 2 + y, 7, 7, .gold); p.dot(11.8, 4.4 + y, 2.2, 2.2, .black); p.box(12, 8.4 + y, 1.9, 9, .gold, r: 0.4); p.dot(13.8, 13 + y, 2.4, 1.3, .gold); p.dot(13.8, 15.6 + y, 1.8, 1.3, .gold)

        // Freizeit
        case .hallo:
            h.r = .wave(osc(0.55)); h.eyes = t.truncatingRemainder(dividingBy: 2) > 1 ? .happy : .open; h.mouth = .smile
            clawd(h); for i in 0..<3 { p.dot(12.6 + CGFloat(i) * 1.4, 2.4 + CGFloat(i) * 2, 2, 0.9, .gold) }
        case .tschuess:
            let u = ph(3.4)
            h.x = -6 + u * 26; h.legs = .walk(t * 2); h.l = .wave(osc(0.5)); h.gx = -1; h.r = .to(9, 14); h.mouth = .smile
            clawd(h)
            p.at(h.x, 0) { p.box(8, 14, 7, 5, .wood, r: 0.8); p.dot(10, 12.8, 3, 0.9, .dark); p.dot(8, 16, 7, 0.9, .gold) }
        case .bereit:
            let k = step(9, 9); h.gx = k == 3 || k == 4 ? -1 : k == 6 ? 1 : 0
            if k == 7 { h.mouth = .smile }
            if ultra, k == 5 || k == 6 { h.gx = 1; bolt(11, 5, .ultra) }
            clawd(h)
        case .spaziert:
            let s = osc(7), v = cos(t / 7 * 2 * .pi)
            h.x = s * 8; h.legs = .walk(t * 1.8); h.gx = v > 0 ? 1 : -1; h.y = -abs(osc(0.55)) * 0.6; h.mouth = .smile
            p.dot(-27, 19.2, 54, 0.8, .green)
            for x in [-15, 14, 4] as [CGFloat] { p.dot(x, 16.6, 0.8, 3, .green); p.dot(x - 0.8, 15.2, 2.4, 1.7, x == 4 ? .pink : .gold) }
            clawd(h)
        case .kaffee:
            let u = ph(4), sip = u > 0.6 && u < 0.85
            h.eyes = sip ? .closed : .happy; h.mouth = sip ? .none : .smile; h.r = sip ? .to(4.5, 14) : .to(8.6, 14.4)
            clawd(h)
            let x: CGFloat = sip ? 0.4 : 8.6, y: CGFloat = sip ? 12.4 : 11.4
            mug(x, y); if !sip { steam(x + 1, y - 2) }
        case .jongliert:
            h.l = .out; h.r = .out; h.gy = -1; h.gx = osc(1.2); h.mouth = .open; h.y = 1
            Stage(p: p, t: t, costume: .none, count: count, ultra: ultra).clawd(h)   // ohne Mütze, sonst sieht man die Bälle nicht
            for (i, k) in ([.red, .sky, .gold] as [Ink]).enumerated() { let u = ph(1.5, Double(i) / 3), d: CGFloat = p.look.pixelated ? 4 : 2.8; p.oval(-9.6 + u * 19 - d / 2, 11.4 - 38 * u * (1 - u) - d / 2, d, d, k) }
        case .angelt:
            let bite = ph(5) > 0.75
            h.x = -7; h.legs = .sit; h.r = .to(7.4, 11); h.gx = 1; h.eyes = bite ? .wide : .open; h.mouth = bite ? .open : .none
            p.box(-17, 18.6, 21, 1.6, .wood, r: 0.4)
            p.at(0, -1.4) { clawd(h) }
            p.line(0, 9.6, 10, bite ? 3 : 1.6, 0.9, .wood); p.line(10, bite ? 3 : 1.6, 11.4, bite ? 10 : 16, 0.5, .paper)
            if bite { let y = 10 + osc(0.25) * 0.6; p.oval(9.4, y, 5.4, 3.2, .sky); p.poly([(14.2, y + 1.6), (16.6, y), (16.6, y + 3.2)], .sky); p.dot(10.4, y + 0.8, 0.9, 0.9, .eye) } else { p.dot(10.6, 15.6 + osc(1.3) * 0.5, 1.7, 1.7, .red) }
            p.water(5, 28) { 17.4 + 0.7 * sin($0 * 0.7 + CGFloat(t) * 2.4) }
        case .tanzt:
            let b = step(0.9, 2)
            h.lean = b == 0 ? 1.2 : -1.2; h.l = b == 0 ? .up : .out; h.r = b == 0 ? .out : .up; h.y = -abs(osc(0.9)) * 1.6; h.eyes = .happy; h.mouth = .open
            for i in 0..<9 { p.dot(-18 + CGFloat(i) * 4, 19, 3.6, 1, [.pink, .sky, .gold, .green][(i + step(1.8, 4)) % 4]) }
            p.at(0, -1) { clawd(h) }
            p.dot(-0.4, 0, 0.8, 1.4, .grey); p.sign("♪", 13, 4 + osc(0.9) * 1, 5, .pink); p.sign("♪", -15, 5 - osc(0.9) * 1, 5, .sky)
        case .gaehnt:
            let u = ph(3), open = u > 0.3 && u < 0.8
            h.eyes = open ? .closed : .half; h.mouth = open ? .yawn : .flat; h.r = open ? .up : .rest; h.l = open ? .up : .rest
            h.squash = open ? -0.8 + osc(0.75) * 0.5 : 0.6 + osc(1.5) * 0.6
            clawd(h)
            if u > 0.55 { let k = (u - 0.55) / 0.45; p.dot(6.4, 12 + k * 6, 1.2, 1.6, .sky, alpha: 1 - k * 0.6) }
            if !open { p.sign("z", 11 + ph(1.5) * 3, 9 - ph(1.5) * 6, 3, .sky) }
        case .schlaeft:
            h.legs = .sit; h.eyes = .closed; h.hat = .nightcap; h.squash = 0.8 + osc(3.4) * 0.5
            clawd(h)
            for i in 0..<2 { let u = ph(3.4, Double(i) * 0.5); p.sign(i == 0 ? "Z" : "z", 10 + u * 5, 10 - u * 9, i == 0 ? 4 : 3, .sky) }
            p.crescent(-17, 1, 6, 2, -1.4, .gold)
        case .gekitzelt:
            h.eyes = .happy; h.mouth = .open; h.x = osc(0.18) * 0.7; h.y = -abs(osc(0.6)) * 1.6
            clawd(h)
            for i in 0..<3 { let u = ph(1.5, Double(i) * 0.33); p.sign("♥", ([10, -15, 13] as [CGFloat])[i] + osc(1, Double(i) * 0.3), 11 - u * 11, 4.4 , i == 1 ? .pink : .red) }
        }
    }
}

// MARK: - Zeichnen

struct Outfit { var look: Look = .pixel; var costume: Costume = .none; var ultra = false
    /// Dunkler Rand um die ganze Szene, 0 bis 1.
    var rim: CGFloat = 0
}

enum Mascot {
    /// Zeichnet eine Szene mittig in `bounds` (y nach unten). `backing`: Gerätepunkte pro Punkt.
    static func draw(_ c: CGContext, bounds: CGRect, _ r: Reaction, t: Double, outfit: Outfit, count: Int = 2, backing: CGFloat = 2) {
        let time = min(t, r.still ?? t), s = bounds.height / 20
        c.saveGState()
        if outfit.look == .retro { c.addPath(CGPath(roundedRect: bounds, cornerWidth: 3, cornerHeight: 3, transform: nil)); c.clip() } else { c.clip(to: bounds) }
        if outfit.look.pixelated {
            let w = Int((bounds.width / s).rounded(.up)), hw = w / 2
            guard let b = CGContext(data: nil, width: w, height: 20, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { c.restoreGState(); return }
            b.setShouldAntialias(false); b.setAllowsAntialiasing(false)
            b.translateBy(x: 0, y: 20); b.scaleBy(x: 1, y: -1)
            let pen = Pen(b, outfit.look, density: 1)
            if outfit.ultra { pen.tones = Ink.ultraTones }
            if outfit.look == .retro { b.setFillColor(pen.tones[0].cg()); b.fill(CGRect(x: 0, y: 0, width: w, height: 20)) }
            b.translateBy(x: CGFloat(hw), y: 0)
            Stage(p: pen, t: time, costume: outfit.costume, count: count, ultra: outfit.ultra).draw(r)
            if let img = b.makeImage() {
                let all = CGRect(x: 0, y: 0, width: CGFloat(w) * s, height: 20 * s)
                c.interpolationQuality = .none
                c.translateBy(x: bounds.minX, y: bounds.maxY); c.scaleBy(x: 1, y: -1)
                if outfit.rim > 0, outfit.look != .retro {
                    // Dieselbe Form in Dunkel, rundherum um ein Kästchen versetzt.
                    b.setBlendMode(.sourceIn); b.setFillColor(rimColor.cg()); b.fill(CGRect(x: -hw, y: 0, width: w, height: 20))
                    if let shape = b.makeImage() {
                        c.saveGState(); c.setAlpha(outfit.rim)
                        for (x, y) in [(-s, 0), (s, 0), (0, -s), (0, s)] as [(CGFloat, CGFloat)] { c.draw(shape, in: all.offsetBy(dx: x, dy: y)) }
                        c.restoreGState()
                    }
                }
                c.draw(img, in: all)
            }
        } else {
            let rim = outfit.rim > 0
            if rim { c.setShadow(offset: .zero, blur: 2.2 * s * backing, color: rimColor.cg(outfit.rim)); c.beginTransparencyLayer(in: bounds, auxiliaryInfo: nil) }
            defer { if rim { c.endTransparencyLayer() } }
            c.translateBy(x: bounds.midX, y: bounds.minY); c.scaleBy(x: s, y: s)
            Stage(p: Pen(c, outfit.look, density: s * backing), t: time, costume: outfit.costume, count: count, ultra: outfit.ultra).draw(r)
        }
        c.restoreGState()
    }

    private static let rimColor = RGB(0x12032E)

    /// Sekunden bis zum nächsten nötigen Bild; nil = das Bild ändert sich nicht mehr.
    static func nextFrame(_ r: Reaction, _ t: Double) -> Double? {
        if let s = r.still, t > s { return nil }
        return 1 / r.fps
    }
}
