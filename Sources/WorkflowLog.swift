import Foundation

/// Zählt die Agents laufender Workflows. Claude Code führt zu jedem Workflow ein Protokoll (`journal.jsonl`): eine Zeile, wenn ein Agent
/// startet, eine, wenn er fertig ist. Gelesen werden daraus nur die Art der Zeile und die Kennung des Agents, nie Aufträge oder Ergebnisse.
/// Nur auf einer Queue benutzen.
final class WorkflowLog {
    struct Count: Equatable {
        var started: Set<String> = [], running: Set<String> = []
        var open = false        // mindestens ein Workflow ist noch nicht zu Ende
    }

    private struct Journal { var offset: UInt64 = 0; var started: [String] = []; var ended: Set<String> = [] }
    private var journals: [String: Journal] = [:]
    private var over: [String: Date] = [:]          // beendete Workflows: Stand des Protokolls, als das festgestellt wurde
    private var paths: [String: String] = [:]
    private let root: String
    /// So lange ohne jedes Lebenszeichen gilt ein Workflow oder Agent als verschwunden (Claude beendet, Mac neu gestartet).
    static let silence = 15 * 60.0

    init(root: String = Transcript.root) { self.root = root }

    /// Der Ordner, in dem Claude Code alles zu einer Sitzung ablegt; liegt neben ihrem Gesprächsprotokoll.
    private func folder(_ id: String, _ transcript: String) -> String? {
        if transcript.isEmpty, paths[id] == nil { paths[id] = Transcript.find(id, root: root) }
        return Transcript.checked(transcript.isEmpty ? paths[id] ?? "" : transcript, root: root).map { String($0.dropLast(6)) }
    }

    private func changed(_ path: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date }
    private func born(_ path: String) -> Date? { (try? FileManager.default.attributesOfItem(atPath: path))?[.creationDate] as? Date }

    /// Alle Agents der Workflows, die in dieser Sitzung gerade laufen.
    func count(_ id: String, transcript: String, now: Date = Date()) -> Count {
        var sum = Count()
        guard let base = folder(id, transcript) else { return sum }
        let flows = base + "/subagents/workflows"
        for name in (try? FileManager.default.contentsOfDirectory(atPath: flows)) ?? [] where name.hasPrefix("wf_") {
            let dir = flows + "/" + name, path = dir + "/journal.jsonl"
            guard let written = changed(path), over[dir] != written else { continue }
            // Am Ende (auch nach einem Abbruch) schreibt Claude Code eine Abschlussdatei. Ist das Protokoll neuer, wurde der Workflow fortgesetzt.
            let end = changed("\(base)/workflows/\(name).json")
            if let end, end >= written.addingTimeInterval(-1) { over[dir] = written; journals[dir] = nil; continue }
            if now.timeIntervalSince(written) > Self.silence {
                let agents = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).filter { $0.hasPrefix("agent-") && $0.hasSuffix(".jsonl") }
                let last = agents.compactMap { changed(dir + "/" + $0) }.max() ?? written
                if now.timeIntervalSince(last) > Self.silence {
                    if now.timeIntervalSince(last) > 24 * 3600 { over[dir] = written }
                    journals[dir] = nil
                    continue
                }
            }
            let j = read(path, journals[dir] ?? Journal())
            journals[dir] = j
            sum.open = true
            // Nach einer Fortsetzung zählen nur die Agents, die seitdem gestartet sind; abgebrochene haben nie ein Ende gemeldet.
            let started = Set(end == nil ? j.started : j.started.filter { (born("\(dir)/agent-\($0).jsonl") ?? now) > end! })
            sum.started.formUnion(started)
            sum.running.formUnion(started.subtracting(j.ended))
        }
        return sum
    }

    /// Von diesen einzeln gestarteten Agents kam schon lange nichts mehr.
    func vanished(_ helpers: [String: Date], _ id: String, transcript: String, now: Date = Date()) -> Set<String> {
        guard !helpers.isEmpty, let base = folder(id, transcript) else { return [] }
        return Set(helpers.filter { h in
            guard h.key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return true }
            return now.timeIntervalSince(max(h.value, changed("\(base)/subagents/agent-\(h.key).jsonl") ?? h.value)) > Self.silence
        }.keys)
    }

    /// Liest nur, was seit dem letzten Mal dazugekommen ist.
    private func read(_ path: String, _ old: Journal) -> Journal {
        guard let f = FileHandle(forReadingAtPath: path) else { return old }
        defer { try? f.close() }
        var j = old
        if let size = try? f.seekToEnd(), size < j.offset { j = Journal() }
        guard (try? f.seek(toOffset: j.offset)) != nil, let new = try? f.readToEnd(), let last = new.lastIndex(of: 10) else { return j }
        for line in new[...last].split(separator: 10) {
            guard let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], let agent = o["agentId"] as? String else { continue }
            if o["type"] as? String == "started" { j.started.append(agent); j.ended.remove(agent) } else { j.ended.insert(agent) }
        }
        j.offset += UInt64(last - new.startIndex + 1)
        return j
    }
}

/// Beendest du eine Hintergrundaufgabe mit dem Knopf in Claude, meldet das kein Hook. Im Gesprächsprotokoll merkt Claude Code es aber sofort vor.
/// Gelesen werden nur diese Vormerkungen und daraus nur Uhrzeit und Kennung der Aufgabe. Nur auf einer Queue benutzen.
final class TaskNews {
    private var offsets: [String: UInt64] = [:]
    private static let most: UInt64 = 2 << 20
    private static let mark = Data(#""queue-operation""#.utf8), news = Data("<task-notification>".utf8)
    private static let clock: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()

    /// Aufgaben, die seit `since` zu Ende gegangen sind. Liest nur, was seit dem letzten Mal dazugekommen ist.
    func ended(_ transcript: String, since: Date, root: String = Transcript.root) -> Set<String> {
        guard let path = Transcript.checked(transcript, root: root), let f = FileHandle(forReadingAtPath: path) else { return [] }
        defer { try? f.close() }
        guard let size = try? f.seekToEnd() else { return [] }
        var from = offsets[path] ?? 0
        if from > size { from = 0 }     // neu geschrieben
        from = max(from, size > Self.most ? size - Self.most : 0)
        guard (try? f.seek(toOffset: from)) != nil, let new = try? f.readToEnd(), let last = new.lastIndex(of: 10) else { return [] }
        offsets[path] = from + UInt64(last - new.startIndex + 1)
        var out: Set<String> = []
        for line in new[...last].split(separator: 10) where line.range(of: Self.mark) != nil && line.range(of: Self.news) != nil {
            guard let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], o["type"] as? String == "queue-operation", o["operation"] as? String == "enqueue",
                  let text = o["content"] as? String, text.hasPrefix("<task-notification>"), let at = (o["timestamp"] as? String).flatMap(Self.clock.date), at > since.addingTimeInterval(-1),
                  // Ohne Status ist es nur eine Zwischenmeldung.
                  text.contains("<status>"), let r = text.range(of: #"<task-id>[A-Za-z0-9_-]+(?=</task-id>)"#, options: .regularExpression) else { continue }
            out.insert(String(text[r].dropFirst("<task-id>".count)))
        }
        return out
    }
}
