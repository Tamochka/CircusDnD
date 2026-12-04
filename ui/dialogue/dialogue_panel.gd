class_name DialoguePanel
extends Control

const KeyBindings = preload("res://gameplay/input_bindings.gd")

signal closed

var _lines: Array[Dictionary] = []
var _line_index := 0
var _portrait_crop: Rect2
## Normalized opaque area shared by every portrait of the current dialogue.
var _trim := Rect2(0, 0, 1, 1)
static var _used_rect_cache: Dictionary = {}
var _default_portrait: Texture2D
var _shadow_portrait_texture: Texture2D
var _entrance_reveal_pending := false
var _transition_tween: Tween
var _is_transitioning := false
var _type_tween: Tween
var _last_speaker := ""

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
	_last_speaker = ""
	_line_index = 0
	_portrait_crop = portrait_crop
	_trim = _shared_trim(lines, portrait_texture) if is_zero_approx(portrait_rotation_degrees) else Rect2(0, 0, 1, 1)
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
	await _transition_tween.finished
	hide()
	_box.position = box_rest
	_portrait_frame.position = portrait_rest
	_portrait_frame.modulate.a = 1.0
	_transition_tween = null
	_is_transitioning = false
	closed.emit()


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
	var speaker := _speaker.text
	if speaker != _last_speaker and not _last_speaker.is_empty():
		_bounce_portrait()
	_last_speaker = speaker
	var line_portrait := data.get("portrait", _default_portrait) as Texture2D
	_portrait.texture = line_portrait
	_portrait_frame.visible = line_portrait != null
	_portrait.modulate.a = 0.0 if _entrance_reveal_pending else 1.0
	_shadow_portrait.visible = _entrance_reveal_pending
	var caption := "Закрыть" if _line_index == _lines.size() - 1 else "Дальше"
	_next.text = "%s  [%s]" % [caption, OS.get_keycode_string(KeyBindings.key_for("interact"))]
	_fit_portrait()


func _shared_trim(lines: Array[Dictionary], fallback: Texture2D) -> Rect2:
	var textures: Array[Texture2D] = []
	if fallback != null:
		textures.append(fallback)
	for data in lines:
		var texture := data.get("portrait") as Texture2D
		if texture != null and texture not in textures:
			textures.append(texture)
	var merged := Rect2()
	for texture in textures:
		var used := _used_rect(texture)
		merged = used if merged.has_area() == false else merged.merge(used)
	return merged if merged.has_area() else Rect2(0, 0, 1, 1)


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


func _bounce_portrait() -> void:
	if not _portrait_frame.visible:
		return
	var rest := _portrait.scale
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_portrait, "scale", rest * 1.06, 0.08)
	tween.tween_property(_portrait, "scale", rest, 0.16)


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
	var crop := Rect2(_trim.position + _portrait_crop.position * _trim.size, _portrait_crop.size * _trim.size)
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
