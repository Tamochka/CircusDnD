class_name DialoguePanel
extends Control

const KeyBindings = preload("res://gameplay/input_bindings.gd")

signal closed
## Игрок выбрал вариант ответа (индекс среди показанных).
signal choice_made(index: int)

## Вызывается при выборе: (index) -> Array[Dictionary] — реплики, которые идут дальше.
## Если не задан, выбор просто закрывает список и продолжает текущие реплики.
var choice_handler: Callable
var _choices_box: VBoxContainer
var _choice_buttons: Array[Button] = []

var _lines: Array[Dictionary] = []
var _line_index := 0
var _portrait_crop: Rect2
static var _used_rect_cache: Dictionary = {}
var _default_portrait: Texture2D
var _shadow_portrait_texture: Texture2D
var _entrance_reveal_pending := false
var _transition_tween: Tween
var _is_transitioning := false
var _type_tween: Tween

## Задник комнаты собеседника: появляется на весь экран, пока идёт разговор.
## Выбирается по первому говорящему, у которого есть комната (герой не в счёт).
const BACKDROPS := {
	"doll": "res://assets/backdrops/doll_room.png",
	"clown": "res://assets/backdrops/clown_closet.png",
	"beppi": "res://assets/backdrops/clown_closet.png",
	"magician": "res://assets/backdrops/magician_room.png",
}
const BACKDROP_FADE := 0.3
## Выключить, если у сцены свой фон (пролог).
var use_backdrops := true
var _backdrop: TextureRect
var _backdrop_tween: Tween

const TYPE_SECONDS_PER_CHAR := 0.022
const TYPE_MAX_DURATION := 1.8

const OPEN_DURATION := 0.38
const SETTLE_DURATION := 0.14
const PORTRAIT_ENTRY_DURATION := 0.3
const CLOSE_DURATION := 0.28
const ENTRY_DISTANCE := 48.0
const PORTRAIT_ENTRY_RATIO := 0.32

@onready var _box: Control = $Box
@onready var _portrait_frame: Control = %PortraitFrame
@onready var _portrait_clip: Control = %PortraitClip
@onready var _portrait: Sprite2D = %Portrait
@onready var _shadow_portrait: Sprite2D = %ShadowPortrait
@onready var _speaker: Label = %Speaker
@onready var _line: Label = %Line
@onready var _next: Button = %Next


func _ready() -> void:
	_backdrop = TextureRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.hide()
	add_child(_backdrop)
	move_child(_backdrop, 0)
	_choices_box = VBoxContainer.new()
	_choices_box.add_theme_constant_override("separation", 4)
	_next.get_parent().add_child(_choices_box)
	_next.get_parent().move_child(_choices_box, _next.get_index())
	_choices_box.hide()
	_next.pressed.connect(_advance)
	_portrait_frame.resized.connect(_fit_portrait)
	_portrait_frame.clip_contents = true


func open_dialogue(
	lines: Array[Dictionary],
	portrait_texture: Texture2D = null,
	portrait_rotation_degrees := 0.0,
	portrait_crop := Rect2(0.0, 0.0, 1.0, 0.55),
	shadow_portrait_texture: Texture2D = null
) -> void:
	if lines.is_empty():
		return
	_lines = lines
	_line_index = 0
	_portrait_crop = portrait_crop
	_default_portrait = portrait_texture
	_shadow_portrait_texture = shadow_portrait_texture
	_entrance_reveal_pending = _shadow_portrait_texture != null
	_portrait.rotation_degrees = portrait_rotation_degrees
	_shadow_portrait.rotation_degrees = portrait_rotation_degrees
	_shadow_portrait.texture = _shadow_portrait_texture
	_shadow_portrait.visible = _entrance_reveal_pending
	_shadow_portrait.modulate = Color.WHITE
	_show_line()
	show()
	_show_backdrop(_backdrop_for(lines))
	_fit_portrait()
	call_deferred("_play_open_animation")


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if _is_transitioning:
		return
	if _choices_box.visible:
		get_viewport().set_input_as_handled()
		var focused := _choice_buttons.find(get_viewport().gui_get_focus_owner())
		if KeyBindings.matches(key, "move_up") or key.physical_keycode == KEY_UP:
			_focus_choice(focused - 1)
		elif KeyBindings.matches(key, "move_down") or key.physical_keycode == KEY_DOWN:
			_focus_choice(focused + 1)
		elif KeyBindings.matches(key, "interact") or key.physical_keycode == KEY_ENTER:
			_pick_choice(maxi(focused, 0))
		elif key.physical_keycode >= KEY_1 and key.physical_keycode <= KEY_9:
			_pick_choice(key.physical_keycode - KEY_1)
		return
	if key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()
	elif KeyBindings.matches(key, "interact"):
		get_viewport().set_input_as_handled()
		_advance()


