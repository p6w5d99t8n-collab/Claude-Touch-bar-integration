import Cocoa

/// Ein leiser Ton, wenn Claude auf dich wartet und du gerade in einem anderen Programm bist.
struct Chime {
    /// Manches erledigt sich in einem Augenblick von selbst.
    static let delay = 1.0
    /// Fragen mehrere Chats kurz nacheinander, reicht ein Ton.
    static let gap = 3.0
    private var heard: Set<String> = []
    private var last = Date.distantPast

    /// Wer gerade seit wann wartet und ob du weg bist. Gibt zurück, ob es jetzt klingen soll: je Wartezeit höchstens einmal.
    /// Fing das Warten an, während du hinsahst, bleibt es auch später still.
    mutating func rings(_ waiting: [(id: String, since: Date, away: Bool)], now: Date) -> Bool {
        heard.formIntersection(waiting.map(\.id))
        let new = waiting.filter { !heard.contains($0.id) && now.timeIntervalSince($0.since) >= Self.delay }
        heard.formUnion(new.map(\.id))
        guard new.contains(where: \.away), now.timeIntervalSince(last) >= Self.gap else { return false }
        last = now
        return true
    }

    static func play() {
        guard let s = NSSound(named: "Glass") else { return }
        s.stop()
        s.volume = 0.3
        s.play()
    }
}
