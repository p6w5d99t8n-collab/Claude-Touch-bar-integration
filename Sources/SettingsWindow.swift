import SwiftUI

// Das Einstellungsfenster: oben die Touch Bar als Vorschau, darunter alles auf einer Seite, im Stil eines alten Spiels.

/// Was das Fenster zeigt und ändert. Gespeichert wird in `Settings`, hier steht nur der Stand für die Anzeige.
final class SettingsModel: ObservableObject {
    enum Show { case rock, storm, growth, all, news, chooser, sound }

    /// nil = wie der Mac.
    @Published var language = Settings.language { didSet { save(language != oldValue) { Settings.language = language } } }
    @Published var look = Settings.look { didSet { save(look != oldValue) { Settings.look = look } } }
    @Published var weekArt = Settings.weekArt { didSet { save(weekArt != oldValue) { Settings.weekArt = weekArt } } }
    @Published var world = Settings.world { didSet { save(world != oldValue) { Settings.world = world } } }
    @Published var costumes = Settings.costumes { didSet { save(costumes != oldValue) { Settings.costumes = costumes } } }
    @Published var expanded = Settings.expanded { didSet { save(expanded != oldValue) { Settings.expanded = expanded } } }
    @Published var big = Settings.big { didSet { save(big != oldValue) { Settings.big = big } } }
    @Published var flashes = Settings.flashes { didSet { save(flashes != oldValue) { Settings.flashes = flashes } } }
    @Published var sounds = Settings.sounds { didSet { save(sounds != oldValue) { Settings.sounds = sounds } } }
    @Published var pace = Settings.limitPace { didSet { save(pace != oldValue) { Settings.limitPace = pace } } }
    @Published var afterAnswer = Settings.asksAfterAnswer { didSet { save(afterAnswer != oldValue) { Settings.asksAfterAnswer = afterAnswer } } }

    /// Kachel unter dem Mauszeiger: schon auf der Touch Bar zu sehen, aber noch nicht gewählt.
    @Published var hoverLook: Look? { didSet { if hoverLook != oldValue { onChange?() } } }
    @Published var hoverWorld: World? { didSet { if hoverWorld != oldValue { onChange?() } } }
    @Published var hoverWeek: WeekArt? { didSet { if hoverWeek != oldValue { onChange?() } } }

    @Published var ultra = false
    @Published var five = Gauge.limit(nil, now: Date())
    @Published var week = Week()
    @Published var note = ""
    @Published var busy = false
    /// Das Fenster ist verdeckt oder im Dock.
    @Published var paused = false { didSet { preview.bar.paused = paused; preview.tray.paused = paused } }

    var onChange: (() -> Void)?
    var onRefresh: (() -> Void)?
    var onShow: ((Show) -> Void)?
    let preview = PreviewStrip()

    private var syncing = false
    private func save(_ changed: Bool, _ write: () -> Void) {
        guard changed, !syncing else { return }
        write()
        onChange?()
    }

    /// Manches ändert sich auch auf der Touch Bar selbst, etwa durch ihr ✕.
    func sync() {
        syncing = true
        defer { syncing = false }
        func set<T: Equatable>(_ path: ReferenceWritableKeyPath<SettingsModel, T>, _ v: T) { if self[keyPath: path] != v { self[keyPath: path] = v } }
        set(\.language, Settings.language)
        set(\.look, Settings.look); set(\.world, Settings.world); set(\.weekArt, Settings.weekArt); set(\.costumes, Settings.costumes); set(\.expanded, Settings.expanded)
        set(\.big, Settings.big); set(\.flashes, Settings.flashes); set(\.sounds, Settings.sounds); set(\.pace, Settings.limitPace); set(\.afterAnswer, Settings.asksAfterAnswer)
    }

    func show(five: Gauge, week: Week, note: String, busy: Bool, ultra: Bool) {
        if self.five != five { self.five = five }
        if self.week != week { self.week = week }
        if self.note != note { self.note = note }
        if self.busy != busy { self.busy = busy }
        if self.ultra != ultra { self.ultra = ultra }
    }
}

