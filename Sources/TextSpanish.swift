import Foundation

struct Spanish: Texts {
    func words(_ r: Reaction) -> (short: String, long: String) {
        switch r {
        case .denkt: return ("piensa", "piensa")
        case .gruebelt: return ("medita", "le da vueltas al siguiente paso")
        case .tueftelt: return ("cavila", "cavila sobre el siguiente paso")
        case .plant: return ("planea", "hace un plan")
        case .liest: return ("lee", "lee archivos")
        case .betrachtet: return ("mira", "mira una imagen")
        case .sucht: return ("busca", "busca en el código")
        case .schreibt: return ("escribe", "escribe un archivo nuevo")
        case .tippt: return ("escribe", "escribe el siguiente paso")
        case .aendert: return ("edita", "edita archivos")
        case .befehl: return ("ejecuta", "ejecuta un comando")
        case .testet: return ("prueba", "ejecuta las pruebas")
        case .baut: return ("compila", "compila el proyecto")
        case .installiert: return ("instala", "instala paquetes")
        case .sichert: return ("guarda", "guarda los cambios en Git")
        case .laedtHoch: return ("sube", "sube algo")
        case .laedtRunter: return ("descarga", "descarga algo")
        case .raeumtAuf: return ("ordena", "pone orden")
        case .startet: return ("inicia", "inicia un programa")
        case .surft: return ("navega", "lee una página web")
        case .recherchiert: return ("en la web", "busca en la web")
        case .delegiert: return ("equipo", "tiene agentes trabajando")
        case .browst: return ("hace clic", "usa el navegador")
        case .steuert: return ("controla", "controla una app del Mac")
        case .iphone: return ("iPhone", "prueba en el simulador de iPhone")
        case .post: return ("correo", "se ocupa de los mensajes")
        case .musik: return ("música", "se ocupa de la música")
        case .malt: return ("dibuja", "diseña algo")
        case .termine: return ("agenda", "se ocupa de la agenda")
        case .daten: return ("datos", "analiza datos")
        case .werkzeug: return ("trabaja", "usa una herramienta")
        case .lernt: return ("aprende", "aprende una habilidad nueva")
        case .geduldig: return ("paciencia", "espera un resultado")
        case .verdichtet: return ("resume", "resume la conversación")
        case .dauert: return ("tarda…", "sigue trabajando, tarda un poco")
        case .schwitzt: return ("suda", "trabaja en algo grande")
        case .rockt: return ("¡ULTRA!", "Ultracode está activado")
        case .antwortet: return ("responde", "te escribe la respuesta")
        case .hakt: return ("tacha", "tacha tareas de la lista")
        case .zeigt: return ("muestra", "te muestra algo")
        case .fotografiert: return ("captura", "hace una captura de pantalla")
        case .kopiert: return ("copia", "copia archivos")
        case .prueft: return ("revisa", "revisa que todo esté bien")
        case .trainiert: return ("deporte", "mira tu entrenamiento")
        case .forscht: return ("estudia", "consulta estudios científicos")
        case .merkt: return ("anota", "anota algo para luego")
        case .fragt: return ("pregunta", "tiene una pregunta para ti")
        case .darfIch: return ("¿puedo?", "necesita tu permiso")
        case .planDa: return ("¡un plan!", "tiene un plan para ti")
        case .ungeduldig: return ("te espera", "te espera")
        case .huhu: return ("¡oye!", "lleva un rato esperándote")
        case .losGehts: return ("¡vamos!", "se pone en marcha")
        case .klingelt: return ("¡ding!", "tiene un resultado")
        case .fertigKurz: return ("hecho", "ha terminado")
        case .fertig: return ("hecho", "ha terminado")
        case .geschafft: return ("¡logrado!", "ha logrado algo grande")
        case .hoppla: return ("¡uy!", "ha tenido un tropiezo")
        case .abgelehnt: return ("bueno…", "no tiene permiso para eso")
        case .gestoppt: return ("¡alto!", "se ha detenido")
        case .fehler: return ("error", "se ha detenido por un error")
        case .limit: return ("agotado", "ha llegado al límite de uso")
        case .offline: return ("sin red", "no puede conectar con el servidor")
        case .anmelden: return ("sesión", "necesita que vuelvas a iniciar sesión")
        case .hallo: return ("¡hola!", "acaba de despertar")
        case .tschuess: return ("¡adiós!", "termina por hoy")
        case .bereit: return ("listo", "listo para ti")
        case .spaziert: return ("listo", "da un paseo")
        case .kaffee: return ("listo", "se toma un café")
        case .jongliert: return ("listo", "hace malabares")
        case .angelt: return ("listo", "pesca")
        case .tanzt: return ("listo", "baila")
        case .gaehnt: return ("con sueño", "le entra sueño")
        case .schlaeft: return ("duerme", "duerme hasta que lo necesites")
        case .gekitzelt: return ("ji, ji", "está contento")
        }
    }
    func working(_ r: Reaction, on file: String) -> String? {
        switch r {
        case .liest: return "lee " + file
        case .betrachtet: return "mira " + file
        case .schreibt: return "escribe " + file
        case .aendert: return "edita " + file
        default: return nil
        }
    }
    func behind(_ r: Reaction) -> String {
        switch r {
        case .testet: return "ejecuta pruebas en segundo plano"
        case .baut: return "sigue compilando en segundo plano"
        case .installiert: return "instala paquetes en segundo plano"
        case .laedtRunter: return "descarga algo en segundo plano"
        case .laedtHoch: return "sube algo en segundo plano"
        case .malt: return "sigue diseñando en segundo plano"
        case .daten: return "analiza datos en segundo plano"
        case .kopiert: return "copia archivos en segundo plano"
        case .geduldig: return "espera algo en segundo plano"
        case .delegiert: return words(r).long
        default: return "sigue trabajando en segundo plano"
        }
    }
    func agents(_ n: Int) -> String { "tiene \(n) agentes trabajando" }
    let quickNote = "te pone al día"
    func slow(_ what: String) -> String { what + ", tarda un poco" }
    func finished(_ what: String, after duration: String) -> String { what + " · en " + duration }

