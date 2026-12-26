import Foundation

// In welcher Sprache die App spricht. Jede Sprache hat ihre eigene Datei: TextGerman.swift, TextEnglish.swift, TextSpanish.swift, TextFrench.swift.

enum Language: String, CaseIterable {
    case de, en, es, fr

    /// So heißt die Sprache bei den Leuten, die sie sprechen.
    var name: String { [.de: "Deutsch", .en: "English", .es: "Español", .fr: "Français"][self]! }
    var texts: Texts {
        switch self {
        case .de: return German()
        case .en: return English()
        case .es: return Spanish()
        case .fr: return French()
        }
    }

    /// Alles, was gerade zu lesen ist, kommt von hier.
    private(set) static var text = current.texts
    static var current = Settings.language ?? system() { didSet { text = current.texts } }

    /// Die Sprache des Macs, sonst Englisch.
    static func system(_ preferred: [String] = Locale.preferredLanguages) -> Language {
        preferred.first.flatMap { Language(rawValue: String($0.prefix { $0 != "-" && $0 != "_" })) } ?? .en
    }
    /// Zeigt der Mac Uhrzeiten mit AM und PM?
    static var twelveHours = usesTwelveHours()
    static func usesTwelveHours() -> Bool { DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .autoupdatingCurrent)?.contains("a") ?? false }
}

/// Alles, was die App sagt. Fehlt einer Sprache etwas, lässt sie sich nicht bauen.
/// Auf der Touch Bar ist wenig Platz: Ob alles passt, prüft `languages()` in den Tests.
protocol Texts {
    // MARK: Reaktionen
    /// Kurzes Wort unter dem Tier (höchstens 54 Punkte breit) und der längere Text für die große Leiste.
    func words(_ r: Reaction) -> (short: String, long: String)
    /// Wenn der Name der Datei bekannt ist; nil = der Text aus `words` passt.
    func working(_ r: Reaction, on file: String) -> String?
    /// Claude hat schon geantwortet, aber das hier läuft noch.
    func behind(_ r: Reaction) -> String
    func agents(_ n: Int) -> String
    var quickNote: String { get }
    func slow(_ what: String) -> String
    func finished(_ what: String, after duration: String) -> String

    // MARK: Fragen und Erlaubnis
    var openInClaude: String { get }
    var answer: String { get }
    var inClaude: String { get }
    var allow: String { get }
    var deny: String { get }
    var next: String { get }
    var done: String { get }
    var hasPlan: String { get }
    var hasQuestion: String { get }
    /// Höchstens 96 Punkte breit.
    func title(_ k: Permission.Kind) -> String
    /// Steht danach im Chat.
    var denied: String { get }

    // MARK: Kontext und Limits
    var context: String { get }
    /// Zwischen benutzten und möglichen Tokens.
    var outOf: String { get }
    var decimal: String { get }
    var fiveHours: String { get }
    func percent(_ n: Int) -> String
    func clock(_ hour: Int, _ minute: Int) -> String
    /// Hängt hinter der Prozentzahl.
    func until(_ clock: String) -> String
    func until(day: String) -> String
    /// Das 5-Stunden-Limit ist leer, und danach geht es wieder.
    var limitEmpty: String { get }
    func pause(_ clock: String) -> String
    var goesOn: String { get }
    var limitFree: String { get }

    // MARK: Was bei einer Antwort herausgekommen ist, und der Rückblick auf die Woche
    func doneAfter(_ duration: String) -> String
    var files: String { get }
    var lines: String { get }
    var tests: String { get }
    var limitWord: String { get }
    var thisWeek: String { get }
    var busiestDay: String { get }
    var startsOver: String { get }

    // MARK: Ein Server läuft schon lange
    var serverRuns: String { get }
    func since(hours: Int) -> String
    func server(hours: Int) -> String

