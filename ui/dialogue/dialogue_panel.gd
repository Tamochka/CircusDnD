class_name DialoguePanel
extends Control

const KeyBindings = preload("res://gameplay/input_bindings.gd")

signal closed

var _lines: Array[Dictionary] = []
var _line_index := 0
var _portrait_crop: Rect2
var _default_portrait: Texture2D

@onready var _portrait_frame: Control = %PortraitFrame
@onready var _portrait_clip: Control = %PortraitClip
@onready var _portrait: Sprite2D = %Portrait
@onready var _speaker: Label = %Speaker
@onready var _line: Label = %Line
@onready var _next: Button = %Next


func _ready() -> void:
	_next.pressed.connect(_advance)
	_portrait_frame.resized.connect(_fit_portrait)


func open_dialogue(
	lines: Array[Dictionary],
	portrait_texture: Texture2D = null,
	portrait_rotation_degrees := 0.0,
	portrait_crop := Rect2(0.0, 0.0, 1.0, 0.55)
) -> void:
	if lines.is_empty():
		return
	_lines = lines
	_line_index = 0
	_portrait_crop = portrait_crop
	_default_portrait = portrait_texture
	_portrait.rotation_degrees = portrait_rotation_degrees
	_show_line()
	show()
	_fit_portrait()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_close()
	elif KeyBindings.matches(key, "interact"):
		get_viewport().set_input_as_handled()
		_advance()


func _advance() -> void:
	_line_index += 1
	if _line_index < _lines.size():
		_show_line()
	else:
		_close()


func _close() -> void:
	hide()
	closed.emit()


func _show_line() -> void:
	var data := _lines[_line_index]
	_speaker.text = data.get("speaker_name", data.get("speaker_id", ""))
	_line.text = data.get("text", "")
	var line_portrait := data.get("portrait", _default_portrait) as Texture2D
	_portrait.texture = line_portrait
	_portrait_frame.visible = line_portrait != null
	var caption := "Закрыть" if _line_index == _lines.size() - 1 else "Дальше"
	_next.text = "%s  [%s]" % [caption, OS.get_keycode_string(KeyBindings.key_for("interact"))]
	_fit_portrait()


func _fit_portrait() -> void:
	if _portrait.texture == null:
		return
	var source_size := _portrait.texture.get_size()
	var angle := _portrait.rotation
	var cosine := absf(cos(angle))
	var sine := absf(sin(angle))
	var rotated_size := Vector2(
		source_size.x * cosine + source_size.y * sine,
		source_size.x * sine + source_size.y * cosine
	)
	var crop_size := rotated_size * _portrait_crop.size
	var fit := _portrait_frame.size / crop_size
	var portrait_scale := minf(fit.x, fit.y)
	var visible_size := crop_size * portrait_scale
	_portrait_clip.size = visible_size
	_portrait_clip.position = (_portrait_frame.size - visible_size) * 0.5
	_portrait.position = (rotated_size * (Vector2(0.5, 0.5) - _portrait_crop.position)) * portrait_scale
	_portrait.scale = Vector2.ONE * portrait_scale
