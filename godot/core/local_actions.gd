extends RefCounted
## Solo órdenes completas e inequívocas. Una frase compuesta se resuelve
## íntegra antes de ejecutar la primera acción.
const PAGES := {
	"inicio":"inicio", "opciones":"opciones", "ajustes":"opciones", "jugar":"jugar",
	"partida online":"online", "online":"online", "mis partidas":"mis_partidas",
	"mis estadisticas":"mis_partidas", "historial":"mis_partidas", "mi nivel":"mi_nivel",
	"mi plan":"mi_nivel", "campeonatos":"campeonatos", "torneos":"campeonatos",
	"entrenar":"entrenar", "entrenamiento":"entrenar", "aprender":"aprender", "curso":"aprender",
	"reto del dia":"reto_del_dia", "repasar fallos":"repasar_fallos", "repasar mis errores":"repasar_fallos",
	"mi icono":"mi_icono", "idioma":"idioma", "test de nivel":"test_nivel", "premium":"premium",
	"copia de seguridad":"copia", "importar partidas":"importar", "jugadores bloqueados":"bloqueados",
	"avisos online":"avisos", "mi ultima partida":"ultima", "analiza mi ultima partida":"ultima",
	"licencias":"licencias", "ayuda":"como_se_usa", "finales de campeones":"finales_campeones"
}
const SWITCHES := {"sonido":"sonido", "contorno":"contorno", "tutor":"tutor", "tutor ia":"tutor", "voz del tutor":"voz_tutor", "aviso del reloj":"aviso_reloj", "pulsar reloj":"pulsar_reloj", "giro fijo":"fijar_giro", "pista de gestos":"pista_gestos", "seguir movil":"seguir_movil"}


static func command(name: String, args: Dictionary = {}) -> Dictionary:
	return {"name": name, "input": args}


static func parse(text: String, state: Dictionary) -> Array:
	var q := text.to_lower().strip_edges().trim_suffix(".").trim_prefix("¿").trim_suffix("?").trim_suffix(" por favor").trim_prefix("por favor ")
	q = q.replace("á","a").replace("é","e").replace("í","i").replace("ó","o").replace("ú","u")
	var actions := []
	for part in q.split(" y "):
		var action := one(part.strip_edges(), state)
		if action.is_empty() or actions.size() >= 6:
			return []
		actions.append(action)
	return actions