/// Dieselben Ansichten wie auf der Touch Bar, nur im Fenster.
final class PreviewStrip: NSView {
    let bar = BarView(frame: NSRect(x: 0, y: 0, width: BarView.statusWidth, height: 30))
    let tray = TrayView(frame: NSRect(x: BarView.statusWidth + 8, y: 0, width: TrayView.size.width, height: 30))
    static let size = NSSize(width: BarView.statusWidth + 8 + TrayView.size.width, height: 30)
    override var intrinsicContentSize: NSSize { Self.size }

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        addSubview(bar)
        addSubview(tray)
        setAccessibilityElement(true)
    }
    required init?(coder: NSCoder) { fatalError() }

    func mirror(_ b: BarView, _ t: TrayView) {
        setAccessibilityLabel(Language.text.previewLabel)
        for (mine, other) in [(bar, b), (tray, t)] as [(AnimatedView, AnimatedView)] {
            mine.outfit = other.outfit
            mine.ultracode = other.ultracode
            mine.agents = other.agents
            mine.filled = other.filled
            mine.world = other.world
            mine.plans = other.plans
            mine.startEmpty(with: other)
            mine.count = other.count
        }
        bar.follow(b)
        tray.big = t.big
        tray.others = t.others
        tray.week = t.week
        tray.weekArt = t.weekArt
        tray.inside = t.inside
        tray.setReaction(t.reaction)
    }
}

/// Das große Tier oben im Fenster: winkt zur Begrüßung, jongliert kurz und steht dann still, damit es keinen Akku kostet.
private final class HeroView: AnimatedView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        setReaction(.hallo)
        for (s, r) in [(3.0, Reaction.jongliert), (9, .bereit)] { DispatchQueue.main.asyncAfter(deadline: .now() + s) { [weak self] in self?.setReaction(r) } }
    }
    override func draw(_ dirty: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        Mascot.draw(c, bounds: bounds, reaction, t: time, outfit: dressed)
    }
}
private struct Hero: NSViewRepresentable {
    var outfit: Outfit, ultra: Bool, paused: Bool
    func makeNSView(context: Context) -> HeroView { HeroView(frame: .zero) }
    func updateNSView(_ v: HeroView, context: Context) { v.outfit = outfit; v.ultracode = ultra; v.paused = paused }
}
private struct Strip: NSViewRepresentable {
    var view: PreviewStrip
    func makeNSView(context: Context) -> PreviewStrip { view }
    func updateNSView(_ v: PreviewStrip, context: Context) {}
}

// MARK: Bausteine im Spiel-Look

private extension Color { init(_ k: RGB) { self.init(cgColor: k.cg()) } }
private enum Paint {
    static let back = Color(RGB(0x120D16)), card = Color(RGB(0x1E1824)), edge = Color(RGB(0x3D3247)), off = Color(RGB(0x342B3C)), soft = Color(RGB(0xAFA5B8)), dark = Color(RGB(0x160C12))
    static func main(_ ultra: Bool) -> Color { Color(ultra ? RGB(0xB978FF) : RGB(0xE07F59)) }
}

