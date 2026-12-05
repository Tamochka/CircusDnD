extends "res://gameplay/playground.gd"

@export var item_name := ""
@export var search_hint := ""
@export var reminder: PackedStringArray
@export var acceptance: PackedStringArray
@export var reminder_emotions: PackedInt32Array
@export var acceptance_emotions: PackedInt32Array
@export var item_in_cabinet := false

@export_group("Наставник")
## Реплики обучения. Если заданы, NPC на карте (N) — наставник: выход открыт сразу,
## разговор начинается сам при входе и повторяется при обращении.
@export var guide_lines: PackedStringArray
## Индексы эмоций для реплик наставника (см. GUIDE_PORTRAITS).
@export var guide_emotions: PackedInt32Array

@export_group("Кампания")
## Подсказка цели для уровней без NPC.
@export_multiline var objective_text := ""

const GUIDE_PORTRAITS := {
	"doll": {
		"portrait": "res://assets/characters/doll/emotion_expressive.png",
		"emotions": [
			"res://assets/characters/doll/emotion_expressive.png",
			"res://assets/characters/doll/emotion_irritated.png",
			"res://assets/characters/doll/emotion_kind.png",
			"res://assets/characters/doll/emotion_fear.png",
		],
	},
	"beppi": {
		"portrait": "res://assets/characters/beppi/portrait_new.png",
		# Силуэт (старый спрайт, залитый тенью) — только до знакомства, см. _hide_stranger.
		"shadow": "res://assets/characters/beppi/portrait_silhouette.png",
		"stranger_flag": "met_beppi",
		"emotions": [
			"res://assets/characters/beppi/portrait_new.png",
			"res://assets/characters/beppi/portrait_watchful.png",
			"res://assets/characters/beppi/portrait_coin.png",
		],
	},
	"magician": {
		"portrait": "res://assets/characters/magician/portrait_smirk.png",
	},
}

var requested := false
var objective: Label
var quest_item_cells: Array[Vector2i] = []
var level_info: Dictionary = {}
var finished := false
## Механизм: найти вентиль (I), вкрутить в гнездо (O), дёрнуть рычаг (L) —
## только тогда откроется выход.
var mechanism := false
var _minigame: Node
const VALVE := "Вентиль"
const VolumeSettings = preload("res://ui/volume_settings.gd")
const Notes = preload("res://gameplay/notes.gd")
## Необязательная записка уровня (gameplay/notes.gd): клетка выбирается сама.
var note: Dictionary = {}
var note_cell := Vector2i(-1, -1)
var _note_art: Node2D
var _note_panel: CanvasLayer
var _note_opened_ms := 0


func _ready() -> void:
	level_info = Campaign.find_by_path(scene_file_path)
	super()
	npc.visible = board.npc_cell != Vector2i(-1, -1)
	board.exit_open = not npc.visible or is_guide()
	mechanism = item_name.is_empty() and (not board.sockets.is_empty() or not _exit_levers().is_empty())
	if mechanism:
		board.exit_open = false
	if npc.visible:
		_apply_portraits()
	if npc.visible and is_guide():
		_setup_guide()
	elif npc.visible and not level_info.is_empty():
		# В кампании персонаж с поручением заговаривает сам.
		_talk_to_npc.call_deferred()
	if npc.visible and not item_name.is_empty():
		quest_item_cells.assign(board.items.duplicate())
		board.items.clear()
		board.queue_redraw()
	else:
		requested = true
	var rows := status.get_parent()
	inventory_label.reparent(rows, false)
	inventory_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	objective = Label.new()
	objective.visible = false
	objective.add_theme_color_override("font_color", Color("f4dfbd"))
	objective.add_theme_font_size_override("font_size", 17)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.custom_minimum_size.x = 500
	rows.add_child(objective)
	$HUD/Panel/Margin/Rows/Controls.text += "   Esc — меню"
	# Цель уровня больше не висит в углу — она в «Подсказке» меню паузы.
	_show_objective()
	_place_note()


func is_guide() -> bool:
	return not guide_lines.is_empty()


func _setup_guide() -> void:
	npc.lines = guide_lines
	npc.emotion_by_line = guide_emotions
	_talk_to_npc.call_deferred()


## Портреты по типу NPC, если сцена не задала свои.
func _apply_portraits() -> void:
	if not npc.portrait_emotions.is_empty():
		return
	var profile: Dictionary = GUIDE_PORTRAITS.get(board.npc_type, {})
	if profile.has("portrait"):
		npc.portrait = load(profile.portrait)
		npc.portrait_crop = Rect2(0, 0, 1, 1)
		npc.portrait_rotation_degrees = 0.0
	var stranger := _is_stranger(profile)
	if profile.has("shadow") and (stranger or not profile.has("stranger_flag")):
		npc.shadow_portrait = load(profile.shadow)
	if stranger:
		_hide_stranger(profile)
	var emotions: Array[Texture2D] = []
	for path in profile.get("emotions", []):
		emotions.append(load(path))
	npc.portrait_emotions = emotions


