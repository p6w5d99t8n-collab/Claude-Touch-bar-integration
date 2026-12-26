import Foundation

struct English: Texts {
    func words(_ r: Reaction) -> (short: String, long: String) {
        switch r {
        case .denkt: return ("thinking", "thinking")
        case .gruebelt: return ("pondering", "pondering the next step")
        case .tueftelt: return ("tinkering", "working out the next step")
        case .plant: return ("planning", "making a plan")
        case .liest: return ("reading", "reading files")
        case .betrachtet: return ("looking", "looking at a picture")
        case .sucht: return ("searching", "searching the code")
        case .schreibt: return ("writing", "writing a new file")
        case .tippt: return ("writing", "writing the next step")
        case .aendert: return ("editing", "editing files")
        case .befehl: return ("running", "running a command")
        case .testet: return ("testing", "running tests")
        case .baut: return ("building", "building the project")
        case .installiert: return ("installing", "installing packages")
        case .sichert: return ("saving", "saving the work to Git")
        case .laedtHoch: return ("uploading", "uploading something")
        case .laedtRunter: return ("fetching", "downloading something")
        case .raeumtAuf: return ("tidying", "tidying up")
        case .startet: return ("starting", "starting a program")
        case .surft: return ("surfing", "reading a web page")
        case .recherchiert: return ("on the web", "searching the web")
        case .delegiert: return ("team", "agents at work")
        case .browst: return ("clicking", "using the browser")
        case .steuert: return ("controlling", "controlling a Mac app")
        case .iphone: return ("iPhone", "testing in the simulator")
        case .post: return ("mail", "taking care of messages")
        case .musik: return ("music", "taking care of the music")
        case .malt: return ("drawing", "designing something")
        case .termine: return ("calendar", "taking care of the calendar")
        case .daten: return ("data", "crunching data")
        case .werkzeug: return ("tool", "using a tool")
        case .lernt: return ("learning", "learning a new skill")
        case .geduldig: return ("patience", "waiting for a result")
        case .verdichtet: return ("sorting", "summing up the chat")
        case .dauert: return ("hold on…", "still at it, taking a while")
        case .schwitzt: return ("sweating", "working on something big")
        case .rockt: return ("ULTRA!", "Ultracode is on")
        case .antwortet: return ("replying", "writing you an answer")
        case .hakt: return ("to-dos", "updating the to-do list")
        case .zeigt: return ("showing", "showing you something")
        case .fotografiert: return ("snap!", "taking a screenshot")
        case .kopiert: return ("copying", "copying files")
        case .prueft: return ("checking", "making sure it all works")
        case .trainiert: return ("workouts", "looking at your workouts")
        case .forscht: return ("studying", "digging through studies")
        case .merkt: return ("noted!", "making a note for later")
        case .fragt: return ("asking", "has a question for you")
        case .darfIch: return ("may I?", "needs your permission")
        case .planDa: return ("a plan!", "has a plan for you")
        case .ungeduldig: return ("waiting…", "waiting for you")
        case .huhu: return ("yoo-hoo!", "still waiting for you")
        case .losGehts: return ("let’s go!", "getting started")
        case .klingelt: return ("ding!", "got a result")
        case .fertigKurz: return ("done", "is done")
        case .fertig: return ("done", "is done")
        case .geschafft: return ("made it!", "finished something big")
        case .hoppla: return ("oops", "had a little stumble")
        case .abgelehnt: return ("oh well", "isn’t allowed to do that")
        case .gestoppt: return ("stopped", "was stopped")
        case .fehler: return ("error", "was stopped by an error")
        case .limit: return ("empty", "has reached the usage limit")
        case .offline: return ("offline", "can’t reach the server")
        case .anmelden: return ("log in", "needs you to log in again")
        case .hallo: return ("hello!", "is awake")
        case .tschuess: return ("bye!", "calling it a day")
        case .bereit: return ("ready", "ready for you")
        case .spaziert: return ("ready", "out for a walk")
        case .kaffee: return ("ready", "having a coffee")
        case .jongliert: return ("ready", "juggling")
        case .angelt: return ("ready", "fishing")
        case .tanzt: return ("ready", "dancing")
        case .gaehnt: return ("sleepy", "getting sleepy")
        case .schlaeft: return ("asleep", "asleep until you need it")
        case .gekitzelt: return ("hee hee", "is happy")
        }
    }
    func working(_ r: Reaction, on file: String) -> String? {
        switch r {
        case .liest: return "reading " + file
        case .betrachtet: return "looking at " + file
        case .schreibt: return "writing " + file
        case .aendert: return "editing " + file
        default: return nil
        }
    }
    func behind(_ r: Reaction) -> String {
        switch r {
        case .testet: return "still testing in the background"
        case .baut: return "still building in the background"
        case .installiert: return "installing in the background"
        case .laedtRunter: return "downloading in the background"
        case .laedtHoch: return "uploading in the background"
        case .malt: return "still designing in the background"
        case .daten: return "crunching data in the background"
        case .kopiert: return "copying in the background"
        case .geduldig: return "waiting for background work"
        case .delegiert: return words(r).long
        default: return "still working in the background"
        }
    }
    func agents(_ n: Int) -> String { "\(n) agents at work" }
    let quickNote = "giving you a quick update"
    func slow(_ what: String) -> String { what + ", taking a while" }
    func finished(_ what: String, after duration: String) -> String { what + " · took " + duration }