/// Rechteck mit treppenförmigen Ecken.
struct PixelRect: InsettableShape {
    var step: CGFloat = 3, inset: CGFloat = 0
    func inset(by d: CGFloat) -> PixelRect { PixelRect(step: step, inset: inset + d) }
    func path(in r: CGRect) -> Path {
        let b = r.insetBy(dx: inset, dy: inset), s = step
        var p = Path()
        p.addRect(CGRect(x: b.minX + 2 * s, y: b.minY, width: b.width - 4 * s, height: b.height))
        p.addRect(CGRect(x: b.minX + s, y: b.minY + s, width: b.width - 2 * s, height: b.height - 2 * s))
        p.addRect(CGRect(x: b.minX, y: b.minY + 2 * s, width: b.width, height: b.height - 4 * s))
        return p
    }
}
#if TOUCHPET_TEST
/// Wo jedes Bedienelement auf der Seite liegt, damit die Tests es treffen.
enum Spots { static var all: [String: CGRect] = [:] }
#endif
private extension View {
    /// Merkt sich in den Tests die Stelle des Bedienelements, in der App ohne Wirkung.
    func spot(_ name: String) -> some View {
        #if TOUCHPET_TEST
        return background(GeometryReader { g -> Color in Spots.all[name] = g.frame(in: .global); return Color.clear })
        #else
        return self
        #endif
    }
    func box(_ fill: Color, edge: Color, line: CGFloat = 2, step: CGFloat = 3) -> some View {
        background { ZStack { PixelRect(step: step).fill(edge); PixelRect(step: step).inset(by: line).fill(fill) } }
    }
}

/// Überschriften aus Pixeln, alle Rundungen mit derselben abgesetzten Ecke.
struct PixelText: View {
    var text: String, scale: CGFloat = 2, color = Color.white
    init(_ text: String, scale: CGFloat = 2, color: Color = .white) { self.text = text; self.scale = scale; self.color = color }

    static let glyphs: [Character: [String]] = {
        let two = "XX..XX", round = ".XXXX."
        return [
            "A": [round, two, two, "XXXXXX", two, two, two], "B": ["XXXXX.", two, two, "XXXXX.", two, two, "XXXXX."], "C": [round, two, "XX....", "XX....", "XX....", two, round],
            "E": ["XXXXXX", "XX....", "XX....", "XXXXX.", "XX....", "XX....", "XXXXXX"], "F": ["XXXXXX", "XX....", "XX....", "XXXXX.", "XX....", "XX....", "XX...."],
            "G": [round, two, "XX....", "XX.XXX", two, two, round], "H": [two, two, two, "XXXXXX", two, two, two], "I": Array(repeating: "XX", count: 7),
            "L": Array(repeating: "XX....", count: 6) + ["XXXXXX"], "M": ["XX...XX", "XXX.XXX", "XXXXXXX", "XX.X.XX", "XX...XX", "XX...XX", "XX...XX"],
            "N": [two, "XXX.XX", "XXX.XX", "XXXXXX", "XX.XXX", "XX.XXX", two], "O": [round, two, two, two, two, two, round], "R": ["XXXXX.", two, two, "XXXXX.", "XXXX..", "XX.XX.", two],
            "S": [".XXXXX", "XX....", "XX....", round, "....XX", "....XX", "XXXXX."], "T": ["XXXXXX"] + Array(repeating: "..XX..", count: 6), "U": Array(repeating: two, count: 6) + [round],
            "D": ["XXXXX.", two, two, two, two, two, "XXXXX."], "J": Array(repeating: "....XX", count: 5) + [two, round], "K": [two, two, "XX.XX.", "XXXX..", "XX.XX.", two, two],
            "P": ["XXXXX.", two, two, "XXXXX.", "XX....", "XX....", "XX...."], "Y": [two, two, two, round, "..XX..", "..XX..", "..XX.."],
            "V": [two, two, two, two, two, round, "..XX.."], "W": ["XX...XX", "XX...XX", "XX...XX", "XX.X.XX", "XXXXXXX", "XXX.XXX", "XX...XX"],
            "Z": ["XXXXXX", "....XX", "...XX.", "..XX..", ".XX...", "XX....", "XXXXXX"], " ": Array(repeating: "...", count: 7),
        ]
    }()
    private var width: Int { text.reduce(-2) { $0 + (Self.glyphs[$1]?[0].count ?? 0) + 2 } }

