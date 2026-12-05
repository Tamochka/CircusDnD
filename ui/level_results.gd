extends CanvasLayer
## Карточка итогов уровня кампании: ходы, рекорд, рычаги акта, кнопки перехода.

const INK := Color("f4dfbd")
const MUTED := Color("c9ad99")
const GOLD := Color("ffd27a")

var _next: Dictionary = {}
var _level_id := ""
const StoryScene = preload("res://ui/story_scene.gd")


func show_results(level: Dictionary, turns: int, result: Dictionary) -> void:
	layer = 10
	_level_id = level.id
	_next = Campaign.next_level(level.id)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.01, 0.02, 0.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440, 0)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.105, 0.055, 0.075, 0.97)
	frame.border_color = Color(0.63, 0.45, 0.28, 0.9)
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(8)
	frame.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", frame)
	center.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	panel.add_child(rows)

	_label(rows, level.segment_title, 15, MUTED)
	_label(rows, "«%s» — номер окончен!" % level.name, 26, INK)
	_label(rows, "Ходов: %d" % turns, 20, INK)
	var best_text := "Рекорд: %d" % result.best
	if result.record and not result.first_time:
		best_text = "Новый рекорд!"
	var par := int(level.get("par", 0))
	if par > 0:
		best_text += "   ·   Цель: %d %s" % [par, "✓" if turns <= par else ""]
	_label(rows, best_text, 17, GOLD if result.record else MUTED)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	rows.add_child(buttons)
	var first: Button
	if not _next.is_empty() or Campaign.STORY_AFTER.has(level.id):
		first = _button(buttons, "Дальше", _go_next)
	var again := _button(buttons, "Заново", _restart)
	_button(buttons, "В меню", _to_menu)
	(first if first != null else again).grab_focus()

	panel.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	tween.tween_property(dim, "color:a", 0.6, 0.3)
	tween.tween_property(panel, "modulate:a", 1.0, 0.3)


func _label(parent: Node, text: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)


func _button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(120, 40)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _go_next() -> void:
	var story: String = Campaign.STORY_AFTER.get(_level_id, "")
	var then_path: String = _next.get("path", "res://ui/main_menu.tscn")
	if _level_id == "magician_final":
		# Сцена Фокусницы → возвращение Дракона → меню.
		StoryScene.play_chain(get_tree(), [story, Campaign.FINALE])
		return
	if not story.is_empty():
		StoryScene.play(get_tree(), story, then_path)
		return
	get_tree().change_scene_to_file(then_path)


func _restart() -> void:
	get_tree().reload_current_scene()


func _to_menu() -> void:
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
