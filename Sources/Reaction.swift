import Foundation

// Alles, was das Tierchen zeigen kann, und woran es das erkennt.

enum Reaction: String, CaseIterable {
    // Claude arbeitet
    case denkt, gruebelt, tueftelt, plant, liest, betrachtet, sucht, schreibt, tippt, aendert, befehl, testet, baut, installiert
    case sichert, laedtHoch, laedtRunter, raeumtAuf, startet, surft, recherchiert, delegiert, browst, steuert, iphone
    case post, musik, malt, termine, daten, werkzeug, lernt, geduldig, verdichtet, dauert, schwitzt, rockt
    case antwortet, hakt, zeigt, fotografiert, kopiert, prueft, trainiert, forscht, merkt
    // Claude braucht dich
    case fragt, darfIch, planDa, ungeduldig, huhu
    // Ergebnis
    case losGehts, klingelt, fertigKurz, fertig, geschafft, hoppla, abgelehnt, gestoppt, fehler, limit, offline, anmelden
    // Freizeit
    case hallo, tschuess, bereit, spaziert, kaffee, jongliert, angelt, tanzt, gaehnt, schlaeft, gekitzelt

    enum Group: String, CaseIterable { case arbeit = "Claude arbeitet", dich = "Claude braucht dich", ergebnis = "Ergebnis", freizeit = "Freizeit" }

    var group: Group {
        switch self {
        case .fragt, .darfIch, .planDa, .ungeduldig, .huhu: return .dich
        case .losGehts, .klingelt, .fertigKurz, .fertig, .geschafft, .hoppla, .abgelehnt, .gestoppt, .fehler, .limit, .offline, .anmelden: return .ergebnis
        case .hallo, .tschuess, .bereit, .spaziert, .kaffee, .jongliert, .angelt, .tanzt, .gaehnt, .schlaeft, .gekitzelt: return .freizeit
        default: return .arbeit
        }
    }

    enum Tone { case normal, attention, good, bad, ultra }
    var tone: Tone {
        switch self {
        case .fragt, .darfIch, .planDa, .ungeduldig, .huhu: return .attention
        case .fertigKurz, .fertig, .geschafft: return .good
        case .fehler, .limit, .offline, .anmelden, .hoppla: return .bad
        case .rockt: return .ultra
        default: return .normal
        }
    }

    /// Kurzes Wort unter dem Tierchen und der längere Text für die aufgeklappte Leiste.
    var words: (short: String, long: String) {
        switch self {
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
        case .delegiert: return ("Team", "lässt Helfer arbeiten")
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

    /// Bilder pro Sekunde und ab wann (in Sekunden) das Bild stehen bleibt.
    var fps: Double {
        switch self {
        case .schlaeft: return 3
        case .bereit: return 5
        case .denkt, .gruebelt, .liest, .betrachtet, .geduldig, .dauert, .limit, .offline, .anmelden, .fehler: return 10
        case .rockt: return 24
        default: return 15
        }
    }
    var still: Double? {
        switch self {
        case .schlaeft: return 1200
        case .fertigKurz, .fertig, .geschafft: return 24
        case .gestoppt, .fehler, .limit, .offline, .anmelden: return 60
        default: return nil
        }
    }
}