    var body: some View {
        Canvas { g, _ in
            var x = 0
            for ch in text {
                guard let rows = Self.glyphs[ch] else { continue }
                for (r, row) in rows.enumerated() { for (n, on) in row.enumerated() where on == "X" {
                    g.fill(Path(CGRect(x: CGFloat(x + n) * scale, y: CGFloat(r) * scale, width: scale, height: scale)), with: .color(color))
                } }
                x += rows[0].count + 2
            }
        }
        .frame(width: CGFloat(width) * scale, height: 7 * scale)
        .accessibilityLabel(Text(text.capitalized)).accessibilityAddTraits(.isHeader)
    }
}

private struct PixelSwitch: ToggleStyle {
    var main: Color
    func makeBody(configuration c: Configuration) -> some View {
        Button { c.isOn.toggle() } label: {
            HStack(spacing: 12) {
                c.label.frame(maxWidth: .infinity, alignment: .leading)
                Rectangle().fill(c.isOn ? Paint.dark : Paint.soft).frame(width: 14, height: 14).padding(4)
                    .frame(width: 44, alignment: c.isOn ? .trailing : .leading)
                    .box(c.isOn ? main : Paint.off, edge: c.isOn ? main : Paint.edge, step: 2)
                    .animation(.easeOut(duration: 0.12), value: c.isOn)
            }.padding(.horizontal, 14).padding(.vertical, 9).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

private struct PixelButton: ButtonStyle {
    var main: Color, chosen = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 12, weight: .bold, design: .monospaced)).lineLimit(1).fixedSize()
            .foregroundStyle(chosen ? Paint.dark : .white)
            .padding(.horizontal, 11).padding(.vertical, 6)
            .box(chosen ? main : c.isPressed ? Paint.edge : Paint.off, edge: chosen ? main : Paint.edge, step: 2)
            .contentShape(Rectangle())
    }
}

/// Zwanzig Blöcke wie eine Lebensanzeige; ab 75 % gelb, ab 90 % rot.
private struct Blocks: View {
    var part: Double?, main: Color
    var body: some View {
        let p = part ?? 0, ink = p >= 0.9 ? Color(RGB(0xFF5C54)) : p >= 0.75 ? Color(RGB(0xF5C543)) : main
        HStack(spacing: 2) {
            ForEach(0..<20, id: \.self) { i in
                Rectangle().fill(Paint.off).overlay(alignment: .leading) { GeometryReader { g in Rectangle().fill(ink).frame(width: g.size.width * max(0, min(1, p * 20 - Double(i)))) } }
            }
        }.frame(height: 12)
    }
}

private struct Tile<V: View>: View {
    var id: String, name: String, chosen: Bool, main: Color, size: CGSize
    var pick: () -> Void, hover: (Bool) -> Void
    @ViewBuilder var picture: V
    @State private var over = false
    var body: some View {
        Button(action: pick) {
            VStack(spacing: 6) {
                picture.frame(width: size.width, height: size.height).clipShape(PixelRect(inset: 3)).box(.black, edge: chosen ? main : over ? Paint.soft : Paint.edge, line: chosen ? 3 : 2)
                Text(name).font(.system(size: 11, weight: chosen ? .bold : .regular)).foregroundStyle(chosen ? main : Paint.soft).lineLimit(1)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0; hover($0) }.spot(id)
        .accessibilityLabel(Text(name)).accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: Die Seite

struct SettingsPage: View {
    @ObservedObject var m: SettingsModel
    static let width: CGFloat = 780, inner: CGFloat = width - 48
    /// So hoch ist alles auf einmal zu sehen.
    static let height: CGFloat = 1320
    private var main: Color { Paint.main(m.ultra) }
    private var say: Texts { Language.text }

    var body: some View {
        VStack(spacing: 0) {
            head
            ScrollView { sections.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 20) }
        }
        .frame(width: Self.width).background(Paint.back).foregroundStyle(.white).environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.4), value: m.ultra)
    }

