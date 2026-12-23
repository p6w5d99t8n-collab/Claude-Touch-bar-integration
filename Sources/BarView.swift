import Cocoa

// Alles, was auf der Touch Bar zu sehen ist: das kleine Tier und die aufgeklappte Leiste.

private let clay = NSColor(srgbRed: 0.85, green: 0.47, blue: 0.34, alpha: 1)

/// Aussehen, das du ausgesucht hast. Gilt für alle Ansichten.
enum Settings {
    private static let d = UserDefaults.standard
    static var look: Look {
        get { d.string(forKey: "look").flatMap(Look.init) ?? .pixel }
        set { d.set(newValue.rawValue, forKey: "look") }
    }
    /// Großes Tier ohne Wort darunter.
    static var big: Bool { get { d.bool(forKey: "big") } set { d.set(newValue, forKey: "big") } }
    static var costumes: Bool { get { d.object(forKey: "costumes") as? Bool ?? true } set { d.set(newValue, forKey: "costumes") } }
    /// Große Leiste immer offen; mit ✕ wird sie klein.
    static var expanded: Bool { get { d.object(forKey: "expanded") as? Bool ?? true } set { d.set(newValue, forKey: "expanded") } }
    /// Auch wenn die Leiste klein ist: bei Start und Ende einer Antwort kurz aufklappen.
    static var flashes: Bool { get { d.bool(forKey: "flashesWhenSmall") } set { d.set(newValue, forKey: "flashesWhenSmall") } }
    /// Welt ohne Ultracode.
    static var world: World { get { d.string(forKey: "world").flatMap(World.init) ?? .wiese } set { d.set(newValue.rawValue, forKey: "world") } }
    static var limitPace: LimitPace { get { d.string(forKey: "limitPace").flatMap(LimitPace.init) ?? .dynamisch } set { d.set(newValue.rawValue, forKey: "limitPace") } }
    static var asksAfterAnswer: Bool { get { d.object(forKey: "asksAfterAnswer") as? Bool ?? true } set { d.set(newValue, forKey: "asksAfterAnswer") } }
    /// Grafik für das Wochenlimit im kleinen Fenster.
    static var weekArt: WeekArt { get { d.string(forKey: "weekArt").flatMap(WeekArt.init) ?? .kaffee } set { d.set(newValue.rawValue, forKey: "weekArt") } }
    /// nil = wie der Mac.
    static var language: Language? {
        get { d.string(forKey: "language").flatMap(Language.init) }
        set { d.set(newValue?.rawValue, forKey: "language"); Language.current = newValue ?? .system() }
    }
    static var outfit: Outfit { Outfit(look: look, costume: costumes ? .forDate(Date()) : .none) }
}

/// Zeichnet das Tier und plant selbst das nächste nötige Bild.
class AnimatedView: NSView {
    private(set) var reaction = Reaction.bereit
    var outfit = Outfit() { didSet { needsDisplay = true } }
    /// Ultracode ist im gezeigten Chat eingeschaltet: lila Akzente und die lila Welt dahinter.
    var ultracode = false { didSet { if ultracode != oldValue { needsDisplay = true; schedule() } } }
    /// So viele Agents arbeiten gerade: Je mehr, desto wilder die Ultracode-Welt.
    var agents = 0 { didSet { if agents != oldValue { needsDisplay = true; schedule() } } }
    /// Wie hoch die Wiese stehen soll, 0 bis 1; nil = schwarz. Bei Ultracode ist stattdessen die lila Welt da.
    var meadow: CGFloat? { didSet { if meadow != oldValue { needsDisplay = true; schedule() } } }
    private var grown = Lawn()
    var lawn: Lawn { frozen.map { Lawn(part: meadow ?? 0, clock: $0) } ?? grown }
    var hasWorld: Bool { ultracode || meadow != nil }
    /// Im Sturm und im hohen Gras bekommt das Tier einen dunklen Rand, damit es sich vom hellen Hintergrund abhebt.
    var dressed: Outfit { var o = outfit; o.ultra = ultracode; o.rim = ultracode ? min(1, weather.power * 2.5) : meadow != nil ? min(1, lawn.part * 3) : 0; return o }
    var count = 2
    private var start = CACurrentMediaTime()
    private var timer: Timer?
    /// Für Testbilder: feste Zeit statt der Uhr.
    var frozen: Double?
    /// Gerade verdeckt: nicht weiterzeichnen.
    var paused = false { didSet { if paused != oldValue { schedule() } } }

    override var isFlipped: Bool { true }
    var time: Double { frozen ?? CACurrentMediaTime() - start }
    /// Die Ultracode-Welt läuft über einen Szenenwechsel hinweg weiter. Steht das Tier still und ist kein Agent da, steht auch sie.
    private var sky = Weather()
    var weather: Weather { frozen.map { Weather(power: Weather.power(agents: agents), clock: $0) } ?? sky }
    private var worldFrame: Double? { ultracode ? sky.nextFrame(agents: agents) : meadow.flatMap { grown.nextFrame(goal: $0) } }
    func blowOn() {
        guard hasWorld, frozen == nil, worldFrame != nil || Mascot.nextFrame(reaction, time) != nil else { return }
        if ultracode { sky.advance(to: CACurrentMediaTime(), agents: agents) } else if let meadow { grown.advance(to: CACurrentMediaTime(), goal: meadow) }
    }
    /// Während der Gitarren-Nummer hat die ihre eigene Bühne; die Welt blendet erst ein, wenn sie ausklingt.
    var worldAlpha: CGFloat { reaction == .rockt ? CGFloat(max(0, min(1, (time - Rock.length + 0.7) / 0.7))) : 1 }

    func setReaction(_ r: Reaction) {
        if r != reaction { reaction = r; start = CACurrentMediaTime() }
        needsDisplay = true
        schedule()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        needsDisplay = true
        schedule()
    }

    /// Etwas anderes als das Tier bewegt sich gerade (z. B. der Füllbalken beim Halten).
    var extraFrame: Double? { nil }
    /// Sekunden bis zum nächsten nötigen Bild; nil = steht still.
    var nextFrame: Double? { [extraFrame, worldFrame, Mascot.nextFrame(reaction, time)].compactMap { $0 }.min() }

