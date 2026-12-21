class_name BoardView3D
extends Control
## El tablero 3D como control de interfaz: se coloca en cualquier pantalla, recibe los toques y avisa de las
## jugadas. Ofrece lo mismo que el tablero 2D (misma información, mismos avisos) para poder compararlos.
##
## Toque: tocar una pieza y luego su destino, o arrastrarla.
## Dos dedos: pellizcar amplía el tablero (puede hacerse más ancho que la pantalla); girarlos, como quien
## gira un mapa, gira el tablero; arrastrarlos a la par inclina y rodea la vista o, si el tablero está
## ampliado, lo desplaza. Con el tablero ampliado también se desplaza con un dedo, arrastrando desde donde
## no haya una pieza propia.
## El giro se puede fijar (la chincheta de la pantalla): entonces ni los dedos ni el móvil giran el tablero,
## pero se sigue pudiendo ampliar y desplazar.
## Opcional: la vista sigue la inclinación del móvil (giroscopio).
##
## El 3D se dibuja en una vista opaca con el mismo color de fondo que la pantalla y a los píxeles reales
## del dispositivo (no a las unidades del lienzo): así el tablero sale nítido en cualquier móvil.

## La jugada ya se ha hecho en el tablero (texto UCI, p. ej. «e2e4»).
signal move_played(uci: String)
## Para medir toques fallidos: "select", "deselect", "illegal" o "move"; "locked": un toque (sin arrastrar el
## tablero) cuando no se puede mover.
signal tapped(kind: String)
## El jugador ha movido la vista con los dedos: "zoom" (ampliar), "twist" (girar), "orbit" (inclinar y rodear)
## o "pan" (desplazar el tablero ampliado). Se avisa una vez por gesto, cuando se reconoce.
signal view_gesture(kind: String)
## La jugada preparada dejó de ser legal al llegar el turno y se ha cancelado sin jugar nada.
signal premove_cancelled

const DRAG_THRESHOLD := 18.0
## Recorrido de los dos dedos a partir del cual se decide qué gesto es.
const GESTURE_THRESHOLD := 14.0
## Por debajo de esta ampliación, al soltar los dedos el tablero vuelve a su tamaño.
const ZOOM_SNAP := 1.12
## Si al soltar los dedos el tablero queda casi derecho (menos de estos grados), se endereza solo: un giro
## tan pequeño suele ser sin querer y deja el tablero torcido.
const YAW_SNAP := 8.0
## Sentido del giro con el móvil. Sin verificar en un dispositivo real: si gira al revés, cambiar el signo.
const ROLL_SIGN := 1.0
const TWIST_SIGN := 1.0
## Fundido de los bordes de arriba y de abajo con el fondo de la pantalla.
const FADE_SHADER := """
shader_type canvas_item;
uniform float fade_top = 0.0;
uniform float fade_bottom = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float a = 1.0;
	if (fade_top > 0.0) {
		a *= smoothstep(0.0, fade_top, UV.y);
	}
	if (fade_bottom > 0.0) {
		a *= smoothstep(0.0, fade_bottom, 1.0 - UV.y);
	}
	COLOR = vec4(c.rgb, a);
}
"""

var board: Board3D
## Sonidos de la partida (ver BoardSounds). Se apagan con set_sound_enabled.
var sounds: BoardSounds
var interactive := true
## Preparar la próxima jugada durante el turno rival (premove): la pantalla lo enciende en las partidas
## mientras piensa el rival y dice de qué bando es el jugador. Al llegar el turno, la pantalla llama a
## execute_premove().
var premove_enabled := false
var premove_color := 0
## Fuente del nombre de la pieza bajo el tablero (la de la app); sin ella, la del tema.
var piece_font: Font:
	set(value):
		piece_font = value
		if _piece_label != null and value != null:
			_piece_label.add_theme_font_override("font", value)
## La vista sigue al móvil.
var tilt_enabled := false
## Giro fijado: ni el móvil ni los dedos giran o inclinan la vista (ampliar y desplazar siguen funcionando).
var view_locked := false
## Franja (en unidades del lienzo), arriba y abajo, en la que la vista se funde con el fondo de la pantalla.
## Sirve para colocar el control algo más alto que el hueco del tablero sin que se note dónde acaba.
var edge_fade := 0.0:
	set(value):
		edge_fade = maxf(value, 0.0)
		_sync_surface()

## Gama baja (DeviceProfile): MSAA apagado y render 3D al 75 % de los píxeles reales.
var low_end := false
var _surface: SubViewportContainer
var _viewport: SubViewport
var _fade: ShaderMaterial
## Píxeles de la vista 3D por cada unidad de este control.
var _ratio := Vector2.ONE
enum Gesture { NONE, PENDING, ZOOM, ORBIT, TWIST }

