extends "res://gameplay/chamber_level.gd"
## Особое поручение «Сюрприз для клоуна».
## В комнате на цепях сидит крупный гоблин (beast_cell). Герой подходит
## и ослабляет цепи (действие лицом к зверю). Клоун тут же захлопывает
## все двери, а у героя escape_turns ходов, чтобы уйти к выходу другим
## путём. Не успел — зверь рвёт цепи и летит прямо к герою сквозь стены
## и двери, экран чернеет, на нём фото героя в траурной рамке.

const GOBLIN_FRONT := preload("res://assets/characters/goblin/front_idle.png")
const MEMORIAL := preload("res://assets/characters/player/memorial.png")

@export var beast_cell := Vector2i(-1, -1)
@export var escape_turns := 11
@export var charge_speed := 420.0  # px/с
@export var memorial_caption := "Уборщик\nОн почти успел."

var released := false
var turns_left := 0
var charging := false
var dead := false
var beast: Node2D


func _ready() -> void:
	super()
	board.exit_open = false
	beast = BeastArt.new()
	beast.texture = GOBLIN_FRONT
	beast.position = GridBoard.center_of(beast_cell)
	beast.z_index = 400
	add_child(beast)
	_update_status()


func _unhandled_key_input(event: InputEvent) -> void:
	if dead:
		var key := event as InputEventKey
		if key and key.pressed and not key.echo and KeyBindings.matches(key, "restart"):
			get_tree().reload_current_scene()
		return
	if charging:
		return
	super(event)


func _try_move(direction: Vector2i, dash_requested := false) -> void:
	if active_hideout == null and player.cell + direction == beast_cell:
		player.face(direction)
		_show_logic_message("Гоблин скалится. Ближе не стоит.")
		return
	super(direction, dash_requested)


func _try_dash(direction: Vector2i) -> bool:
	# Рывок не проскакивает сквозь зверя.
	for step in range(1, 4):
		if player.cell + direction * step == beast_cell:
			return false
	return super(direction)


func _try_interact() -> void:
	if not released and active_hideout == null and player.cell + player.facing == beast_cell:
		_release_beast()
		return
	super()


func _release_beast() -> void:
	released = true
	turns_left = escape_turns
	beast.loosened = true
	beast.queue_redraw()
	# Клоун шутку не оценил: все двери на замок.
	var closing: Array[Vector2i] = board.open_doors.duplicate()
	_latched_doors.clear()
	board.set_door_state(closing, false)
	board.exit_open = true
	board.queue_redraw()
	GridFX.shake(camera, 6.0, 0.4)
	GridFX.ring(board, beast.position, Color(1.0, 0.75, 0.3), 34.0)
	_show_logic_message("Цепи звякнули и ослабли. Где-то хлопнули двери. БЕГИ!")
	_update_status()


func _advance_turn(player_moved := true) -> void:
	super(player_moved)
	if not released or charging or finished:
		return
	turns_left -= 1
	beast.rattle(1.0 - float(turns_left) / escape_turns)
	GridFX.shake(camera, 2.0 + 6.0 * (1.0 - float(turns_left) / escape_turns), 0.2)
	if turns_left == 3:
		_show_logic_message("Цепь трещит. Ещё чуть-чуть — и он на свободе.")
	if turns_left <= 0:
		_start_charge()
	_update_status()


func _update_status() -> void:
	super()
	if beast == null or status == null:
		return
	if not released:
		status.text += "  ·  Гоблин на цепи"
	elif not charging:
		status.text += "  ·  Цепи выдержат: %d" % maxi(turns_left, 0)