    /// Sonntag zuerst, wie im Kalender von macOS.
    var days: [String] { get }
    /// Dasselbe in der Pixelschrift, zwei Buchstaben.
    var shortDays: [String] { get }
    /// Pixelschrift im kleinen Fenster, höchstens 22 Kästchen breit.
    var weekPixels: String { get }
    var leftPixels: String { get }
    var untilPixels: String { get }

    // MARK: Aufschlüsselungen. In der Leiste ist wenig Platz: höchstens 12 Buchstaben.
    var conversation: String { get }
    var services: String { get }
    var tools: String { get }
    var system: String { get }
    var skills: String { get }
    /// Belegt, solange die Teile noch nicht bekannt sind.
    var occupied: String { get }
    var free: String { get }
    var chat: String { get }
    var agentsLabel: String { get }
    var others: String { get }

    // MARK: Namen
    func name(_ l: Look) -> String
    func name(_ w: World) -> String
    func name(_ a: WeekArt) -> String
    func name(_ p: LimitPace) -> String
    func info(_ p: LimitPace) -> String
    var sizeBig: String { get }
    var sizeWord: String { get }

    // MARK: Einstellungen. Überschriften in Großbuchstaben, die es in `PixelText` gibt.
    var petHead: String { get }
    var settingsHead: String { get }
    var languageHead: String { get }
    var lookHead: String { get }
    var worldHead: String { get }
    var limitHead: String { get }
    /// So heißt die App in dieser Sprache.
    var appName: String { get }
    var windowTitle: String { get }
    var previewLabel: String { get }
    var previewHint: String { get }
    var language: String { get }
    var likeTheMac: String { get }
    var demo: String { get }
    var demoAgents: String { get }
    var demoAll: String { get }
    var demoRockHelp: String { get }
    var demoAgentsHelp: String { get }
    var demoAllHelp: String { get }
    var demoNew: String { get }
    var demoNewHelp: String { get }
    /// Die Schilder in der Vorführung der Neuerungen und die erfundenen Chats darin.
    func tour(_ s: Tour.Stop) -> (title: String, text: String)
    var tourChats: [String] { get }
    var pickOnTouchBar: String { get }
    var costumes: String { get }
    var costumesInfo: String { get }
    var letItGrow: String { get }
    var worldInfo: String { get }
    var fiveHoursLong: String { get }
    var week: String { get }
    var howOften: String { get }
    var now: String { get }
    var asking: String { get }
    var afterAnswer: String { get }
    var afterAnswerInfo: String { get }
    var weekPicture: String { get }
    var sound: String { get }
    var soundInfo: String { get }
    var listen: String { get }
    var alwaysBig: String { get }
    var alwaysBigInfo: String { get }
    var withoutWord: String { get }
    var flashes: String { get }
    var flashesInfo: String { get }

    // MARK: Wann zuletzt nach dem Limit gefragt wurde
    func asked(_ clock: String) -> String
    var neverAsked: String { get }
    func retry(_ clock: String) -> String
    func nextTime(_ clock: String) -> String
    func currentPace(_ seconds: Double) -> String

    // MARK: Menü und Fehler beim Start
    var noSession: String { get }
    var openSettings: String { get }
    var showAgain: String { get }
    var hide: String { get }
    var quit: String { get }
    var noTouchBar: String { get }
    func noConnection(_ why: String) -> String
}

extension Texts {
    /// Unter anderthalb Minuten in Sekunden, auf Zehner gerundet, sonst in Minuten.
    func pace(_ seconds: Double) -> (Int, short: Bool) { seconds < 90 ? (Int((seconds / 10).rounded()) * 10, true) : (Int((seconds / 60).rounded()), false) }
    var outOf: String { " / " }
    var decimal: String { "," }
    var demoAgents: String { "AGENTS" }
    var skills: String { "Skills" }
    var chat: String { "Chat" }
    var agentsLabel: String { "Agents" }
    func percent(_ n: Int) -> String { "\(n) %" }
    func clock(_ hour: Int, _ minute: Int) -> String { String(format: "%d:%02d", hour, minute) }
    func clock(_ d: Date, _ calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: d)
        return clock(c.hour!, c.minute!)
    }
}