var _touches := {}
## Hay (o ha habido, hasta que se levanten todos) dos dedos en la pantalla: no se tocan piezas.
var _multi := false
var _gesture := Gesture.NONE
var _g_start_dist := 0.0
var _g_start_mid := Vector2.ZERO
var _g_dist := 0.0
var _g_mid := Vector2.ZERO
var _g_start_angle := 0.0
var _g_angle := 0.0
## Toque de un dedo donde no hay nada que seleccionar: al arrastrar, desplaza el tablero ampliado.
var _empty_press := false
var _panning := false
var _pan_last := Vector2.ZERO
var _drag_from := -1
var _drag_premove := false
var _premove_tap := false
var _premove_repick := false
var _promo_premove := false
var _premove_type := 0
var _piece_pill: PanelContainer
var _piece_dot: Panel
var _piece_label: Label
var _piece_dark := false
var _press_pos := Vector2.ZERO
var _dragging := false
var _press_same := false
var _promo_panel: PanelContainer
## Contorno de neón de la pieza que el jugador acaba de tocar (ui/neon_piece.gd).
var neon: NeonPiece
var show_neon := true
## La selección viene de un toque del jugador (las pistas también seleccionan piezas, y no llevan neón).
var _user_pick := false
var _promo_title: Label
var _promo_buttons: Array[Button] = []
var _promo_moves := PackedInt32Array()
var _promo_dropped := false
var _tilt_ref_set := false
var _tilt_ref_elev := 0.0
var _tilt_ref_roll := 0.0
var _tilt_base_pitch := 0.0
var _tilt_base_yaw := 0.0
var _tilt_twist := 0.0
var _tilt_pitch := 0.0
var _tilt_yaw := 0.0


func _init() -> void:
	_surface = SubViewportContainer.new()
	# Sin estirar: la vista 3D tiene el tamaño en píxeles reales y el contenedor se escala para ocupar el control.
	_surface.stretch = false
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade_shader := Shader.new()
	fade_shader.code = FADE_SHADER
	_fade = ShaderMaterial.new()
	_fade.shader = fade_shader
	_surface.material = _fade
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.transparent_bg = false
	_viewport.gui_disable_input = true
	_viewport.size = Vector2i(64, 64)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_surface.add_child(_viewport)
	add_child(_surface)
	board = Board3D.new()
	_viewport.add_child(board)
	sounds = BoardSounds.new()
	add_child(sounds)
	board.sound.connect(sounds.play)
	board.selection_changed.connect(_on_selection_changed)
	board.premove_changed.connect(_on_premove_changed)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	neon = NeonPiece.new()
	neon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(neon)
	_build_promotion_panel()
	_build_armor_button()
	_build_piece_label()
	_sync_piece_label()
	get_viewport().size_changed.connect(_sync_surface)
	_sync_surface()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_surface()


## Ajusta la vista 3D al tamaño del control en píxeles reales de la pantalla.
func _sync_surface() -> void:
	if _surface == null or not is_inside_tree() or size.x < 1.0 or size.y < 1.0:
		return
	var canvas := get_viewport_rect().size
	var window := get_window().size
	var px := 1.0
	if canvas.x > 0.0 and window.x > 0:
		px = clampf(float(window.x) / canvas.x, 0.25, 4.0)
	if low_end:
		px *= 0.75
	var want := Vector2i(maxi(int(round(size.x * px)), 8), maxi(int(round(size.y * px)), 8))
	if _viewport.size != want:
		_viewport.size = want
	_ratio = Vector2(want) / size
	_surface.position = Vector2.ZERO
	_surface.size = Vector2(want)
	_surface.scale = Vector2.ONE / _ratio
	_fade.set_shader_parameter("fade_top", edge_fade / size.y)
	_fade.set_shader_parameter("fade_bottom", edge_fade / size.y)


## De un punto de este control (unidades del lienzo) al mismo punto en la vista 3D (píxeles), y al revés.
func local_to_view(p: Vector2) -> Vector2:
	return p * _ratio


func view_to_local(p: Vector2) -> Vector2:
	return p / _ratio


## Modo gama baja: sin MSAA, render reducido y tablero sin sombras. Idempotente.
func set_low_end(on: bool) -> void:
	low_end = on
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if on else Viewport.MSAA_4X
	board.set_low_end(on)
	_sync_surface()


# ---------------------------------------------------------------- interfaz pública

## Dónde acaba el tablero por abajo, en unidades de este control: la esquina más baja del marco en pantalla.
## (Con la perspectiva, el tablero no siempre llena su hueco: lo que sobra debajo lo puede usar la tarjeta.)
func board_bottom() -> float:
	if board == null or board.camera == null or not board.camera.is_inside_tree():
		return size.y
	var low := 0.0
	var h := Board3D.FRAME_HALF
	for ix: int in [-1, 1]:
		for iz: int in [-1, 1]:
			for y: float in [0.0, -Board3D.FRAME_THICK]:
				var p := board.camera.unproject_position(Vector3(float(ix) * h, y, float(iz) * h))
				low = maxf(low, p.y)
	return view_to_local(Vector2(0.0, low)).y

## Dónde empieza el tablero por arriba, en unidades de este control: lo más alto en pantalla de las piezas más altas
## de la fila del fondo (un rey). Lo de encima es cielo libre (ahí va, por ejemplo, el rival del Campeonato).
func board_top() -> float:
	if board == null or board.camera == null or not board.camera.is_inside_tree():
		return 0.0
	var high := INF
	var h := Board3D.FRAME_HALF
	var tall := float(Board3D.PIECE_HEIGHT[6]) * Board3D.PIECE_SCALE
	for ix: int in [-1, 0, 1]:
		for iz: int in [-1, 1]:
			for y: float in [0.0, tall]:
				# La pieza más alta en la fila del fondo (esquinas y centro, media casilla dentro del marco).
				var p := board.camera.unproject_position(Vector3(float(ix) * (h - 0.6), y, float(iz) * (h - 0.6)))
				high = minf(high, p.y)
	return view_to_local(Vector2(0.0, high)).y


