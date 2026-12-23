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

    enum Group { case arbeit, dich, ergebnis, freizeit }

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
    var words: (short: String, long: String) { Language.text.words(self) }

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
