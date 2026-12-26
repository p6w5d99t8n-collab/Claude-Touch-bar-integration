import Foundation

/// Erkennt aus dem Werkzeug, was Claude gerade tut. Befehle werden nur eingeordnet, nie gespeichert.
enum Classify {
    static func tool(_ tool: String, _ input: [String: Any]) -> Reaction {
        let path = input["file_path"] as? String ?? input["notebook_path"] as? String ?? ""
        switch tool {
        case "AskUserQuestion": return .fragt
        case "ExitPlanMode": return .planDa
        case "EnterPlanMode": return .plant
        case "TodoWrite", "TaskCreate", "TaskUpdate", "TaskList", "TaskGet": return .hakt
        case "Read", "NotebookRead":
            let ext = (path as NSString).pathExtension.lowercased()
            return ["png", "jpg", "jpeg", "gif", "webp", "heic", "svg", "tiff", "bmp"].contains(ext) ? .betrachtet : .liest
        case "Grep", "Glob", "LS": return .sucht
        case "Write", "Edit", "MultiEdit", "NotebookEdit":
            if path.contains("/.claude/"), path.contains("/memory/") { return .merkt }
            return tool == "Write" ? .schreibt : .aendert
        case "Bash", "PowerShell": return command(input["command"] as? String ?? "", about: input["description"] as? String ?? "")
        case "WebFetch": return .surft
        case "WebSearch": return .recherchiert
        case "Agent", "Task", "Workflow", "SendMessage": return .delegiert
        case "Skill": return .lernt
        case "Monitor", "ScheduleWakeup", "TaskOutput", "BashOutput", "Sleep": return .geduldig
        case "TaskStop", "KillShell": return .raeumtAuf
        case "CronCreate", "CronList", "CronDelete", "RemoteTrigger": return .termine
        case "ToolSearch": return .werkzeug
        case "SendUserFile", "ReportFindings": return .zeigt
        case "PushNotification": return .post
        case "Artifact": return .laedtHoch
        case "ArtifactComments": return .post
        case "ArtifactData": return .daten
        default:
            // "ReadNotifications" → "read_notifications"
            let snake = tool.contains("_") ? tool : tool.replacingOccurrences(of: "(?<=[a-z])(?=[A-Z])", with: "_", options: .regularExpression)
            return service(snake.lowercased(), input)
        }
    }

    /// Listen abhaken und Kapitel setzen dauert nur Millisekunden und läuft neben der Arbeit her. Das soll nichts verdecken.
    static func isAside(_ tool: String) -> Bool {
        ["TodoWrite", "TaskCreate", "TaskUpdate", "TaskList", "TaskGet", "mcp__ccd_turn__update_plan", "mcp__ccd_turn__wrap_up", "mcp__ccd_session__mark_chapter"].contains(tool)
    }
    /// Eine ganz neue Liste ist ein Plan, alles andere nur ein Haken darin.
    static func aside(_ input: [String: Any]) -> Reaction {
        guard let list = (input["items"] ?? input["todos"]) as? [[String: Any]], list.count > 1 else { return .hakt }
        return list.contains { $0["status"] as? String == "completed" } ? .hakt : .plant
    }

    // MARK: Verbundene Dienste

    private static func find(_ table: [(Reaction, String)], _ x: String) -> Reaction? {
        table.first { x.range(of: $0.1, options: .regularExpression) != nil }?.0
    }