func set_fen(fen: String) -> void:
	_hide_promotion()
	_reset_touch()
	board.set_fen(fen)
	_sync_piece_label()


func set_orientation(o: int) -> void:
	board.set_orientation(o)
	_tilt_ref_set = false


## Juega una jugada desde fuera (la del rival, la solución…). Devuelve false si no es legal.
func show_move(uci: String) -> bool:
	var m := board.chess.find_uci(uci)
	if m < 0:
		return false
	board.play_move(m)
	_sync_piece_label()
	return true


## Tema claro u oscuro ("light" | "dark") del tablero y de sus ventanas, y color de fondo de la pantalla
## que lo contiene (la vista 3D se pinta de ese color para que no se note dónde acaba).
## (No se llama set_theme: ese nombre ya es de Control.)
func set_board_theme(theme_name: String, backdrop: Color = Color(0, 0, 0, 0)) -> void:
	if backdrop.a > 0.0:
		board.set_backdrop(backdrop)
	board.set_theme(theme_name)
	_style_promotion(theme_name == "dark")
	_style_armor_button(theme_name == "dark")
	_piece_dark = theme_name == "dark"
	_sync_piece_label()


## Acabado del tablero y de las piezas: "madera", "marmol" o "metal" (realistas, con texturas fotográficas)
## o "ilustrado" (liso, con contorno de tinta).
func set_board_style(style_name: String, with_outline: Variant = null) -> void:
	board.set_style(style_name, with_outline)


## Juego de piezas: "clasico" (figuras) o "fichas" (fichas planas con el icono de la pieza en relieve).
func set_piece_set(set_name: String) -> void:
	_hide_promotion()
	_reset_touch()
	board.set_piece_set(set_name)


func set_sound_enabled(on: bool) -> void:
	sounds.enabled = on
	if not on:
		sounds.stop_all()


## La vista actual es (casi) en picado.
func is_top_view() -> bool:
	return board.cam_pitch > 84.0


## Botón «Centrar»: vista en picado sobre el tablero, entero (deshace la ampliación).
func center_view() -> void:
	board.animate_view(90.0, 0.0)
	_tilt_ref_set = false


## Vuelve a la vista inclinada de siempre, con el tablero entero.
func default_view() -> void:
	board.animate_view(Board3D.DEFAULT_PITCH, 0.0)
	_tilt_ref_set = false


## El jugador ha ampliado el tablero con los dedos.
func is_zoomed() -> bool:
	return board.zoom > 1.02


## Deshace la ampliación sin cambiar la inclinación ni el giro.
func reset_zoom() -> void:
	board.animate_view(board.cam_pitch, board.cam_yaw, 0.3)


func set_tilt_enabled(on: bool) -> void:
	tilt_enabled = on
	_tilt_ref_set = false


func set_view_locked(on: bool) -> void:
	view_locked = on
	_tilt_ref_set = false


## Hay una jugada preparada esperando el turno.
func has_premove() -> bool:
	return board.has_premove()


## Cancela la jugada preparada y la selección para prepararla, sin aviso.
func clear_premove() -> void:
	_premove_type = 0
	board.clear_premove()
	_sync_piece_label()


## Llega el turno: juega la jugada preparada si sigue siendo legal (como una jugada normal, con su
## move_played) y devuelve true. Si dejó de serlo, la cancela, avisa con premove_cancelled y no juega nada.
func execute_premove() -> bool:
	if not board.has_premove():
		return false
	var uci := board.premove_uci()
	var m := Premove.resolve(board.chess, uci)
	clear_premove()
	if m < 0:
		premove_cancelled.emit()
		return false
	_commit(m, false)
	return true


# ---------------------------------------------------------------- toques

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			_touches[e.index] = e.position
			if _touches.size() == 1:
				_on_press(e.position)
			else:
				# Segundo dedo: se suelta la pieza y empieza un gesto de dos dedos.
				_cancel_piece_drag()
				_multi = true
				_start_gesture()
		else:
			var single := _touches.size() == 1 and not _multi
			_touches.erase(e.index)
			if single:
				_on_release(e.position)
			if _touches.size() < 2:
				# Una ampliación mínima suele ser un pellizco sin querer: el tablero vuelve a verse entero.
				if _gesture == Gesture.ZOOM and board.zoom > 1.0 and board.zoom < ZOOM_SNAP:
					board.animate_view(board.cam_pitch, board.cam_yaw, 0.18)
				elif (_gesture == Gesture.TWIST or _gesture == Gesture.ORBIT) and absf(board.cam_yaw) > 0.01 and absf(board.cam_yaw) < YAW_SNAP:
					board.animate_view(board.cam_pitch, 0.0, 0.18, false)
				_gesture = Gesture.NONE
			if _touches.is_empty():
				_multi = false
				_tilt_ref_set = false
		accept_event()
	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		_touches[e.index] = e.position
		if _multi:
			_two_finger_update()
		else:
			_on_drag(e.position)
		accept_event()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and \
			(event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		# PC: la rueda del ratón amplía donde apunta (como separar los dedos); al volver al tamaño normal, se recoloca.
		var e := event as InputEventMouseButton
		var up := e.button_index == MOUSE_BUTTON_WHEEL_UP
		board.zoom_at(1.12 if up else 1.0 / 1.12, local_to_view(e.position))
		if not up and board.zoom < ZOOM_SNAP:
			board.animate_view(board.cam_pitch, board.cam_yaw, 0.18)
		view_gesture.emit("zoom")
		accept_event()
	elif event is InputEventMouseMotion and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_RIGHT) != 0:
		# PC: arrastrar con el botón derecho inclina y rodea el tablero (como llevar dos dedos a la par).
		if view_locked:
			return
		var d := (event as InputEventMouseMotion).relative
		board.set_view(board.cam_pitch + d.y * 0.24, board.cam_yaw - d.x * 0.32)
		view_gesture.emit("orbit")
		accept_event()


