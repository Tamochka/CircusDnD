extends CanvasLayer
## Мини-игра «прикрутить вентиль»: жми стрелки по кругу (вверх → вправо →
## вниз → влево). Неверная клавиша — вентиль соскальзывает назад.
## Каждые TURN_EVERY верных нажатий проходит игровой ход: гоблины не ждут.

signal finished(success: bool)

const ORDER: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const NAMES := ["W / ↑", "D / →", "S / ↓", "A / ←"]
const NEEDED := 12
const TURN_EVERY := 4

var on_turn: Callable
var progress := 0
var _angle := 0.0
var _shown_angle := 0.0
var _canvas: Control
var _label: Label


func _ready() -> void:
	layer = 50
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_valve)
	add_child(_canvas)
	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_label.position.y -= 160
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 26)
	_label.add_theme_color_override("font_color", Color("f4dfbd"))
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_label)
	_update_label()


func _process(delta: float) -> void:
	_shown_angle = lerpf(_shown_angle, _angle, minf(1.0, delta * 14.0))
	_canvas.queue_redraw()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	get_viewport().set_input_as_handled()
	var key: int = event.physical_keycode
	if key == KEY_ESCAPE:
		_close(false)
		return
	var dir := Vector2i.ZERO
	match key:
		KEY_W, KEY_UP: dir = Vector2i.UP
		KEY_D, KEY_RIGHT: dir = Vector2i.RIGHT
		KEY_S, KEY_DOWN: dir = Vector2i.DOWN
		KEY_A, KEY_LEFT: dir = Vector2i.LEFT
		_: return
	if dir == ORDER[progress % 4]:
		progress += 1
		_angle += PI / 2
		if progress >= NEEDED:
			_close(true)
			return
		if progress % TURN_EVERY == 0 and on_turn.is_valid() and not on_turn.call():
			_close(false)
			return
	else:
		progress = maxi(0, progress - 2)
		_angle -= PI
	_update_label()


func _update_label() -> void:
	_label.text = "Крути вентиль: %s   (%d/%d)\nКаждые %d щелчка — ход гоблинов.  Esc — бросить" % [NAMES[progress % 4], progress, NEEDED, TURN_EVERY]


func _draw_valve() -> void:
	var c := _canvas.size / 2 - Vector2(0, 60)
	_canvas.draw_rect(Rect2(c + Vector2(-22, -260), Vector2(44, 520)), Color("#5b4a42"))
	GridBoard._draw_valve(_canvas, c, 130, _shown_angle)
	var hint: Vector2i = ORDER[progress % 4]
	_canvas.draw_circle(c + Vector2(hint) * 175, 16, Color("#e0b54f"))
	_canvas.draw_arc(c, 175, 0, TAU * progress / NEEDED, 48, Color("#7fc97f"), 8)


func _close(success: bool) -> void:
	set_process_input(false)
	finished.emit(success)
	queue_free()