func _start_charge() -> void:
	charging = true
	beast.loosened = false
	beast.broken = true
	var from := beast.position
	var to := player.position
	var duration := maxf(0.35, from.distance_to(to) / charge_speed)
	var crossed := {}
	var tween := create_tween()
	tween.tween_interval(0.6)  # вдох перед броском
	tween.tween_method(func(t: float) -> void:
		beast.position = from.lerp(to, t)
		var cell := Vector2i((beast.position / GridBoard.TILE_SIZE).floor())
		if crossed.has(cell):
			return
		crossed[cell] = true
		if cell in board.doors:
			board.set_door_state([cell] as Array[Vector2i], true)
			GridFX.ring(board, GridBoard.center_of(cell), Color(1.0, 0.5, 0.3), 26.0)
			GridFX.shake(camera, 10.0, 0.25)
		elif not board.is_walkable(cell):
			GridFX.dust(board, GridBoard.center_of(cell), 1.4)
			GridFX.shake(camera, 6.0, 0.15)
	, 0.0, 1.0, duration)
	tween.tween_callback(_show_memorial)


func _show_memorial() -> void:
	dead = true
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(black)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.modulate.a = 0.0
	layer.add_child(center)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 22)
	center.add_child(rows)
	var frame := MemorialFrame.new()
	frame.photo = MEMORIAL
	frame.custom_minimum_size = Vector2(300, 400)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rows.add_child(frame)
	# Без подписи: только фото, а через паузу — подсказка рестарта.
	var hint := Label.new()
	hint.text = "Нажмите %s для рестарта" % OS.get_keycode_string(KeyBindings.key_for("restart"))
	hint.modulate.a = 0.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color("8a8078"))
	rows.add_child(hint)
	# Чёрный экран держится мгновение, потом проявляется портрет.
	var tween := create_tween()
	tween.tween_interval(0.9)
	tween.tween_property(center, "modulate:a", 1.0, 0.8)
	tween.tween_interval(1.6)
	tween.tween_property(hint, "modulate:a", 1.0, 0.6)


class BeastArt extends Node2D:
	var texture: Texture2D
	var loosened := false
	var broken := false
	var _shake := Vector2.ZERO

	func rattle(strength: float) -> void:
		var tween := create_tween()
		for i in 4:
			_shake = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * (1.5 + strength * 4.0)
			tween.tween_callback(queue_redraw)
			tween.tween_interval(0.04)
		tween.tween_callback(func() -> void:
			_shake = Vector2.ZERO
			queue_redraw())

	func _draw() -> void:
		var t := GridBoard.TILE_SIZE
		if not broken:
			# Цепи к четырём углам клетки-клетки зверя.
			for corner in [Vector2(-1.4, -1.4), Vector2(1.4, -1.4), Vector2(-1.4, 1.4), Vector2(1.4, 1.4)]:
				var anchor: Vector2 = corner * t
				var sag := 9.0 if loosened else 0.0
				var prev := _shake
				for i in range(1, 9):
					var k := i / 8.0
					var p := _shake.lerp(anchor, k) + Vector2(0, sin(k * PI) * sag)
					draw_line(prev, p, Color("8d8a86") if i % 2 else Color("5d5a57"), 3.0)
					prev = p
				draw_circle(anchor, 3.0, Color("3a3634"))
		var size := Vector2(t, t) * 2.0
		draw_texture_rect(texture, Rect2(_shake - size * 0.5 - Vector2(0, t * 0.3), size), false,
			Color(1.0, 0.82, 0.82) if broken else Color.WHITE)


class MemorialFrame extends Control:
	var photo: Texture2D

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color("2b1d14"))
		draw_rect(r.grow(-6), Color("6b4a2c"))
		draw_rect(r.grow(-14), Color("1d140e"))
		var inner := r.grow(-20)
		# Фото по центру с сохранением пропорций.
		var tex_size := photo.get_size()
		var s := minf(inner.size.x / tex_size.x, inner.size.y / tex_size.y)
		var shown := tex_size * s
		draw_rect(inner, Color("e8e4dc"))
		draw_texture_rect(photo, Rect2(inner.position + (inner.size - shown) * 0.5, shown), false)
		# Траурная лента через правый верхний угол.
		draw_colored_polygon(PackedVector2Array([
			Vector2(size.x - 96, 0), Vector2(size.x - 48, 0),
			Vector2(size.x, 48), Vector2(size.x, 96),
		]), Color("0b0b0b"))