# ---------------------------------------------------------------- dos dedos: ampliar, desplazar y girar

func _two_fingers() -> PackedVector2Array:
	var keys := _touches.keys()
	keys.sort()
	return PackedVector2Array([_touches[keys[0]], _touches[keys[1]]])


func _start_gesture() -> void:
	var f := _two_fingers()
	_gesture = Gesture.PENDING
	_g_start_dist = f[0].distance_to(f[1])
	_g_start_mid = (f[0] + f[1]) * 0.5
	_g_start_angle = (f[1] - f[0]).angle()
	_g_dist = _g_start_dist
	_g_mid = _g_start_mid
	_g_angle = _g_start_angle


func _two_finger_update() -> void:
	if _touches.size() < 2 or _gesture == Gesture.NONE:
		return
	var f := _two_fingers()
	var dist := f[0].distance_to(f[1])
	var mid := (f[0] + f[1]) * 0.5
	var angle := (f[1] - f[0]).angle()
	if _gesture == Gesture.PENDING:
		# Cuánto se han separado los dedos, cuánto han ido a la par y cuánto han girado (recorrido de cada dedo).
		var spread := absf(dist - _g_start_dist)
		var travel := mid.distance_to(_g_start_mid)
		var twist := absf(angle_difference(_g_start_angle, angle)) * _g_start_dist * 0.5
		if view_locked:
			# Con el giro fijado solo se amplía (y, ampliado, se desplaza).
			twist = 0.0
			if board.zoom <= 1.02:
				travel = 0.0
		if maxf(maxf(spread, travel), twist) < GESTURE_THRESHOLD:
			return
		# Lo que más pesa decide el gesto. Separar o juntar los dedos: ampliar. Girarlos: girar el tablero.
		# Llevarlos a la par: con el tablero ampliado es desplazarlo; sin ampliar, inclinar y rodear la vista.
		if twist > spread and twist > travel:
			_gesture = Gesture.TWIST
		elif spread >= travel or board.zoom > 1.02:
			_gesture = Gesture.ZOOM
		else:
			_gesture = Gesture.ORBIT
		_g_dist = dist
		_g_mid = mid
		_g_angle = angle
		view_gesture.emit(["", "", "zoom", "orbit", "twist"][_gesture])
		return
	if _gesture == Gesture.ZOOM:
		if _g_dist > 1.0 and dist > 1.0:
			board.zoom_at(dist / _g_dist, local_to_view(mid))
		board.pan_by((mid - _g_mid) * _ratio)
	elif _gesture == Gesture.ORBIT:
		var d := mid - _g_mid
		board.set_view(board.cam_pitch + d.y * 0.24, board.cam_yaw - d.x * 0.32)
	elif _gesture == Gesture.TWIST:
		# El tablero gira en la pantalla lo mismo que los dedos y hacia el mismo lado.
		board.set_view(board.cam_pitch, board.cam_yaw + rad_to_deg(angle_difference(_g_angle, angle)))
	_g_dist = dist
	_g_mid = mid
	_g_angle = angle


# ---------------------------------------------------------------- un dedo: piezas (y desplazar si está ampliado)

func _reset_touch() -> void:
	_drag_from = -1
	_drag_premove = false
	_premove_tap = false
	_premove_repick = false
	_dragging = false
	_press_same = false
	_empty_press = false
	_panning = false


func _cancel_piece_drag() -> void:
	if _dragging:
		board.cancel_drag()
	_reset_touch()


## Neón: se enciende con la pieza que toca el jugador y se apaga al soltarla, al mover o con otra selección.
func _on_selection_changed(square: int) -> void:
	if neon != null:
		neon.still = board.anim_mode == Board3D.Anim.NONE
		if square >= 0 and _user_pick and show_neon:
			neon.show_piece(Chess.type_of(board.chess.b[square]))
		elif neon.shown() or square < 0:
			neon.hide_piece()
	_sync_piece_label()


## Al elegir pieza para preparar la jugada se enciende su silueta, como en el turno propio; al dejar la
## jugada preparada se apaga y queda la flecha turquesa con el nombre bajo el tablero.
func _on_premove_changed() -> void:
	if neon != null:
		neon.still = board.anim_mode == Board3D.Anim.NONE
		if board.pre_selected >= 0 and show_neon:
			neon.show_piece(Chess.type_of(board.chess.b[board.pre_selected]))
		elif board.pre_selected < 0 and not interactive:
			neon.hide_piece()
	_sync_piece_label()


