import Foundation

struct French: Texts {
    func words(_ r: Reaction) -> (short: String, long: String) {
        switch r {
        case .denkt: return ("réfléchit", "réfléchit")
        case .gruebelt: return ("cogite", "cogite sur la suite")
        case .tueftelt: return ("mijote", "mijote la suite")
        case .plant: return ("planifie", "prépare un plan")
        case .liest: return ("lit", "lit des fichiers")
        case .betrachtet: return ("regarde", "regarde une image")
        case .sucht: return ("cherche", "cherche dans le code")
        case .schreibt: return ("écrit", "écrit un nouveau fichier")
        case .tippt: return ("écrit", "écrit la suite")
        case .aendert: return ("modifie", "modifie des fichiers")
        case .befehl: return ("exécute", "exécute une commande")
        case .testet: return ("teste", "lance les tests")
        case .baut: return ("compile", "compile le projet")
        case .installiert: return ("installe", "installe des paquets")
        case .sichert: return ("enregistre", "enregistre le travail dans Git")
        case .laedtHoch: return ("envoie", "envoie des fichiers en ligne")
        case .laedtRunter: return ("télécharge", "télécharge quelque chose")
        case .raeumtAuf: return ("range", "fait le ménage")
        case .startet: return ("démarre", "démarre un programme")
        case .surft: return ("surfe", "lit une page web")
        case .recherchiert: return ("sur le web", "cherche sur le web")
        case .delegiert: return ("équipe", "fait travailler des agents")
        case .browst: return ("clique", "utilise le navigateur")
        case .steuert: return ("pilote", "pilote une app du Mac")
        case .iphone: return ("iPhone", "teste sur le simulateur iPhone")
        case .post: return ("courrier", "s’occupe des messages")
        case .musik: return ("musique", "s’occupe de la musique")
        case .malt: return ("dessine", "crée un visuel")
        case .termine: return ("agenda", "s’occupe de l’agenda")
        case .daten: return ("données", "analyse des données")
        case .werkzeug: return ("outil", "utilise un outil")
        case .lernt: return ("apprend", "apprend une nouvelle compétence")
        case .geduldig: return ("patience", "attend un résultat")
        case .verdichtet: return ("résume", "résume la conversation")
        case .dauert: return ("ça dure…", "y travaille encore, ça prend du temps")
        case .schwitzt: return ("transpire", "s’attaque à un gros morceau")
        case .rockt: return ("ULTRA !", "Ultracode est activé")
        case .antwortet: return ("répond", "t’écrit la réponse")
        case .hakt: return ("coche", "coche les tâches de la liste")
        case .zeigt: return ("montre", "te montre quelque chose")
        case .fotografiert: return ("capture", "fait une capture d’écran")
        case .kopiert: return ("copie", "copie des fichiers")
        case .prueft: return ("vérifie", "vérifie que tout est bon")
        case .trainiert: return ("sport", "regarde ton entraînement")
        case .forscht: return ("étudie", "fouille dans des études")
        case .merkt: return ("note", "note quelque chose pour plus tard")
        case .fragt: return ("question ?", "a une question pour toi")
        case .darfIch: return ("je peux ?", "a besoin de ton accord")
        case .planDa: return ("un plan !", "a un plan pour toi")
        case .ungeduldig: return ("t’attend", "t’attend")
        case .huhu: return ("coucou !", "t’attend depuis un moment")
        case .losGehts: return ("c’est parti !", "se met au travail")
        case .klingelt: return ("ding !", "a reçu un résultat")
        case .fertigKurz: return ("fini", "a terminé")
        case .fertig: return ("fini", "a terminé")
        case .geschafft: return ("réussi !", "a terminé un gros morceau")
        case .hoppla: return ("oups", "a un peu trébuché")
        case .abgelehnt: return ("tant pis", "n’a pas le droit de faire ça")
        case .gestoppt: return ("stop", "a été arrêté")
        case .fehler: return ("erreur", "a été arrêté par une erreur")
        case .limit: return ("à plat", "a atteint la limite d’utilisation")
        case .offline: return ("hors ligne", "n’arrive pas à joindre le serveur")
        case .anmelden: return ("connexion", "a besoin que tu te reconnectes")
        case .hallo: return ("salut !", "est réveillé")
        case .tschuess: return ("ciao !", "a fini sa journée")
        case .bereit: return ("prêt", "prêt à t’aider")
        case .spaziert: return ("prêt", "se promène")
        case .kaffee: return ("prêt", "boit un café")
        case .jongliert: return ("prêt", "jongle")
        case .angelt: return ("prêt", "pêche")
        case .tanzt: return ("prêt", "danse")
        case .gaehnt: return ("fatigué", "commence à fatiguer")
        case .schlaeft: return ("dort", "dort jusqu’à ton prochain message")
        case .gekitzelt: return ("hi hi", "est content")
        }
    }
    func working(_ r: Reaction, on file: String) -> String? {
        switch r {
        case .liest: return "lit " + file
        case .betrachtet: return "regarde " + file
        case .schreibt: return "écrit " + file
        case .aendert: return "modifie " + file
        default: return nil
        }
    }
    func behind(_ r: Reaction) -> String {
        switch r {
        case .testet: return "teste encore en arrière-plan"
        case .baut: return "compile encore en arrière-plan"
        case .installiert: return "installe des paquets en arrière-plan"
        case .laedtRunter: return "télécharge des fichiers en arrière-plan"
        case .laedtHoch: return "envoie des fichiers en arrière-plan"
        case .malt: return "dessine encore en arrière-plan"
        case .daten: return "analyse des données en arrière-plan"
        case .kopiert: return "copie des fichiers en arrière-plan"
        case .geduldig: return "attend quelque chose en arrière-plan"
        case .delegiert: return words(r).long
        default: return "travaille encore en arrière-plan"
        }
    }
    func agents(_ n: Int) -> String { "fait travailler \(n) agents" }
    let quickNote = "te tient au courant"
    func slow(_ what: String) -> String { what + ", ça dure" }
    func finished(_ what: String, after duration: String) -> String { what + " · en " + duration }

