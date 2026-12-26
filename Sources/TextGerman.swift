import Foundation

struct German: Texts {
    func words(_ r: Reaction) -> (short: String, long: String) {
        switch r {
        case .denkt: return ("denkt", "denkt nach")
        case .gruebelt: return ("grübelt", "grübelt am nächsten Schritt")
        case .tueftelt: return ("tüftelt", "tüftelt am nächsten Schritt")
        case .plant: return ("plant", "macht einen Plan")
        case .liest: return ("liest", "liest Dateien")
        case .betrachtet: return ("schaut", "schaut sich ein Bild an")
        case .sucht: return ("sucht", "durchsucht den Code")
        case .schreibt: return ("schreibt", "schreibt eine neue Datei")
        case .tippt: return ("schreibt", "schreibt am nächsten Schritt")
        case .aendert: return ("ändert", "ändert Dateien")
        case .befehl: return ("führt aus", "führt einen Befehl aus")
        case .testet: return ("testet", "führt Tests aus")
        case .baut: return ("baut", "baut das Projekt")
        case .installiert: return ("installiert", "installiert Pakete")
        case .sichert: return ("sichert", "sichert den Stand in Git")
        case .laedtHoch: return ("lädt hoch", "lädt etwas hoch")
        case .laedtRunter: return ("holt ab", "lädt etwas herunter")
        case .raeumtAuf: return ("räumt auf", "räumt auf")
        case .startet: return ("startet", "startet ein Programm")
        case .surft: return ("surft", "liest eine Webseite")
        case .recherchiert: return ("im Web", "recherchiert im Web")
        case .delegiert: return ("Team", "lässt Agents arbeiten")
        case .browst: return ("klickt", "bedient den Browser")
        case .steuert: return ("steuert", "steuert ein Programm am Mac")
        case .iphone: return ("iPhone", "testet auf dem iPhone-Simulator")
        case .post: return ("Post", "kümmert sich um Nachrichten")
        case .musik: return ("Musik", "kümmert sich um Musik")
        case .malt: return ("malt", "gestaltet etwas")
        case .termine: return ("Termine", "kümmert sich um Termine")
        case .daten: return ("Daten", "wertet Daten aus")
        case .werkzeug: return ("Werkzeug", "nutzt ein Werkzeug")
        case .lernt: return ("lernt", "lernt eine neue Fähigkeit")
        case .geduldig: return ("Geduld", "wartet auf ein Ergebnis")
        case .verdichtet: return ("sortiert", "fasst das Gespräch zusammen")
        case .dauert: return ("dauert …", "ist noch dran, es dauert etwas")
        case .schwitzt: return ("schwitzt", "arbeitet an etwas Großem")
        case .rockt: return ("ULTRA!", "Ultracode ist an")
        case .antwortet: return ("antwortet", "schreibt dir die Antwort")
        case .hakt: return ("hakt ab", "hakt die Aufgabenliste ab")
        case .zeigt: return ("zeigt", "zeigt dir etwas")
        case .fotografiert: return ("knipst", "macht ein Bildschirmfoto")
        case .kopiert: return ("kopiert", "kopiert Dateien")
        case .prueft: return ("prüft", "prüft, ob alles stimmt")
        case .trainiert: return ("Training", "schaut auf dein Training")
        case .forscht: return ("forscht", "forscht in Studien")
        case .merkt: return ("merkt sich", "merkt sich etwas für später")
        case .fragt: return ("fragt", "hat eine Frage an dich")
        case .darfIch: return ("darf ich?", "braucht deine Erlaubnis")
        case .planDa: return ("Plan da", "hat einen Plan für dich")
        case .ungeduldig: return ("wartet …", "wartet auf dich")
        case .huhu: return ("huhu!", "wartet schon länger auf dich")
        case .losGehts: return ("los!", "legt los")
        case .klingelt: return ("pling!", "hat ein Ergebnis bekommen")
        case .fertigKurz: return ("erledigt", "ist fertig")
        case .fertig: return ("fertig", "ist fertig")
        case .geschafft: return ("geschafft", "hat etwas Großes geschafft")
        case .hoppla: return ("hoppla", "hatte einen kleinen Stolperer")
        case .abgelehnt: return ("na gut", "darf das nicht")
        case .gestoppt: return ("Stopp", "wurde gestoppt")
        case .fehler: return ("Fehler", "wurde durch einen Fehler gestoppt")
        case .limit: return ("leer", "hat das Nutzungslimit erreicht")
        case .offline: return ("offline", "erreicht den Server nicht")
        case .anmelden: return ("Login", "braucht eine neue Anmeldung")
        case .hallo: return ("hallo!", "ist wach")
        case .tschuess: return ("tschüss", "macht Feierabend")
        case .bereit: return ("bereit", "bereit für dich")
        case .spaziert: return ("bereit", "geht spazieren")
        case .kaffee: return ("bereit", "trinkt einen Kaffee")
        case .jongliert: return ("bereit", "jongliert")
        case .angelt: return ("bereit", "angelt")
        case .tanzt: return ("bereit", "tanzt")
        case .gaehnt: return ("müde", "wird müde")
        case .schlaeft: return ("schläft", "schläft, bis du es brauchst")
        case .gekitzelt: return ("hihi", "freut sich")
        }
    }
    func working(_ r: Reaction, on file: String) -> String? {
        switch r {
        case .liest: return "liest " + file
        case .betrachtet: return "schaut sich " + file + " an"
        case .schreibt: return "schreibt " + file
        case .aendert: return "ändert " + file
        default: return nil
        }
    }
    func behind(_ r: Reaction) -> String {
        switch r {
        case .testet: return "testet im Hintergrund weiter"
        case .baut: return "baut im Hintergrund weiter"
        case .installiert: return "installiert im Hintergrund"
        case .laedtRunter: return "lädt im Hintergrund herunter"
        case .laedtHoch: return "lädt im Hintergrund hoch"
        case .malt: return "gestaltet im Hintergrund weiter"
        case .daten: return "wertet im Hintergrund Daten aus"
        case .kopiert: return "kopiert im Hintergrund"
        case .geduldig: return "wartet im Hintergrund auf etwas"
        case .delegiert: return words(r).long
        default: return "arbeitet im Hintergrund weiter"
        }
    }
    func agents(_ n: Int) -> String { "lässt \(n) Agents arbeiten" }
    let quickNote = "sagt dir kurz Bescheid"
    func slow(_ what: String) -> String { what + ", dauert etwas" }
    func finished(_ what: String, after duration: String) -> String { what + " · nach " + duration }