func _on_press(pos: Vector2) -> void:
	if _promo_panel.visible:
		_hide_promotion()
		board.cancel_drag()
		board.deselect()
		if _promo_premove:
			_promo_premove = false
			board.select_premove(-1, premove_color)
		return
	_reset_touch()
	if interactive:
		board.finish_animations()
		var pk := board.pick(local_to_view(pos))
		var sel := board.selected
		if sel >= 0:
			var dest := -1
			if pk.y >= 0 and board.is_target(pk.y):
				dest = pk.y
			elif pk.x >= 0 and board.is_target(pk.x):
				dest = pk.x
			if dest >= 0:
				_try_move(dest, false)
				return
		var own := -1
		if pk.y >= 0 and board.is_own(pk.y):
			own = pk.y
		elif pk.x >= 0 and board.is_own(pk.x):
			own = pk.x
		if own >= 0:
			_press_same = own == sel
			if not _press_same:
				_user_pick = true
				board.select(own)
				_user_pick = false
				tapped.emit("select")
			_drag_from = own
			_press_pos = pos
			_dragging = false
			return
	if not interactive and premove_enabled:
		# Turno rival: se puede preparar la próxima jugada. Tocar una pieza propia la elige (y cancela la
		# jugada que hubiera preparada); tocar la misma la cancela; tocar un destino la deja preparada.
		board.finish_animations()
		var pk := board.pick(local_to_view(pos))
		if board.pre_selected >= 0:
			var dest := -1
			if pk.y >= 0 and board.is_premove_target(pk.y):
				dest = pk.y
			elif pk.x >= 0 and board.is_premove_target(pk.x):
				dest = pk.x
			if dest >= 0:
				_premove_tap = true
				_try_premove(dest)
				return
		var own := -1
		if pk.y >= 0 and board.is_own_color(pk.y, premove_color):
			own = pk.y
		elif pk.x >= 0 and board.is_own_color(pk.x, premove_color):
			own = pk.x
		if own >= 0:
			_premove_tap = true
			_press_same = own == board.pre_selected or (board.pre_selected < 0 and own == board.premove_from)
			if _press_same and board.pre_selected < 0:
				# Tocar la pieza de la jugada preparada: soltar sin arrastrar la cancela; arrastrar a otro
				# destino la cambia. Mientras, la jugada preparada sigue marcada.
				_premove_repick = true
				board.select_premove(own, premove_color)
			elif not _press_same:
				clear_premove()
				board.select_premove(own, premove_color)
				tapped.emit("select")
			_drag_from = own
			_drag_premove = true
			_press_pos = pos
			_dragging = false
			return
		if board.pre_selected >= 0:
			# Toque en vacío preparando: se suelta la pieza elegida (la jugada preparada, si la hay, se queda).
			_premove_tap = true
			board.select_premove(-1, premove_color)
			tapped.emit("deselect")
			return
	# Aquí no hay nada que seleccionar (o ahora no se puede jugar). Qué era el toque se decide al soltar:
	# si el tablero está ampliado y el dedo se arrastra, lo desplaza; si no, es un toque en vacío.
	_empty_press = true
	_press_pos = pos
	_pan_last = pos


func _on_drag(pos: Vector2) -> void:
	if _empty_press:
		if not _panning and board.zoom > 1.02 and pos.distance_to(_press_pos) > DRAG_THRESHOLD:
			_panning = true
			_pan_last = pos
			view_gesture.emit("pan")
		if _panning:
			board.pan_by((pos - _pan_last) * _ratio)
			_pan_last = pos
		return
	if _drag_from < 0:
		return
	if not _dragging and pos.distance_to(_press_pos) > DRAG_THRESHOLD:
		_dragging = true
	if _dragging:
		board.drag_piece(_drag_from, local_to_view(pos))


func _on_release(_pos: Vector2) -> void:
	if not interactive and not _panning and not _premove_tap:
		tapped.emit("locked")
	if _empty_press:
		# Toque en vacío con una pieza seleccionada: «ahí no» y se suelta la selección.
		if not _panning and interactive and board.selected >= 0:
			board.shake(board.selected)
			board.deselect()
			tapped.emit("illegal")
		_reset_touch()
		return
	if _drag_from < 0:
		return
	if _dragging:
		var dest := board.drag_square()
		if _drag_premove:
			if dest >= 0 and dest != _drag_from and board.is_premove_target(dest):
				board.cancel_drag()
				_try_premove(dest)
			else:
				board.cancel_drag()
				if _premove_repick:
					board.select_premove(-1, premove_color)
				if dest != _drag_from:
					tapped.emit("illegal")
		elif dest >= 0 and dest != _drag_from and board.is_target(dest):
			_try_move(dest, true)
		else:
			board.cancel_drag()
			if dest != _drag_from:
				tapped.emit("illegal")
	elif _press_same:
		if _drag_premove:
			clear_premove()
		else:
			board.deselect()
		tapped.emit("deselect")
	_reset_touch()


func _try_move(dest: int, dropped: bool) -> void:
	var moves := board.moves_to(dest)
	if moves.is_empty():
		return
	if moves.size() > 1:
		_promo_moves = moves
		_promo_dropped = dropped
		_promo_panel.visible = true
		return
	_commit(moves[0], dropped)


## Deja preparada la jugada de la pieza elegida al destino; si corona, se elige la pieza ahora mismo.
func _try_premove(dest: int) -> void:
	var moves := board.premove_moves_to(dest)
	if moves.is_empty():
		return
	if moves.size() > 1:
		_promo_moves = moves
		_promo_dropped = false
		_promo_premove = true
		_promo_panel.visible = true
		return
	_set_premove(moves[0])


func _set_premove(m: int) -> void:
	_premove_type = Chess.type_of(board.chess.b[Chess.move_from(m)])
	board.set_premove(m)
	tapped.emit("premove")
	_sync_piece_label()


func _commit(m: int, dropped: bool) -> void:
	clear_premove()
	var uci := Chess.uci(m)
	board.play_move(m, dropped)
	tapped.emit("move")
	move_played.emit(uci)