    private var head: some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                Hero(outfit: Outfit(look: m.hoverLook ?? m.look, costume: m.costumes ? .forDate(Date()) : .none), ultra: m.ultra, paused: m.paused).frame(width: 150, height: 60).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 9) {
                    // Ein langer Name bekommt kleinere Buchstaben, sonst schiebt er die Tasten daneben über den Rand.
                    PixelText(say.petHead, scale: say.petHead.count > 8 ? 3 : 4, color: main)
                    PixelText(say.settingsHead, scale: 2, color: Paint.soft)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 7) {
                    Text(say.demo).font(.system(size: 11)).foregroundStyle(Paint.soft)
                    HStack(spacing: 6) {
                        Button("▶ ULTRACODE") { m.onShow?(.rock) }.help(say.demoRockHelp)
                        Button("▶ " + say.demoAgents) { m.onShow?(.storm) }.help(say.demoAgentsHelp)
                        Button("▶ " + say.demoAll) { m.onShow?(.all) }.help(say.demoAllHelp)
                    }.buttonStyle(PixelButton(main: main))
                }
            }
            Strip(view: m.preview).frame(width: PreviewStrip.size.width, height: 30).padding(.horizontal, 16).padding(.vertical, 9).frame(maxWidth: .infinity).box(.black, edge: main, line: 3)
            HStack(spacing: 12) {
                Text(say.previewHint).font(.system(size: 11)).foregroundStyle(Paint.soft)
                Spacer(minLength: 0)
                Button("▶ " + say.demoNew) { m.onShow?(.news) }.buttonStyle(PixelButton(main: main)).help(say.demoNewHelp).spot("news")
            }
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 10)
        .background(Paint.back).overlay(alignment: .bottom) { Rectangle().fill(Paint.edge).frame(height: 2) }
    }

    @ViewBuilder private var sections: some View {
        VStack(alignment: .leading, spacing: 18) {
            section(say.languageHead) {
                // Auch wer die eingestellte Sprache nicht versteht, soll diese Stelle finden.
                Text(Language.allCases.filter { $0 != .current }.map(\.texts.language).joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(Paint.soft)
            } content: {
                HStack(spacing: 6) {
                    ForEach([nil] + Language.allCases, id: \.self) { (l: Language?) in
                        Button(l?.name.uppercased() ?? say.likeTheMac) { m.language = l }.buttonStyle(PixelButton(main: main, chosen: l == m.language))
                            .accessibilityAddTraits(l == m.language ? .isSelected : []).spot("language.\(l?.rawValue ?? "auto")")
                    }
                }
            }
            section(say.lookHead) {
                Button(say.pickOnTouchBar) { m.onShow?(.chooser) }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(main)
            } content: {
                HStack(spacing: 0) {
                    ForEach(Look.allCases, id: \.self) { l in
                        if l != Look.allCases.first { Spacer(minLength: 0) }
                        Tile(id: "look.\(l)", name: say.name(l), chosen: l == m.look, main: main, size: CGSize(width: 112, height: 50), pick: { m.look = l }, hover: { m.hoverLook = $0 ? l : m.hoverLook == l ? nil : m.hoverLook }) {
                            Canvas { g, s in g.withCGContext { Mascot.draw($0, bounds: CGRect(origin: .zero, size: s), .bereit, t: 0, outfit: Outfit(look: l, ultra: m.ultra)) } }.padding(6)
                        }
                    }
                }
                card { row(say.costumes, say.costumesInfo, $m.costumes) }
            }
            section(say.worldHead) {
                Button("▶ " + say.letItGrow) { m.onShow?(.growth) }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(main)
            } content: {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed((Self.inner - 24) / 3), spacing: 12), count: 3), spacing: 10) {
                    ForEach(World.allCases, id: \.self) { k in
                        Tile(id: "world.\(k)", name: say.name(k), chosen: k == m.world, main: main, size: CGSize(width: (Self.inner - 24) / 3, height: 46), pick: { m.world = k }, hover: { m.hoverWorld = $0 ? k : m.hoverWorld == k ? nil : m.hoverWorld }) {
                            Canvas { g, s in g.withCGContext { c in
                                let b = CGRect(origin: .zero, size: s), growth = Growth(part: 0.75, clock: 3), home = CGRect(x: 24, y: 0, width: s.height * 1.8, height: s.height)
                                // Ganz rechts ist Platz für das, was in einer Welt nur einmal vorkommt.
                                Scenery.draw(k, c, b, growth, look: m.look, home: home, calm: [-1...1])
                                Mascot.draw(c, bounds: home, .bereit, t: 0, outfit: Outfit(look: m.look, rim: k == .schwarz ? 0 : 1))
                                Scenery.front(k, c, home, growth, look: m.look)
                            } }.padding(4)
                        }
                    }
                }
                Text(say.worldInfo).font(.system(size: 11)).foregroundStyle(Paint.soft).fixedSize(horizontal: false, vertical: true)
            }
            section(say.limitHead) { EmptyView() } content: {
                card {
                    HStack(spacing: 24) {
                        usage(say.fiveHoursLong, m.five.value, m.five.part, old: m.five.old)
                        usage(say.week, weekText, m.week.part, old: m.week.old)
                    }.padding(14)
                    line
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(say.howOften).font(.system(size: 13, weight: .medium))
                            Spacer()
                            Button(m.busy ? say.asking : say.now) { m.onRefresh?() }.buttonStyle(PixelButton(main: main)).disabled(m.busy || m.pace == .aus).opacity(m.pace == .aus ? 0.4 : 1)
                        }
                        HStack(spacing: 6) {
                            ForEach(LimitPace.allCases, id: \.self) { p in
                                Button(say.name(p)) { m.pace = p }.buttonStyle(PixelButton(main: main, chosen: p == m.pace)).accessibilityAddTraits(p == m.pace ? .isSelected : []).spot("pace.\(p)")
                            }
                        }
                        Text(say.info(m.pace)).font(.system(size: 12)).foregroundStyle(Paint.soft).lineLimit(2, reservesSpace: true)
                        Text(m.note).font(.system(size: 11, design: .monospaced)).foregroundStyle(main)
                    }.padding(14)
                    line
                    row(say.afterAnswer, say.afterAnswerInfo, $m.afterAnswer).disabled(m.pace == .aus).opacity(m.pace == .aus ? 0.4 : 1)
                }
                Text(say.weekPicture).font(.system(size: 13, weight: .medium)).padding(.top, 4)
                HStack(spacing: 0) {
                    ForEach(WeekArt.allCases, id: \.self) { a in
                        if a != WeekArt.allCases.first { Spacer(minLength: 0) }
                        Tile(id: "week.\(a)", name: say.name(a), chosen: a == m.weekArt, main: main, size: CGSize(width: 96, height: 46), pick: { m.weekArt = a }, hover: { m.hoverWeek = $0 ? a : m.hoverWeek == a ? nil : m.hoverWeek }) {
                            Canvas { g, _ in g.withCGContext { a.draw($0, CGRect(x: 0, y: 0, width: 54, height: 30), m.week, t: 1.2, ultra: m.ultra) } }.frame(width: 54, height: 30)
                        }
                    }
                }
            }
            section("TOUCH BAR") { EmptyView() } content: {
                card {
                    row(say.alwaysBig, say.alwaysBigInfo, $m.expanded).spot("expanded")
                    line
                    row(say.withoutWord, nil, $m.big)
                    line
                    row(say.flashes, say.flashesInfo, $m.flashes)
                    line
                    // Links neben dem Schalter, damit alle Schalter untereinander stehen.
                    row(say.sound, say.soundInfo, $m.sounds).spot("sounds").overlay(alignment: .trailing) {
                        Button("▶ " + say.listen) { m.onShow?(.sound) }.buttonStyle(PixelButton(main: main)).padding(.trailing, 74).spot("listen")
                    }
                }
            }
        }
    }

    private var weekText: String { m.week.part.map { say.percent(Int(($0 * 100).rounded())) + (m.week.until.map { say.until(day: say.days[$0]) } ?? "") } ?? "–" }
    private var line: some View { Rectangle().fill(Paint.edge).frame(height: 1).padding(.horizontal, 3) }

    private func section<A: View, V: View>(_ title: String, @ViewBuilder side: () -> A, @ViewBuilder content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack { PixelText(title); Spacer(); side() }
            content()
        }
    }
    private func card<V: View>(@ViewBuilder _ v: () -> V) -> some View { VStack(alignment: .leading, spacing: 0) { v() }.padding(2).frame(maxWidth: .infinity, alignment: .leading).box(Paint.card, edge: Paint.edge) }
    private func row(_ title: String, _ info: String?, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 2) { Text(title).font(.system(size: 13, weight: .medium)); if let info { Text(info).font(.system(size: 11)).foregroundStyle(Paint.soft) } }
        }.toggleStyle(PixelSwitch(main: main))
    }
    private func usage(_ name: String, _ value: String, _ part: Double?, old: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack { Text(name).font(.system(size: 13, weight: .medium)); Spacer(); Text(value).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(old ? Paint.soft : .white) }
            Blocks(part: part, main: main).opacity(old ? 0.5 : 1)
        }
    }
}

