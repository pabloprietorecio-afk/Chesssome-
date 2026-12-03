class_name OsoSplash
extends Control
## Sello de OsoStudio al arrancar: el oso (anillo naranja y dos orejas) cae con un rebote y escribe «so» y «Studio»
## a su derecha. Dibujado con código: las letras son contornos de Poppins Bold (SIL OFL 1.1, ver fonts/LEEME.md)
## que Godot rasteriza como SVG, así que no lleva vídeo ni sonido. Dura ~2,3 s; un toque la salta.
## Va delante de la intro del caballo (demo.gd, _play_intro). Pruebas: tests/test_intro_oso.gd.

signal finished
## Empieza a irse (se funde): lo que venga después tiene que estar ya debajo, o durante el fundido se ve lo que haya
## detrás (Pablo, 3 dic: asomaba el inicio entre el sello y la intro del caballo).
signal leaving

const BG := Color("faf9f7")
const ORANGE := "#F0832A"
const NAVY := "#0B1F42"
## Ancho del sello respecto a la pantalla.
const WIDTH_FRAC := 0.78
const HOLD := 0.65
const FADE := 0.35

var _stage: Control
var _bear: TextureRect
var _ears: Array[TextureRect] = []
var _letters: Array[TextureRect] = []
var _scale := 1.0
var _done := false
var _tween: Tween


static func _svg(inner: String) -> String:
	var v := OsoSplashData.VIEW
	return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="%d %d %d %d" width="%d" height="%d">%s</svg>' % [
		v.position.x, v.position.y, v.size.x, v.size.y, v.size.x, v.size.y, inner]


func _tex(inner: String) -> TextureRect:
	var img := Image.new()
	var err := img.load_svg_from_string(_svg(inner), _scale)
	var tr := TextureRect.new()
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if err == OK:
		tr.texture = ImageTexture.create_from_image(img)
	tr.size = OsoSplashData.VIEW.size * _scale
	return tr


func _letter(x: float, d: String, color: String) -> String:
	return '<path transform="translate(%s 0) scale(1 -1)" d="%s" fill="%s"/>' % [x, d, color]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = BG
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var vp := get_viewport_rect().size
	var w := maxf(vp.x, 1.0) * WIDTH_FRAC
	_scale = w / OsoSplashData.VIEW.size.x
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.size = OsoSplashData.VIEW.size * _scale
	_stage.position = ((vp - _stage.size) * 0.5).round()
	add_child(_stage)
	var c := OsoSplashData.CENTER
	var ring := '<circle cx="%s" cy="%s" r="%s" fill="none" stroke="%s" stroke-width="%s"/>' % [
		c.x, c.y, OsoSplashData.RADIUS, ORANGE, OsoSplashData.STROKE]
	_bear = _tex(ring)
	_stage.add_child(_bear)
	var origin := (c - OsoSplashData.VIEW.position) * _scale
	for sx in [-1.0, 1.0]:
		var ear := _tex('<circle cx="%s" cy="%s" r="%s" fill="%s"/>' % [
			c.x + sx * OsoSplashData.EAR_DX, c.y - OsoSplashData.EAR_DY, OsoSplashData.EAR_R, ORANGE])
		ear.pivot_offset = (Vector2(c.x + sx * OsoSplashData.EAR_DX, c.y - OsoSplashData.EAR_DY) - OsoSplashData.VIEW.position) * _scale
		_stage.add_child(ear)
		_ears.append(ear)
	_bear.pivot_offset = origin
	for item in OsoSplashData.SO:
		_add_letter(item, ORANGE)
	for item in OsoSplashData.STUDIO:
		_add_letter(item, NAVY)
	_play()


func _add_letter(item: Array, color: String) -> void:
	var t := _tex(_letter(item[0], item[1], color))
	_stage.add_child(t)
	_letters.append(t)


func _play() -> void:
	# Con «reducir animaciones» del sistema no hay movimiento: se ve el sello entero un momento.
	_bear.modulate.a = 0.0
	_bear.scale = Vector2(0.5, 0.5)
	var drop := -_stage.size.y * 0.7
	_bear.position.y = drop
	for e in _ears:
		e.scale = Vector2.ZERO
	var shift := 90.0 * _scale
	for l in _letters:
		l.modulate.a = 0.0
		l.position.x = -shift
	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_bear, "modulate:a", 1.0, 0.3)
	_tween.tween_property(_bear, "position:y", 0.0, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_bear, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for e in _ears:
		_tween.tween_property(e, "scale", Vector2.ONE, 0.45).set_delay(0.38).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in _letters.size():
		var l := _letters[i]
		var at := 0.62 + i * 0.06
		_tween.tween_property(l, "modulate:a", 1.0, 0.3).set_delay(at)
		_tween.tween_property(l, "position:x", 0.0, 0.5).set_delay(at).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var end := 0.62 + _letters.size() * 0.06 + 0.5 + HOLD
	var closing := create_tween()
	closing.tween_interval(end)
	closing.tween_callback(_leave)


func _gui_input(event: InputEvent) -> void:
	if _done:
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		_leave()


func _leave() -> void:
	if _done:
		return
	_done = true
	leaving.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, FADE)
	tw.tween_callback(_end)


## Cierra al instante (la usan las pruebas).
func skip_now() -> void:
	_done = true
	_end()


func _end() -> void:
	finished.emit()
	queue_free()