## Незнакомец: NPC, с которым герой ещё не знаком (флаг stranger_flag).
## Чиби затемнён, имя скрыто; после первого разговора — обычный вид навсегда.
func _is_stranger(profile: Dictionary) -> bool:
	return profile.has("stranger_flag") and int(Campaign.get_flag(profile.stranger_flag, 0)) == 0


func _hide_stranger(profile: Dictionary) -> void:
	# Пока говорит силуэт (первая реплика) — «???», после — настоящее имя.
	npc.set_meta("first_line_name", "???")
	npc.modulate = Color(0.12, 0.1, 0.14)
	var reveal := func() -> void:
		Campaign.set_flag(profile.stranger_flag, 1)
		npc.remove_meta("first_line_name")
		var tween := npc.create_tween()
		tween.tween_property(npc, "modulate", Color.WHITE, 0.6)
	dialogue.closed.connect(reveal, CONNECT_ONE_SHOT)


func _use_socket(cell: Vector2i) -> void:
	if cell in board.fitted_sockets:
		_show_logic_message("Вентиль уже на месте.")
		return
	if VALVE not in inventory:
		_show_logic_message("Пустое гнездо. Сюда что-то вкручивается.")
		return
	_minigame = preload("res://ui/valve_minigame.gd").new()
	_minigame.on_turn = func() -> bool:
		_advance_turn(false)
		return not caught
	_minigame.finished.connect(func(success: bool) -> void:
		_minigame = null
		if not success:
			return
		inventory.erase(VALVE)
		_update_inventory()
		board.fitted_sockets.append(cell)
		board.queue_redraw()
		GridFX.ring(board, GridBoard.center_of(cell), Color(0.9, 0.75, 0.3))
		var door := _socket_door(cell)
		if door != Vector2i(-1, -1):
			var chain := board.door_chain(door)
			for c in chain:
				if c not in _latched_doors:
					_latched_doors.append(c)
			board.set_door_state(chain, true)
			_show_logic_message("Вентиль провернулся. Где-то с шипением открылась дверь.")
		else:
			_show_logic_message("Трубы загудели." if _sockets_done() else "Один вентиль на месте. Есть ещё гнёзда.")
		_check_mechanism()
		_show_objective())
	add_child(_minigame)


## Гнёзда без своей двери питают выход.
func _sockets_done() -> bool:
	for socket in board.sockets:
		if _socket_door(socket) == Vector2i(-1, -1) and socket not in board.fitted_sockets:
			return false
	return true


func _socket_door(socket: Vector2i) -> Vector2i:
	for link in board.socket_links:
		if link.get("socket", Vector2i(-1, -1)) == socket:
			return link.get("door", Vector2i(-1, -1))
	return Vector2i(-1, -1)


func _pull_lever(cell: Vector2i) -> void:
	if mechanism and cell in _exit_levers() and not _sockets_done():
		_show_logic_message("Рычаг не поддаётся: в трубах нет давления.")
		_advance_turn(false)
		return
	super(cell)
	_check_mechanism()
	_show_objective()


## Рычаги выхода — все, кроме рычагов по порядку.
func _exit_levers() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for lever in board.levers:
		if _sequence_for(lever) < 0:
			result.append(lever)
	return result


func _check_mechanism() -> void:
	if mechanism and _sockets_done() and _exit_levers().all(func(l): return l in board.pulled_levers):
		board.exit_open = true
		board.queue_redraw()
		_show_logic_message("Где-то лязгнул засов. Выход открыт.")


func _unhandled_key_input(event: InputEvent) -> void:
	if _note_panel != null:
		# Короткая пауза, чтобы шаг, которым наступили на записку, её не закрыл.
		if event is InputEventKey and event.pressed and not event.echo and Time.get_ticks_msec() - _note_opened_ms > 350:
			_close_note()
		return
	if _pause_layer != null:
		if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
			_close_pause()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE and not dialogue.visible:
		_open_pause()
		get_viewport().set_input_as_handled()
		return
	if finished:
		return
	super(event)


func _try_interact() -> void:
	var target := player.cell + player.facing
	if mechanism and active_hideout == null and target in board.sockets:
		_use_socket(target)
		return
	if active_hideout == null and (target == board.exit_cell or player.cell == board.exit_cell):
		if board.exit_open:
			_finish_level()
		else:
			_show_objective("Выход заперт. ")
		return
	super()