// MARK: Fenster

/// Esc und ⌘W schließen; die App hat sonst keine Menüleiste, die das übernehmen könnte.
private final class PageWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) { performClose(sender) }
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, e.charactersIgnoringModifiers == "w" { performClose(nil); return true }
        return super.performKeyEquivalent(with: e)
    }
    #if TOUCHPET_TEST
    /// macOS kürzt Fenster auf die Höhe des Bildschirms. Die Tests brauchen überall dieselbe Größe.
    override func constrainFrameRect(_ r: NSRect, to screen: NSScreen?) -> NSRect { r }
    #endif
}

final class SettingsWindow: NSObject, NSWindowDelegate {
    let model = SettingsModel()
    private var window: NSWindow?
    private var before: NSRunningApplication?
    var isOpen: Bool { window != nil }

    static func make(_ model: SettingsModel, height: CGFloat) -> NSWindow {
        let w = PageWindow(contentRect: NSRect(x: 0, y: 0, width: SettingsPage.width, height: height), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = Language.text.windowTitle
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(cgColor: RGB(0x120D16).cg())
        let host = NSHostingView(rootView: SettingsPage(m: model).ignoresSafeArea())
        host.sizingOptions = []
        w.contentView = host
        w.setContentSize(NSSize(width: SettingsPage.width, height: height))
        w.contentMinSize = NSSize(width: SettingsPage.width, height: 420)
        w.contentMaxSize = NSSize(width: SettingsPage.width, height: 1400)
        return w
    }

    func open() {
        if window == nil {
            let front = NSWorkspace.shared.frontmostApplication
            before = front == .current ? nil : front
            model.sync()
            let w = Self.make(model, height: min(SettingsPage.height, (NSScreen.main?.visibleFrame.height ?? 800) - 60))
            w.delegate = self
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    static func translate(_ w: NSWindow?) { w?.title = Language.text.windowTitle }
    func translate() { Self.translate(window) }

    func windowDidChangeOcclusionState(_ n: Notification) { if let window { model.paused = !window.occlusionState.contains(.visible) } }

    /// Mit dem Fenster verschwinden auch seine Ansichten: Zugeklappt zeichnet nichts weiter. Danach ist wieder das Programm von vorher vorn.
    func windowWillClose(_ n: Notification) {
        window?.contentView = nil
        window = nil
        model.paused = false
        model.hoverLook = nil
        model.hoverWorld = nil
        model.hoverWeek = nil
        if NSApp.isActive, let before {
            if #available(macOS 14, *) { NSApp.yieldActivation(to: before); before.activate(from: .current) } else { before.activate(options: []) }
        }
        before = nil
    }
}