    let openInClaude = "Ouvrir dans Claude", inClaude = "Ouvrir", allow = "Maintenir pour autoriser", deny = "Refuser", answer = "Répondre", next = "Suivant", done = "Valider"
    let hasPlan = "Claude a un plan pour toi", hasQuestion = "Claude a une question pour toi"
    func title(_ k: Permission.Kind) -> String {
        switch k {
        case .command: return "Commande"
        case .webPage: return "Page web"
        case .webSearch: return "Recherche web"
        case .readFile: return "Lire un fichier"
        case .changeFile: return "Éditer un fichier"
        case .tool: return "Outil"
        }
    }
    let denied = "Refusé sur la Touch Bar."

    let context = "Contexte", fiveHours = "5 h", outOf = "/"
    func until(_ clock: String) -> String { " · fin à " + clock }
    func until(day: String) -> String { " · jusqu’à " + day }
    let limitEmpty = "Limite atteinte", goesOn = "C’est reparti !", limitFree = "la limite est réinitialisée"
    func doneAfter(_ duration: String) -> String { "Terminé en " + duration }
    let files = "Fichiers", lines = "Lignes", tests = "Tests", limitWord = "Limite"
    let thisWeek = "cette semaine", busiestDay = "jour record", startsOver = "repart"
    let serverRuns = "Serveur actif"
    func since(hours: Int) -> String { "depuis \(hours) h" }
    func server(hours: Int) -> String { "serveur : \(hours) h" }
    func pause(_ clock: String) -> String { "en pause jusqu’à " + clock }
    let days = ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"], shortDays = ["DI", "LU", "MA", "ME", "JE", "VE", "SA"]
    let weekPixels = "SEM.", leftPixels = "RESTE", untilPixels = "FIN"

    let conversation = "Messages", services = "Services", tools = "Outils", system = "Système"
    let occupied = "occupé", free = "libre", others = "Autres"

