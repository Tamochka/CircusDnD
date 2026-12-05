extends Node2D
## Мини-игра «Колесо ножей» (пьяный снайпер).
## Прицел сам виляет по кругу (дрейф + дрожь), игрок только ловит момент:
## ЛКМ/Пробел — бросок. Нож летит, попадание считается в момент прилёта
## в координатах колеса: "clown", "board" или "miss". После каждого броска
## колесо ускоряется, прицел виляет сильнее. При cliffhanger — занавес.
##
## Спрайт колеса — цельная картинка (колесо + клоун) на белом фоне.
## Белый фон срезается, круг находится автоматически. Хитбокс клоуна:
## либо clown_mask (картинка того же размера, клоун непрозрачный),
## либо строится сам по цвету: всё, что не похоже на сектора колеса.

signal throw_resolved(index: int, result: String)
signal finished(results: Array)

const KNIFE := preload("res://assets/minigames/knife.png")
@export var wheel_texture: Texture2D = preload("res://assets/minigames/knife_wheel.png")
@export var clown_mask: Texture2D
@export var wheel_radius := 300.0  # радиус колеса на экране, px
@export var board_colors: PackedColorArray = [Color("a69d8a"), Color("2a2823")]
@export var knives := 3
## Скорость колеса (рад/с) до броска и после каждого броска.
@export var spin_speeds: PackedFloat32Array = [1.2, 4.5, 14.0, 26.0]
## Насколько далеко гуляет прицел (доля радиуса) и скорость его гуляния.
@export var sway_reach: PackedFloat32Array = [0.55, 0.7, 0.85, 0.95]
@export var sway_tempo: PackedFloat32Array = [0.8, 1.1, 1.5, 1.9]
@export var knife_flight_time := 0.28
@export var cliffhanger := true
@export var curtain_text := "Что же было дальше?..\nА мы вам не скажем."
## Куда после занавеса (клик/клавиша), если колесо — текущая сцена (финал).
@export_file("*.tscn") var then_path := "res://ui/main_menu.tscn"
## Финал игры: Огонёк стоит спиной к нам, два броска идут как обычно,
## а третий не случается. Огонёк вздрагивает, опускает руку; темнота сползает сверху вниз.
@export var finale := false
## Сколько секунд Огонёк «отказывается» перед затемнением и как долго оно идёт.
@export var refuse_time := 2.2
@export var finale_fall_time := 5.0

const STATE_AIM := 0
const STATE_FLYING := 1
const STATE_CURTAIN := 2
const STATE_DONE := 3
const STATE_REFUSE := 4
const CELL := 6  # размер ячейки маски клоуна, px исходника

var state := STATE_AIM
var angle := 0.0
var speed := 0.0
var stage := 0
var results: Array = []
var stuck: Array = []  # локальные точки ножей на колесе
var crosshair := Vector2.ZERO
var flight_t := 0.0
var flight_from := Vector2.ZERO
var flight_to := Vector2.ZERO
var curtain := 0.0
var ghosts: Array = []
var _time := 0.0
## Проявление из чёрного: мы «появляемся» перед клоуном после фокуса.
var _intro := 1.0
var _refuse_t := 0.0
## Куда прицел «уплывает», когда рука опускается.
var _refuse_from := Vector2.ZERO
var _phase := 0.0
var _noise := FastNoiseLite.new()
var _center := Vector2.ZERO
var _tex: Texture2D
var _src_radius := 1.0
var _mask := PackedByteArray()
var _mask_size := Vector2i.ZERO


func _ready() -> void:
	_noise.seed = randi()
	_noise.frequency = 0.9
	_phase = randf() * 100.0
	speed = spin_speeds[0]
	_build_wheel()
	_center = get_viewport_rect().size * 0.5
	crosshair = _center