# ---------------------------------------------------------------- promoción

func _build_promotion_panel() -> void:
	_promo_panel = PanelContainer.new()
	_promo_panel.visible = false
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	_promo_panel.add_child(column)
	_promo_title = Label.new()
	_promo_title.text = "¿En qué pieza se convierte?"
	_promo_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_promo_title.add_theme_font_size_override("font_size", 42)
	column.add_child(_promo_title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var names := {Chess.QUEEN: "Dama", Chess.ROOK: "Torre", Chess.BISHOP: "Alfil", Chess.KNIGHT: "Caballo"}
	for t: int in names:
		# Cada botón enseña la figura de la pieza (su nombre queda para lectores de pantalla y como ayuda).
		var b := Button.new()
		b.tooltip_text = names[t]
		b.custom_minimum_size = Vector2(210.0, 190.0)
		b.focus_mode = Control.FOCUS_NONE
		b.icon = UiIcons.texture("piece_" + str(Board3D.PIECE_FILES[t]))
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 132)
		b.pressed.connect(_on_promotion_chosen.bind(t))
		row.add_child(b)
		_promo_buttons.append(b)
	add_child(_promo_panel)
	_promo_panel.set_anchors_preset(Control.PRESET_CENTER)
	_promo_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_promo_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_style_promotion(false)


func _style_promotion(dark: bool) -> void:
	if _promo_panel == null:
		return
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("151d36") if dark else Color.WHITE
	panel.set_corner_radius_all(40)
	panel.set_content_margin_all(26.0)
	panel.shadow_color = Color(0.0, 0.0, 0.0, 0.45) if dark else Color(0.12, 0.2, 0.42, 0.28)
	panel.shadow_size = 28
	panel.shadow_offset = Vector2(0.0, 8.0)
	_promo_panel.add_theme_stylebox_override("panel", panel)
	_promo_title.add_theme_color_override("font_color", Color("a9b1c7") if dark else Color("5b6782"))
	var fg := Color("edeff7") if dark else Color("1b2540")
	for b in _promo_buttons:
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("222c4e") if dark else Color("eaf1fb")
			if state == "pressed":
				sb.bg_color = Color("3a2416") if dark else Color("ffebd9")
			sb.set_corner_radius_all(30)
			sb.set_content_margin_all(14.0)
			b.add_theme_stylebox_override(state, sb)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, fg)
		for c: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(c, fg)


func _hide_promotion() -> void:
	if _promo_panel != null:
		_promo_panel.visible = false
	_promo_moves = PackedInt32Array()


func _on_promotion_chosen(piece_type: int) -> void:
	var chosen := -1
	for m in _promo_moves:
		if Chess.move_promo(m) == piece_type:
			chosen = m
	var dropped := _promo_dropped
	var premove := _promo_premove
	_promo_premove = false
	_hide_promotion()
	if chosen >= 0:
		if premove:
			_set_premove(chosen)
		else:
			_commit(chosen, dropped)


# ---------------------------------------------------------------- la vista sigue al móvil

func _process(delta: float) -> void:
	_sync_armor_button()
	_place_piece_label()
	if not tilt_enabled or view_locked or not _touches.is_empty():
		# Con un dedo en la pantalla la vista se queda quieta: el tablero no puede moverse bajo el dedo.
		_tilt_ref_set = false
		return
	var g := Input.get_gravity()
	if g.length() < 1.0:
		return
	g = g.normalized()
	# Elevación del móvil: 0 tumbado sobre la mesa, 90° de pie. No depende del signo de los ejes.
	var elev := rad_to_deg(atan2(absf(g.y), absf(g.z)))
	var roll := rad_to_deg(asin(clampf(g.x, -1.0, 1.0)))
	var gyro := Input.get_gyroscope()
	var twist_rate := rad_to_deg(gyro.dot(g))
	if not _tilt_ref_set:
		_tilt_ref_set = true
		_tilt_ref_elev = elev
		_tilt_ref_roll = roll
		_tilt_base_pitch = board.cam_pitch
		_tilt_base_yaw = board.cam_yaw
		_tilt_twist = 0.0
		_tilt_pitch = board.cam_pitch
		_tilt_yaw = board.cam_yaw
		return
	if absf(twist_rate) > 1.5:
		_tilt_twist = clampf(_tilt_twist + twist_rate * delta * TWIST_SIGN, -70.0, 70.0)
	# Tumbar el móvil acerca la vista al picado; ladearlo o girarlo rodea el tablero.
	var want_pitch := clampf(_tilt_base_pitch + (_tilt_ref_elev - elev), Board3D.PITCH_MIN, Board3D.PITCH_MAX)
	var want_yaw := _tilt_base_yaw + clampf((roll - _tilt_ref_roll) * 1.2 * ROLL_SIGN, -40.0, 40.0) + _tilt_twist
	var k := 1.0 - exp(-delta * 9.0)
	_tilt_pitch = lerpf(_tilt_pitch, want_pitch, k)
	_tilt_yaw = lerpf(_tilt_yaw, want_yaw, k)
	if absf(_tilt_pitch - board.cam_pitch) > 0.02 or absf(_tilt_yaw - board.cam_yaw) > 0.02:
		board.set_view(_tilt_pitch, _tilt_yaw)


