import Cocoa

// Der "Stift": zeichnet einfache Formen in sechs verschiedenen Stilen.
//
// Alle Szenen sind in Kästchen beschrieben: 20 Kästchen hoch, x = 0 ist die Mitte, y = 0 oben, y = 20 der Boden.
// Die Pixelstile zeichnen zuerst in ein Bild mit genau diesen Kästchen und vergrößern es dann ohne Weichzeichnen.

enum Look: String, CaseIterable {
    case klassik, pixel, weich, block, neon, retro

    var name: String {
        switch self {
        case .klassik: return "Klassik"
        case .pixel: return "Pixel"
        case .weich: return "Knuddel"
        case .block: return "3D"
        case .neon: return "Neon"
        case .retro: return "Retro"
        }
    }
    var pixelated: Bool { [.klassik, .pixel, .retro].contains(self) }
}

struct RGB {
    var r, g, b: CGFloat
    init(_ v: UInt32) { r = CGFloat(v >> 16 & 255) / 255; g = CGFloat(v >> 8 & 255) / 255; b = CGFloat(v & 255) / 255 }
    func mix(_ o: RGB, _ k: CGFloat) -> RGB { var x = self; x.r += (o.r - r) * k; x.g += (o.g - g) * k; x.b += (o.b - b) * k; return x }
    var light: RGB { mix(RGB(0xFFFFFF), 0.32) }
    var dark: RGB { mix(RGB(0x1A0A20), 0.36) }
    func cg(_ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

enum Ink {
    case body, eye, black, white, paper, line, grey, dark, steel, wood, gold, red, green, blue, sky, purple, pink, ultra, violet, lilac

    var rgb: RGB {
        switch self {
        case .body: return RGB(0xDD7A57)
        case .eye: return RGB(0x24140F)
        case .black: return RGB(0x1B1A22)
        case .white: return RGB(0xFFFFFF)
        case .paper: return RGB(0xF4EFE4)
        case .line: return RGB(0x8C8378)
        case .grey: return RGB(0x8F96A0)
        case .dark: return RGB(0x4B515C)
        case .steel: return RGB(0xB9C2CC)
        case .wood: return RGB(0x9A6540)
        case .gold: return RGB(0xF5C543)
        case .red: return RGB(0xEF5350)
        case .green: return RGB(0x6CCB6E)
        case .blue: return RGB(0x4F7FE0)
        case .sky: return RGB(0x74C7F2)
        case .purple: return RGB(0xA27BE8)
        case .pink: return RGB(0xF58FB0)
        case .ultra: return RGB(0xB061FF)
        case .violet: return RGB(0x6326C4)
        case .lilac: return RGB(0xE2D0FF)
        }
    }

    /// Leuchtfarben für den Neon-Stil.
    var neon: RGB {
        switch self {
        case .body: return RGB(0xFF7A45)
        case .eye: return RGB(0xFFF1D6)
        case .black: return RGB(0x0A1020)
        case .white, .paper: return RGB(0xE8F6FF)
        case .line, .grey, .steel: return RGB(0x8FD0FF)
        case .dark: return RGB(0x6C8CC8)
        case .wood: return RGB(0xFFB066)
        case .gold: return RGB(0xFFE14D)
        case .red: return RGB(0xFF3B5C)
        case .green: return RGB(0x4DFF9A)
        case .blue: return RGB(0x4D8BFF)
        case .sky: return RGB(0x35E0FF)
        case .purple: return RGB(0xC46BFF)
        case .pink: return RGB(0xFF5FC4)
        case .ultra: return RGB(0xC95CFF)
        case .violet: return RGB(0x7B3DFF)
        case .lilac: return RGB(0xE2D0FF)
        }
    }

    /// Vier Töne wie auf einem alten Handheld (0 = Hintergrund, 3 = fast schwarz).
    var tone: Int {
        switch self {
        case .eye, .black, .white, .paper: return 0
        case .lilac: return 3
        case .sky, .pink, .steel, .green, .violet: return 1
        case .ultra, .gold, .line, .grey, .red, .purple, .wood, .blue: return 2
        case .body, .dark: return 3
        }
    }
    static let tones = [RGB(0xC5D96B), RGB(0x8FAF45), RGB(0x4F7A33), RGB(0x1F3D22)]
    /// Bei Ultracode wird der ganze Handheld-Bildschirm lila.
    static let ultraTones = [RGB(0xD6BEFF), RGB(0xA77CEB), RGB(0x6D3CC4), RGB(0x2B0F5E)]
}

final class Pen {
    let c: CGContext
    let look: Look
    /// Gerätepunkte pro Kästchen, nur für das Leuchten im Neon-Stil.
    let density: CGFloat
    /// Ultracode: Tinten, die in der laufenden Szene gegen lila getauscht werden.
    var swap: [Ink: Ink] = [:]
    var tones = Ink.tones

    init(_ c: CGContext, _ look: Look, density: CGFloat) { self.c = c; self.look = look; self.density = density }

    private var snap: Bool { look.pixelated }
    private func rgb(_ ink: Ink) -> RGB {
        if look == .retro { return tones[ink.tone] }
        let i = swap[ink] ?? ink
        return look == .neon ? i.neon : i.rgb
    }

    private func snapped(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        guard snap else { return CGRect(x: x, y: y, width: w, height: h) }
        let x0 = (x + 0.001).rounded(), y0 = (y + 0.001).rounded()
        return CGRect(x: x0, y: y0, width: max(1, (x + w + 0.001).rounded() - x0), height: max(1, (y + h + 0.001).rounded() - y0))
    }

    /// Verschiebt (und dreht) alles, was in `f` gezeichnet wird.
    func at(_ x: CGFloat, _ y: CGFloat, rot: CGFloat = 0, _ f: () -> Void) {
        c.saveGState()
        c.translateBy(x: snap ? x.rounded() : x, y: snap ? y.rounded() : y)
        let r = snap ? (rot / 15).rounded() * 15 : rot
        if r != 0 { c.rotate(by: r * .pi / 180) }
        f()
        c.restoreGState()
    }

    /// Neigt alles darüber zur Seite, der Fußpunkt bleibt stehen. Pixelstile verschieben um ganze Pixel statt zu drehen.
    func lean(_ k: CGFloat, foot y: CGFloat, _ f: () -> Void) {
        guard k != 0 else { return f() }
        c.saveGState()
        c.translateBy(x: 0, y: y)
        if snap { c.translateBy(x: (k * 1.2).rounded(), y: 0) } else { c.rotate(by: k * 6 * .pi / 180) }
        c.translateBy(x: 0, y: -y)
        f()
        c.restoreGState()
    }

    // MARK: Formen

    private func gradient(_ path: CGPath, _ i: Ink) {
        let r = path.boundingBoxOfPath, k = rgb(i)
        c.saveGState()
        c.addPath(path); c.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [k.light.cg(), k.cg(), k.mix(k.dark, 0.5).cg()] as CFArray, locations: [0, 0.4, 1])!
        c.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.minY), end: CGPoint(x: r.minX + r.width * 0.15, y: r.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    private func glow(_ path: CGPath, _ i: Ink, width: CGFloat = 0.62, fill: CGFloat = 0.2) {
        let k = rgb(i)
        c.saveGState()
        c.addPath(path); c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fillPath()
        c.addPath(path); c.setFillColor(k.cg(fill)); c.fillPath()
        c.setShadow(offset: .zero, blur: 1.7 * density, color: k.cg(0.95))
        c.setLineWidth(width); c.setLineJoin(.round); c.setLineCap(.round)
        c.setStrokeColor(k.mix(RGB(0xFFFFFF), 0.25).cg())
        c.addPath(path); c.strokePath()
        c.restoreGState()
    }

    /// Schiebt eine Kopie nach rechts oben: die Seitenflächen im 3D-Stil.
    private func extrude(_ path: CGPath, _ i: Ink, depth: CGFloat) {
        let steps = 6
        for s in (0...steps).reversed() {
            let d = depth * CGFloat(s) / CGFloat(steps)
            var m = CGAffineTransform(translationX: d, y: -d * 0.8)
            guard let p = path.copy(using: &m) else { continue }
            c.addPath(p)
            c.setFillColor(rgb(i).mix(rgb(i).dark, 1.15).cg())
            c.fillPath()
        }
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ i: Ink, r: CGFloat? = nil) {
        guard w > 0, h > 0 else { return }
        let q = snapped(x, y, w, h), k = rgb(i)
        switch look {
        case .klassik: c.setFillColor(k.cg()); c.fill(q)
        case .retro:
            // Helles wäre auf dem hellen Bildschirm unsichtbar: mit Rand zeichnen.
            let edge = (i == .white || i == .paper) && q.width >= 3 && q.height >= 2
            c.setFillColor(edge ? tones[2].cg() : k.cg()); c.fill(q)
            if edge, q.height >= 3 { c.setFillColor(k.cg()); c.fill(q.insetBy(dx: 1, dy: 1)) }
        case .pixel:
            c.setFillColor(k.cg()); c.fill(q)
            guard q.width >= 3, q.height >= 3 else { return }
            c.setFillColor(k.mix(k.dark, 0.75).cg())
            c.fill(CGRect(x: q.minX, y: q.maxY - 1, width: q.width, height: 1))
            c.fill(CGRect(x: q.maxX - 1, y: q.minY + 1, width: 1, height: q.height - 1))
            c.setFillColor(k.mix(k.light, 0.85).cg())
            c.fill(CGRect(x: q.minX, y: q.minY, width: q.width - 1, height: 1))
        case .weich:
            gradient(CGPath(roundedRect: q, cornerWidth: min(r ?? min(w, h) * 0.3, w / 2), cornerHeight: min(r ?? min(w, h) * 0.3, h / 2), transform: nil), i)
        case .block:
            let p = CGPath(rect: q, transform: nil), d = min(1.5, 0.35 + min(w, h) * 0.16)
            // obere Fläche hell, rechte dunkel, vorn leichter Verlauf
            c.setFillColor(k.mix(k.light, 1.1).cg())
            c.addLines(between: [CGPoint(x: q.minX, y: q.minY), CGPoint(x: q.minX + d, y: q.minY - d * 0.8), CGPoint(x: q.maxX + d, y: q.minY - d * 0.8), CGPoint(x: q.maxX, y: q.minY)]); c.fillPath()
            c.setFillColor(k.dark.cg())
            c.addLines(between: [CGPoint(x: q.maxX, y: q.minY), CGPoint(x: q.maxX + d, y: q.minY - d * 0.8), CGPoint(x: q.maxX + d, y: q.maxY - d * 0.8), CGPoint(x: q.maxX, y: q.maxY)]); c.fillPath()
            c.saveGState(); c.addPath(p); c.clip()
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [k.mix(k.light, 0.35).cg(), k.mix(k.dark, 0.25).cg()] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(g, start: CGPoint(x: q.minX, y: q.minY), end: CGPoint(x: q.minX, y: q.maxY), options: [])
            c.restoreGState()
        case .neon:
            if i == .black { c.setFillColor(k.cg()); c.fill(q); return }
            let rr = min(r ?? 0.7, w / 2, h / 2)
            if min(w, h) < 1.3 { dot(x, y, w, h, i); return }
            glow(CGPath(roundedRect: q.insetBy(dx: 0.3, dy: 0.3), cornerWidth: rr, cornerHeight: rr, transform: nil), i)
        }
    }

    /// Einfarbige Fläche ohne Effekt: Linien auf Papier, kleine Details.
    func dot(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ i: Ink, alpha: CGFloat = 1) {
        guard w > 0, h > 0 else { return }
        let q = snapped(x, y, w, h)
        c.saveGState()
        c.setFillColor(rgb(i).cg(look == .retro ? 1 : alpha))
        if look == .neon, i == .black { c.fill(q) }
        else if snap { c.fill(q) }
        else {
            if look == .neon { c.setShadow(offset: .zero, blur: 1.2 * density, color: rgb(i).cg(0.9 * alpha)) }
            let r = look == .block ? 0.12 : min(w, h) * 0.45
            c.addPath(CGPath(roundedRect: q, cornerWidth: min(r, w / 2), cornerHeight: min(r, h / 2), transform: nil)); c.fillPath()
        }
        c.restoreGState()
    }

    /// Ein Kreis als Pixelzeilen.
    private func round(_ q: CGRect) -> [CGRect] {
        let rx = q.width / 2, ry = q.height / 2, limit: CGFloat = min(q.width, q.height) <= 3 ? 0.85 : 1
        guard min(q.width, q.height) > 2 else { return [q] }
        return (0..<Int(q.height)).compactMap { row in
            let dy = (CGFloat(row) + 0.5 - ry) / ry
            let cells = (0..<Int(q.width)).filter { let dx = (CGFloat($0) + 0.5 - rx) / rx; return dx * dx + dy * dy <= limit }
            guard let a = cells.first, let b = cells.last else { return nil }
            return CGRect(x: q.minX + CGFloat(a), y: q.minY + CGFloat(row), width: CGFloat(b - a + 1), height: 1)
        }
    }

    /// Kleines, von Hand gesetztes Pixelbild (nur für die Pixelstile): `ink` = Pixel.
    func bitmap(_ x: CGFloat, _ y: CGFloat, _ rows: [String], _ i: Ink, ink: Character = "X") {
        let o = snapped(x, y, 1, 1).origin
        c.setFillColor(rgb(i).cg())
        for (r, row) in rows.enumerated() {
            for (n, ch) in row.enumerated() where ch == ink { c.fill(CGRect(x: o.x + CGFloat(n), y: o.y + CGFloat(r), width: 1, height: 1)) }
        }
    }

    /// Mondsichel: ein Kreis, aus dem ein zweiter, um (dx, dy) versetzter fehlt.
    func crescent(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat, _ dx: CGFloat, _ dy: CGFloat, _ i: Ink) {
        if snap {
            bitmap(x, y, [".XX...", "XX....", "XX....", "XXX..X", ".XXXXX", "..XXX."], i)
            return
        }
        let full = CGPath(ellipseIn: CGRect(x: x, y: y, width: d, height: d), transform: nil)
        let m = full.subtracting(CGPath(ellipseIn: CGRect(x: x + dx, y: y + dy, width: d, height: d), transform: nil))
        if look == .neon { glow(m, i) } else { gradient(m, i) }
    }

    /// Wasser von x0 bis x1; `top` gibt die Höhe der Oberfläche an.
    func water(_ x0: CGFloat, _ x1: CGFloat, _ top: (CGFloat) -> CGFloat) {
        let xs = stride(from: x0, through: x1, by: snap ? 1 : 0.5).map { $0 }
        if look != .weich, look != .neon {
            for x in xs where x < x1 { let y = top(x); dot(x, y, snap ? 1 : 0.6, 20 - y, .blue); dot(x, y, snap ? 1 : 0.6, 0.9, .sky) }
            return
        }
        poly([(x0, 21)] + xs.map { ($0, top($0)) } + [(x1, 21)], .blue)
        for (a, b) in zip(xs, xs.dropFirst()) { line(a, top(a), b, top(b), 0.9, .sky) }
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ i: Ink) {
        var q = snapped(x, y, w, h)
        if snap { q.size = CGSize(width: max(1, w.rounded()), height: max(1, h.rounded())) }   // Kreise behalten beim Bewegen ihre Größe
        let k = rgb(i), p = CGPath(ellipseIn: q, transform: nil)
        switch look {
        case .klassik: c.setFillColor(k.cg()); c.fill(round(q))
        case .retro:
            let edge = i == .white || i == .paper
            c.setFillColor(edge ? tones[2].cg() : k.cg()); c.fill(round(q))
            if edge, q.width >= 4, q.height >= 4 { c.setFillColor(k.cg()); c.fill(round(q.insetBy(dx: 1, dy: 1))) }
        case .pixel:
            guard q.width >= 4, q.height >= 4 else { c.setFillColor(k.cg()); c.fill(round(q)); return }
            c.setFillColor(k.mix(k.dark, 0.7).cg()); c.fill(round(q))
            let inside = round(q).flatMap { a in round(q.offsetBy(dx: -1, dy: -1)).map { a.intersection($0) } }.filter { !$0.isNull && !$0.isEmpty }
            c.setFillColor(k.cg()); c.fill(inside)
            c.setFillColor(k.light.cg()); c.fill(CGRect(x: q.minX + (q.width / 4).rounded(), y: q.minY + 1, width: max(1, (q.width / 4).rounded()), height: 1))
        case .weich, .block:
            c.saveGState(); c.addPath(p); c.clip()
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [k.light.cg(), k.cg(), k.mix(k.dark, look == .block ? 1 : 0.7).cg()] as CFArray, locations: [0, 0.5, 1])!
            c.drawRadialGradient(g, startCenter: CGPoint(x: q.minX + q.width * 0.35, y: q.minY + q.height * 0.3), startRadius: 0,
                                 endCenter: CGPoint(x: q.midX, y: q.midY), endRadius: max(w, h) * 0.62, options: [.drawsAfterEndLocation])
            c.restoreGState()
        case .neon: glow(CGPath(ellipseIn: q.insetBy(dx: 0.3, dy: 0.3), transform: nil), i)
        }
    }

    func poly(_ pts: [(CGFloat, CGFloat)], _ i: Ink) {
        let m = CGMutablePath()
        m.addLines(between: pts.map { CGPoint(x: $0.0, y: $0.1) }); m.closeSubpath()
        switch look {
        case .klassik, .retro, .pixel: c.setFillColor(rgb(i).cg()); c.addPath(m); c.fillPath()
        case .weich:
            let round = m.copy(strokingWithWidth: 0.9, lineCap: .round, lineJoin: .round, miterLimit: 1)
            c.setFillColor(rgb(i).cg()); c.addPath(round); c.fillPath()
            gradient(m, i)
        case .block: extrude(m, i, depth: 0.9); gradient(m, i)
        case .neon: glow(m, i)
        }
    }

    func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ w: CGFloat, _ i: Ink) {
        if snap {
            let n = max(1, Int(max(abs(x2 - x1), abs(y2 - y1)).rounded())), s = max(1, w.rounded())
            c.setFillColor(rgb(i).cg())
            for k in 0...n {
                let u = CGFloat(k) / CGFloat(n)
                c.fill(CGRect(x: (x1 + (x2 - x1) * u - s / 2 + 0.001).rounded(), y: (y1 + (y2 - y1) * u - s / 2 + 0.001).rounded(), width: s, height: s))
            }
            return
        }
        let m = CGMutablePath()
        m.move(to: CGPoint(x: x1, y: y1)); m.addLine(to: CGPoint(x: x2, y: y2))
        if look == .neon {
            c.saveGState()
            c.setShadow(offset: .zero, blur: 1.6 * density, color: rgb(i).cg(0.95))
            c.setStrokeColor(rgb(i).mix(RGB(0xFFFFFF), 0.2).cg()); c.setLineWidth(max(0.6, w * 0.55)); c.setLineCap(.round)
            c.addPath(m); c.strokePath(); c.restoreGState()
            return
        }
        let body = m.copy(strokingWithWidth: w, lineCap: look == .weich ? .round : .butt, lineJoin: .round, miterLimit: 2)
        if look == .block, w >= 1.5 { extrude(body, i, depth: min(1, w * 0.35)) }
        gradient(body, i)
    }