    let openInClaude = "Abrir en Claude", inClaude = "Abrir", allow = "Mantén para permitir", deny = "Rechazar", answer = "Responder", next = "Seguir", done = "Listo"
    let hasPlan = "Claude tiene un plan para ti", hasQuestion = "Claude tiene una pregunta para ti"
    func title(_ k: Permission.Kind) -> String {
        switch k {
        case .command: return "Comando"
        case .webPage: return "Página web"
        case .webSearch: return "Búsqueda web"
        case .readFile: return "Leer archivo"
        case .changeFile: return "Editar archivo"
        case .tool: return "Herramienta"
        }
    }
    let denied = "Rechazado en la Touch Bar."

    let context = "Contexto", fiveHours = "5 h", outOf = "/"
    func until(_ clock: String) -> String { " · hasta " + clock }
    func until(day: String) -> String { " · hasta el " + day }
    let limitEmpty = "Límite alcanzado", goesOn = "¡Seguimos!", limitFree = "el límite está libre otra vez"
    func doneAfter(_ duration: String) -> String { "Listo en " + duration }
    let files = "Archivos", lines = "Líneas", tests = "Pruebas", limitWord = "Límite"
    let thisWeek = "esta semana", busiestDay = "día más activo", startsOver = "reinicio"
    let serverRuns = "Servidor activo"
    func since(hours: Int) -> String { "desde hace \(hours) h" }
    func server(hours: Int) -> String { "servidor: \(hours) h" }
    func pause(_ clock: String) -> String { "en pausa hasta " + clock }
    let days = ["domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"], shortDays = ["DO", "LU", "MA", "MI", "JU", "VI", "SA"]
    let weekPixels = "SEM.", leftPixels = "QUEDA", untilPixels = "FIN"

    let conversation = "Mensajes", services = "Servicios", tools = "Herramientas", system = "Sistema"
    let occupied = "ocupado", free = "libre", others = "Otros", agentsLabel = "Agentes"