# ---------------------------------------------------------------- nombre de la pieza elegida
# Bajo el tablero, una pastilla con el nombre de la pieza elegida en su color (peón negro, alfil azul,
# caballo verde, torre marrón, dama rojo, rey morado), para no mover la pieza que no era pensando que se
# había tocado otra (Pablo, 21-12). Va superpuesta justo bajo el marco, sobre el aire que ya deja el
# encuadre: no reserva hueco en la pantalla ni tapa el reloj ni los botones, y el tablero no salta al
# aparecer o desaparecer. Con la jugada preparada enseña también el destino («Caballo g1 → f3»).

func _build_piece_label() -> void:
	_piece_pill = PanelContainer.new()
	_piece_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_piece_pill.visible = false
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 16)
	_piece_pill.add_child(row)
	_piece_dot = Panel.new()
	_piece_dot.custom_minimum_size = Vector2(26.0, 26.0)
	_piece_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_piece_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_piece_dot)
	_piece_label = Label.new()
	_piece_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_piece_label.add_theme_font_size_override("font_size", 44)
	if piece_font != null:
		_piece_label.add_theme_font_override("font", piece_font)
	row.add_child(_piece_label)
	add_child(_piece_pill)


## Qué pieza se enseña: la seleccionada en tu turno, la elegida para preparar o la de la jugada preparada.
func _sync_piece_label() -> void:
	if _piece_pill == null or board == null:
		return
	var sq := -1
	var type := 0
	var text := ""
	if board.selected >= 0 and board.chess.b[board.selected] != 0:
		sq = board.selected
	elif board.pre_selected >= 0 and board.chess.b[board.pre_selected] != 0:
		sq = board.pre_selected
	if sq >= 0:
		type = Chess.type_of(board.chess.b[sq])
		text = "%s · %s" % [_piece_name(type), Chess.sq_name(sq)]
	elif board.has_premove():
		type = _premove_type
		if type == 0 and board.chess.b[board.premove_from] != 0:
			type = Chess.type_of(board.chess.b[board.premove_from])
		if type != 0:
			text = "%s · %s → %s" % [_piece_name(type), Chess.sq_name(board.premove_from),
					Chess.sq_name(board.premove_to)]
	if text == "" or type == 0:
		_piece_pill.visible = false
		return
	var c := Premove.color_of(type)
	# Sobre la pastilla oscura, el negro del peón (y el marrón) no se leerían: se aclaran solo ahí.
	var ink := c
	if _piece_dark and ink.get_luminance() < 0.35:
		ink = ink.lerp(Color.WHITE, 0.55)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("151d36") if _piece_dark else Color.WHITE
	sb.bg_color.a = 0.96
	sb.set_corner_radius_all(36)
	sb.content_margin_left = 30.0
	sb.content_margin_right = 34.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 12.0
	sb.border_color = ink
	sb.set_border_width_all(4)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.4) if _piece_dark else Color(0.12, 0.2, 0.42, 0.25)
	sb.shadow_size = 16
	sb.shadow_offset = Vector2(0.0, 5.0)
	_piece_pill.add_theme_stylebox_override("panel", sb)
	var dot := StyleBoxFlat.new()
	dot.bg_color = ink
	dot.set_corner_radius_all(13)
	_piece_dot.add_theme_stylebox_override("panel", dot)
	_piece_label.text = text
	_piece_label.add_theme_color_override("font_color", ink)
	_piece_pill.visible = true
	_place_piece_label()


func _piece_name(type: int) -> String:
	var noun := Loc.t(Premove.noun_of(type))
	if noun == "":
		return noun
	return noun.substr(0, 1).to_upper() + noun.substr(1)


## Centrada bajo el marco del tablero. Si el encuadre no deja aire debajo, se queda pegada al borde
## inferior de la vista (que se sale del hueco del tablero hacia la tarjeta, sin llegar al reloj).
func _place_piece_label() -> void:
	if _piece_pill == null or not _piece_pill.visible:
		return
	_piece_pill.reset_size()
	var w := _piece_pill.get_combined_minimum_size()
	var y := board_bottom() + 8.0
	y = minf(y, size.y - w.y - 4.0)
	y = maxf(y, 0.0)
	_piece_pill.position = Vector2((size.x - w.x) * 0.5, y)
	_piece_pill.size = w


# ---------------------------------------------------------------- War Chess: botón «Blindar»
# Al seleccionar una pieza que puede blindarse aparece, flotando sobre ella, una pastilla con el escudo. Tocarla
# es la jugada (gasta el turno). No va en la barra de acciones (no cambia el diseño de la pantalla) ni en un
# toque doble sobre la pieza (blindarse sin querer costaría un turno).

## Texto del botón (lo pone la pantalla, en el idioma de la app).
var armor_text := "Blindar":
	set(value):
		armor_text = value
		if _armor_button != null:
			_armor_button.text = value
## Fuente del botón (la de la app); sin ella, la del tema.
var armor_font: Font:
	set(value):
		armor_font = value
		if _armor_button != null and value != null:
			_armor_button.add_theme_font_override("font", value)
var _armor_button: Button
var _armor_for := -1
var _armor_dark := false


func _build_armor_button() -> void:
	_armor_button = Button.new()
	_armor_button.text = armor_text
	_armor_button.visible = false
	_armor_button.focus_mode = Control.FOCUS_NONE
	_armor_button.icon = UiIcons.texture("shield")
	_armor_button.expand_icon = false
	_armor_button.add_theme_constant_override("icon_max_width", 58)
	_armor_button.add_theme_constant_override("h_separation", 14)
	_armor_button.add_theme_font_size_override("font_size", 40)
	_armor_button.custom_minimum_size = Vector2(0.0, 98.0)
	_armor_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_armor_button.pressed.connect(_on_armor_pressed)
	add_child(_armor_button)
	_style_armor_button(false)