func _build_wheel() -> void:
	var img := wheel_texture.get_image()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	# Рамка круга: строки/столбцы, где много не белых пикселей
	# (одиночные точки на фоне не считаются).
	var cols := PackedInt32Array(); cols.resize(img.get_width())
	var rows := PackedInt32Array(); rows.resize(img.get_height())
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b < 2.7 and c.a > 0.5:
				cols[x] += 1
				rows[y] += 1
	var rmin := Vector2i(_first_over(cols, 8), _first_over(rows, 8))
	var rmax := Vector2i(_last_over(cols, 8), _last_over(rows, 8))
	var rect := Rect2i(rmin, rmax - rmin + Vector2i.ONE)
	img = img.get_region(rect)
	var mask_img: Image = null
	if clown_mask:
		mask_img = clown_mask.get_image()
		if mask_img.is_compressed():
			mask_img.decompress()
		mask_img = mask_img.get_region(rect)
	var size := img.get_size()
	var center := Vector2(size) * 0.5
	_src_radius = minf(size.x, size.y) * 0.5
	# Срезаем всё вне круга.
	for y in size.y:
		for x in size.x:
			if Vector2(x + 0.5, y + 0.5).distance_to(center) > _src_radius:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	_tex = ImageTexture.create_from_image(img)
	_build_mask(img, mask_img)


func _first_over(a: PackedInt32Array, n: int) -> int:
	for i in a.size():
		if a[i] > n:
			return i
	return 0


func _last_over(a: PackedInt32Array, n: int) -> int:
	for i in range(a.size() - 1, -1, -1):
		if a[i] > n:
			return i
	return a.size() - 1


func _build_mask(img: Image, mask_img: Image) -> void:
	var size := img.get_size()
	_mask_size = Vector2i(ceili(size.x / float(CELL)), ceili(size.y / float(CELL)))
	var raw := PackedByteArray()
	raw.resize(_mask_size.x * _mask_size.y)
	var center := Vector2(size) * 0.5
	for cy in _mask_size.y:
		for cx in _mask_size.x:
			var hits := 0
			var total := 0
			for y in range(cy * CELL, mini(cy * CELL + CELL, size.y), 2):
				for x in range(cx * CELL, mini(cx * CELL + CELL, size.x), 2):
					total += 1
					if mask_img:
						if mask_img.get_pixel(x, y).a > 0.5:
							hits += 1
					elif _is_clown_color(img.get_pixel(x, y)) \
							and Vector2(x, y).distance_to(center) < _src_radius * 0.93:
						hits += 1
			raw[cy * _mask_size.x + cx] = 1 if total > 0 and hits * 3 >= total else 0
	if mask_img:
		_mask = raw
		return
	# Открытие (сузить, расширить) убирает тонкие линии между секторами,
	# затем закрытие склеивает контуры и тёмные волосы клоуна.
	_mask = _dilate(_erode(raw))
	_mask = _erode(_erode(_dilate(_dilate(_mask))))


func _is_clown_color(c: Color) -> bool:
	if c.a < 0.5:
		return false
	if c.get_luminance() < 0.08:
		return false  # чёрные линии: и у колеса, и у клоуна — решит закрытие
	for b in board_colors:
		if absf(c.r - b.r) + absf(c.g - b.g) + absf(c.b - b.b) < 0.12:
			return false
	return true


func _dilate(m: PackedByteArray) -> PackedByteArray:
	return _morph(m, true)


func _erode(m: PackedByteArray) -> PackedByteArray:
	return _morph(m, false)


func _morph(m: PackedByteArray, grow: bool) -> PackedByteArray:
	var out := m.duplicate()
	var w := _mask_size.x
	var h := _mask_size.y
	for y in h:
		for x in w:
			var v := m[y * w + x]
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = Vector2i(x, y) + d
				var nv := 0 if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h else m[n.y * w + n.x]
				v = maxi(v, nv) if grow else mini(v, nv)
			out[y * w + x] = v
	return out