    func name(_ l: Look) -> String {
        switch l {
        case .klassik: return "Classique"
        case .pixel: return "Pixel"
        case .weich: return "Peluche"
        case .block: return "3D"
        case .neon: return "Néon"
        case .retro: return "Rétro"
        }
    }
    func name(_ w: World) -> String {
        switch w {
        case .schwarz: return "Noir"
        case .wiese: return "Prairie"
        case .winter: return "Hiver"
        case .wasser: return "Sous l’eau"
        case .weltraum: return "Espace"
        case .stadt: return "Ville la nuit"
        }
    }
    func name(_ a: WeekArt) -> String {
        switch a {
        case .kaffee: return "Tasse et canette"
        case .ring: return "Anneau"
        case .becher: return "Mug"
        case .tage: return "Sept jours"
        case .herzen: return "Cœurs"
        case .pegel: return "Niveau d’eau"
        case .sanduhr: return "Sablier"
        }
    }
    func name(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "DYNAMIQUE"
        case .halbe: return "30 S"
        case .aus: return "JAMAIS"
        default: return "\(p.minutes!) MIN"
        }
    }
    func info(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "S’adapte à ta consommation : si elle grimpe vite, l’app vérifie jusqu’à toutes les 30 secondes, sinon toutes les 5 minutes. Quand Claude fait une pause, toutes les 15 suffisent."
        case .halbe: return "Toutes les 30 secondes tant que Claude travaille. Le plus précis, mais consomme plus de batterie. Si le serveur refuse de répondre, l’app demande moins souvent."
        case .aus: return "N’interroge pas le serveur. Tu vois seulement la dernière valeur enregistrée par l’app Claude."
        default: return "Toujours toutes les \(p.minutes!) minutes, quelle que soit ta consommation."
        }
    }
    let sizeBig = "Taille : grande", sizeWord = "Taille : avec mot"

    let settingsHead = "OPTIONS", languageHead = "LANGUE", lookHead = "STYLE", worldHead = "MONDE", limitHead = "UTILISATION"
    let appName = "Compagnon", petHead = "COMPAGNON", windowTitle = "Compagnon – Options", previewLabel = "Aperçu de la Touch Bar"
    let previewHint = "Voici ta Touch Bar en ce moment. Survole une vignette pour l’essayer."
    let language = "Langue", likeTheMac = "COMME LE MAC"
    let demo = "Démonstration", demoAll = "TOUT"
    let demoRockHelp = "L’animation de la guitare", demoAgentsHelp = "Le monde Ultracode avec 0 à 14 agents", demoAllHelp = "Toutes les réactions, l’une après l’autre"
    let demoNew = "NOUVEAU", demoNewHelp = "Les nouveautés, lentement l’une après l’autre, un peu plus de deux minutes"
    let tourChats = ["Station météo", "Trier les recettes", "Préparer le voyage", "Site web", "Ranger les photos"]
    func tour(_ s: Tour.Stop) -> (title: String, text: String) {
        switch s {
        case .start: return ("Nouveautés", "défile lentement, touche pour passer à la suite")
        case .worlds: return ("Quatre nouveaux décors", "ils se remplissent en même temps que le contexte")
        case .plan: return ("Plan d’architecte", "derrière la mascotte en mode plan")
        case .done: return ("Après une longue réponse", "quelques secondes : ce qu’elle a donné")
        case .week: return ("Ta semaine en un coup d’œil", "apparaît quand tu touches la petite fenêtre à droite")
        case .server: return ("Serveurs oubliés", "apparaissent s’ils tournent depuis plus d’une heure")
        case .sound: return ("Son discret", "quand Claude a besoin de toi et que tu es ailleurs")
        case .end: return ("C’est tout", "tout redevient comme avant")
        }
    }
    let pickOnTouchBar = "Choisir sur la Touch Bar"
    let costumes = "Déguisement selon la saison", costumesInfo = "Bonnet de Noël, citrouille, lunettes de soleil et chapeau de fête"
    let letItGrow = "Voir le monde se remplir", worldInfo = "Chaque monde se remplit avec le contexte. Avec Ultracode, c’est toujours le monde violet ; en mode plan, un plan d’architecte."
    let fiveHoursLong = "5 heures", week = "Semaine"
    let howOften = "À quelle fréquence actualiser ?", now = "MAINTENANT", asking = "EN COURS…"
    let afterAnswer = "Aussi après chaque réponse", afterAnswerInfo = "Au plus une fois toutes les 30 secondes"
    let weekPicture = "Image pour la limite hebdomadaire"
    let alwaysBig = "Toujours afficher la grande barre", alwaysBigInfo = "Le ✕ à sa gauche la réduit ; un appui sur le compagnon l’agrandit à nouveau"
    let withoutWord = "Masquer le mot sous le compagnon, pour qu’il soit plus grand"
    let flashes = "Agrandir la barre un instant au début et à la fin d’une réponse", flashesInfo = "Seulement quand la barre est petite"
    let sound = "Son discret quand Claude a besoin de toi", soundInfo = "Seulement si tu es dans une autre app", listen = "ÉCOUTER"

    func asked(_ clock: String) -> String { "Dernière mise à jour à " + clock }
    let neverAsked = "Pas encore de valeur"
    func retry(_ clock: String) -> String { " · pas de réponse pour l’instant, prochain essai vers " + clock }
    func nextTime(_ clock: String) -> String { " · prochaine vers " + clock }
    func currentPace(_ seconds: Double) -> String { let (n, short) = pace(seconds); return " · en ce moment toutes les \(n) \(short ? "secondes" : "minutes")" }

    let noSession = "Aucune session Claude active", openSettings = "Options…", showAgain = "Réafficher le compagnon"
    let hide = "Masquer jusqu’au redémarrage de Claude", quit = "Quitter"
    let noTouchBar = "Cette version de macOS ne fournit pas l’interface Touch Bar nécessaire."
    func noConnection(_ why: String) -> String { "Connexion à Claude impossible : " + why }
}