static func one(q: String, state: Dictionary) -> Dictionary:
	for prefix in ["abre ", "muestrame ", "ve a ", "quiero ver ", "ver ", "ir a "]:
		var page := q.trim_prefix(prefix)
		if PAGES.has(page):
			return command("abrir", {"pantalla": PAGES[page]})
	if q in ["hay alguien esperando", "hay alguien conectado para jugar", "hay alguien online", "hay rivales", "hay partidas online"]:
		return command("ver_partidas_online")
	if q in ["no me avises mas", "desactiva los avisos online", "deja de avisarme", "desactiva avisos online"]:
		return command("avisos_online", {"activo":false})
	if q in ["como estan los avisos online", "tengo avisos activos"]:
		return command("estado_avisos")
	var re := RegEx.new()
	re.compile("^(?:avisame|activa los avisos online)(?: cuando (?:haya|este|entre) (?:un |algun )?(?:rival|jugador|alguien|partida)(?: disponible| esperando| online)?)?(?: (?:en |de |para )?(war chess|clasica))?(?: (?:de |a |en )?(sin reloj|[0-9]{1,3}\\+[0-9]{1,2}))?(?: durante (1|24) horas?)?$")
	var m := re.search(q)
	if m:
		var r := m.get_string(2).replace("sin reloj", "0+0")
		if r != "" and not Online.rhythm_ok(r):
			return {}
		return command("avisos_online", {"activo":true, "mode":["","clasica","war chess"].find(m.get_string(1)), "rhythm":r, "hours":int(m.get_string(3))})
	re.compile("^(activa|desactiva|enciende|apaga|quita|pon) (?:el |la )?(.+)$")
	m = re.search(q)
	if m and SWITCHES.has(m.get_string(2)):
		return command("ajuste", {"nombre":SWITCHES[m.get_string(2)], "activo":m.get_string(1) in ["activa","enciende","pon"]})
	var value := q.trim_prefix("pon ").trim_prefix("cambia ").trim_prefix("el ").trim_prefix("modo ").trim_prefix("tema ")
	if value in ["oscuro","claro"]:
		return command("cambiar_tema", {"tema":value})
	var material := value.trim_prefix("tablero ").trim_prefix("de ").trim_prefix("a ")
	if material in ["madera","marmol","metal","ilustrado"]:
		return command("cambiar_material", {"material":material.replace("marmol","mármol")})
	if value in ["piezas 3d","figuras","fichas","simple"]:
		return command("cambiar_piezas", {"piezas":value.replace("piezas 3d","figuras")})
	re.compile("^(?:(?:empieza|inicia|jugar|juega|quiero jugar) )?(?:una )?(?:partida )?(?:en )?(?:nivel )?(muy facil|facil|medio|intermedio|dificil|muy dificil|experto)(?: ([1-4]))?(?: con (blancas|negras))?(?: (sin reloj|3\\+2|5\\+0|10\\+0|15\\+10|30\\+0|90\\+30))?$")
	m = re.search(q)
	if m:
		var args := {"nivel":m.get_string(1).replace("intermedio","medio").replace("facil","fácil").replace("dificil","difícil")}
		if m.get_string(2) != "":
			args.subnivel = int(m.get_string(2))
		if m.get_string(3) != "":
			args.color = m.get_string(3)
		if m.get_string(4) != "":
			args.ritmo = m.get_string(4)
		return command("empezar_partida", args)
	if q in ["pista","deshacer","explicamelo"]:
		return command("accion_partida", {"accion":q})
	var move := q.trim_prefix("juega ").trim_prefix("mueve ")
	var matches := []
	for entry: String in state.get("legal", []):
		var uci := entry.get_slice("=", entry.count("="))
		if move == uci or move == entry.trim_suffix("=" + uci).to_lower().trim_suffix("+").trim_suffix("#"):
			matches.append(uci)
	return command("mover", {"uci":matches[0]}) if matches.size() == 1 else {}


## Preguntas inequívocas de ajedrez durante el análisis ya terminado.
## Las órdenes locales tienen prioridad y las ambiguas siguen en el asistente.
static func analysis_question(text: String, state: Dictionary) -> bool:
	if not bool(state.get("analisis", false)) or str(state.get("fen", "")) == "" or bool(state.get("partida", {}).get("online", false)):
		return false
	var q := text.to_lower().strip_edges()
	q = q.replace("á", "a").replace("é", "e").replace("í", "i").replace("ó", "o").replace("ú", "u")
	q = q.trim_prefix("¿").strip_edges()
	var re := RegEx.new()
	re.compile("^(por que |que pasaria |que ocurriria |que pasa si |y si |como continu|como seguir|como sigo|como jugarias|como deberia jugar|cual es la mejor jugada|que jugada |que amenaza |que plan |why |what if |what happens if |how (would|should) (i|we|you) (continue|play)|best move)")
	if re.search(q) == null:
		return false
	# Preguntar por opciones de la app (p. ej. por qué no suena) no es una pregunta de ajedrez.
	re.compile("\\b(tablero|ajustes|opciones|sonido|idioma|premium|suscripcion|notificaciones|app|settings|sound|language|subscription)\\b")
	if re.search(q) != null:
		return false
	re.compile("\\b(jugada|jugadas|posicion|alfil|peon|caballo|torre|dama|rey|mate|jaque|enroque|rival|blancas|negras|captur[a-z]*|comer|come|sacrific[a-z]*|move|moves|position|bishop|pawn|knight|rook|queen|king|check|castle|capture|white|black|[a-h][1-8])\\b")
	if re.search(q) != null:
		return true
	return q.begins_with("como continu") or q.begins_with("como seguir") or q.begins_with("como sigo") or q.begins_with("como jugarias")