    func schedule() {
        timer?.invalidate()
        timer = nil
        guard window != nil, frozen == nil, !paused, let d = nextFrame else { return }
        let t = Timer(timeInterval: max(d, 1 / 30), repeats: false) { [weak self] _ in
            self?.needsDisplay = true
            self?.schedule()
        }
        t.tolerance = d * 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}

/// Das kleine Fenster neben Helligkeit und Lautstärke: rennende Agents, das Wochenlimit oder, wenn die große Leiste zu ist, das Tier.
final class TrayView: AnimatedView {
    static let size = NSSize(width: 54, height: 30)
    var big = false { didSet { needsDisplay = true } }
    /// Wie viele andere Chats gerade arbeiten.
    var others = 0 { didSet { if others != oldValue { needsDisplay = true } } }
    var onTap: (() -> Void)?

    enum Inside { case animal, race, week }
    var inside = Inside.animal { didSet { if inside != oldValue { needsDisplay = true; schedule() } } }
    var week = Week() { didSet { if week != oldValue { needsDisplay = true } } }
    var weekArt = WeekArt.kaffee { didSet { if weekArt != oldValue { needsDisplay = true; schedule() } } }
    private var race = Race()
    /// Sind die Agents fertig, laufen sie erst noch aus dem Bild.
    private var visible: Inside { inside == .week && frozen == nil && !race.empty ? .race : inside }
    override var nextFrame: Double? {
        switch visible {
        case .animal: return super.nextFrame
        case .race: return 1 / 24
        case .week: return weekArt.frame
        }
    }

    override var intrinsicContentSize: NSSize { Self.size }
    override init(frame: NSRect) {
        super.init(frame: frame)
        let tap = NSClickGestureRecognizer(target: self, action: #selector(tapped))
        tap.allowedTouchTypes = .direct
        addGestureRecognizer(tap)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func tapped() { onTap?() }

    static let font = NSFont.systemFont(ofSize: 9, weight: .medium)

    override func draw(_ dirty: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        blowOn()
        switch visible {
        case .race:
            let n = inside == .race ? Race.runners(agents) : 0
            if let frozen { race = Race(runners: n, clock: frozen) } else { race.advance(to: CACurrentMediaTime(), runners: n, power: weather.power) }
            race.draw(c, bounds, power: weather.power, look: outfit.look, costume: outfit.costume)
            return
        case .week:
            weekArt.draw(c, bounds, week, t: frozen ?? CACurrentMediaTime(), ultra: ultracode)
            return
        case .animal: race = Race()
        }
        let stage = CGRect(x: 0, y: 0, width: bounds.width, height: big ? 30 : 20)
        let lawn = ultracode || meadow == nil ? nil : self.lawn
        if ultracode { UltraWorld.draw(c, stage, weather, look: outfit.look, home: stage.midX, alpha: worldAlpha) }
        if let lawn { Meadow.draw(c, stage, lawn, look: outfit.look, alpha: worldAlpha, fade: 6) }
        Mascot.draw(c, bounds: stage, reaction, t: time, outfit: dressed, count: count)
        if let lawn { Meadow.front(c, stage, lawn, look: outfit.look, alpha: worldAlpha) }
        if !big {
            let color: NSColor
            switch reaction.tone {
            case .normal: color = ultracode ? Rock.light : NSColor(white: 1, alpha: 0.75)
            case .attention: color = .systemYellow
            case .good: color = .systemGreen
            case .bad: color = NSColor(srgbRed: 1, green: 0.45, blue: 0.42, alpha: 1)
            case .ultra: color = Rock.purple
            }
            let text = NSAttributedString(string: reaction.words.short, attributes: [.font: Self.font, .foregroundColor: color])
            text.draw(at: NSPoint(x: bounds.midX - text.size().width / 2, y: 19))
        }
        if others > 0 {
            let n = NSAttributedString(string: "+\(others)", attributes: [.font: NSFont.systemFont(ofSize: 8, weight: .bold), .foregroundColor: outfit.look == .retro ? NSColor(srgbRed: 0.12, green: 0.24, blue: 0.13, alpha: 1) : clay])
            n.draw(at: NSPoint(x: 2, y: 0))
        }
    }
}

enum Action: Equatable { case close, open, pet, show(BarView.Page), pick(Int), submit, deny, allow }

struct Zone {
    enum Style { case plain, option, selected, deny, allow, close, none }
    var rect: CGRect
    var action: Action
    var label = ""
    var style: Style = .plain
}

/// Die aufgeklappte Leiste: Projektstatus, die Aufschlüsselung einer Anzeige, eine Frage mit Tasten oder Erlauben/Ablehnen.
final class BarView: AnimatedView {
    enum Content {
        case none
        case status(Session, Reaction, project: String)
        case demo(Reaction)
        case ask(Ask, project: String)
    }

    /// Was die Statusleiste zeigt: das Tier oder, woraus sich Kontext oder Limit zusammensetzen.
    enum Page { case pet, context, limit }

    private(set) var content: Content = .none
    var page = Page.pet {
        didSet {
            guard page != oldValue else { return }
            // Die Aufschlüsselung kommt von rechts herein und geht dorthin zurück.
            slide = window == nil || frozen != nil ? nil : (oldValue, CACurrentMediaTime())
            arm(0.3)
            rebuild()
            schedule()
        }
    }
    /// Die Gitarren-Nummer hat Vorrang, danach ist die Aufschlüsselung wieder da.
    var visiblePage: Page { if case .status = content, reaction != .rockt { return page }; return .pet }
    private var slide: (from: Page, start: Double)?
    private static let slideTime = 0.28
    var slices: [Slice] = [] { didSet { if slices != oldValue { needsDisplay = true } } }
    var limitParts: [Gauge] = [] { didSet { if limitParts != oldValue { needsDisplay = true } } }
    var gauges: [Gauge] = [] { didSet { if gauges != oldValue { rebuild() } } }
    static let statusWidth: CGFloat = 616
    private(set) var zones: [Zone] = []
    private(set) var questionIndex = 0
    private(set) var choices: [Set<Int>] = []
    var now: () -> Date = { Date() }

    var onOpen: (() -> Void)?
    /// Das Tier wurde angetippt.
    var onPet: (() -> Void)?
    /// Eine Anzeige oder der Pfeil zurück wurde angetippt.
    var onPage: (() -> Void)?
    var onClose: (() -> Void)?
    var onAnswer: ((Ask, [[Int]]) -> Void)?
    var onAllow: ((Ask) -> Void)?
    var onDeny: ((Ask) -> Void)?

    static let holdTime = 0.7
    /// Kurz nach dem Aufklappen zählt keine Berührung: Der Finger könnte schon dort gelegen haben.
    static let armDelay = 0.6
    private var armedAt = 0.0
    private var touched: (id: NSObjectProtocol & NSCopying, zone: Zone)?
    private var holdStart: Double?
    private var holdTimer: Timer?
    /// Für Testbilder: wie weit der Halten-Balken gefüllt ist.
    var demoHold: CGFloat?

    override init(frame: NSRect) { super.init(frame: frame); allowedTouchTypes = .direct }
    required init?(coder: NSCoder) { fatalError() }
    override var extraFrame: Double? { holdStart != nil || slide != nil ? 1 / 30 : nil }
    /// Neben den Aufschlüsselungen bewegt sich nichts.
    override var nextFrame: Double? { visiblePage == .pet ? super.nextFrame : extraFrame }

    var ask: Ask? { if case .ask(let a, _) = content { return a }; return nil }

    func show(_ new: Content) {
        if case .ask(let a, _) = new, let old = ask, old === a { return }   // dieselbe Anfrage: Auswahl behalten
        content = new
        questionIndex = 0
        choices = []
        switch new {
        case .none: break
        case .status(_, let r, _), .demo(let r): setReaction(r)
        case .ask(let a, _):
            if case .questions(let qs) = a.kind { choices = qs.map { _ in [] } }
            setReaction(a.tool == "AskUserQuestion" ? .fragt : a.tool == "ExitPlanMode" ? .planDa : .darfIch)
            arm(Self.armDelay)
        }
        rebuild()
    }

    /// Beim Aufklappen aufrufen.
    func opened() { arm(Self.armDelay) }

    private func arm(_ delay: Double) {
        cancelTouch()
        armedAt = CACurrentMediaTime() + delay
    }

    /// Auch nach einem Wechsel der Sprache: Die Beschriftungen der Tasten entstehen hier.
    func rebuild() { zones = layout(); needsDisplay = true }

    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); rebuild() }