func _finish_level() -> void:
	if level_info.is_empty():
		get_tree().change_scene_to_file("res://ui/main_menu.tscn")
		return
	finished = true
	var result := Campaign.complete_level(level_info.id, turns)
	var results := preload("res://ui/level_results.gd").new()
	add_child(results)
	results.show_results(level_info, turns, result)


func _talk_to_npc() -> void:
	if not requested:
		requested = true
		_reveal_quest_items()
	elif item_name in inventory:
		inventory.erase(item_name)
		board.exit_open = true
		board.queue_redraw()
		npc.lines = acceptance
		npc.emotion_by_line = acceptance_emotions
		_update_inventory()
	elif not board.exit_open:
		npc.lines = reminder
		npc.emotion_by_line = reminder_emotions
	super()
	_show_objective()


func _collect_item(cell: Vector2i) -> bool:
	if mechanism:
		_store_item(cell, VALVE)
		_show_objective()
		return true
	if npc.visible and not requested:
		_show_objective()
		return false
	_store_item(cell, item_name)
	_switch_to_return_routes()
	_show_objective()
	return true


## Маршруты с ключом return_points включаются, когда игрок взял предмет:
## на обратном пути гоблины стерегут уже другую часть локации.
func _switch_to_return_routes() -> void:
	for index in range(goblins.size()):
		for route in board.goblin_routes:
			if route.get("start") == board.goblin_starts[index] and route.has("return_points"):
				var points: Array[Vector2i] = []
				points.assign(route.return_points)
				goblins[index].set_patrol_route(points)


func _reveal_quest_items() -> void:
	for cell in quest_item_cells:
		if cell not in board.items:
			board.items.append(cell)
	board.queue_redraw()


func _enter_hideout(hideout: GridHideout) -> void:
	super(hideout)
	if item_in_cabinet and requested:
		for direction in GridBoard.DIRECTIONS:
			var shelf := hideout.cell + direction
			if shelf in board.items:
				_collect_item(shelf)
				break


func _show_objective(prefix := "") -> void:
	var goal := ""
	if mechanism:
		if board.exit_open:
			goal = "Выход открыт."
		elif not _sockets_done():
			goal = "Выход заперт. Найди вентиль и вкрути его в гнездо на трубе." if VALVE not in inventory else "Вентиль у тебя. Найди гнездо на трубе."
		else:
			goal = "Давление есть. Найди рычаг."
	elif not npc.visible or is_guide():
		goal = objective_text if not objective_text.is_empty() else "Испытай реквизит. Выход рядом со стартом."
	elif board.exit_open:
		goal = "Дверь у начала пути открыта. Подойди и нажми %s." % OS.get_keycode_string(KeyBindings.key_for("interact"))
	elif item_name in inventory:
		goal = "В рюкзаке — %s. Отнеси находку обратно." % item_name
	elif requested:
		goal = search_hint
	else:
		goal = "%s ждёт у старта. Нажми %s рядом с персонажем." % [npc.display_name, OS.get_keycode_string(KeyBindings.key_for("interact"))]
	objective.text = prefix + goal


# --- Меню паузы -----------------------------------------------------------

var _pause_layer: CanvasLayer
var _pause_box: VBoxContainer


func _open_pause() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 30
	add_child(_pause_layer)
	var shade := ColorRect.new()
	shade.color = Color(0.04, 0.01, 0.03, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("2a1216f0")
	style.border_color = Color("c9a45c")
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	_pause_box = VBoxContainer.new()
	_pause_box.custom_minimum_size = Vector2(460, 0)
	_pause_box.add_theme_constant_override("separation", 12)
	panel.add_child(_pause_box)
	_show_pause_main()


func _close_pause() -> void:
	if _pause_layer != null:
		_pause_layer.queue_free()
		_pause_layer = null


func _pause_clear(title: String) -> void:
	for child in _pause_box.get_children():
		child.queue_free()
	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", Color("f3d79a"))
	_pause_box.add_child(label)


func _pause_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 46)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(callback)
	_pause_box.add_child(button)
	return button


func _pause_text(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("f4dfbd"))
	_pause_box.add_child(label)


func _show_pause_main() -> void:
	_pause_clear("ПАУЗА")
	_pause_button("Продолжить", _close_pause).grab_focus.call_deferred()
	_pause_button("Настройки", _show_pause_settings)
	_pause_button("Подсказка", _show_pause_hint)
	_pause_button("Меню", func(): get_tree().change_scene_to_file("res://ui/main_menu.tscn"))


func _show_pause_hint() -> void:
	_pause_clear("ПОДСКАЗКА")
	_show_objective()
	_pause_text(objective.text if not objective.text.is_empty() else "Найди выход.")
	_pause_button("Назад", _show_pause_main).grab_focus.call_deferred()