    func name(_ l: Look) -> String {
        switch l {
        case .klassik: return "Clásico"
        case .pixel: return "Píxel"
        case .weich: return "Peluche"
        case .block: return "3D"
        case .neon: return "Neón"
        case .retro: return "Retro"
        }
    }
    func name(_ w: World) -> String {
        switch w {
        case .schwarz: return "Negro"
        case .wiese: return "Pradera"
        case .winter: return "Invierno"
        case .wasser: return "Bajo el agua"
        case .weltraum: return "Espacio"
        case .stadt: return "Ciudad de noche"
        }
    }
    func name(_ a: WeekArt) -> String {
        switch a {
        case .kaffee: return "Taza y lata"
        case .ring: return "Anillo"
        case .becher: return "Taza grande"
        case .tage: return "Siete días"
        case .herzen: return "Corazones"
        case .pegel: return "Nivel de agua"
        case .sanduhr: return "Reloj de arena"
        }
    }
    func name(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "DINÁMICO"
        case .halbe: return "30 S"
        case .aus: return "NUNCA"
        default: return "\(p.minutes!) MIN"
        }
    }
    func info(_ p: LimitPace) -> String {
        switch p {
        case .dynamisch: return "Se adapta a tu consumo: si gastas rápido, la app consulta hasta cada 30 segundos; si no, cada 5 minutos. Cuando Claude descansa, basta con cada 15."
        case .halbe: return "Cada 30 segundos mientras Claude trabaja. Es lo más preciso, pero gasta más batería. Si el servidor bloquea las consultas, la app las hace con menos frecuencia."
        case .aus: return "No consulta. Solo se ve lo último que guardó la propia app de Claude."
        default: return "Siempre cada \(p.minutes!) minutos, sin importar lo rápido que gastes el límite."
        }
    }
    let sizeBig = "Tamaño: grande", sizeWord = "Tamaño: normal"

    let settingsHead = "AJUSTES", languageHead = "IDIOMA", lookHead = "ASPECTO", worldHead = "MUNDO", limitHead = "USO"
    let appName = "Mascota", petHead = "MASCOTA", windowTitle = "Mascota – Ajustes", previewLabel = "Vista previa de la Touch Bar"
    let previewHint = "Así se ve tu Touch Bar ahora mismo. Pasa el cursor sobre una imagen para probarla."
    let language = "Idioma", likeTheMac = "COMO EL MAC"
    let demo = "Demostración", demoAgents = "AGENTES", demoAll = "TODAS"
    let demoRockHelp = "La animación de la guitarra", demoAgentsHelp = "El mundo de Ultracode, de 0 a 14 agentes", demoAllHelp = "Todas las reacciones, una tras otra"
    let demoNew = "NOVEDADES", demoNewHelp = "Las novedades, despacio y una tras otra, algo más de dos minutos"
    let tourChats = ["Estación meteorológica", "Ordenar recetas", "Planear el viaje", "Página web", "Ordenar las fotos"]
    func tour(_ s: Tour.Stop) -> (title: String, text: String) {
        switch s {
        case .start: return ("Novedades", "va despacio, toca para saltar")
        case .worlds: return ("Cuatro fondos nuevos", "se llenan a medida que se llena el contexto")
        case .plan: return ("Plano", "aparece detrás de la mascota en modo plan")
        case .done: return ("Tras una respuesta larga", "unos segundos: lo que ha salido de ella")
        case .week: return ("Tu semana de un vistazo", "aparece al tocar la ventanita de la derecha")
        case .server: return ("Servidores olvidados", "aparecen si llevan más de una hora en marcha")
        case .sound: return ("Sonido suave", "cuando Claude te necesita y estás en otra cosa")
        case .end: return ("Eso es todo", "ahora todo vuelve a ser como antes")
        }
    }
    let pickOnTouchBar = "Elegir en la Touch Bar"
    let costumes = "Disfraz según la época del año", costumesInfo = "Gorro de Navidad, calabaza, gafas de sol y gorro de fiesta"
    let letItGrow = "Ver cómo se llena", worldInfo = "Cada mundo se llena con el contexto. Con Ultracode siempre se ve el mundo morado; en modo plan, un plano."
    let fiveHoursLong = "5 horas", week = "Semana"
    let howOften = "¿Cada cuánto actualizar?", now = "AHORA", asking = "CONSULTANDO…"
    let afterAnswer = "También después de cada respuesta", afterAnswerInfo = "Como máximo, una vez cada 30 segundos"
    let weekPicture = "Gráfico del límite semanal"
    let alwaysBig = "Mostrar siempre la barra grande", alwaysBigInfo = "Con la ✕ de la izquierda se hace pequeña y con un toque vuelve a ser grande"
    let withoutWord = "Sin palabra debajo de la mascota, así es más grande"
    let flashes = "Agrandar la barra un momento al empezar y terminar una respuesta", flashesInfo = "Solo cuando la barra está pequeña"
    let sound = "Sonido suave cuando Claude te necesita", soundInfo = "Solo si estás en otro programa", listen = "ESCUCHAR"

    func asked(_ clock: String) -> String { "Última actualización: " + clock }
    let neverAsked = "Aún sin datos"
    func retry(_ clock: String) -> String { " · sin respuesta por ahora, próximo intento: " + clock }
    func nextTime(_ clock: String) -> String { " · próxima: " + clock }
    func currentPace(_ seconds: Double) -> String { let (n, short) = pace(seconds); return " · ahora cada \(n) \(short ? "segundos" : "minutos")" }

    let noSession = "Ninguna sesión de Claude activa", openSettings = "Ajustes…", showAgain = "Volver a mostrar la mascota"
    let hide = "Ocultar hasta que Claude se reinicie", quit = "Salir"
    let noTouchBar = "Esta versión de macOS no ofrece la interfaz de la Touch Bar que necesita la app."
    func noConnection(_ why: String) -> String { "No se puede conectar con Claude: " + why }
}
