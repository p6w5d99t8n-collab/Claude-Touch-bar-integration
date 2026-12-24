import Cocoa

/// Große Ziffern für den Countdown, gezeichnet wie die Figur: aus Klötzchen, weich, räumlich, leuchtend oder auf dem grünen Bildschirm.
enum Digits {
    /// Ein Klötzchen ist zwei mal zwei Pixel der Figur in der großen Leiste groß.
    private static let cell: CGFloat = 3, pixel: CGFloat = 1.5
    /// Rand des kleinen Bildschirms im Retro-Stil und Tiefe der Klötze im 3D-Stil.
    private static let margin: CGFloat = 5, depth: CGFloat = 1.5

    /// Alle Ziffern sind gleich breit, damit beim Zählen nichts wackelt.
    private static func rows(_ ch: Character) -> [String] {
        if ch == ":" { return ["..", "XX", "XX", "..", "XX", "XX", ".."] }
        let g = WeekArt.big[ch] ?? []
        return g.first?.count == 4 ? g.map { "." + $0 } : g
    }

    private static func cells(_ s: String) -> (on: Set<[Int]>, width: Int) {
        var on: Set<[Int]> = [], x = 0
        for ch in s {
            let g = rows(ch)
            for (r, row) in g.enumerated() { for (n, mark) in row.enumerated() where mark == "X" { on.insert([x + n, r]) } }
            x += (g.first?.count ?? 0) + 1
        }
        return (on, max(0, x - 1))
    }

    /// Umrisse der runden Mac-Schrift. Der Doppelpunkt steht auf halber Höhe der Ziffern.
    private static func curves(_ s: String, _ weight: NSFont.Weight) -> (path: CGPath, width: CGFloat) {
        let plain = NSFont.systemFont(ofSize: 26, weight: weight), font = plain.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 26) } ?? plain
        func glyph(_ ch: Character) -> (CGPath, CGFloat) {
            var u = Array(String(ch).utf16), g = [CGGlyph](repeating: 0, count: u.count), advance = CGSize.zero
            CTFontGetGlyphsForCharacters(font, &u, &g, u.count)
            CTFontGetAdvancesForGlyphs(font, .horizontal, g, &advance, 1)
            return (CTFontCreatePathForGlyph(font, g[0], nil) ?? CGMutablePath(), advance.width)
        }
        let all = CGMutablePath(), wide = "0123456789".map { glyph($0).1 }.max()!, half = glyph("0").0.boundingBoxOfPath.midY
        var x: CGFloat = 0
        for ch in s {
            let (p, own) = glyph(ch), box = p.boundingBoxOfPath, w = ch == ":" ? own : wide
            all.addPath(p, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: x + w / 2 - box.midX, ty: ch == ":" ? box.midY : half))
            x += w
        }
        return (all, x)
    }

    static func width(_ s: String, _ look: Look) -> CGFloat {
        switch look {
        case .klassik, .pixel: return CGFloat(cells(s).width) * cell
        case .block: return CGFloat(cells(s).width) * cell + depth
        case .retro: return CGFloat(cells(s).width) * cell + 2 * margin
        case .weich: return curves(s, .heavy).width
        case .neon: return curves(s, .bold).width
        }
    }

    /// `edge`: Dahinter liegt eine Welt, dann bekommen die Ziffern einen dunklen Rand.
    static func draw(_ s: String, _ c: CGContext, right: CGFloat, middle: CGFloat, look: Look, ultra: Bool, edge: Bool) {
        let left = right - width(s, look)
        c.saveGState()
        defer { c.restoreGState() }
        func rim(_ p: CGPath) {
            guard edge else { return }
            c.addPath(p); c.setLineWidth(3); c.setLineJoin(look == .weich || look == .neon ? .round : .miter)
            c.setStrokeColor(CGColor(gray: 0, alpha: 0.85)); c.strokePath()
        }
        func shade(_ p: CGPath, _ colors: [RGB]) {
            let b = p.boundingBoxOfPath
            c.saveGState(); c.addPath(p); c.clip()
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map { $0.cg() } as CFArray, locations: nil)!
            c.drawLinearGradient(g, start: CGPoint(x: b.minX, y: b.minY), end: CGPoint(x: b.minX, y: b.maxY), options: [])
            c.restoreGState()
        }
        if look == .weich || look == .neon {
            var move = CGAffineTransform(translationX: left, y: middle)
            let p = curves(s, look == .weich ? .heavy : .bold).path.copy(using: &move)!
            rim(p)
            if look == .weich { shade(p, [RGB(0xFFFFFF), RGB(0xF4EFE4), RGB(0xC9BEB4)]); return }
            // Wie die Figur: eine leuchtende Röhre außen herum, innen nur ein Schimmer
            let k = (ultra ? Ink.ultra : .body).neon
            c.addPath(p); c.setFillColor(k.cg(0.25)); c.fillPath()
            c.setShadow(offset: .zero, blur: 2.5 * abs(c.ctm.a), color: k.cg(0.95))
            c.addPath(p); c.setLineWidth(1.2); c.setLineJoin(.round); c.setStrokeColor(k.mix(RGB(0xFFFFFF), 0.45).cg()); c.strokePath()
            return
        }
        let on = cells(s).on, x = left + (look == .retro ? margin : 0), y = middle - 3.5 * cell, p = CGMutablePath()
        for a in on { p.addRect(CGRect(x: x + CGFloat(a[0]) * cell, y: y + CGFloat(a[1]) * cell, width: cell, height: cell)) }
        func paint(_ path: CGPath, _ k: RGB) { c.addPath(path); c.setFillColor(k.cg()); c.fillPath() }
        switch look {
        case .retro:
            let tones = ultra ? Ink.ultraTones : Ink.tones
            paint(CGPath(roundedRect: CGRect(x: left, y: middle - 15, width: right - left, height: 30), cornerWidth: 3, cornerHeight: 3, transform: nil), tones[0])
            paint(p, tones[3])
        case .pixel:
            let k = Ink.paper.rgb, dark = CGMutablePath()
            for a in on {
                let q = CGRect(x: x + CGFloat(a[0]) * cell, y: y + CGFloat(a[1]) * cell, width: cell, height: cell)
                if !on.contains([a[0], a[1] + 1]) { dark.addRect(CGRect(x: q.minX, y: q.maxY - pixel, width: cell, height: pixel)) }
                if !on.contains([a[0] + 1, a[1]]) { dark.addRect(CGRect(x: q.maxX - pixel, y: q.minY, width: pixel, height: cell)) }
            }
            rim(p); paint(p, k); paint(dark, k.mix(k.dark, 0.75))
        case .block:
            // Die Seiten schieben sich nach rechts oben, vorn liegt ein leichter Verlauf.
            let back = CGMutablePath()
            for i in 1...3 { let d = depth * CGFloat(i) / 3; back.addPath(p, transform: CGAffineTransform(translationX: d, y: -d)) }
            rim(back); rim(p); paint(back, RGB(0x8C8378)); shade(p, [RGB(0xFFFFFF), RGB(0xE2DACE)])
        default: rim(p); paint(p, RGB(0xFFFFFF))
        }
    }
}