func _show_pause_settings() -> void:
	_pause_clear("НАСТРОЙКИ")
	VolumeSettings.add_sliders(_pause_box, Color("f4dfbd"), Color("a17e69"), _pause_box.custom_minimum_size.x)
	_pause_button("Анимация: %s" % ("быстрая" if KeyBindings.fast_mode else "плавная"), func():
		KeyBindings.toggle_fast_mode()
		_show_pause_settings.call_deferred()).grab_focus.call_deferred()
	_pause_button("Назад", _show_pause_main)


# --- Записки ---------------------------------------------------------------

func _place_note() -> void:
	if level_info.is_empty():
		return
	note = Notes.for_level(level_info.id)
	if note.is_empty():
		return
	note_cell = pick_note_cell(board)
	if note_cell == Vector2i(-1, -1):
		return
	_note_art = NoteArt.new()
	_note_art.position = GridBoard.center_of(note_cell)
	_note_art.found = Campaign.has_note(note.id)
	_note_art.z_index = 5
	add_child(_note_art)


## Закуток в стороне от пути: клетка пола с наибольшей суммой расстояний
## от старта и от выхода (двери считаются проходимыми).
static func pick_note_cell(grid: GridBoard) -> Vector2i:
	var from_start := _distances(grid, grid.player_start)
	var from_exit := _distances(grid, grid.exit_cell)
	var busy: Array[Vector2i] = [grid.player_start, grid.exit_cell]
	for list in [grid.items, grid.vents, grid.mire, grid.plates, grid.trapdoors, grid.goblin_starts, grid.npc_cells, grid.hideout_cells]:
		busy.append_array(list)
	var best := Vector2i(-1, -1)
	var best_score := -1
	for cell in from_start:
		if cell in busy or cell in grid.doors or not from_exit.has(cell):
			continue
		var score: int = from_start[cell] + from_exit[cell]
		if score > best_score:
			best_score = score
			best = cell
	return best


static func _distances(grid: GridBoard, origin: Vector2i) -> Dictionary:
	var dist := {origin: 0}
	var queue: Array[Vector2i] = [origin]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var nexts: Array[Vector2i] = []
		for direction in GridBoard.DIRECTIONS:
			nexts.append(cell + direction)
		if cell in grid.vents:
			nexts.append_array(PortalRouter.destinations(cell, grid.vent_links))
		for next in nexts:
			if dist.has(next) or not grid.bounds.has_point(next):
				continue
			if not (grid.is_walkable(next) or next in grid.doors or next == grid.exit_cell):
				continue
			dist[next] = dist[cell] + 1
			queue.append(next)
	return dist


func _collect_item_on_entry(cell: Vector2i) -> void:
	super(cell)
	if cell == note_cell and not note.is_empty():
		_read_note()


func _read_note() -> void:
	Campaign.collect_note(note.id)
	if _note_art != null:
		_note_art.found = true
		_note_art.queue_redraw()
	_note_opened_ms = Time.get_ticks_msec()
	_note_panel = show_note_panel(self, note)


func _close_note() -> void:
	if _note_panel != null:
		_note_panel.queue_free()
	_note_panel = null


## Окно чтения записки; используется и в меню.
static func show_note_panel(parent: Node, data: Dictionary) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 20
	parent.add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.01, 0.02, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var paper := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("efe2c6")
	style.border_color = Color("8a6a44")
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(26)
	paper.add_theme_stylebox_override("panel", style)
	center.add_child(paper)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	paper.add_child(rows)
	var title := Label.new()
	title.text = data.title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color("3a2416"))
	rows.add_child(title)
	if data.get("intro", "") != "":
		var intro := Label.new()
		intro.text = data.intro
		intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		intro.add_theme_font_size_override("font_size", 16)
		intro.add_theme_color_override("font_color", Color("7a5a3c"))
		rows.add_child(intro)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.add_child(scroll)
	var text := Label.new()
	text.text = data.text
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 730
	text.add_theme_font_size_override("font_size", 18)
	text.add_theme_color_override("font_color", Color("2a1a10"))
	scroll.add_child(text)
	var hint := Label.new()
	hint.text = "Любая клавиша — закрыть"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color("8a6a44"))
	rows.add_child(hint)
	return layer


class NoteArt extends Node2D:
	const NOTE_TEXTURE := preload("res://assets/world/props/note.png")
	var found := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var bob := 0.0 if found else sin(_t * 3.0) * 1.5
		var a := 0.55 if found else 1.0
		draw_texture_rect(NOTE_TEXTURE, Rect2(-13, -8 + bob, 26, 16), false, Color(1, 1, 1, a))