    let openInClaude = "In Claude öffnen", inClaude = "In Claude", allow = "Erlauben · halten", deny = "Ablehnen", answer = "Antworten", next = "Weiter", done = "Fertig"
    let hasPlan = "Claude hat einen Plan für dich", hasQuestion = "Claude hat eine Frage an dich"
    func title(_ k: Permission.Kind) -> String {
        switch k {
        case .command: return "Befehl"
        case .webPage: return "Webseite"
        case .webSearch: return "Websuche"
        case .readFile: return "Datei lesen"
        case .changeFile: return "Datei ändern"
        case .tool: return "Werkzeug"
        }
    }
    let denied = "Auf der Touch Bar abgelehnt."

    let context = "Kontext", fiveHours = "5 Std."
    func until(_ clock: String) -> String { " · bis " + clock }
    func until(day: String) -> String { " · bis " + day }
    let limitEmpty = "Limit erreicht", goesOn = "Es geht weiter!", limitFree = "das Limit ist wieder frei"
    func doneAfter(_ duration: String) -> String { "Fertig nach " + duration }
    let files = "Dateien", lines = "Zeilen", tests = "Tests", limitWord = "Limit"
    let thisWeek = "diese Woche", busiestDay = "stärkster Tag", startsOver = "neu ab"
    let serverRuns = "Server läuft"
    func since(hours: Int) -> String { "seit \(hours) Std." }
    func server(hours: Int) -> String { "Server seit \(hours) Std." }
    func pause(_ clock: String) -> String { "macht Pause bis " + clock }
    let days = ["Sonntag", "Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag"], shortDays = ["SO", "MO", "DI", "MI", "DO", "FR", "SA"]
    let weekPixels = "WOCHE", leftPixels = "NOCH", untilPixels = "BIS"

    let conversation = "Gespräch", services = "Dienste", tools = "Werkzeuge", system = "System"
    let occupied = "belegt", free = "frei", others = "andere"