    let openInClaude = "Open in Claude", inClaude = "In Claude", allow = "Hold to allow", deny = "Deny", answer = "Answer", next = "Next", done = "Done"
    let hasPlan = "Claude has a plan for you", hasQuestion = "Claude has a question for you"
    func title(_ k: Permission.Kind) -> String {
        switch k {
        case .command: return "Command"
        case .webPage: return "Web page"
        case .webSearch: return "Web search"
        case .readFile: return "Read file"
        case .changeFile: return "Edit file"
        case .tool: return "Tool"
        }
    }
    let denied = "Denied on the Touch Bar."

    let context = "Context", fiveHours = "5h"
    let decimal = "."
    func percent(_ n: Int) -> String { "\(n)%" }
    func clock(_ hour: Int, _ minute: Int) -> String {
        Language.twelveHours ? String(format: "%d:%02d %@", (hour + 11) % 12 + 1, minute, hour < 12 ? "AM" : "PM") : String(format: "%d:%02d", hour, minute)
    }
    /// Mit AM und PM ist nur noch Platz für das kurze "til".
    func until(_ clock: String) -> String { (Language.twelveHours ? " · til " : " · until ") + clock }
    func until(day: String) -> String { " · until " + day }
    let limitEmpty = "Limit reached", goesOn = "Back to work!", limitFree = "the limit has reset"
    func doneAfter(_ duration: String) -> String { "Done in " + duration }
    let files = "Files", lines = "Lines", tests = "Tests", limitWord = "Limit"
    let thisWeek = "this week", busiestDay = "busiest day", startsOver = "resets"
    let serverRuns = "Server running"
    func since(hours: Int) -> String { "for \(hours) h" }
    func server(hours: Int) -> String { "server for \(hours) h" }
    func pause(_ clock: String) -> String { "taking a break until " + clock }
    let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"], shortDays = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
    let weekPixels = "WEEK", leftPixels = "LEFT", untilPixels = "TIL"

    let conversation = "Messages", services = "Services", tools = "Tools", system = "System"
    let occupied = "used", free = "free", others = "Others"