func _style_armor_button(dark: bool) -> void:
	if _armor_button == null:
		return
	_armor_dark = dark
	var red := Color("e0453f") if not dark else Color("ff6a5f")
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = (Color("151d36") if dark else Color.WHITE)
		if state == "pressed":
			sb.bg_color = Color("3a1a1c") if dark else Color("ffe4e1")
		sb.bg_color.a = 0.97
		sb.set_corner_radius_all(49)
		sb.content_margin_left = 26.0
		sb.content_margin_right = 34.0
		sb.content_margin_top = 12.0
		sb.content_margin_bottom = 12.0
		sb.border_color = red
		sb.set_border_width_all(4)
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45) if dark else Color(0.3, 0.06, 0.06, 0.28)
		sb.shadow_size = 18
		sb.shadow_offset = Vector2(0.0, 6.0)
		_armor_button.add_theme_stylebox_override(state, sb)
	var fg := Color("edeff7") if dark else Color("1b2540")
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		_armor_button.add_theme_color_override(c, fg)
	for c: String in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
		_armor_button.add_theme_color_override(c, red)


## Enseña, coloca o esconde el botón según la pieza seleccionada.
func _sync_armor_button() -> void:
	if _armor_button == null:
		return
	var sq := board.selected
	var wanted := interactive and sq >= 0 and board.armor_option >= 0 and not _dragging \
			and not _promo_panel.visible and _touches.size() < 2 and not _multi
	if not wanted:
		if _armor_button.visible:
			_armor_button.visible = false
		_armor_for = -1
		return
	var cam := board.camera
	if cam == null or not cam.is_inside_tree():
		return
	_armor_button.reset_size()
	var w := _armor_button.get_combined_minimum_size()
	var at := _armor_place(sq, w)
	_armor_button.position = at
	_armor_button.pivot_offset = w * 0.5
	if _armor_for != sq:
		# Aparece con un pequeño salto, una vez por selección.
		_armor_for = sq
		_armor_button.visible = true
		_armor_button.scale = Vector2(0.7, 0.7)
		_armor_button.modulate.a = 0.0
		var tw := _armor_button.create_tween().set_parallel(true)
		tw.tween_property(_armor_button, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(_armor_button, "modulate:a", 1.0, 0.1)


## Sitio para el botón: encima de la pieza, debajo, a la derecha o a la izquierda; el primero que no tape ninguna
## casilla a la que pueda ir la pieza (ni la propia pieza) y, a ser posible, ninguna otra pieza. Si no, el que menos.
func _armor_place(sq: int, w: Vector2) -> Vector2:
	var cam := board.camera
	var h := board._piece_height(board.chess.b[sq] & 7)
	var head := view_to_local(cam.unproject_position(Board3D.sq_pos(sq) + Vector3(0.0, h + 0.2, 0.0)))
	var foot := view_to_local(cam.unproject_position(Board3D.sq_pos(sq)))
	var c := view_to_local(cam.unproject_position(Board3D.sq_pos(sq) + Vector3(0.0, h * 0.5, 0.0)))
	# Media casilla en pantalla (aproximada), para saber qué tapa un rectángulo.
	var half := view_to_local(cam.unproject_position(Board3D.sq_pos(sq) + Vector3(0.5, 0.0, 0.0))).distance_to(foot)
	var spots: Array[Vector2] = [
		Vector2(head.x - w.x * 0.5, head.y - w.y - 6.0),
		Vector2(foot.x - w.x * 0.5, foot.y + half + 10.0),
		Vector2(c.x + half + 10.0, c.y - w.y * 0.5),
		Vector2(c.x - half - 10.0 - w.x, c.y - w.y * 0.5),
	]
	# Lo que no debe tapar: la pieza y sus casillas de destino (peso 4) y, si se puede, otras piezas (peso 1).
	var avoid: Array[Vector2] = [foot]
	var weight: Array[int] = [4]
	for m in board._targets:
		avoid.append(view_to_local(cam.unproject_position(Board3D.sq_pos(Chess.move_to(m)))))
		weight.append(4)
	for o in 64:
		if o != sq and board.chess.b[o] != 0:
			avoid.append(view_to_local(cam.unproject_position(Board3D.sq_pos(o))))
			weight.append(1)
	var best := spots[0]
	var best_hits := 1 << 30
	var inside := Rect2(Vector2(8.0, 8.0), size - Vector2(16.0, 16.0))
	for spot in spots:
		if not inside.encloses(Rect2(spot, w)):
			continue
		var r := Rect2(spot, w).grow(half * 0.35)
		var hits := 0
		for i in avoid.size():
			if r.has_point(avoid[i]):
				hits += weight[i]
		if hits < best_hits:
			best_hits = hits
			best = spot
			if hits == 0:
				break
	best.x = clampf(best.x, 10.0, maxf(10.0, size.x - w.x - 10.0))
	best.y = clampf(best.y, 8.0, maxf(8.0, size.y - w.y - 8.0))
	return best


func _on_armor_pressed() -> void:
	var m := board.armor_option
	if not interactive or m < 0:
		return
	_armor_button.visible = false
	_armor_for = -1
	_commit(m, false)