    func name(_ l: Look) -> String {
        switch l {
        case .klassik: return "Klassik"
        case .pixel: return "Pixel"
        case .weich: return "Knuddel"
        case .block: return "3D"
        case .neon: return "Neon"
        case .retro: return "Retro"
        }
    }
    func name(_ w: World) -> String {
        switch w {
        case .schwarz: return "Schwarz"
        case .wiese: return "Wiese"
        case .winter: return "Winter"
        case .wasser: return "Unter Wasser"
        case .weltraum: return "Weltraum"
        case .stadt: return "Stadt bei Nacht"
        }
    }
    func name(_ a: WeekArt) -> String {
        switch a {
        case .kaffee: return "Tasse & Dose"
        case .ring: return "Ring"
        case .becher: return "Becher"
        case .tage: return "Sieben Tage"
        case .herzen: return "Herzen"
        case .pegel: return "Pegel"
        case .sanduhr: return "Sanduhr"
        }
    }
    func name(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "DYNAMISCH"
        case .halbe: return "30 SEK"
        case .aus: return "AUS"
        default: return "\(p.minutes!) MIN"
        }
    }
    func info(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "Richtet sich nach deinem Verbrauch: Geht das Limit schnell hoch, wird bis zu alle 30 Sekunden nachgesehen, sonst alle 5 Minuten. Macht Claude Pause, reichen 15."
        case .halbe: return "Alle 30 Sekunden, solange Claude arbeitet. Am genauesten, braucht aber mehr Akku. Blockt der Server mal, wird automatisch seltener gefragt."
        case .aus: return "Fragt nicht nach. Zu sehen ist nur, was die Claude-App selbst zuletzt gespeichert hat."
        default: return "Immer alle \(p.minutes!) Minuten, egal wie schnell du verbrauchst."
        }
    }
    let sizeBig = "Größe: groß", sizeWord = "Größe: mit Wort"

    let settingsHead = "EINSTELLUNGEN", languageHead = "SPRACHE", lookHead = "AUSSEHEN", worldHead = "WELT", limitHead = "NUTZUNGSLIMIT"
    let appName = "Helfer", petHead = "HELFER", windowTitle = "Helfer – Einstellungen", previewLabel = "Vorschau der Touch Bar"
    let previewHint = "So sieht deine Touch Bar gerade aus. Fahr über eine Kachel, um sie auszuprobieren."
    let language = "Sprache", likeTheMac = "WIE DER MAC"
    let demo = "Vorführen", demoAll = "ALLES"
    let demoRockHelp = "Die Gitarren-Animation", demoAgentsHelp = "Die Ultracode-Welt mit 0 bis 14 Agents", demoAllHelp = "Alle Reaktionen nacheinander"
    let demoNew = "NEUES", demoNewHelp = "Die neuen Funktionen langsam nacheinander, gut zwei Minuten"
    let tourChats = ["Wetterstation", "Rezepte sortieren", "Urlaub planen", "Webseite", "Fotos aufräumen"]
    func tour(_ s: Tour.Stop) -> (title: String, text: String) {
        switch s {
        case .start: return ("Neue Funktionen", "läuft langsam durch, antippen springt weiter")
        case .worlds: return ("Vier neue Hintergründe", "sie füllen sich, je voller der Kontext wird")
        case .plan: return ("Bauplan", "liegt im Planmodus hinter der Figur")
        case .done: return ("Nach einer längeren Antwort", "ein paar Sekunden lang: was dabei herausgekommen ist")
        case .week: return ("Rückblick auf die Woche", "erscheint, wenn du rechts auf das kleine Fenster tippst")
        case .server: return ("Vergessene Server", "erscheinen, wenn sie schon über eine Stunde laufen")
        case .sound: return ("Leiser Ton", "wenn Claude dich braucht und du woanders bist")
        case .end: return ("Das war alles", "jetzt ist alles wieder wie vorher")
        }
    }
    let pickOnTouchBar = "Auf der Touch Bar aussuchen"
    let costumes = "Verkleidung je nach Jahreszeit", costumesInfo = "Weihnachtsmütze, Kürbis, Sonnenbrille und Partyhut"
    let letItGrow = "Füllen lassen", worldInfo = "Jede Welt füllt sich mit dem Kontext. Bei Ultracode ist immer die lila Welt zu sehen, im Planmodus ein Bauplan."
    let fiveHoursLong = "5 Stunden", week = "Woche"
    let howOften = "Wie oft aktualisieren?", now = "JETZT", asking = "FRAGT …"
    let afterAnswer = "Zusätzlich nach jeder Antwort", afterAnswerInfo = "Höchstens alle 30 Sekunden"
    let weekPicture = "Grafik für das Wochenlimit"
    let alwaysBig = "Leiste immer groß anzeigen", alwaysBigInfo = "Mit dem ✕ links daneben wird sie klein, mit Antippen wieder groß"
    let withoutWord = "Kleiner Helfer ohne Wort, dafür größer"
    let flashes = "Bei Start und Ende einer Antwort kurz groß werden", flashesInfo = "Gilt, wenn die Leiste klein ist"
    let sound = "Leiser Ton, wenn Claude dich braucht", soundInfo = "Nur wenn du gerade in einem anderen Programm bist", listen = "ANHÖREN"

    func asked(_ clock: String) -> String { "Zuletzt um " + clock }
    let neverAsked = "Noch kein Wert"
    func retry(_ clock: String) -> String { " · gerade keine Antwort, nächster Versuch gegen " + clock }
    func nextTime(_ clock: String) -> String { " · das nächste Mal gegen " + clock }
    func currentPace(_ seconds: Double) -> String { let (n, short) = pace(seconds); return " · gerade alle \(n) \(short ? "Sekunden" : "Minuten")" }

    let noSession = "Keine Claude-Sitzung aktiv", openSettings = "Einstellungen …", showAgain = "Helfer neu anzeigen"
    let hide = "Ausblenden, bis Claude neu startet", quit = "Ganz beenden"
    let noTouchBar = "Diese macOS-Version stellt die nötige Touch-Bar-Schnittstelle nicht bereit."
    func noConnection(_ why: String) -> String { "Verbindung zu Claude nicht möglich: " + why }
}