    /// Verbundene Dienste (MCP) nach ihrem Namen: mcp__Dienst__Werkzeug.
    private static func service(_ t: String, _ input: [String: Any]) -> Reaction {
        var parts = t.components(separatedBy: "__")
        guard parts.first == "mcp", parts.count >= 3 else { return t.contains("search") ? .recherchiert : byVerb(t) ?? .werkzeug }
        let tool = parts.dropFirst(2).joined(separator: "__")
        // Manche Dienste heißen nur wie eine Nummer. Darin stecken zufällige Buchstaben, die nichts bedeuten.
        if parts[1].range(of: "^[0-9a-f]{8}-[0-9a-f-]+$", options: .regularExpression) != nil { parts[1] = "" }
        let server = parts[1], action = input["action"] as? String ?? ""

        // Erst der Dienst, dann das einzelne Werkzeug: "read_console_messages" im Browser ist keine Post.
        if server.contains("simulator") || server.contains("iphone") || server.contains("android") || server.contains("adb") { return .iphone }
        if tool.range(of: "screenshot|zoom", options: .regularExpression) != nil || ["screenshot", "zoom"].contains(action) { return .fotografiert }
        if tool.hasSuffix("wait") || action == "wait" { return .geduldig }
        if server.contains("computer-use") || server.contains("computer_use") { return .steuert }
        if server.contains("browser") || server.contains("chrome") || server.contains("playwright") || server.contains("puppeteer") {
            return tool == "get_page_text" ? .surft : .browst
        }
        if server.contains("scrapling") { return .surft }
        if server.contains("terminal") { return tool.contains("run") ? command(input["command"] as? String ?? "") : tool.contains("read") || tool.contains("list") ? .liest : .befehl }
        if server.hasPrefix("ccd") {       // Funktionen der Claude-App selbst
            if tool == "update_plan" || tool == "wrap_up" || tool == "mark_chapter" { return .hakt }
            if tool.range(of: "^(show|open|reveal)_", options: .regularExpression) != nil { return .zeigt }
            if tool.range(of: "start_session|hand_off|send_message|move_to_cloud", options: .regularExpression) != nil { return .delegiert }
            return tool.hasPrefix("get_") || tool.hasPrefix("list_") || tool.hasPrefix("search_") ? .liest : .werkzeug
        }
        if tool.range(of: "(^|_)(read_me|guide|instructions)$", options: .regularExpression) != nil { return .lernt }
        if server.contains("artifact") {
            return find([(.post, "comment"), (.daten, "^db_"), (.laedtHoch, "publish|edit_version|upload|create|copy"), (.raeumtAuf, "delete")], tool) ?? .liest
        }

        let topics: [(Reaction, String)] = [
            (.musik, "spotify|playlist|playback|music|queue|speech|voice|audio|playing"),
            (.post, "gmail|mail|message|slack|teams|telegram|whatsapp|discord|thread|draft|_labels?$"),
            (.trainiert, "garmin|workout|exercise|activit|training|sleep_|heart_rate|hrv|stress|steps|body_battery|body_composition|vo2|weigh|hydration|respiration|spo2|fitness|_gear|(^|_)food|nutrition|coach"),
            (.termine, "calendar|schedul|reminder|meeting|event"),
            (.forscht, "pubmed|article|preprint|_trial|trials|compound|bioactivity|admet|get_mechanism|target_search|drug_search|citation|wiley|econ_index"),
            (.malt, "blender|figma|canva|gamma|image|video|design|shadcn|21st|visualize|chart|creative_(generate|edit)|^generate"),
            (.plant, "todo|linear|jira|asana"),
            (.merkt, "memory|remember"),
            (.daten, "sql|query|database|bigquery|amplitude|analytics|db_"),
        ]
        if let r = find(topics, tool) ?? find(topics, server) { return r }
        if tool.contains("search") || server.contains("docs") { return .recherchiert }
        return byVerb(tool) ?? .werkzeug
    }

    /// Ein unbekanntes Werkzeug verrät oft im Namen, was es tut.
    private static func byVerb(_ tool: String) -> Reaction? {
        func has(_ words: String) -> Bool { tool.range(of: "(^|_)(" + words + ")(_|$)", options: .regularExpression) != nil }
        if has("delete|remove|trash|clear|stop|cancel") { return .raeumtAuf }
        if has("update|edit|set|patch|move|rename|replace|batch") { return .aendert }
        if has("create|write|add|append|insert|upload|save") { return .schreibt }
        if has("read|get|list|view|open|describe|show|fetch|status|export") { return .liest }
        if has("suggest|present") { return .zeigt }
        return nil
    }