func _process(delta: float) -> void:
	_time += delta
	_intro = maxf(0.0, _intro - delta / 1.1)
	_center = get_viewport_rect().size * 0.5
	var target_speed: float = spin_speeds[mini(stage, spin_speeds.size() - 1)]
	speed = lerpf(speed, target_speed, 1.0 - exp(-3.0 * delta))
	angle = wrapf(angle + speed * delta, 0.0, TAU)
	ghosts.push_front(angle)
	ghosts.resize(mini(ghosts.size(), 8))
	if state == STATE_AIM:
		_phase += delta * sway_tempo[mini(stage, sway_tempo.size() - 1)]
		crosshair = _center + sway_offset(_phase, _time)

	match state:
		STATE_FLYING:
			flight_t += delta / knife_flight_time
			if flight_t >= 1.0:
				_resolve_throw()
		STATE_REFUSE:
			_refuse_t += delta
			if _refuse_t >= refuse_time:
				state = STATE_CURTAIN
		STATE_CURTAIN:
			curtain = minf(1.0, curtain + delta * (1.0 / finale_fall_time if finale else 0.9))
			if curtain >= 1.0:
				state = STATE_DONE
				finished.emit(results)
	queue_redraw()


## Пьяное виляние: несоизмеримые синусы (не повторяется) + дрожь рук.
func sway_offset(p: float, t: float) -> Vector2:
	var reach: float = sway_reach[mini(stage, sway_reach.size() - 1)] * wheel_radius
	var drift := Vector2(
		sin(p * 1.3) * 0.65 + sin(p * 2.9 + 1.0) * 0.35,
		sin(p * 1.7 + 0.4) * 0.6 + cos(p * 3.3) * 0.4)
	var jitter := Vector2(_noise.get_noise_1d(t * 40.0), _noise.get_noise_1d(t * 40.0 + 500.0))
	return drift * reach + jitter * (10.0 + stage * 8.0)


func _unhandled_input(event: InputEvent) -> void:
	if state == STATE_DONE and get_tree().current_scene == self and not then_path.is_empty():
		var go: bool = (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed and not event.echo)
		if go:
			get_viewport().set_input_as_handled()
			get_tree().change_scene_to_file(then_path)
		return
	if state != STATE_AIM or _intro > 0.3:
		return
	var fire: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
		or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE)
	# Финал: два броска как обычно, третий — не случается.
	if fire and finale and results.size() >= knives - 1:
		refuse()
	elif fire:
		throw_at(crosshair)


## Финал: бросок не случается — Огонёк вздрагивает и опускает руку.
func refuse() -> void:
	if state != STATE_AIM:
		return
	state = STATE_REFUSE
	_refuse_t = 0.0
	_refuse_from = crosshair


func throw_at(point: Vector2) -> void:
	if state != STATE_AIM or results.size() >= knives:
		return
	state = STATE_FLYING
	flight_t = 0.0
	flight_from = Vector2(_center.x, get_viewport_rect().size.y + 40.0)
	flight_to = point


func _resolve_throw() -> void:
	var local := to_wheel_local(flight_to)
	var result := classify_local(local)
	results.append(result)
	if result != "miss":
		stuck.append(local)
	throw_resolved.emit(results.size() - 1, result)
	stage += 1
	if results.size() >= knives:
		state = STATE_CURTAIN
	elif cliffhanger and results.size() == knives - 1:
		# Перед последним броском колесо разгоняется до смаза — и занавес.
		stage += 1
		state = STATE_CURTAIN
	else:
		state = STATE_AIM


func to_wheel_local(world: Vector2) -> Vector2:
	return (world - _center).rotated(-angle)


func classify_local(local: Vector2) -> String:
	if local.length() > wheel_radius:
		return "miss"
	var src := local / wheel_radius * _src_radius + Vector2(_mask_size * CELL) * 0.5
	var cell := Vector2i((src / CELL).floor())
	if cell.x >= 0 and cell.y >= 0 and cell.x < _mask_size.x and cell.y < _mask_size.y:
		if _mask[cell.y * _mask_size.x + cell.x] == 1:
			return "clown"
	return "board"