func _advance() -> void:
	if _is_transitioning:
		return
	# First press while the line is still typing just reveals it completely.
	if _is_typing():
		_type_tween.kill()
		_line.visible_ratio = 1.0
		_show_choices_if_any()
		return
	if _line_index < _lines.size() and _lines[_line_index].has("choices"):
		_show_choices_if_any()
		return
	if _entrance_reveal_pending:
		_is_transitioning = true
		await _play_shadow_reveal()
		_line_index += 1
		if _line_index < _lines.size():
			_show_line()
		_is_transitioning = false
		if _line_index >= _lines.size():
			_close()
		return
	_line_index += 1
	if _line_index < _lines.size():
		_show_line()
	else:
		_close()


func _close() -> void:
	if _is_transitioning:
		return
	_is_transitioning = true
	if _transition_tween != null:
		_transition_tween.kill()
	var box_rest := _box.position
	var portrait_rest := _portrait_frame.position
	var portrait_offset := maxf(_portrait_frame.size.x * PORTRAIT_ENTRY_RATIO, 120.0)
	_transition_tween = create_tween().set_parallel(true)
	_transition_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_transition_tween.tween_property(_box, "position", box_rest + Vector2(0.0, _box.size.y + ENTRY_DISTANCE), CLOSE_DURATION)
	_transition_tween.tween_property(_portrait_frame, "position", portrait_rest + Vector2(portrait_offset, 0.0), CLOSE_DURATION)
	_transition_tween.tween_property(_portrait_frame, "modulate:a", 0.0, CLOSE_DURATION * 0.75)
	_fade_backdrop(0.0, CLOSE_DURATION)
	await _transition_tween.finished
	hide()
	_backdrop.hide()
	_box.position = box_rest
	_portrait_frame.position = portrait_rest
	_portrait_frame.modulate.a = 1.0
	_transition_tween = null
	_is_transitioning = false
	choice_handler = Callable()
	closed.emit()


static func _backdrop_for(lines: Array[Dictionary]) -> String:
	# Хозяин сцены — первый, кто говорит, кроме героя (у Дракона комнаты нет).
	for line in lines:
		var id := str(line.get("speaker_id", ""))
		if id == "hero" or id.is_empty():
			continue
		return BACKDROPS.get(id, "")
	return ""


func _show_backdrop(path: String) -> void:
	if not use_backdrops or path.is_empty():
		_backdrop.hide()
		return
	var texture := load(path) as Texture2D
	if texture == null:
		_backdrop.hide()
		return
	_backdrop.texture = texture
	_backdrop.modulate.a = 0.0
	_backdrop.show()
	_fade_backdrop(1.0, BACKDROP_FADE)


func _fade_backdrop(alpha: float, duration: float) -> void:
	if _backdrop_tween != null and _backdrop_tween.is_valid():
		_backdrop_tween.kill()
	if not _backdrop.visible:
		return
	_backdrop_tween = create_tween()
	_backdrop_tween.tween_property(_backdrop, "modulate:a", alpha, duration)