    /// Das Wort "ultracode" in deiner Nachricht schaltet Ultracode für diese Antwort ein.
    /// Nur wenn du es selbst schreibst: Auch Meldungen aus dem Hintergrund können das Wort enthalten.
    static func asksForUltracode(_ prompt: String) -> Bool { !isNews(prompt) && prompt.range(of: #"(?i)\bultracode\b"#, options: .regularExpression) != nil }
    /// So meldet Claude Code von selbst, dass im Hintergrund etwas fertig ist. Diese Nachricht kommt nicht von dir.
    static func isNews(_ prompt: String) -> Bool { prompt.prefix(2000).contains("<task-notification>") }

    // MARK: Befehle

    private static let pm = "(npm|pnpm|yarn|bun)", run = "((ba|z|da)?sh|python3?|node|swift)( -[^ ]+)* "
    private typealias Rule = (kind: Reaction, regex: NSRegularExpression)
    private static func rules(_ list: [(Reaction, String)], start: String = "^") -> [Rule] {
        list.map { ($0.0, try! NSRegularExpression(pattern: start + "(" + $0.1 + ")")) }
    }
    private static func hit(_ r: Rule, _ p: String) -> Bool { r.regex.firstMatch(in: p, range: NSRange(p.startIndex..., in: p)) != nil }

    /// Die Hauptsache: In dieser Reihenfolge gewinnt das Wichtigste, egal wo es in der Kette steht.
    private static let main = rules([
        (.laedtHoch, #"git push\b|gh (pr|release) create|\#(pm) publish|(vercel|netlify|firebase|fly)\b|(rsync|scp)\b.* \S+@?\S*:|\#(pm)( run)? deploy|(\S*/)?deploy(\.sh)?\b"#),
        (.installiert, #"npx playwright install"#),
        (.testet, #"\#(pm)( run)? test|(npx )?(jest|vitest|playwright|pytest|mocha|rspec|phpunit)\b|python3? -m (pytest|unittest)|(cargo|go|swift|dotnet|flutter|deno|mix) test|bundle exec rspec|xcodebuild .*\btest\b|(make|just) (\w*test|check|parity)\b|(\#(run))?(\S*/)?tests?/\S+|(\#(run))?(\S*/)?(run[-_]?)?(tests?|testen)\.(sh|py|js|swift)\b"#),
        (.baut, #"\#(pm)( run)? build|(cargo|go|swift|docker|flutter|dotnet) build|(xcodebuild|make|cmake|ninja|tsc|swiftc|clang|gcc|gradle|mvn)\b(?! clean|.*--noEmit)|npx (tsc|vite build)(?!.*--noEmit)|(\S*/)?gradlew|(\#(run))?(\S*/)?(build|bauen)\w*\.(sh|py)\b"#),
        (.installiert, #"\#(pm) (i|install|add|ci|update|upgrade)\b|(pip3?|brew|gem|cargo|apt|apt-get|uv|poetry|pod|bundle) .*\b(install|add|sync|update|upgrade)\b|python3? -m pip install"#),
        (.sichert, #"git (commit|add|stash|tag|merge|rebase|init|switch|checkout -b)\b"#),
        (.iphone, #"xcrun simctl|(adb|emulator|maestro|idb)\b"#),
        (.startet, #"\#(pm)( run)? (dev|start|serve|preview)\b|docker(-compose| compose)? up|(open|vite|next dev|flask run|rails s|uvicorn)\b|python3? -m http|(cargo|swift|go|dotnet|flutter) run\b"#),
        (.malt, #"(magick|convert|ffmpeg|sips|rsvg-convert|\S*/Blender|blender)\b"#),
        (.fotografiert, #"screencapture\b"#),
        (.laedtHoch, #"curl\b.* (-T|--upload-file|-F|--form)\b"#),
        (.laedtRunter, #"git (pull|fetch|clone)\b|wget\b|curl\b.* (-[a-zA-Z]*[oO]|--output|--remote-name)\b|gh .*download"#),
        (.surft, #"curl\b(?!.*(localhost|127\.0\.0\.1|0\.0\.0\.0))"#),
        (.liest, #"curl\b"#),
        (.steuert, #"osascript\b"#),
    ])
    /// Wird für diese Dinge wirklich ein Programm gestartet, gilt das mehr als jede Beschreibung.
    private static let certain: Set<Reaction> = [.laedtHoch, .testet, .installiert, .sichert, .iphone]
    /// Kleinere Schritte: Hier zählt der erste in der Kette, der etwas verändert, sonst der erste überhaupt.
    private static let steps = rules([
        (.aendert, #"(sed|perl) (-\S+ )*-[A-Za-z]*i|patch\b|git (apply|restore)\b"#),
        (.schreibt, #"(cat|printf|echo)\b.*>|tee\b"#),
        (.kopiert, #"(cp|mv|ditto|rsync)\b"#),
        (.prueft, #"(cmp|diff|shellcheck|eslint|ruff|mypy|swiftlint|gitleaks|plutil -lint|codesign .*(-v|--verify))\b|(ba|z)?sh -n\b|(npx )?tsc\b.*--noEmit|npx (eslint|prettier)|\#(pm)( run)? (lint|typecheck|check)"#),
        (.sucht, #"(rg|grep|egrep|find|fd|ag|mdfind|locate|pgrep|git grep)\b"#),
        (.liest, #"(cat|head|tail|less|bat|jq|sed|awk|tree|strings|log show|defaults read|git (status|log|diff|show|blame|branch))\b"#),
        (.daten, #"(psql|sqlite3|mysql|duckdb|bq|mongosh|redis-cli)\b"#),
    ])
    /// Beiwerk: zählt nur, wenn sonst nichts zu erkennen ist.
    private static let extras = rules([
        (.raeumtAuf, #"(rm|rmdir|trash|kill|killall|pkill)\b|git clean|make clean|\#(pm)( run)? clean"#),
        (.liest, #"(ls|wc|stat|file|du|df|pwd|ps)\b"#),
        (.sucht, #"(which|type)\b"#),
    ])
    private static let idle = rules([(.geduldig, #"(sleep|wait|echo|true|date)\b(?!.*>)"#)])[0]

    /// `about`: die kurze Beschreibung, die Claude den meisten Befehlen mitgibt ("Run the unit tests").
    static func command(_ full: String, about: String = "") -> Reaction {
        let all = parts(full), own = all.filter { !$0.piped }.map(\.text)
        // Nur wer sonst nichts tut, wartet. Ein kurzes "sleep" hinter anderer Arbeit bedeutet nichts.
        if own.contains(where: { $0.hasPrefix("sleep") || $0.hasPrefix("wait") }), own.allSatisfy({ hit(idle, $0) }) { return .geduldig }
        let told = intent(about), strong = main.first { r in all.contains { hit(r, $0.text) } }?.kind
        if let strong, certain.contains(strong) { return strong }
        if strong == .baut {
            // "Fix the colours and rebuild" ist vor allem ein Bau, "Render the overview" nicht.
            return told.map { [.malt, .fotografiert, .daten, .testet, .startet].contains($0) } == true ? told! : .baut
        }
        let inner = script(full), found = own.compactMap { p in steps.first { hit($0, p) }?.kind }
        if told == .sucht, strong == .surft || strong == .laedtRunter { return .recherchiert }
        if told == .prueft, strong == nil, inner == nil, found.first == .sucht { return .sucht }
        // Klingt nach Nachsehen, ändert aber etwas: dann zählt die Änderung.
        if let told { return [.liest, .sucht, .prueft].contains(told) && (inner == .aendert || found.contains(.aendert)) ? .aendert : told }
        if let r = strong ?? inner ?? found.first(where: { ![.sucht, .liest].contains($0) }) ?? found.first { return r }
        return extras.first { r in all.contains { hit(r, $0.text) } }?.kind ?? .befehl
    }

    // MARK: Beschreibung

    /// Was etwas tut, zählt mehr als was nur nachsieht: "Find the old name and replace it" ist eine Änderung.
    private static let acts: [(Reaction, String)] = [
        (.fotografiert, "screenshot|photograph"),
        (.malt, "render|redraw|draw|paint|sketch|illustrate|design|plot|animate|zeichne|male|rendere|gestalte"),
        (.testet, "test|retest|rerun|exercise|teste"),
        (.aendert, "fix|amend|replace|change|update|rename|apply|insert|adjust|mark|point|wire|refactor|bump|patch|edit|modify|make|add|convert|improve|correct|record|register|swap|switch|set|put|raise|lower|tighten|simplify|inline|drop|ändere|ersetze|korrigiere|ergänze|füge"),
        (.schreibt, "write|create|save|generate|draft|append|schreibe|erstelle|erzeuge"),
        (.baut, "build|rebuild|regenerate|compile|bundle|package|assemble|baue|kompiliere"),
        (.installiert, "install|reinstall|upgrade|installiere"),
        (.kopiert, "copy|move|duplicate|transfer|mirror|kopiere|verschiebe"),
        (.sichert, "commit|stash|back|backup|snapshot|archive|sichere"),
        (.laedtHoch, "push|upload|publish|deploy|release"),
        (.laedtRunter, "download|fetch|pull|clone"),
        (.startet, "start|restart|launch|relaunch|open|reopen|boot|serve|starte|öffne"),
        (.raeumtAuf, "stop|kill|quit|clean|delete|remove|clear|restore|tidy|reset|close|terminate|lösche|entferne|beende|räume"),
        (.geduldig, "wait|sleep|poll|warte"),
        (.daten, "count|measure|compute|calculate|analyze|analyse|summarize|map|score|evaluate|benchmark|profile|estimate|aggregate|tally|simulate|zähle|miss|berechne|vergleiche|werte"),
    ]
    /// Dasselbe auf Spanisch und Französisch, als Aufforderung, in der dritten Person und in der Grundform.
    private static let moreActs: [(Reaction, String)] = [
        (.fotografiert, "fotografía|fotografiar|photographie|photographier"),
        (.malt, "dibuja|dibujar|redibuja|redibujar|pinta|pintar|diseña|diseñar|renderiza|renderizar|dessine|dessiner|redessine|redessiner|peins|peindre|conçois|concevoir"),
        (.testet, "prueba|probar|testea|testear|tester|essaie|essaye|essayer"),
        (.aendert, "cambia|cambiar|actualiza|actualizar|corrige|corregir|arregla|arreglar|reemplaza|reemplazar|sustituye|sustituir|añade|añadir|agrega|agregar|modifica|modificar|edita|editar|ajusta|ajustar|renombra|renombrar|convierte|convertir|pon|poner|mejora|mejorar|inserta|insertar|simplifica|simplificar|aplica|aplicar|configura|configurar|establece|establecer|define|definir|activa|activar|desactiva|desactivar|habilita|habilitar|deshabilita|deshabilitar"
            + "|soluciona|solucionar|resuelve|resolver|repara|reparar|reescribe|reescribir|refactoriza|refactorizar|formatea|formatear|optimiza|optimizar|combina|combinar|fusiona|fusionar|ordena|ordenar|traduce|traducir|migra|migrar|revierte|revertir"
            + "|changer|modifie|modifier|corriger|remplace|remplacer|ajoute|ajouter|renomme|renommer|adapte|adapter|ajuste|ajuster|met|mets|mettre|mise|améliore|améliorer|répare|réparer|insère|insérer|simplifie|simplifier|applique|appliquer|convertis|convertit|rend|rends|rendre|configure|configurer|activer|désactive|désactiver|définis|définit|définir|réécris|réécrit|réécrire|formater|traduis|traduit|traduire|remets|remet|remettre"),
        (.schreibt, "escribe|escribir|crea|crear|genera|generar|guarda|guardar|redacta|redactar|exporta|exportar|écris|écrit|écrire|crée|créer|création|génère|générer|enregistre|enregistrer|rédige|rédiger"),
        (.baut, "compila|compilar|recompila|recompilar|construye|construir|empaqueta|empaquetar|reconstruye|reconstruir|regenera|regenerar|compiler|recompile|recompiler|construis|construit|construire|reconstruis|reconstruit|reconstruire|régénère|régénérer|regénère|regénérer"),
        (.installiert, "instala|instalar|reinstala|reinstalar|installe|installer|réinstalle|réinstaller"),
        (.kopiert, "copia|copiar|mueve|mover|duplica|duplicar|copie|copier|déplace|déplacer|duplique|dupliquer"),
        (.sichert, "respalda|respaldar|archiva|archivar|sauvegarde|sauvegarder|archiver"),
        (.laedtHoch, "sube|subir|publica|publicar|despliega|desplegar|envía|enviar|publie|publier|pousse|pousser|envoie|envoyer|déploie|déployer|téléverse|téléverser"),
        (.laedtRunter, "descarga|descargar|clona|clonar|télécharge|télécharger|téléchargement|cloner"),
        (.startet, "inicia|iniciar|arranca|arrancar|lanza|lanzar|abre|abrir|reinicia|reiniciar|levanta|levantar|lance|lancer|relance|relancer|démarre|démarrer|redémarre|redémarrer|ouvre|ouvrir"),
        (.raeumtAuf, "borra|borrar|elimina|eliminar|limpia|limpiar|quita|quitar|detén|detiene|detener|cierra|cerrar|mata|matar|parar|termina|terminar|finaliza|finalizar|vacía|vaciar|restaura|restaurar|restablece|restablecer|desinstala|desinstalar|descarta|descartar|cancela|cancelar|supprime|supprimer|efface|effacer|nettoie|nettoyer|arrête|arrêter|ferme|fermer|enlève|enlever|retire|retirer|vide|vider|tue|tuer|désinstalle|désinstaller|réinitialise|réinitialiser|restaure|restaurer|annule|annuler"),
        (.geduldig, "espera|esperar|attends|attend|attendre|patiente|patienter"),
        (.daten, "cuenta|contar|mide|medir|calcula|calcular|analiza|analizar|resumir|evalúa|evaluar|estima|estimar|suma|sumar|procesa|procesar|simula|simular|compte|compter|mesure|mesurer|calcule|calculer|analyser|résume|résumer|évalue|évaluer"),
    ]
    private static let looks: [(Reaction, String)] = [
        (.prueft, "check|recheck|verify|validate|confirm|lint|audit|scan|ensure|prove|prüfe|kontrolliere"),
        (.daten, "compare|rank"),
        (.sucht, "find|search|locate|grep|look|trace|discover|suche|finde"),
        (.geduldig, "watch|monitor"),
        (.liest, "lese|read|show|inspect|extract|print|list|view|dump|see|get|display|review|examine|tail|query|lies|zeige"),
    ]
    private static let moreLooks: [(Reaction, String)] = [
        (.prueft, "comprueba|comprobar|verifica|verificar|revisa|revisar|valida|validar|confirma|confirmar|asegura|asegurar|asegúrate|chequea|chequear|audita|auditar|escanea|escanear|vérifie|vérifier|vérification|contrôle|contrôler|valide|valider|confirme|confirmer|assure|assurer|diagnostique|diagnostiquer"),
        (.daten, "compara|comparar|comparer"),
        (.sucht, "busca|buscar|encuentra|encontrar|localiza|localizar|explora|explorar|identifica|identificar|rastrea|rastrear|averigua|averiguar|cherche|chercher|recherche|rechercher|trouve|trouver|repère|repérer|localise|localiser|identifie|détecte|détecter"),
        (.geduldig, "vigila|vigilar|monitoriza|monitorizar|monitorea|monitorear|surveille|surveiller"),
        (.liest, "lee|leer|muestra|mostrar|lista|listar|mira|mirar|ver|imprime|imprimir|extrae|extraer|inspecciona|inspeccionar|examina|examinar|consulta|consultar|obtén|obtiene|obtener|visualiza|visualizar|enumera|enumerar|recopila|recopilar"
            + "|lit|lis|lire|lecture|affiche|afficher|montre|montrer|liste|lister|regarde|regarder|voir|imprimer|extrais|extrait|extraire|inspecte|inspecter|examiner|consulte|consulter|obtiens|obtient|obtenir|parcours|parcourt|parcourir|explore|explorer|relis|relit|relire|suivre"),
    ]
    /// Bei diesen Wendungen sagt erst das zweite Wort, worum es geht.
    private static let phrases: [(Reaction, String)] = [
        (.testet, #"^(ejecuta|ejecutar|corre|correr|pasa|pasar|exécute|exécuter|faire tourner|fais tourner|fait tourner) .*\b(tests?|pruebas?|suite)\b"#),
        // "Lance le serveur de test" startet einen Server.
        (.testet, #"^(lanza|lanzar|lance|lancer|relance|relancer) ((l|la|le|les|los|las|el|un|una|une|de|des|tous|toutes|todos|todas|suite|batería) )*(tests?|pruebas?|suite)\b"#),
        (.fotografiert, #"^(toma|tomar|saca|sacar|realiza|realizar|haz|hace|hacer|prends|prend|prendre|fais|fait|faire|capture|capturer) .*\b(captura|pantalla|capture|écran)\b"#),
        (.fotografiert, #"^(captura|capturar) .*\b(pantalla|ventana|página|imagen)\b"#),
        (.sichert, #"^(haz|hace|hacer|fais|fait|faire) .*\b(commit|sauvegarde)\b"#),
        (.sichert, #"^(haz|hace|hacer|crea|crear|realiza|realizar|guarda|guardar) .*\b(copias? de seguridad|respaldos?)\b"#),
        (.kopiert, #"^(haz|hace|hacer|fais|fait|faire) (una|une) copi[ae]\b"#),
        (.laedtHoch, #"^(met|mets|mettre|mise) .*\ben (ligne|production|prod)\b"#),
        (.startet, #"^(pon|poner|met|mets|mettre|mise) .*\ben (marcha|marche|route)\b"#),
        (.malt, #"^(trace|tracer) .*\b(graphiques?|courbes?|diagrammes?|histogrammes?|cartes?)\b"#),
        (.aendert, #"^(sube|subir) la versión\b(?! (al|en)\b)"#),
        (.daten, #"^resume (el|la|los|las|un|una)\b"#),
    ] + launched.map { ($0.0, #"^(ejecuta|ejecutar|corre|correr|lanza|lanzar|exécute|exécuter|lance|lancer|relance|relancer) ((l|la|le|les|un|une|des|el|los|las|una) )?("# + $0.1 + #")\b"#) }
    /// "Lancer le build" startet nichts, sondern baut.
    private static let launched: [(Reaction, String)] = [
        (.baut, "build|compilation|compilación"), (.prueft, "lint|linter|eslint|typecheck|vérifications?|contrôles?|verificación|comprobación"), (.installiert, "installation|instalación"),
        (.laedtHoch, "déploiement|publication|despliegue|publicación"), (.laedtRunter, "téléchargement|descarga"), (.sucht, "recherche|búsqueda"), (.daten, "analyse|análisis"),
        (.fotografiert, "capture|captura"), (.sichert, "sauvegarde|copia de seguridad|respaldo"),
    ]
    /// Auf Deutsch und Englisch sind das Dinge: "Liste erstellen", "Installer log check". Tätigkeiten sind sie nur vor einem Artikel.
    private static let nouns: Set = ["liste", "recherche", "adapter", "installer", "compiler", "tester", "modifier", "archiver", "mise"]
    private static let articles: Set = ["le", "la", "les", "l", "un", "une", "des", "du", "de", "ce", "cette", "ces", "tout", "tous", "toute", "toutes", "à", "au", "aux", "en"]
    /// "Inspect y change" meint eine Achse. Als "und" zählt "y" nur vor einem spanischen Tätigkeitswort.
    private static let joints = try! NSRegularExpression(pattern: #"\s*([,;:.]|&|\+)\s+|\b(and|then|und|dann|luego|después|et|puis|ensuite)\b|(?<=\s)e(?=\sh?i)|\by\b(?=\s+("#
        + (moreActs + moreLooks).map(\.1).joined(separator: "|") + #")(l[aeo]s?|se)?\b)"#)
    /// Spanisch hängt Fürwörter an: "borrarlo" ist "borrar".
    private static func plain(_ w: String) -> String { w.replacingOccurrences(of: "(?<=[aeií]r)(l[aeo]s?|se)$", with: "", options: .regularExpression) }
    /// Deutsch steht das Tätigkeitswort oft hinten: "Code lesen", "Dateien ändern".
    private static func germanVerb(_ words: [String]) -> String? {
        guard words.count > 1, let last = words.last, last.hasSuffix("n") else { return nil }
        return last.hasSuffix("en") ? String(last.dropLast()) : last.dropLast() + "e"
    }
    private static func table(_ list: [(Reaction, String)]) -> [String: Reaction] {
        Dictionary(list.flatMap { r in r.1.split(separator: "|").map { (String($0), r.0) } }) { a, _ in a }
    }
    private static let actWords = table(acts + moreActs), lookWords = table(looks + moreLooks)
    /// "Print statistics per region" liest nicht bloß vor, sondern wertet aus.
    private static let sums = try! NSRegularExpression(pattern: #"(?i)\b(statistics?|stats|average|median|percent\w*|histogram|distribution|counts?|totals?|per [a-z]+|usage numbers|estadísticas?|la media|totales|recuentos?|distribución|histogramas?|cantidad de|promedio|mediana|porcentajes?|statistiques?|moyennes?|médiane|pourcentages?)\b"#)

    private static let fillers: Set = ["briefly", "quickly", "now", "also", "finally", "again", "just", "re",
                                       "ahora", "también", "primero", "finalmente", "rápidamente", "brevemente", "maintenant", "aussi", "d", "abord", "enfin", "finalement", "rapidement", "brièvement", "vuelve", "volver", "a", "s"]

    /// Die Absicht aus der Beschreibung: das erste Tätigkeitswort jedes Satzteils. nil, wenn keines bekannt ist.
    static func intent(_ about: String) -> Reaction? {
        let text = about.prefix(200).lowercased()
        guard !text.isEmpty else { return nil }
        let clauses = joints.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "\n").split(separator: "\n")
        var look: Reaction?, tidy = false
        for c in clauses {
            let words = c.split(whereSeparator: { !($0.isLetter || $0 == "-") }).map(String.init).filter { !fillers.contains($0) }
            guard let first = words.first else { continue }
            if let r = find(phrases, words.joined(separator: " ")) { return r }
            let noun = nouns.contains(first) && !(words.count > 1 && articles.contains(words[1]))
            if !noun, let r = actWords[first] ?? actWords[plain(first)] {
                if r != .raeumtAuf { return r }
                tidy = true      // "Quit the old one and launch the new" ist ein Start
                continue
            }
            if first == "run" || first == "führe" {        // sagt allein wenig, "Run the tests" schon
                if words.contains(where: { ["test", "tests", "suite", "checks"].contains($0) }) { return .testet }
                continue
            }
            if look == nil, let r = (noun ? nil : lookWords[first] ?? lookWords[plain(first)]) ?? (words.contains("scan") ? .prueft : nil) { look = r }
            if look == nil, let verb = germanVerb(words) {
                if let r = actWords[verb] { return r }
                look = lookWords[verb]
            }
        }
        if tidy { return .raeumtAuf }
        if look == .liest, sums.firstMatch(in: about, range: NSRange(about.startIndex..., in: about)) != nil { return .daten }
        return look
    }

    // MARK: Eingebettete Skripte

    private static let scriptStart = try! NSRegularExpression(pattern: #"\b(python3?|node|ruby|perl|swift|osascript)\b[^\n|;&]*(<<|\s-[ce]\s)"#)
    private static func has(_ s: String, _ pattern: String) -> Bool { s.range(of: pattern, options: .regularExpression) != nil }

    /// Was ein Skript tut, das direkt im Befehl steht (`python3 - <<EOF …` oder `python3 -c "…"`).
    static func script(_ full: String) -> Reaction? {
        guard let m = scriptStart.firstMatch(in: full, range: NSRange(full.startIndex..., in: full)), let r = Range(m.range, in: full) else { return nil }
        let body = String(full[r.lowerBound...].prefix(60_000))
        if has(body, #"savefig|\.save\([^)]*\.(png|jpe?g|webp|gif)|b?["'](\\x89PNG|IHDR)|bpy\.ops\.render|\.(png|jpe?g|gif)["'], *["']wb"#) { return .malt }
        if has(body, #"\bunittest\b|\bpytest\b|(?m)^\s*assert .*\n(.*\n)*\s*assert "#), !has(body, #"\.write\(|write_text"#) { return .testet }
        if has(body, #"\.write\(|write_text|writeFileSync|json\.dump\("#) { return has(body, #"\.replace\(|re\.subn?\(|\.sub\("#) ? .aendert : .schreibt }
        if has(body, #"\b(sum|mean|median|Counter|sorted|len|max|min)\(|json\.loads?\(|csv\.|pandas|sqlite3|statistics"#) { return .daten }
        if has(body, #"\bassert "#) { return .testet }
        return has(body, #"\bopen\(|read_text|readFileSync"#) ? .liest : nil
    }

    /// Zerlegt eine Eingabe wie ein Terminal in einzelne Befehle. Texte in Anführungszeichen, `$(…)`, Kommentare und
    /// eingebettete Texte (`<<`) sind keine Befehle. `piped`: bekommt nur die Ausgabe des vorigen Befehls.
    static func parts(_ full: String) -> [(text: String, piped: Bool)] {
        let c = Array(full.prefix(60_000))
        var out: [(String, Bool)] = [], cur = "", quoted = "", open: [Character] = [], ends: [String] = [], piped = false, i = 0
        func at(_ k: Int) -> Character? { k < c.count ? c[k] : nil }
        func finish(nextPiped: Bool) {
            let t = clean(cur)
            // Hinter "| xargs" steht wieder ein eigener Befehl.
            if !t.isEmpty { out.append((t, piped && !cur.trimmingCharacters(in: .whitespaces).hasPrefix("xargs"))) }
            cur = ""; piped = nextPiped
        }
        func add(_ ch: Character) {
            if open.contains("(") { return }
            if open.isEmpty { cur.append(ch) } else { quoted.append(ch) }
        }
        while let ch = at(i) {
            let top = open.last
            if ch == "\\", top != "'" {
                if at(i + 1) == "\n" { add(" ") } else if let n = at(i + 1) { add(n) }
                i += 2; continue
            }
            if let q = top, q != "(" {
                if ch == q {
                    open.removeLast()
                    // Kurze Pfade behalten, ganze Sätze nicht.
                    if open.isEmpty { cur += quoted.range(of: #"^[\w./$~{}@:+-]+$"#, options: .regularExpression) != nil ? quoted : "\"\""; quoted = "" }
                } else if q == "\"", ch == "$", at(i + 1) == "(" { open.append("("); i += 1 }
                else { add(ch) }
                i += 1; continue
            }
            switch ch {
            case "'", "\"", "`": open.append(ch)
            case "$" where at(i + 1) == "(": add("$"); open.append("("); i += 1
            case "(" where top == "(": open.append("(")
            case ")" where top == "(": open.removeLast()
            case "<" where at(i + 1) == "<" && at(i + 2) == "<": i += 2
            case "<" where at(i + 1) == "<":
                i += 2
                while let n = at(i), n == "-" || n == " " { i += 1 }
                var word = ""
                while let n = at(i), !" \n;|&<>)".contains(n) { if !"'\"\\".contains(n) { word.append(n) }; i += 1 }
                ends.append(word); add(" ")
                continue
            case "\n":
                i += 1
                for end in ends {
                    while i < c.count {
                        let from = i
                        while let n = at(i), n != "\n" { i += 1 }
                        let line = String(c[from..<i]).trimmingCharacters(in: .whitespaces)
                        i += 1
                        if line == end { break }
                    }
                }
                ends = []
                if open.isEmpty { finish(nextPiped: false) }
                continue
            case ";" where open.isEmpty: finish(nextPiped: false)
            case "|" where open.isEmpty:
                let or = at(i + 1) == "|"
                if or { i += 1 }
                finish(nextPiped: !or)
            case "&" where open.isEmpty:
                if at(i + 1) == ">" || i > 0 && c[i - 1] == ">" { add(ch) } else { finish(nextPiped: false) }
            case "#" where open.isEmpty && (cur.isEmpty || cur.last == " "):
                while let n = at(i), n != "\n" { i += 1 }
                continue
            default: add(ch)
            }
            i += 1
        }
        finish(nextPiped: false)
        return out
    }

    private static func clean(_ part: String) -> String {
        var s = part.replacingOccurrences(of: #"\s*[0-9&]*>{1,2} *(/dev/null|&[0-9-])"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " \t(){}"))
        // Vorsilben wie "sudo", "do" oder "NAME=wert" abnehmen, ebenso den Ordner von Systemprogrammen.
        let prefix = #"^((sudo|time|env|exec|nohup|command|do|then|else|if|elif|while|until|!|\{|xcrun(?= (?!simctl))|caffeinate|nice|g?timeout [0-9.]+[smh]?|xargs|-[A-Za-z0-9{}]+|[A-Za-z_][A-Za-z0-9_]*=[^ ]*) +|git -C [^ ]+ (?=[a-z])|(/usr)?(/local)?/bin/|/opt/homebrew/bin/)"#
        while let r = s.range(of: prefix, options: .regularExpression) {
            let git = s[r].hasPrefix("git -C")
            s.removeSubrange(r)
            if git { s = "git " + s; break }
        }
        return s
    }

    /// "grep" und "diff" melden mit Fehlercode 1 nur, dass nichts gefunden wurde. Das ist kein Stolperer.
    static func foundNothing(_ command: String, _ error: String) -> Bool {
        guard error.range(of: #"^\s*(Error: )?Exit code 1\s*$"#, options: .regularExpression) != nil else { return false }
        return parts(command).contains { $0.text.range(of: #"^(rg|grep|egrep|git grep|diff|git diff|cmp|test|\[|pgrep|pkill|which|type|find)\b"#, options: .regularExpression) != nil || $0.text.hasPrefix("[ ") }
    }

    /// Was laut Claude Code nach der Antwort noch im Hintergrund läuft. nil für Dinge, die gar nicht fertig werden sollen, etwa ein Server,
    /// und für alles, was nicht zu deiner Aufgabe gehört.
    static func behind(_ task: [String: Any]) -> Reaction? {
        if ended(task) { return nil }
        switch task["type"] as? String ?? "" {
        case "shell":
            let c = task["command"] as? String ?? ""
            if isServer(task) || endless(c) { return nil }
            return command(c, about: task["description"] as? String ?? "")
        case "subagent", "workflow", "teammate", "cloud session": return .delegiert
        case "monitor":
            // Ohne Befehl lauscht Claude Code nur dauerhaft, etwa ob sich eine veröffentlichte Seite ändert. Das schaltet es selbst ein, und es endet nie.
            let c = task["command"] as? String ?? ""
            return c.isEmpty || endless(c) ? nil : .geduldig
        case "MCP task": return .werkzeug
        // Eigene Nebenarbeiten von Claude Code kommen unter ihrem internen Namen, etwa das Aufräumen des Gedächtnisses.
        default: return nil
        }
    }
    private static func endless(_ command: String) -> Bool { command.range(of: #"\btail\b[^|;&]* -[a-zA-Z]*[fF]\b|--watch\b"#, options: .regularExpression) != nil }

    /// Ein Server, der gerade im Hintergrund läuft.
    static func isServer(_ task: [String: Any]) -> Bool {
        guard task["type"] as? String == "shell", !ended(task) else { return false }
        let c = task["command"] as? String ?? ""
        func has(_ p: String) -> Bool { c.range(of: p, options: .regularExpression) != nil }
        if has(#"\bhttp\.server\b"#) || command(c, about: task["description"] as? String ?? "") == .startet { return true }
        // "Build and start the dev server" klingt nach Bauen, bleibt aber ein Server. "cargo run" kann dagegen auch eine lange Rechnung sein.
        return command(c) == .startet && !has(#"\b(cargo|swift|go|dotnet|flutter) run\b|\bvite build\b|(^|[;&|]\s*)open\b"#)
    }
    private static func ended(_ task: [String: Any]) -> Bool { ["completed", "failed", "killed", "stopped", "cancelled"].contains(task["status"] as? String ?? "") }

    static func failure(_ error: String) -> Reaction {
        switch error {
        case "rate_limit": return .limit
        case "server_error": return .offline
        case "authentication_failed", "oauth_org_not_allowed", "cloud_credential_error": return .anmelden
        default: return .fehler
        }
    }
}