    func name(_ l: Look) -> String {
        switch l {
        case .klassik: return "Classic"
        case .pixel: return "Pixel"
        case .weich: return "Cuddly"
        case .block: return "3D"
        case .neon: return "Neon"
        case .retro: return "Retro"
        }
    }
    func name(_ w: World) -> String {
        switch w {
        case .schwarz: return "Black"
        case .wiese: return "Meadow"
        case .winter: return "Winter"
        case .wasser: return "Underwater"
        case .weltraum: return "Space"
        case .stadt: return "City at night"
        }
    }
    func name(_ a: WeekArt) -> String {
        switch a {
        case .kaffee: return "Cup & can"
        case .ring: return "Ring"
        case .becher: return "Mug"
        case .tage: return "Seven days"
        case .herzen: return "Hearts"
        case .pegel: return "Water level"
        case .sanduhr: return "Hourglass"
        }
    }
    func name(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "DYNAMIC"
        case .halbe: return "30 SEC"
        case .aus: return "OFF"
        default: return "\(p.minutes!) MIN"
        }
    }
    func info(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "Follows your usage: if it climbs fast, the app checks as often as every 30 seconds, otherwise every 5 minutes. When Claude takes a break, every 15 is enough."
        case .halbe: return "Every 30 seconds while Claude is working. The most accurate, but uses more battery. If the server blocks a request, the app automatically checks less often."
        case .aus: return "Doesn’t check. You only see what the Claude app itself last saved."
        default: return "Every \(p.minutes!) minutes, no matter how fast you use up your limit."
        }
    }
    let sizeBig = "Size: large", sizeWord = "Size: with word"

    let settingsHead = "SETTINGS", languageHead = "LANGUAGE", lookHead = "STYLE", worldHead = "WORLD", limitHead = "USAGE LIMIT"
    let appName = "Touch Pet", petHead = "PET", windowTitle = "Touch Pet – Settings", previewLabel = "Touch Bar preview"
    let previewHint = "This is your Touch Bar right now. Point at a tile to try it out."
    let language = "Language", likeTheMac = "SAME AS MAC"
    let demo = "Demo", demoAll = "ALL"
    let demoRockHelp = "The guitar animation", demoAgentsHelp = "The Ultracode world with 0 to 14 agents", demoAllHelp = "All reactions, one after another"
    let demoNew = "NEW", demoNewHelp = "The new features, slowly one after another, a good two minutes"
    let tourChats = ["Weather station", "Sort recipes", "Plan a trip", "Website", "Tidy up photos"]
    func tour(_ s: Tour.Stop) -> (title: String, text: String) {
        switch s {
        case .start: return ("What’s new", "plays slowly, tap to skip ahead")
        case .worlds: return ("Four new backgrounds", "they fill up as the context does")
        case .plan: return ("Blueprint", "sits behind the pet in plan mode")
        case .done: return ("After a longer answer", "for a few seconds: what came out of it")
        case .week: return ("Your week at a glance", "appears when you tap the small window on the right")
        case .server: return ("Forgotten servers", "appear once they have been running for over an hour")
        case .sound: return ("Soft sound", "when Claude needs you and you are elsewhere")
        case .end: return ("That’s all", "everything is back to normal now")
        }
    }
    let pickOnTouchBar = "Choose on the Touch Bar"
    let costumes = "Seasonal costumes", costumesInfo = "Santa hat, pumpkin, sunglasses and party hat"
    let letItGrow = "Fill it up", worldInfo = "Every world fills up with the context. With Ultracode on you always see the purple world, in plan mode a blueprint."
    let fiveHoursLong = "5 hours", week = "Week"
    let howOften = "How often to check", now = "CHECK NOW", asking = "CHECKING…"
    let afterAnswer = "Also check after every answer", afterAnswerInfo = "No more than once every 30 seconds"
    let weekPicture = "Picture for the weekly limit"
    let alwaysBig = "Always show the large bar", alwaysBigInfo = "The ✕ to its left makes it small, and a tap makes it large again"
    let withoutWord = "No word under the small pet, so it can be bigger"
    let flashes = "Briefly show the large bar when an answer starts and ends", flashesInfo = "Applies while the bar is small"
    let sound = "Soft sound when Claude needs you", soundInfo = "Only while you are in another app", listen = "LISTEN"

    func asked(_ clock: String) -> String { "Last updated at " + clock }
    let neverAsked = "No value yet"
    func retry(_ clock: String) -> String { " · no answer right now, next try around " + clock }
    func nextTime(_ clock: String) -> String { " · next check around " + clock }
    func currentPace(_ seconds: Double) -> String { let (n, short) = pace(seconds); return " · currently every \(n) \(short ? "seconds" : "minutes")" }

    let noSession = "No active Claude session", openSettings = "Settings…", showAgain = "Show the pet again"
    let hide = "Hide until Claude restarts", quit = "Quit"
    let noTouchBar = "This version of macOS doesn’t offer the Touch Bar interface the app needs."
    func noConnection(_ why: String) -> String { "Can’t connect to Claude: " + why }
}