func _play_open_animation() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree() or not visible:
		return
	_is_transitioning = true
	if _transition_tween != null:
		_transition_tween.kill()
	var box_rest := _box.position
	var portrait_rest := _portrait_frame.position
	var portrait_offset := maxf(_portrait_frame.size.x * PORTRAIT_ENTRY_RATIO, 120.0)
	_box.position = box_rest + Vector2(0.0, _box.size.y + ENTRY_DISTANCE)
	_portrait_frame.position = portrait_rest + Vector2(portrait_offset, 0.0)
	_portrait_frame.modulate.a = 0.0
	_transition_tween = create_tween().set_parallel(true)
	_transition_tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_transition_tween.tween_property(_box, "position", box_rest + Vector2(0.0, -14.0), OPEN_DURATION)
	_transition_tween.tween_property(_portrait_frame, "position", portrait_rest + Vector2(-10.0, 0.0), PORTRAIT_ENTRY_DURATION)
	_transition_tween.tween_property(_portrait_frame, "modulate:a", 1.0, PORTRAIT_ENTRY_DURATION * 0.8)
	_transition_tween.set_parallel(false)
	_transition_tween.tween_property(_box, "position", box_rest, SETTLE_DURATION)
	_transition_tween.parallel().tween_property(_portrait_frame, "position", portrait_rest, SETTLE_DURATION)
	await _transition_tween.finished
	_transition_tween = null
	_is_transitioning = false


func _play_shadow_reveal() -> void:
	_portrait.modulate.a = 0.0
	_shadow_portrait.visible = true
	_shadow_portrait.modulate.a = 1.0
	var shadow_rest := _shadow_portrait.position
	var shadow_scale := _shadow_portrait.scale
	_shadow_portrait.position = shadow_rest + Vector2(34.0, 10.0)
	_shadow_portrait.scale = shadow_scale * 0.82
	_transition_tween = create_tween().set_parallel(true)
	_transition_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_transition_tween.tween_property(_shadow_portrait, "position", shadow_rest - Vector2(22.0, 2.0), 0.62)
	_transition_tween.tween_property(_shadow_portrait, "scale", shadow_scale * 1.04, 0.62)
	_transition_tween.tween_property(_shadow_portrait, "modulate:a", 0.0, 0.62)
	_transition_tween.tween_property(_portrait, "modulate:a", 1.0, 0.48).set_delay(0.12)
	await _transition_tween.finished
	_shadow_portrait.visible = false
	_shadow_portrait.modulate.a = 1.0
	_portrait.modulate.a = 1.0
	_entrance_reveal_pending = false
	_transition_tween = null


func _show_line() -> void:
	var data := _lines[_line_index]
	_speaker.text = data.get("speaker_name", data.get("speaker_id", ""))
	_line.text = data.get("text", "")
	_start_typing()
	var line_portrait := data.get("portrait", _default_portrait) as Texture2D
	_portrait.texture = line_portrait
	_portrait_frame.visible = line_portrait != null
	_portrait.modulate.a = 0.0 if _entrance_reveal_pending else 1.0
	_shadow_portrait.visible = _entrance_reveal_pending
	_choices_box.hide()
	_next.show()
	var caption := "Закрыть" if _line_index == _lines.size() - 1 else "Дальше"
	_next.text = "%s  [%s]" % [caption, OS.get_keycode_string(KeyBindings.key_for("interact"))]
	_fit_portrait()


static func _used_rect(texture: Texture2D) -> Rect2:
	var key := texture.resource_path if not texture.resource_path.is_empty() else str(texture.get_instance_id())
	if _used_rect_cache.has(key):
		return _used_rect_cache[key]
	var result := Rect2(0, 0, 1, 1)
	var image := texture.get_image()
	if image != null and not image.is_empty():
		if image.is_compressed():
			image.decompress()
		var used := image.get_used_rect()
		var size := Vector2(image.get_size())
		if used.has_area():
			result = Rect2(Vector2(used.position) / size, Vector2(used.size) / size)
	_used_rect_cache[key] = result
	return result