    // MARK: Zeichen

    private static let glyphs: [Character: [String]] = [
        "?": ["###", "..#", ".##", "...", ".#."], "!": ["##", "##", "##", "..", "##"], "Z": ["####", "..#.", ".#..", "####"], "z": ["###", ".#.", "###"],
        "+": [".#.", "###", ".#."], "-": ["###"], "x": ["#.#", ".#.", "#.#"], "X": ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
        "v": ["....#", "...##", "#.##.", "###..", ".#..."], "♥": [".#.#.", "#####", ".###.", "..#.."], "♪": [".##", ".##", ".#.", "##.", "##."],
        "♫": ["#####", "#...#", "#...#", "##.##", "##.##"], ">": ["#..", ".#.", "#.."], "*": ["#.#", ".#.", "#.#"], "…": ["#.#.#"],
        "1": [".#", "##", ".#", ".#"],
    ]

    /// Zeichen mit der linken oberen Ecke bei (x, y) und der Höhe `h`.
    func sign(_ ch: Character, _ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ i: Ink) {
        if snap {
            guard let g = Self.glyphs[ch] else { return }
            c.setFillColor(look == .retro && i.tone == 1 ? tones[2].cg() : rgb(i).cg())
            for (r, row) in g.enumerated() { for (k, on) in row.enumerated() where on == "#" { c.fill(CGRect(x: x.rounded() + CGFloat(k), y: y.rounded() + CGFloat(r), width: 1, height: 1)) } }
            return
        }
        switch ch {
        case "v":
            line(x, y + h * 0.55, x + h * 0.35, y + h * 0.9, h * 0.24, i); line(x + h * 0.35, y + h * 0.9, x + h, y + h * 0.1, h * 0.24, i); return
        case "X", "x":
            line(x, y, x + h, y + h, h * 0.24, i); line(x + h, y, x, y + h, h * 0.24, i); return
        case "♥":
            let m = CGMutablePath()
            m.move(to: CGPoint(x: x + h / 2, y: y + h))
            m.addCurve(to: CGPoint(x: x + h / 2, y: y + h * 0.28), control1: CGPoint(x: x - h * 0.55, y: y + h * 0.35), control2: CGPoint(x: x + h * 0.1, y: y - h * 0.35))
            m.addCurve(to: CGPoint(x: x + h / 2, y: y + h), control1: CGPoint(x: x + h * 0.9, y: y - h * 0.35), control2: CGPoint(x: x + h * 1.55, y: y + h * 0.35))
            m.closeSubpath()
            if look == .neon { glow(m, i) } else { if look == .block { extrude(m, i, depth: 0.7) }; gradient(m, i) }
            return
        default: break
        }
        let base = NSFont.systemFont(ofSize: h * 1.36, weight: .black)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: h * 1.36) } ?? base
        let k = look == .neon ? rgb(i).mix(RGB(0xFFFFFF), 0.25) : rgb(i)
        let lineRef = CTLineCreateWithAttributedString(NSAttributedString(string: String(ch), attributes: [.font: font, .foregroundColor: NSColor(cgColor: k.cg()) ?? .white]))
        let b = CTLineGetBoundsWithOptions(lineRef, .useGlyphPathBounds)
        func put(_ dx: CGFloat, _ dy: CGFloat) {
            c.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            c.textPosition = CGPoint(x: x - b.minX + dx, y: y + b.maxY + dy)
            CTLineDraw(lineRef, c)
        }
        c.saveGState()
        if look == .neon { c.setShadow(offset: .zero, blur: 1.8 * density, color: rgb(i).cg()) }
        if look == .block {
            let d = CTLineCreateWithAttributedString(NSAttributedString(string: String(ch), attributes: [.font: font, .foregroundColor: NSColor(cgColor: rgb(i).dark.cg()) ?? .black]))
            for s in [0.6, 0.4, 0.2] as [CGFloat] {
                c.textMatrix = CGAffineTransform(scaleX: 1, y: -1); c.textPosition = CGPoint(x: x - b.minX + s, y: y + b.maxY - s); CTLineDraw(d, c)
            }
        }
        put(0, 0)
        c.restoreGState()
    }
}