func _draw() -> void:
	var blur := clampf((speed - 6.0) / 12.0, 0.0, 1.0)
	var ghost_count := int(round(blur * ghosts.size()))
	for i in range(ghost_count, 0, -1):
		_draw_wheel(ghosts[mini(i, ghosts.size() - 1)], 0.18)
	_draw_wheel(angle, 1.0 - blur * 0.5)

	if state == STATE_FLYING:
		var p := flight_from.lerp(flight_to, ease(flight_t, 0.6))
		_draw_knife(p, (flight_to - flight_from).angle() + PI * 0.5, 1.0)

	if state == STATE_REFUSE:
		# Прицел дрожит и сползает вниз, гаснет — рука опускается.
		var k := clampf(_refuse_t / 1.2, 0.0, 1.0)
		var shake := Vector2(sin(_time * 47.0), cos(_time * 39.0)) * 6.0 * (1.0 - k)
		var pos := _refuse_from + Vector2(0, 220.0 * ease(k, 2.2)) + shake
		var fade := Color(1, 0.2, 0.2, 1.0 - k)
		draw_arc(pos, 18.0, 0.0, TAU, 32, fade, 3.0)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(pos + d * 8.0, pos + d * 26.0, fade, 3.0)

	if state == STATE_AIM:
		var c := Color(1, 0.2, 0.2)
		draw_arc(crosshair, 18.0, 0.0, TAU, 32, c, 3.0)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(crosshair + d * 8.0, crosshair + d * 26.0, c, 3.0)

	var vp := get_viewport_rect().size
	for i in knives:
		_draw_knife(Vector2(40 + i * 34, vp.y - 50), 0.0, 0.25 if i < results.size() else 1.0)
	if finale:
		_draw_finale_fall(vp)
		_draw_intro_fade()
		return

	if curtain > 0.0:
		var w := vp.x * 0.5 * curtain
		var red := Color(0.45, 0.03, 0.06)
		draw_rect(Rect2(0, 0, w, vp.y), red)
		draw_rect(Rect2(vp.x - w, 0, w, vp.y), red)
		if curtain >= 1.0 and curtain_text != "":
			var lines := curtain_text.split("\n")
			for i in lines.size():
				draw_string(ThemeDB.fallback_font, Vector2(0, vp.y * 0.5 + i * 40), lines[i], HORIZONTAL_ALIGNMENT_CENTER, vp.x, 32)
	_draw_intro_fade()


## Темнота опускается сверху вниз мягким краем; в конце — титр.
func _draw_finale_fall(vp: Vector2) -> void:
	if curtain <= 0.0:
		return
	var soft := 220.0
	var edge := lerpf(-soft, vp.y + soft, ease(curtain, -1.6))
	var dark := Color(0.02, 0.005, 0.01, 1.0)
	var clear := Color(dark, 0.0)
	if edge - soft > 0.0:
		draw_rect(Rect2(0, 0, vp.x, edge - soft), dark)
	var top := edge - soft
	draw_polygon(PackedVector2Array([Vector2(0, top), Vector2(vp.x, top), Vector2(vp.x, edge), Vector2(0, edge)]),
		PackedColorArray([dark, dark, clear, clear]))
	if curtain >= 1.0 and curtain_text != "":
		var lines := curtain_text.split("\n")
		for i in lines.size():
			draw_string(ThemeDB.fallback_font, Vector2(0, vp.y * 0.5 + i * 40), lines[i], HORIZONTAL_ALIGNMENT_CENTER, vp.x, 32, Color(0.95, 0.9, 0.82))


func _draw_intro_fade() -> void:
	if _intro > 0.0:
		draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0, 0, 0, ease(_intro, 0.6)))


func _draw_wheel(a: float, alpha: float) -> void:
	draw_set_transform(_center, a, Vector2.ONE)
	var d := wheel_radius * 2.0
	draw_texture_rect(_tex, Rect2(-d * 0.5, -d * 0.5, d, d), false, Color(1, 1, 1, alpha))
	for p in stuck:
		_draw_knife(p, p.angle() + PI * 0.5, alpha, Transform2D(a, _center))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_knife(pos: Vector2, rot: float, alpha: float, base := Transform2D.IDENTITY) -> void:
	# Нарисованный нож: остриё вверх, как раньше у полигона (кончик на -22).
	draw_set_transform_matrix(base * Transform2D(rot, pos))
	var h := 46.0
	var w := h * KNIFE.get_width() / float(KNIFE.get_height())
	draw_texture_rect(KNIFE, Rect2(-w * 0.5, -24.0, w, h), false, Color(1, 1, 1, alpha))
	draw_set_transform_matrix(base)