func _is_typing() -> bool:
	return _type_tween != null and _type_tween.is_valid() and _type_tween.is_running()


func _start_typing() -> void:
	if _type_tween != null:
		_type_tween.kill()
	var length := _line.text.length()
	if length == 0 or not is_inside_tree():
		_line.visible_ratio = 1.0
		return
	_line.visible_ratio = 0.0
	_type_tween = create_tween()
	_type_tween.tween_property(_line, "visible_ratio", 1.0, minf(length * TYPE_SECONDS_PER_CHAR, TYPE_MAX_DURATION))
	_type_tween.finished.connect(_show_choices_if_any)


func _show_choices_if_any() -> void:
	if _line_index >= _lines.size() or not _lines[_line_index].has("choices"):
		return
	if _choices_box.visible:
		return
	for button in _choice_buttons:
		button.queue_free()
	_choice_buttons.clear()
	var labels: Array = _lines[_line_index].choices
	for i in labels.size():
		var button := Button.new()
		button.text = "%d. %s" % [i + 1, labels[i]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_pick_choice.bind(i))
		_choices_box.add_child(button)
		_choice_buttons.append(button)
	_next.hide()
	_choices_box.show()
	_focus_choice(0)


func _focus_choice(index: int) -> void:
	if _choice_buttons.is_empty():
		return
	_choice_buttons[posmod(index, _choice_buttons.size())].grab_focus()


func _pick_choice(index: int) -> void:
	if index < 0 or index >= _choice_buttons.size() or _is_transitioning:
		return
	_choices_box.hide()
	_next.show()
	_lines[_line_index].erase("choices")
	choice_made.emit(index)
	if choice_handler.is_valid():
		var more: Array = choice_handler.call(index)
		_lines.resize(_line_index + 1)
		for line in more:
			_lines.append(line)
	_advance()


func _fit_portrait() -> void:
	if _portrait.texture == null:
		return
	_fit_sprite(_portrait)
	if _shadow_portrait.texture != null:
		_fit_sprite(_shadow_portrait)


func _fit_sprite(sprite: Sprite2D) -> void:
	var source_size := sprite.texture.get_size()
	var angle := sprite.rotation
	var cosine := absf(cos(angle))
	var sine := absf(sin(angle))
	var rotated_size := Vector2(
		source_size.x * cosine + source_size.y * sine,
		source_size.x * sine + source_size.y * cosine
	)
	# The authored crop is relative to the visible (non-transparent) part of the
	# art, so padded 1920x1080 canvases and tight busts end up the same size.
	var trim := _used_rect(sprite.texture) if is_zero_approx(angle) else Rect2(0, 0, 1, 1)
	var crop := Rect2(trim.position + _portrait_crop.position * trim.size, _portrait_crop.size * trim.size)
	var crop_size := rotated_size * crop.size
	var fit := _portrait_frame.size / crop_size
	var portrait_scale := minf(fit.x, fit.y)
	var visible_size := crop_size * portrait_scale
	if sprite == _portrait:
		_portrait_clip.size = visible_size
		# Centered horizontally, standing on the dialogue box.
		_portrait_clip.position = Vector2((_portrait_frame.size.x - visible_size.x) * 0.5, _portrait_frame.size.y - visible_size.y)
		sprite.position = (rotated_size * (Vector2(0.5, 0.5) - crop.position)) * portrait_scale
	else:
		sprite.position = (_portrait_clip.size - visible_size) * 0.5
		sprite.position += (rotated_size * (Vector2(0.5, 0.5) - crop.position)) * portrait_scale
	sprite.scale = Vector2.ONE * portrait_scale