    // MARK: Aufteilung

    /// Fragen gehen über die ganze Touch Bar, dort gibt es kein ✕ von macOS. Neben der Statusleiste steht schon eins.
    private var ownClose: Bool { ask != nil }
    private var animalX: CGFloat { ownClose ? 37 : 1 }
    private var textX: CGFloat { animalX + 61 }
    private static let mono = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    private static let monoAdvance = ("0" as NSString).size(withAttributes: [.font: mono]).width
    private static let labelWidth: CGFloat = 104, denyWidth: CGFloat = 84, openWidth: CGFloat = 126
    /// "Zum Erlauben halten" ist in manchen Sprachen länger. Die Taste wächst mit, damit der Hinweis nie fehlt.
    private static var allowWidth: CGFloat { max(126, ceil((Language.text.allow as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium)]).width) + 12) }

    private var textWidth: CGFloat = 0
    private var commandLines: [String]?

    /// Breit genug für den längsten Text: "167k / 200k" und "100 % · bis 20:20".
    static let gaugeWidths: [CGFloat] = [112, 134]
    static let gaugeFonts = (label: NSFont.systemFont(ofSize: 11), value: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold))
    private static let gaugeGap: CGFloat = 14
    /// Wo die Anzeigen für Kontext und Limit beginnen.
    private var gaugeX: CGFloat {
        let n = min(gauges.count, Self.gaugeWidths.count)
        return bounds.width - 6 - Self.gaugeWidths.prefix(n).reduce(0, +) - CGFloat(max(0, n - 1)) * Self.gaugeGap
    }

    private func drawGauges() {
        var x = gaugeX
        for (g, w) in zip(gauges, Self.gaugeWidths) {
            draw(g, x: x, width: w, edge: onGrass, world: hasWorld)
            x += w + Self.gaugeGap
        }
    }

    private func paint(_ t: Tint) -> NSColor {
        switch t {
        case .clay: return clay
        case .sky: return NSColor(srgbRed: 0.36, green: 0.61, blue: 0.9, alpha: 1)
        case .gold: return NSColor(srgbRed: 0.89, green: 0.7, blue: 0.25, alpha: 1)
        case .violet: return NSColor(srgbRed: 0.61, green: 0.48, blue: 0.88, alpha: 1)
        case .teal: return NSColor(srgbRed: 0.31, green: 0.7, blue: 0.65, alpha: 1)
        }
    }

    private func draw(_ g: Gauge, x: CGFloat, width w: CGFloat, edge: Bool = false, world: Bool = false) {
        // Alles deckend gemalt: So bleiben Schrift und Balken gleich, egal wie hell die Welt dahinter ist.
        let strong = NSColor(white: g.old ? (edge ? 0.62 : 0.45) : 0.95, alpha: 1)
        text(g.label, NSRect(x: x, y: 2, width: w, height: 14), Self.gaugeFonts.label, NSColor(white: edge ? 0.95 : world ? 0.8 : 0.6, alpha: 1), edge: edge)
        text(g.value, NSRect(x: x, y: 2, width: w, height: 14), Self.gaugeFonts.value, strong, align: .right, edge: edge)
        let track = NSRect(x: x, y: 19, width: w, height: 7)
        NSColor(white: 0.24, alpha: 1).setFill()
        NSBezierPath(roundedRect: track, xRadius: 3.5, yRadius: 3.5).fill()
        if let p = g.part, p > 0 {
            let color: NSColor = g.tint.map(paint) ?? (p >= 0.9 ? NSColor(srgbRed: 1, green: 0.36, blue: 0.33, alpha: 1) : p >= 0.75 ? .systemYellow : ultracode ? Rock.purple : clay)
            (color.blended(withFraction: g.old ? 0.55 : 0, of: .black) ?? color).setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: 19, width: max(7, w * CGFloat(p)), height: 7), xRadius: 3.5, yRadius: 3.5).fill()
        }
        // Abgerundeter Strich, etwas höher als der Balken; der dunkle Rand hebt ihn auch vom gefüllten Teil ab.
        if let m = g.mark {
            let line = NSRect(x: (x + w * CGFloat(m) - 1.5).rounded(), y: 17.5, width: 3, height: 10)
            NSColor(srgbRed: 0.07, green: 0.03, blue: 0.13, alpha: 1).setFill()
            NSBezierPath(roundedRect: line.insetBy(dx: -1.5, dy: -1), xRadius: 3, yRadius: 3).fill()
            NSColor(white: 0.95, alpha: 1).setFill()
            NSBezierPath(roundedRect: line, xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    // MARK: Aufschlüsselungen

    static let backRect = CGRect(x: 1, y: 2, width: 32, height: 26)
    private static let partsX: CGFloat = 46
    /// Weißer Pfeil nach links. Ein ✕ gibt es schon: Das von macOS schließt die ganze Leiste.
    private static let arrow: NSImage? = NSImage(systemSymbolName: "arrow.left", accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 13, weight: .semibold)).map { icon in
            NSImage(size: icon.size, flipped: false) { r in icon.draw(in: r); NSColor.white.set(); r.fill(using: .sourceAtop); return true }
        }

    private func drawBack() {
        NSColor(white: touched?.zone.action == .show(.pet) ? 0.42 : 0.2, alpha: 1).setFill()
        NSBezierPath(roundedRect: Self.backRect, xRadius: 6, yRadius: 6).fill()
        guard let a = Self.arrow else { return }
        a.draw(in: NSRect(x: Self.backRect.midX - a.size.width / 2, y: Self.backRect.midY - a.size.height / 2, width: a.size.width, height: a.size.height),
               from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private static func width(_ s: String, _ f: NSFont) -> CGFloat { ceil((s as NSString).size(withAttributes: [.font: f]).width) }
    /// So breit ist ein Eintrag über der langen Leiste: Farbpunkt, Name und Wert.
    static func entryWidth(_ s: Slice) -> CGFloat { 10 + width(s.label, gaugeFonts.label) + 4 + width(s.value, gaugeFonts.value) }
    static func entryGap(_ s: [Slice]) -> CGFloat { s.count < 2 ? 0 : (statusWidth - 6 - partsX - s.map(entryWidth).reduce(0, +)) / CGFloat(s.count - 1) }

    /// Eine lange Leiste, darüber steht, was jede Farbe bedeutet.
    private func drawContext() {
        let track = NSRect(x: Self.partsX, y: 19, width: bounds.width - 6 - Self.partsX, height: 7), pill = NSBezierPath(roundedRect: track, xRadius: 3.5, yRadius: 3.5)
        NSColor(white: 0.24, alpha: 1).setFill()
        pill.fill()
        guard !slices.isEmpty else {
            text(Language.text.context + "  –", NSRect(x: Self.partsX, y: 2, width: track.width, height: 14), Self.gaugeFonts.label, NSColor(white: 0.66, alpha: 1))
            return
        }
        let gap = Self.entryGap(slices)
        var x = Self.partsX
        for s in slices {
            let dot = NSRect(x: x, y: 6, width: 6, height: 6), name = Self.width(s.label, Self.gaugeFonts.label)
            if let t = s.tint {
                paint(t).setFill()
                NSBezierPath(roundedRect: dot, xRadius: 1.5, yRadius: 1.5).fill()
            } else {
                NSColor(white: 0.5, alpha: 1).setStroke()
                NSBezierPath(roundedRect: dot.insetBy(dx: 0.5, dy: 0.5), xRadius: 1.5, yRadius: 1.5).stroke()
            }
            text(s.label, NSRect(x: x + 10, y: 2, width: name + 1, height: 14), Self.gaugeFonts.label, NSColor(white: 0.66, alpha: 1))
            text(s.value, NSRect(x: x + 14 + name, y: 2, width: Self.width(s.value, Self.gaugeFonts.value) + 1, height: 14), Self.gaugeFonts.value, NSColor(white: 0.95, alpha: 1))
            x += Self.entryWidth(s) + gap
        }
        NSGraphicsContext.saveGraphicsState()
        pill.addClip()
        var from = track.minX
        for s in slices where s.part > 0 {
            guard let t = s.tint else { continue }
            let w = track.width * CGFloat(s.part)
            paint(t).setFill()
            NSRect(x: from, y: track.minY, width: max(1, w - 1), height: track.height).fill()     // 1 Punkt Lücke trennt die Farben
            from += w
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    /// Links das Limit wie immer, rechts vom Strich seine Teile und die Woche.
    static let limitPartWidth: CGFloat = {
        let from = partsX + gaugeWidths[1] + 27
        return ((statusWidth - 6 - from - 3 * 12) / 4).rounded(.down)
    }()
    private func drawLimit() {
        guard let total = limitParts.first else { return }
        draw(total, x: Self.partsX, width: Self.gaugeWidths[1])
        var x = Self.partsX + Self.gaugeWidths[1] + 13
        NSColor(white: 0.3, alpha: 1).setFill()
        NSRect(x: x, y: 5, width: 1, height: 20).fill()
        x += 14
        for g in limitParts.dropFirst() {
            draw(g, x: x, width: Self.limitPartWidth)
            x += Self.limitPartWidth + 12
        }
    }

    private func layout() -> [Zone] {
        let w = bounds.width, h = bounds.height
        guard w > 300 else { return [] }
        commandLines = nil
        let say = Language.text
        var out = ownClose ? [Zone(rect: CGRect(x: 0, y: 0, width: 36, height: h), action: .close, label: "✕", style: .close)] : []
        func right(_ x: inout CGFloat, _ width: CGFloat, _ a: Action, _ label: String, _ style: Zone.Style) {
            x -= width
            out.append(Zone(rect: CGRect(x: x, y: 0, width: width, height: h), action: a, label: label, style: style))
            x -= 6
        }
        var x = w
        switch content {
        case .none: return []
        case .demo: textWidth = gaugeX - textX - 14
        case .status:
            textWidth = gaugeX - textX - 14
            guard visiblePage == .pet else { return [Zone(rect: CGRect(x: 0, y: 0, width: Self.partsX - 6, height: h), action: .show(.pet), style: .none)] }
            out.append(Zone(rect: CGRect(x: 0, y: 0, width: textX - 4, height: h), action: .pet, style: .none))
            // Jede Anzeige führt zu ihrer Aufschlüsselung, der Text dazwischen zum Chat.
            let half = Self.gaugeGap / 2
            let from = gauges.isEmpty ? w : gaugeX - half
            out.append(Zone(rect: CGRect(x: textX - 4, y: 0, width: from - textX + 4, height: h), action: .open, style: .none))
            if !gauges.isEmpty { out.append(Zone(rect: CGRect(x: from, y: 0, width: Self.gaugeWidths[0] + 2 * half, height: h), action: .show(.context), style: .none)) }
            if gauges.count > 1 { let x = from + Self.gaugeWidths[0] + 2 * half; out.append(Zone(rect: CGRect(x: x, y: 0, width: w - x, height: h), action: .show(.limit), style: .none)) }
        case .ask(let a, _):
            switch a.kind {
            case .openOnly:
                right(&x, Self.openWidth, .open, say.openInClaude, .allow)
                textWidth = x - textX
            case .permission(let p):
                let textFrom = textX + Self.labelWidth
                let room = w - Self.allowWidth - 6 - Self.denyWidth - 6 - 6 - textFrom
                let perLine = Int(room / Self.monoAdvance)
                if p.complete, let lines = FullText.lines(p.text, perLine: perLine, maxLines: 2) {
                    commandLines = lines
                    right(&x, Self.allowWidth, .allow, say.allow, .allow)
                } else {
                    right(&x, Self.openWidth, .open, say.openInClaude, .plain)
                }
                right(&x, Self.denyWidth, .deny, say.deny, .deny)
                textWidth = x - textFrom
            case .questions(let qs):
                let q = qs[questionIndex]
                right(&x, 66, .open, say.inClaude, .plain)
                if q.multi { right(&x, 58, .submit, questionIndex + 1 < qs.count ? say.next : say.done, choices[questionIndex].isEmpty ? .plain : .allow) }
                let n = CGFloat(q.options.count)
                let bw = min(170, ((x - textX - 190) / n - 6).rounded(.down))
                let from = x - n * (bw + 6) + 6
                textWidth = from - textX - 10
                for (i, o) in q.options.enumerated() {
                    out.append(Zone(rect: CGRect(x: from + CGFloat(i) * (bw + 6), y: 0, width: bw, height: h), action: .pick(i),
                                    label: (choices[questionIndex].contains(i) ? "✓ " : "") + Words.option(o),
                                    style: choices[questionIndex].contains(i) ? .selected : .option))
                }
            }
        }
        return out
    }

    // MARK: Zeichnen

    private static let titleFont = NSFont.systemFont(ofSize: 13, weight: .semibold), restFont = NSFont.systemFont(ofSize: 12)
    var titles: (title: String, rest: String)? {
        switch content {
        case .none, .ask: return nil
        case .status(let s, let r, let project): return (project, Words.long(s, r, now: now()) { ($0 as NSString).size(withAttributes: [.font: Self.restFont]).width <= textWidth })
        case .demo(let r): return (r.words.short, r.words.long)
        }
    }
    /// Wo in der Leiste etwas zu lesen ist, von x bis x.
    private var written: [ClosedRange<CGFloat>] {
        guard let titles else { return (ownClose ? [0...26] : []) + [textX...max(textX, bounds.width)] }
        if titles != measured.titles {      // nur neu messen, wenn sich der Text ändert
            measured = (titles, max((titles.title as NSString).size(withAttributes: [.font: Self.titleFont]).width, (titles.rest as NSString).size(withAttributes: [.font: Self.restFont]).width))
        }
        return [textX...(textX + max(0, min(measured.width, textWidth)))]
    }
    /// Und wo die Anzeigen für Kontext und Limit stehen.
    private var gaugeRange: [ClosedRange<CGFloat>] { titles == nil || gauges.isEmpty ? [] : [min(gaugeX, bounds.width)...bounds.width] }
    /// Name, Status und Anzeigen stehen vor hellem Gras; ein schmaler dunkler Rand um die Buchstaben hält sie lesbar. Bei Fragen bleibt es hinter dem Text dunkel.
    private var onGrass: Bool { meadow != nil && !ultracode && titles != nil }
    private var measured: (titles: (title: String, rest: String), width: CGFloat) = (("", ""), 0)

    override func draw(_ dirty: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        if case .none = content { return }
        blowOn()
        let page = visiblePage
        guard let s = slide else { draw(page, c); return }
        let p = min(1, (CACurrentMediaTime() - s.start) / Self.slideTime), part = CGFloat(p * p * (3 - 2 * p)), w = bounds.width
        if p >= 1 { slide = nil }
        let left: CGFloat = page == .pet ? 1 : -1      // zurück geht es andersherum
        for (which, x) in [(s.from, left * part * w), (page, -left * (1 - part) * w)] where abs(x) < w {
            c.saveGState()
            c.translateBy(x: x, y: 0)
            c.clip(to: bounds)
            draw(which, c)
            c.restoreGState()
        }
    }

    private func draw(_ page: Page, _ c: CGContext) {
        if page != .pet {
            drawBack()
            if page == .context { drawContext() } else { drawLimit() }
            return
        }
        let lawn = ultracode || meadow == nil ? nil : self.lawn
        if ultracode { UltraWorld.draw(c, bounds, weather, look: outfit.look, home: animalX + 27, texts: written + gaugeRange, alpha: worldAlpha, fade: 26) }
        let home = CGRect(x: animalX, y: 0, width: 54, height: bounds.height)
        if let lawn { Meadow.draw(c, bounds, lawn, look: outfit.look, home: home, texts: onGrass ? [] : written, calm: onGrass ? written + gaugeRange : [], alpha: worldAlpha, fade: 26) }
        if reaction == .rockt { Rock.draw(c, bounds, time, pixel: outfit.look.pixelated) }
        for z in zones { draw(z) }
        Mascot.draw(c, bounds: home, reaction, t: time, outfit: dressed, count: count)
        if let lawn { Meadow.front(c, home, lawn, look: outfit.look, alpha: worldAlpha) }

        func two(_ top: String, _ bottom: String, x: CGFloat, width: CGFloat) {
            text(top, NSRect(x: x, y: 1, width: width, height: 15), .systemFont(ofSize: 12, weight: .semibold), .white)
            text(bottom, NSRect(x: x, y: 15, width: width, height: 14), .systemFont(ofSize: 11), NSColor(white: hasWorld ? 0.8 : 0.65, alpha: 1))
        }
        if let titles, reaction != .rockt {     // dort steht groß "ULTRACODE"
            let (title, rest) = titles
            text(title, NSRect(x: textX, y: 0, width: textWidth, height: 16), Self.titleFont, ultracode ? Rock.light : .white, edge: onGrass)
            text(rest, NSRect(x: textX, y: 15, width: textWidth, height: 15), Self.restFont, NSColor(white: onGrass ? 0.95 : hasWorld ? 0.86 : 0.7, alpha: 1), edge: onGrass)
            drawGauges()
        }
        switch content {
        case .none, .status, .demo: break
        case .ask(let a, let project):
            switch a.kind {
            case .openOnly:
                two(project, a.tool == "ExitPlanMode" ? Language.text.hasPlan : Language.text.hasQuestion, x: textX, width: textWidth)
            case .permission(let p):
                two(p.title, project, x: textX, width: Self.labelWidth - 8)
                let x = textX + Self.labelWidth
                if let lines = commandLines {
                    let lh: CGFloat = 14
                    for (i, l) in lines.enumerated() {
                        (l as NSString).draw(at: NSPoint(x: x, y: bounds.midY - lh * CGFloat(lines.count) / 2 + lh * CGFloat(i)),
                                             withAttributes: [.font: Self.mono, .foregroundColor: NSColor.white])
                    }
                } else {
                    text(FullText.preview(p.text), NSRect(x: x, y: 0, width: textWidth, height: bounds.height), Self.mono, .white, lines: 2)
                }
            case .questions(let qs):
                let prefix = qs.count > 1 ? "\(questionIndex + 1)/\(qs.count)  " : ""
                text(prefix + FullText.preview(qs[questionIndex].text), NSRect(x: textX, y: 0, width: textWidth, height: bounds.height),
                     .systemFont(ofSize: 11, weight: .medium), .white, lines: 2)
            }
        }
    }

    private func draw(_ z: Zone) {
        let pressed = touched?.zone.action == z.action
        let fill: NSColor
        switch z.style {
        case .none: return
        case .close:
            text(z.label, z.rect, .systemFont(ofSize: 14), NSColor(white: 1, alpha: pressed ? 1 : 0.6), align: .center)
            return
        case .plain, .option, .deny: fill = NSColor(white: pressed ? 0.42 : 0.24, alpha: 1)
        case .selected: fill = clay
        case .allow: fill = clay.blended(withFraction: z.action == .allow ? 0.35 : (pressed ? 0.2 : 0), of: .black) ?? clay
        }
        let path = NSBezierPath(roundedRect: z.rect, xRadius: 6, yRadius: 6)
        fill.setFill()
        path.fill()
        if z.action == .allow, let k = demoHold ?? holdStart.map({ CGFloat(min(1, (CACurrentMediaTime() - $0) / Self.holdTime)) }) {
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            clay.setFill()
            NSRect(x: z.rect.minX, y: 0, width: z.rect.width * k, height: z.rect.height).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        let small = z.style == .option || z.style == .selected
        text(z.label, z.rect.insetBy(dx: 6, dy: 0), .systemFont(ofSize: small ? 11 : 12, weight: .medium), .white, lines: small ? 2 : 1, align: .center)
    }

    /// Text senkrecht mittig, höchstens `lines` Zeilen, zu Langes endet mit "…".
    private func text(_ s: String, _ r: NSRect, _ font: NSFont, _ color: NSColor, lines: Int = 1, align: NSTextAlignment = .left, edge: Bool = false) {
        guard r.width > 4 else { return }
        let para = NSMutableParagraphStyle()
        para.alignment = align
        para.lineBreakMode = lines == 1 ? .byTruncatingTail : .byWordWrapping
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: para])
        let opts: NSString.DrawingOptions = [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        let lh = ceil(font.ascender - font.descender + font.leading)
        let need = lines == 1 ? lh : ceil(a.boundingRect(with: NSSize(width: r.width, height: 1000), options: [.usesLineFragmentOrigin]).height)
        let h = min(need, (lh + 2) * CGFloat(lines))
        let place = NSRect(x: r.minX, y: r.midY - h / 2, width: r.width, height: h)
        if edge { drawRim(a, font, place, opts) }
        a.draw(with: place, options: opts)
    }

    /// Dunkler Rand um die Buchstaben. Ihn zu zeichnen dauert länger als die ganze Wiese, deshalb bleibt er als Bild liegen, bis sich der Text ändert.
    private func drawRim(_ a: NSAttributedString, _ font: NSFont, _ place: NSRect, _ opts: NSString.DrawingOptions) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        let scale = max(1, abs(c.convertToDeviceSpace(CGSize(width: 1, height: 1)).width).rounded(.up)), box = place.insetBy(dx: -3, dy: -3).integral
        let key = "\(a.string)|\(font.fontName)|\(font.pointSize)|\(place)|\(scale)"
        if rims[key] == nil {
            guard let b = CGContext(data: nil, width: Int(box.width * scale), height: Int(box.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            b.translateBy(x: 0, y: box.height * scale)
            b.scaleBy(x: scale, y: -scale)
            b.translateBy(x: -box.minX, y: -box.minY)
            // Runde Ecken: Sonst wachsen dem Rand an spitzen Stellen, etwa bei der 2, lange Zacken.
            b.setLineJoin(.round)
            let rim = NSMutableAttributedString(attributedString: a)
            rim.addAttributes([.foregroundColor: NSColor.black, .strokeColor: NSColor.black, .strokeWidth: -100 * 2.4 / font.pointSize], range: NSRange(location: 0, length: a.length))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: b, flipped: true)
            rim.draw(with: place, options: opts)
            NSGraphicsContext.restoreGraphicsState()
            if rims.count >= 16 { rims.removeAll() }
            rims[key] = b.makeImage()
        }
        guard let image = rims[key] else { return }
        c.saveGState()
        c.translateBy(x: box.minX, y: box.maxY)
        c.scaleBy(x: 1, y: -1)
        c.draw(image, in: CGRect(origin: .zero, size: box.size))
        c.restoreGState()
    }
    private var rims: [String: CGImage] = [:]

    // MARK: Berührungen

    private func zone(at p: CGPoint) -> Zone? { zones.first { $0.rect.insetBy(dx: -3, dy: -10).contains(p) } }

    override func touchesBegan(with event: NSEvent) {
        guard touched == nil, let t = event.touches(matching: .began, in: self).first, let z = zone(at: t.location(in: self)) else { return }
        guard CACurrentMediaTime() >= armedAt || z.action == .close else { return }
        touched = (t.identity, z)
        if z.action == .allow, let a = ask { startHold(a) }
        needsDisplay = true
    }

    override func touchesMoved(with event: NSEvent) {
        guard let touched, let t = event.touches(matching: .moved, in: self).first(where: { $0.identity.isEqual(touched.id) }) else { return }
        if zone(at: t.location(in: self))?.action != touched.zone.action { cancelTouch() }   // weggezogen = doch nicht
    }

    override func touchesEnded(with event: NSEvent) {
        guard let touched, event.touches(matching: .ended, in: self).contains(where: { $0.identity.isEqual(touched.id) }) else { return }
        cancelTouch()
        if touched.zone.action != .allow { perform(touched.zone.action) }   // Erlauben gibt es nur durch Halten
    }

    override func touchesCancelled(with event: NSEvent) { cancelTouch() }

    private func startHold(_ a: Ask) {
        holdStart = CACurrentMediaTime()
        let t = Timer(timeInterval: Self.holdTime, repeats: false) { [weak self] _ in
            guard let self, self.holdStart != nil, self.ask === a else { return }
            self.cancelTouch()
            self.onAllow?(a)
        }
        RunLoop.main.add(t, forMode: .common)
        holdTimer = t
        schedule()
    }

    private func cancelTouch() {
        touched = nil
        holdStart = nil
        holdTimer?.invalidate()
        holdTimer = nil
        needsDisplay = true
    }

    func perform(_ action: Action) {
        switch action {
        case .close: onClose?()
        case .open: onOpen?()
        case .pet: onPet?()
        case .show(let p): page = p; onPage?()
        case .deny: if let ask { onDeny?(ask) }
        case .allow: break
        case .pick(let i):
            guard let ask, case .questions(let qs) = ask.kind else { return }
            if qs[questionIndex].multi {
                choices[questionIndex].formSymmetricDifference([i])
                rebuild()
            } else {
                choices[questionIndex] = [i]
                next(ask, qs)
            }
        case .submit:
            guard let ask, case .questions(let qs) = ask.kind, !choices[questionIndex].isEmpty else { return }
            next(ask, qs)
        }
    }

    private func next(_ ask: Ask, _ qs: [Question]) {
        if questionIndex + 1 < qs.count {
            questionIndex += 1
            arm(0.3)
            rebuild()
        } else {
            onAnswer?(ask, choices.map { $0.sorted() })
        }
    }
}

/// Die lila Bühne über die ganze Leiste, wenn Ultracode angeht.
enum Rock {
    static let purple = NSColor(srgbRed: 0.69, green: 0.38, blue: 1, alpha: 1), light = NSColor(srgbRed: 0.82, green: 0.68, blue: 1, alpha: 1)
    static let length = 6.0

    /// Eckige Buchstaben für die Pixel-Stile: 6 × 7 Kästchen, Striche zwei Kästchen breit. Wo ein Buchstabe rund ist, fehlt das Eckkästchen.
    static let word = Array("ULTRACODE")
    static let letters: [Character: [String]] = [
        "U": ["XX..XX", "XX..XX", "XX..XX", "XX..XX", "XX..XX", "XXXXXX", ".XXXX."], "L": ["XX....", "XX....", "XX....", "XX....", "XX....", "XXXXXX", "XXXXXX"],
        "T": ["XXXXXX", "XXXXXX", "..XX..", "..XX..", "..XX..", "..XX..", "..XX.."], "R": ["XXXXX.", "XXXXXX", "XX..XX", "XXXXXX", "XXXXX.", "XX.XXX", "XX..XX"],
        "A": [".XXXX.", "XXXXXX", "XX..XX", "XX..XX", "XXXXXX", "XX..XX", "XX..XX"], "C": [".XXXX.", "XXXXXX", "XX....", "XX....", "XX....", "XXXXXX", ".XXXX."],
        "O": [".XXXX.", "XXXXXX", "XX..XX", "XX..XX", "XX..XX", "XXXXXX", ".XXXX."], "D": ["XXXXX.", "XXXXXX", "XX..XX", "XX..XX", "XX..XX", "XXXXXX", "XXXXX."],
        "E": ["XXXXXX", "XXXXXX", "XX....", "XXXXX.", "XX....", "XXXXXX", "XXXXXX"],
    ]
    static let cell: CGFloat = 3        // wie die Stufen der Pegelbalken

    /// Ein Buchstabe mit harter dunkler Kontur; die unteren Reihen sind lila wie bei alten Spielautomaten.
    private static func letter(_ c: CGContext, _ rows: [String], _ x: CGFloat, _ y: CGFloat) {
        var runs: [(row: Int, r: CGRect)] = []      // zusammenhängende Kästchen einer Reihe
        for (j, row) in rows.enumerated() {
            var start: Int?
            for (i, ch) in (row + ".").enumerated() {
                if ch == "X" { start = start ?? i } else if let s = start {
                    runs.append((j, CGRect(x: x + CGFloat(s) * cell, y: y + CGFloat(j) * cell, width: CGFloat(i - s) * cell, height: cell)))
                    start = nil
                }
            }
        }
        c.setFillColor(RGB(0x24064F).cg())
        for run in runs { c.fill(run.r.insetBy(dx: -2, dy: -2)) }
        for run in runs { c.setFillColor(RGB(run.row < 4 ? 0xFFFFFF : run.row < 6 ? 0xE2CCFF : 0xC79BFF).cg()); c.fill(run.r) }
    }

    static func draw(_ c: CGContext, _ b: CGRect, _ t: Double, pixel: Bool) {
        let from: CGFloat = 56, beat = t.truncatingRemainder(dividingBy: 0.5) / 0.5, hit = CGFloat(1 - beat)
        let fade = CGFloat(max(0, min(1, (length - t) / 0.7)))      // am Ende ausblenden
        c.saveGState()
        c.clip(to: b)
        c.setAlpha(fade)

        // Leuchten im Takt
        let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [
            RGB(0x5B1FC0).cg(0.55 + 0.35 * hit), RGB(0x8A2BE2).cg(0.30 + 0.25 * hit), RGB(0x2A0A5E).cg(0.35)] as CFArray, locations: [0, 0.45, 1])!
        c.drawLinearGradient(glow, start: .zero, end: CGPoint(x: b.width, y: 0), options: [])

        // Hinter dem Tier bleibt es dunkel, sonst geht die lila Gitarre unter.
        let shade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [RGB(0x07010F).cg(), RGB(0x07010F).cg(0)] as CFArray, locations: [0, 1])!
        c.drawLinearGradient(shade, start: CGPoint(x: from, y: 0), end: CGPoint(x: from + 45, y: 0), options: [.drawsBeforeStartLocation])

        // Pegelbalken, die von der Gitarre aus nach rechts loslaufen
        let front = CGFloat(t / 0.7) * b.width
        for (i, x) in stride(from: from, to: b.width, by: 9).enumerated() where x < from + front {
            let v = abs(CGFloat(sin(Double(i) * 1.9 + t * 6) * cos(Double(i) * 0.53 - t * 2.4)))
            var h = 3 + v * (15 + 11 * hit)
            if pixel { h = (h / 3).rounded() * 3 }
            c.setFillColor(RGB(i % 2 == 0 ? 0x9B4DFF : 0x7A2FE8).cg(0.75))
            c.fill(CGRect(x: x, y: b.height - h, width: 6, height: h))
        }

        // Druckwelle am Anfang
        if t < 0.7 {
            c.setFillColor(RGB(0xF0E2FF).cg(CGFloat(1 - t / 0.7)))
            c.fill(CGRect(x: front, y: 0, width: 26, height: b.height))
        }

        // Blitze an wechselnden Stellen
        let k = Int(t / 0.5), spots: [CGFloat] = [0.27, 0.9, 0.3, 0.83, 0.24, 0.94]
        if beat < 0.5 {
            let x = (b.width * spots[k % spots.count]).rounded(), y: CGFloat = 1
            c.setFillColor(RGB(0xEBD9FF).cg())
            if pixel {
                // Derselbe Blitz wie neben dem Tier, nur größer.
                for (j, row) in Stage.boltRows.enumerated() { for (i, ch) in row.enumerated() where ch == "X" { c.fill(CGRect(x: x + CGFloat(i) * 3.5, y: y + CGFloat(j) * 3.5, width: 3.5, height: 3.5)) } }
            } else {
                let pts: [(CGFloat, CGFloat)] = [(6, 0), (17, 0), (10, 11), (19, 11), (1, 28), (7, 15), (0, 15)]
                c.beginPath()
                c.addLines(between: pts.map { CGPoint(x: x + $0.0, y: y + $0.1) })
                c.closePath()
                c.fillPath()
            }
        }

        // Schriftzug: Buchstaben hüpfen nacheinander
        if t > 0.35 {
            let font = NSFont.systemFont(ofSize: 23, weight: .black)
            let step: CGFloat = 25, x0 = from + (b.width - from - step * CGFloat(word.count)) / 2
            for (i, ch) in word.enumerated() {
                let born = 0.35 + Double(i) * 0.05
                guard t > born else { break }
                let hop = max(0, CGFloat(sin((t - born) * 4 * .pi - Double(i) * 0.5))) * 2.4
                let pop = CGFloat(max(0, 1 - (t - born) / 0.2)) * 8
                if pixel {
                    // Hüpft in festen Stufen statt fließend
                    let rows = letters[ch]!, up = ((hop - pop) / (cell / 2)).rounded() * cell / 2
                    letter(c, rows, (x0 + CGFloat(i) * step + (step - CGFloat(rows[0].count) * cell) / 2).rounded(), 5 - up)
                    continue
                }
                // Erst die dunkle Kontur, dann die Füllung darüber: sonst scheinen innere Linien durch.
                for (color, line) in [(NSColor(srgbRed: 0.2, green: 0.03, blue: 0.42, alpha: 1), 16.0), (.white, 0)] {
                    let a = NSAttributedString(string: String(ch), attributes: [.font: font, .foregroundColor: color, .strokeColor: color, .strokeWidth: line])
                    a.draw(at: NSPoint(x: x0 + CGFloat(i) * step + (step - a.size().width) / 2, y: b.midY - a.size().height / 2 - hop + pop))
                }
            }
        }
        c.restoreGState()
    }
}

/// Alle Stile nebeneinander auf der Touch Bar: Antippen wählt aus.
final class ChooserView: AnimatedView {
    static let sample: [Reaction] = [.denkt, .schreibt, .testet, .laedtHoch, .surft, .fragt, .fertig, .liest, .baut, .musik, .schlaeft, .gekitzelt]
    var onPick: ((Look) -> Void)?
    var onBig: (() -> Void)?
    var onClose: (() -> Void)?
    var chosen = Look.pixel { didSet { needsDisplay = true } }
    var big = false { didSet { needsDisplay = true } }

    override init(frame: NSRect) { super.init(frame: frame); allowedTouchTypes = .direct }
    required init?(coder: NSCoder) { fatalError() }
    override var extraFrame: Double? { 1 / 15 }

    private var cell: CGFloat { ((bounds.width - 40 - 104) / CGFloat(Look.allCases.count)).rounded(.down) }
    func rect(_ i: Int) -> CGRect { CGRect(x: 40 + CGFloat(i) * cell, y: 0, width: cell - 6, height: bounds.height) }
    var bigRect: CGRect { CGRect(x: bounds.width - 100, y: 0, width: 100, height: bounds.height) }

    override func draw(_ dirty: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        func label(_ s: String, _ r: CGRect, _ size: CGFloat, _ color: NSColor, center: Bool = false) {
            let a = NSAttributedString(string: s, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: color])
            a.draw(at: NSPoint(x: center ? r.midX - a.size().width / 2 : r.minX, y: r.midY - a.size().height / 2))
        }
        label("✕", CGRect(x: 0, y: 0, width: 36, height: bounds.height), 14, NSColor(white: 1, alpha: 0.6), center: true)
        let t = time, show = Self.sample[Int(t / 2.6) % Self.sample.count], costume = outfit.costume
        for (i, l) in Look.allCases.enumerated() {
            let r = rect(i), on = l == chosen
            (on ? clay : NSColor(white: 0.17, alpha: 1)).setFill()
            NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6).fill()
            let stage = CGRect(x: r.minX + 2, y: 1, width: 56, height: 28)
            c.saveGState()
            c.addPath(CGPath(roundedRect: stage, cornerWidth: 4, cornerHeight: 4, transform: nil)); c.clip()
            c.setFillColor(CGColor(gray: 0, alpha: 1)); c.fill(stage)
            Mascot.draw(c, bounds: stage, show, t: t.truncatingRemainder(dividingBy: 2.6), outfit: Outfit(look: l, costume: costume))
            c.restoreGState()
            label(Language.text.name(l), CGRect(x: stage.maxX + 6, y: 0, width: 60, height: bounds.height), 12, .white)
        }
        NSColor(white: 0.24, alpha: 1).setFill()
        NSBezierPath(roundedRect: bigRect, xRadius: 6, yRadius: 6).fill()
        label(big ? Language.text.sizeBig : Language.text.sizeWord, bigRect, 11, .white, center: true)
    }

    override func touchesEnded(with event: NSEvent) {
        guard let p = event.touches(matching: .ended, in: self).first?.location(in: self) else { return }
        tap(p.x)
    }

    func tap(_ x: CGFloat) {
        if x < 38 { onClose?() }
        else if x >= bigRect.minX { onBig?() }
        else if let i = Look.allCases.indices.first(where: { rect($0).insetBy(dx: -3, dy: 0).minX <= x && x < rect($0).maxX + 3 }) { onPick?(Look.allCases[i]) }
    }
}
