extends Control

const UserMaps = preload("res://gameplay/user_maps.gd")
const BASE_SCENE_PATH := "res://scenes/playground.tscn"
const LEVEL_SCENES := [
	{"name": "Кукла", "path": "res://scenes/levels/doll.tscn"},
	{"name": "Бэппи", "path": "res://scenes/levels/beppi.tscn"},
	{"name": "Фокусница", "path": "res://scenes/levels/magician.tscn"},
	{"name": "Тест механик", "path": "res://scenes/levels/test_mechanics.tscn"},
]
const NPC_TYPES := [
	{"id": "card_artist", "name": "Карточный артист"},
	{"id": "doll", "name": "Кукла"},
	{"id": "beppi", "name": "Бэппи"},
	{"id": "magician", "name": "Фокусница"},
]
const MechanismArt = preload("res://gameplay/mechanism_art.gd")
const DoorArt = preload("res://gameplay/door_art.gd")
const WALL_AUTOTILE := preload("res://assets/world/wall_autotile.png")
const TILE := 24
const SYMBOLS := [".", "#", "H", "G", "P", "S", "N", "D", "F", "X", "B", "V", "I", "E", "M", "T", "1", "2", "3", "L", "O", "Z", "C"]
const COLORS := [
	Color("#20212a"), Color("#777985"), Color("#f38bb7"), Color("#edb561"),
	Color("#bcecff"), Color("#eb4d57"), Color("#bda5ff"), Color("#a9424b"),
	Color("#735a3c"), Color("#f5c542"), Color("#66c6d6"), Color("#e6e779"),
	Color("#79d69b"), Color("#52684a"), Color("#ddc99c")
]

var rows: Array[String] = []
var selected := 1
var dirty := false
var links: Array[Dictionary] = []
## Рычаги по порядку → дверь: {"levers": [Vector2i...], "door": Vector2i}.
var sequence_links: Array[Dictionary] = []
## Вентиль (гнездо O) → дверь: {"socket": Vector2i, "door": Vector2i}.
var socket_links: Array[Dictionary] = []
## Рычаги, набранные для новой последовательности.
var _sequence_pending: Array[Vector2i] = []
var plate_links: Array[Dictionary] = []
var link_kind := "button"
var vent_links: Array[Dictionary] = []
var portal_switch_links: Array[Dictionary] = []
var goblin_routes: Array[Dictionary] = []
var dragon_route: Array[Vector2i] = []
var dragon_spawn_point := Vector2i(-1, -1)
var dragon_spawn_chance := 0.1
var patrol_avoid: Array[Vector2i] = []
var patrol_forbidden: Array[Vector2i] = []
var zone_mode := 0
var zone_select: OptionButton
var events: Array[Dictionary] = []
var linking := false
var linking_vents := false
var linking_portal_switch := false
var deleting_links := false
var editing_route := false
var editing_dragon_route := false
var event_mode := ""
var route_start := Vector2i(-1, -1)
var selected_button := Vector2i(-1, -1)
var selected_portal_switch := Vector2i(-1, -1)
var selected_portal_switch_kind := ""
var current_scene_path := BASE_SCENE_PATH
var current_level_index := 3
var level_select: OptionButton
var level_entries: Array[Dictionary] = []
var npc_type := "card_artist"
var npc_type_select: OptionButton
var undo_stack: Array[Dictionary] = []
var _hover_cell := Vector2i(-1, -1)
var redo_stack: Array[Dictionary] = []
var _suspend_history := false
var resize_dialog: AcceptDialog
var width_spin: SpinBox
var height_spin: SpinBox
var new_dialog: ConfirmationDialog
var new_name: LineEdit
var new_folder: LineEdit
var new_width: SpinBox
var new_height: SpinBox
var logic_scripts: Array[Dictionary] = []
var logic_dialog: AcceptDialog
var logic_script_select: OptionButton
var logic_trigger_select: OptionButton
var logic_source_row: HBoxContainer
var logic_source_x: SpinBox
var logic_source_y: SpinBox
var logic_block_list: ItemList
var logic_block_edit: VBoxContainer
var logic_block_title: Label
var logic_cond_box: VBoxContainer
var logic_cond_type: OptionButton
var logic_cond_name_row: HBoxContainer
var logic_cond_name: LineEdit
var logic_cond_flag_row: HBoxContainer
var logic_cond_flag_value: OptionButton
var logic_cond_counter_row: HBoxContainer
var logic_cond_op: OptionButton
var logic_cond_number: SpinBox
var logic_cond_door_row: HBoxContainer
var logic_cond_door_x: SpinBox
var logic_cond_door_y: SpinBox
var logic_act_box: VBoxContainer
var logic_act_type: OptionButton
var logic_act_name_row: HBoxContainer
var logic_act_name: LineEdit
var logic_act_flag_row: HBoxContainer
var logic_act_flag_value: OptionButton
var logic_act_doors_row: HBoxContainer
var logic_act_door_x: SpinBox
var logic_act_door_y: SpinBox
var logic_act_message_row: HBoxContainer
var logic_act_message: LineEdit
var logic_act_counter_row: HBoxContainer
var logic_act_delta: SpinBox
var _logic_sync := false
var _logic_snapshot: Dictionary = {}
var settings_dialog: AcceptDialog
var spawn_chance_spin: SpinBox
var validation_dialog: AcceptDialog
var validation_text: Label

@onready var canvas: Control = %Canvas
@onready var scroll: ScrollContainer = %Scroll
@onready var center: CenterContainer = %Center
@onready var status: Label = %Status
var _panning := false


func _ready() -> void:
	canvas.draw.connect(_draw_map)
	canvas.gui_input.connect(_map_input)
	canvas.focus_mode = Control.FOCUS_ALL
	scroll.resized.connect(_update_canvas_size)
	%Palette.item_selected.connect(_select)
	%Save.pressed.connect(_save)
	%Palette.select(selected)
	for entry in ["Дракон (2×2)", "Точка спавна дракона", "Дверь · случайная", "Кнопка дверей", "Вентиляция", "Предмет · вентиль", "Выход", "Паутина", "Нажимная плита"]:
		%Palette.add_item(entry)
	for door_name in DoorArt.NAMES.values():
		%Palette.add_item("Дверь · " + door_name)
	# Порядок — как в хвосте SYMBOLS: L, O, Z, C.
	for entry in ["Рычаг", "Гнездо вентиля", "Люк", "Ящик"]:
		%Palette.add_item(entry)
	# Пункт палитры помнит свой символ: так можно убрать «Переключатель» —
	# это тот же рычаг, а что он делает, решает связь (дверь или портал).
	for i in %Palette.item_count:
		%Palette.set_item_metadata(i, i)
	%Palette.remove_item(SYMBOLS.find("S"))
	var toolbar := %Save.get_parent()
	status.reparent(toolbar.get_parent())
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toolbar.get_parent().move_child(status, 1)
	level_select = OptionButton.new()
	level_select.custom_minimum_size = Vector2(170, 1)
	level_select.tooltip_text = "Уровень для редактирования"
	level_select.item_selected.connect(_select_level)
	toolbar.add_child(level_select)
	toolbar.move_child(level_select, 0)
	_refresh_level_entries()
	_add_toolbar_control(_make_icon_button("Меню", "Вернуться в главное меню", _return_to_menu))
	_add_toolbar_control(_make_icon_button("↶", "Отменить (Ctrl+Z)", _undo))
	_add_toolbar_control(_make_icon_button("↷", "Повторить (Ctrl+Y)", _redo))
	_add_toolbar_control(_make_icon_button("Новая", "Создать новую карту (Ctrl+N)", _open_new_map))
	_add_toolbar_control(_make_icon_button("Размер", "Изменить размер и границы карты", _open_resize))
	_add_toolbar_control(_make_icon_button("Проверить", "Проверить карту перед сохранением", _validate_map))
	_add_toolbar_control(_make_icon_button("▶ Играть", "Сохранить и сразу сыграть эту карту", _play_test))
	_add_toolbar_control(_make_icon_button("Логика", "Редактор логических блоков карты", _open_logic))
	var npc_label := Label.new()
	npc_label.text = "НПС:"
	_add_toolbar_control(npc_label)
	npc_type_select = OptionButton.new()
	for npc_entry in NPC_TYPES:
		npc_type_select.add_item(npc_entry.name)
		npc_type_select.set_item_metadata(npc_type_select.item_count - 1, npc_entry.id)
	npc_type_select.item_selected.connect(_select_npc_type)
	_add_toolbar_control(npc_type_select)
	var zone_label := Label.new()
	zone_label.text = "Зоны:"
	_add_toolbar_control(zone_label)
	zone_select = OptionButton.new()
	zone_select.add_item("Клетки")
	zone_select.add_item("Брожение реже")
	zone_select.add_item("Брожение запрещено")
	zone_select.item_selected.connect(_select_zone_mode)
	_add_toolbar_control(zone_select)
	_add_toolbar_control(_make_tools_menu())
	_build_resize_dialog()
	_build_new_dialog()
	_build_settings_dialog()
	_build_validation_dialog()
	_build_logic_dialog()
	_load_level(current_level_index)
	canvas.grab_focus()
	_status("Рисуй мышью; ПКМ стирает, Ctrl+Z — отмена, Ctrl+S — сохранить, «▶ Играть» — проверить в игре. «Новая», «Размер», «Логика» — карта, границы и скрипты.")


func _add_toolbar_control(control: Control) -> void:
	var toolbar := %Save.get_parent()
	toolbar.add_child(control)
	toolbar.move_child(control, %Save.get_index())


func _make_icon_button(label: String, hint: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.tooltip_text = hint
	button.custom_minimum_size = Vector2(34, 1)
	button.pressed.connect(callback)
	return button


func _make_tools_menu() -> MenuButton:
	var menu := MenuButton.new()
	menu.text = "Инструменты"
	# Выглядит как обычная кнопка панели, а не как голый текст.
	menu.flat = false
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		menu.add_theme_stylebox_override(state, %Save.get_theme_stylebox(state))
	var popup := menu.get_popup()
	popup.add_item("Новая карта…", 8)
	popup.add_item("Логика карты…", 9)
	popup.add_separator()
	popup.add_item("Связать", 16)
	popup.add_item("Удалить связь", 3)
	popup.add_item("Маршрут гоблина", 4)
	popup.add_item("Маршрут дракона", 10)
	popup.add_separator()
	popup.add_item("Событие предмета", 5)
	popup.add_item("Событие двери", 6)
	popup.add_separator()
	popup.add_item("Размер карты…", 7)
	popup.add_item("Настройки карты…", 13)
	popup.add_item("Проверить карту", 12)
	popup.id_pressed.connect(_on_tool_selected)
	return menu


func _on_tool_selected(id: int) -> void:
	match id:
		0: _start_linking()
		1: _start_plate_linking()
		2: _start_vent_linking()
		11: _start_portal_switch_linking()
		3: _start_deleting_links()
		4: _start_route_editing()
		10: _start_dragon_route_editing()
		5: _start_event_linking("item_picked")
		6: _start_event_linking("door_opened")
		7: _open_resize()
		8: _open_new_map()
		9: _open_logic()
		12: _validate_map()
		13: _open_settings()
		14: _start_kind_linking("sequence")
		15: _start_kind_linking("socket")
		16: _start_kind_linking("any")


func _build_resize_dialog() -> void:
	resize_dialog = AcceptDialog.new()
	resize_dialog.title = "Размер карты"
	resize_dialog.ok_button_text = "Применить"
	resize_dialog.min_size = Vector2i(360, 200)
	resize_dialog.max_size = Vector2i(600, 200)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var grid := GridContainer.new()
	grid.columns = 2
	var width_label := Label.new()
	width_label.text = "Ширина"
	grid.add_child(width_label)
	width_spin = SpinBox.new()
	width_spin.min_value = 5
	width_spin.max_value = 80
	width_spin.step = 1
	width_spin.custom_minimum_size = Vector2(110, 1)
	grid.add_child(width_spin)
	var height_label := Label.new()
	height_label.text = "Высота"
	grid.add_child(height_label)
	height_spin = SpinBox.new()
	height_spin.min_value = 5
	height_spin.max_value = 80
	height_spin.step = 1
	height_spin.custom_minimum_size = Vector2(110, 1)
	grid.add_child(height_spin)
	box.add_child(grid)
	var hint := Label.new()
	hint.text = "Края остаются стенами. Связи за пределами карты удаляются."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	resize_dialog.add_child(box)
	resize_dialog.confirmed.connect(_apply_resize)
	add_child(resize_dialog)


func _build_new_dialog() -> void:
	new_dialog = ConfirmationDialog.new()
	new_dialog.title = "Новая карта"
	new_dialog.ok_button_text = "Создать"
	new_dialog.min_size = Vector2i(430, 320)
	new_dialog.max_size = Vector2i(700, 320)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var grid := GridContainer.new()
	grid.columns = 2
	var name_label := Label.new()
	name_label.text = "Название"
	grid.add_child(name_label)
	new_name = LineEdit.new()
	new_name.placeholder_text = "например, arena"
	new_name.custom_minimum_size = Vector2(240, 1)
	grid.add_child(new_name)
	var folder_label := Label.new()
	folder_label.text = "Папка"
	grid.add_child(folder_label)
	new_folder = LineEdit.new()
	new_folder.text = UserMaps.directory()
	new_folder.tooltip_text = "Папка рядом с игрой; res:// и user:// доступны для разработки"
	grid.add_child(new_folder)
	var width_label := Label.new()
	width_label.text = "Ширина"
	grid.add_child(width_label)
	new_width = SpinBox.new()
	new_width.min_value = 5
	new_width.max_value = 80
	new_width.value = 24
	new_width.step = 1
	new_width.custom_minimum_size = Vector2(110, 1)
	grid.add_child(new_width)
	var height_label := Label.new()
	height_label.text = "Высота"
	grid.add_child(height_label)
	new_height = SpinBox.new()
	new_height.min_value = 5
	new_height.max_value = 80
	new_height.value = 16
	new_height.step = 1
	new_height.custom_minimum_size = Vector2(110, 1)
	grid.add_child(new_height)
	box.add_child(grid)
	var hint := Label.new()
	hint.text = "Границы сразу закрываются стенами, игрок ставится в центр. Файл сохраняется в выбранную папку."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	new_dialog.add_child(box)
	new_dialog.confirmed.connect(_create_new_map)
	add_child(new_dialog)


func _build_settings_dialog() -> void:
	settings_dialog = AcceptDialog.new()
	settings_dialog.title = "Настройки карты"
	settings_dialog.ok_button_text = "Применить"
	settings_dialog.min_size = Vector2i(460, 220)
	settings_dialog.max_size = Vector2i(700, 220)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var chance_row := HBoxContainer.new()
	var chance_label := Label.new()
	chance_label.text = "Шанс отложенного спавна дракона"
	chance_row.add_child(chance_label)
	spawn_chance_spin = SpinBox.new()
	spawn_chance_spin.min_value = 0.0
	spawn_chance_spin.max_value = 1.0
	spawn_chance_spin.step = 0.01
	spawn_chance_spin.allow_greater = false
	spawn_chance_spin.allow_lesser = false
	spawn_chance_spin.custom_minimum_size = Vector2(110, 1)
	chance_row.add_child(spawn_chance_spin)
	box.add_child(chance_row)
	var hint := Label.new()
	hint.text = "D появляется сразу. F использует этот шанс и ждёт безопасного момента, если игрок видит точку."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	settings_dialog.add_child(box)
	settings_dialog.confirmed.connect(_apply_settings)
	add_child(settings_dialog)


func _open_settings() -> void:
	spawn_chance_spin.value = dragon_spawn_chance
	settings_dialog.popup_centered(Vector2i(480, 220))


func _apply_settings() -> void:
	_push_history()
	dragon_spawn_chance = clampf(float(spawn_chance_spin.value), 0.0, 1.0)
	dirty = true
	_status("Настройки карты изменены. Сохрани карту.")


func _build_validation_dialog() -> void:
	validation_dialog = AcceptDialog.new()
	validation_dialog.title = "Проверка карты"
	validation_dialog.ok_button_text = "Закрыть"
	validation_dialog.min_size = Vector2i(620, 360)
	validation_dialog.max_size = Vector2i(900, 620)
	validation_text = Label.new()
	validation_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	validation_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	validation_text.custom_minimum_size = Vector2(560, 260)
	validation_dialog.add_child(validation_text)
	add_child(validation_dialog)


func _open_new_map() -> void:
	new_name.text = ""
	new_folder.text = UserMaps.directory()
	new_width.value = 24
	new_height.value = 16
	new_dialog.popup_centered(Vector2i(450, 310))
	new_name.grab_focus()


func _create_new_map() -> void:
	var map_name := new_name.text.strip_edges()
	if map_name.is_empty():
		_status("Введи название новой карты.")
		return
	for character in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		map_name = map_name.replace(character, "_")
	var folder := new_folder.text.strip_edges().replace("\\", "/")
	while folder.ends_with("/") and not folder.ends_with("://"):
		folder = folder.trim_suffix("/")
	if folder.is_empty():
		folder = UserMaps.directory()
	if not (folder == UserMaps.directory().replace("\\", "/").trim_suffix("/") or folder.begins_with("res://") or folder.begins_with("user://")):
		_status("Папка должна начинаться с res:// или user://.")
		return
	var is_user_map := folder == UserMaps.directory().replace("\\", "/").trim_suffix("/")
	var extension := UserMaps.EXT if is_user_map else "tscn"
	if map_name.get_extension() != extension:
		map_name += "." + extension
	var path := folder.path_join(map_name)
	if ResourceLoader.exists(path) or FileAccess.file_exists(path):
		_status("Карта уже существует: %s" % path)
		return
	var packed := ResourceLoader.load(BASE_SCENE_PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		_status("Не удалось открыть базовую сцену.")
		return
	var scene := packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	var board := scene.get_node("Board") as GridBoard
	board.layout = "\n".join(_blank_rows(int(new_width.value), int(new_height.value)))
	board.button_links.clear()
	board.plate_links.clear()
	board.sequence_links.clear()
	board.socket_links.clear()
	board.vent_links.clear()
	board.vent_links_configured = true
	board.portal_switch_links.clear()
	board.goblin_routes.clear()
	board.dragon_route.clear()
	board.dragon_spawn_point = Vector2i(-1, -1)
	board.dragon_spawn_chance = 0.1
	board.patrol_avoid.clear()
	board.patrol_forbidden.clear()
	board.events.clear()
	board.logic_scripts.clear()
	board.npc_type = "card_artist"
	var result: Error
	if is_user_map:
		result = UserMaps.save_board(path, board)
	else:
		var output := PackedScene.new()
		result = output.pack(scene)
		if result == OK:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
			result = ResourceSaver.save(output, path)
	scene.free()
	if result != OK:
		_status("Ошибка создания: %s" % error_string(result))
		return
	var index := _register_level(path)
	_load_level(index)
	_status("Создана карта: %s" % path)


func _blank_rows(width: int, height: int) -> Array[String]:
	var made: Array[String] = []
	for y in range(height):
		var line := ""
		for x in range(width):
			if x == 0 or y == 0 or x == width - 1 or y == height - 1:
				line += "#"
			else:
				line += "."
		made.append(line)
	var start_x := clampi(width / 2, 1, width - 2)
	var start_y := clampi(height / 2, 1, height - 2)
	made[start_y] = _replace_cell(made[start_y], start_x, "P")
	return made


## Точка маршрута гоблина: любая клетка, по которой можно пройти
## (включая свой пост G, выход E, люк Z), кроме стен, мебели и дверей.
const ROUTE_BLOCKERS := ["#", "H", "S", "N", "B", "L", "O", "C"]

func _route_cell_ok(cell: Vector2i) -> bool:
	if cell.y < 0 or cell.y >= rows.size() or cell.x < 0 or cell.x >= rows[cell.y].length():
		return false
	var symbol := _symbol_at(cell)
	return symbol not in ROUTE_BLOCKERS and not DoorArt.is_door(symbol)


var _route_cache := {}
var _route_cache_key := ""


## Кратчайший путь между точками маршрута по проходимым клеткам
## (двери считаем проходимыми — их открывают). Пустой — пути нет.
func _route_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var key := "\n".join(rows)
	if key != _route_cache_key:
		_route_cache.clear()
		_route_cache_key = key
	var cache_key := "%s>%s" % [from, to]
	if _route_cache.has(cache_key):
		return _route_cache[cache_key]
	var came := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell == to:
			break
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var next: Vector2i = cell + d
			if came.has(next) or next.y < 0 or next.y >= rows.size() or next.x < 0 or next.x >= rows[next.y].length():
				continue
			var symbol := _symbol_at(next)
			if symbol in ROUTE_BLOCKERS and next != to:
				continue
			came[next] = cell
			queue.append(next)
	var path: Array[Vector2i] = []
	if came.has(to):
		var cell := to
		while cell != from:
			path.push_front(cell)
			cell = came[cell]
		path.push_front(from)
	_route_cache[cache_key] = path
	return path


func _map_validation_errors() -> PackedStringArray:
	var errors := PackedStringArray()
	if rows.is_empty() or rows[0].is_empty():
		errors.append("Карта пустая.")
		return errors
	var width := rows[0].length()
	var height := rows.size()
	for y in range(height):
		if rows[y].length() != width:
			errors.append("Строки карты должны быть одной длины.")
			continue
		for x in range(width):
			var symbol := rows[y][x]
			if symbol not in SYMBOLS and not DoorArt.is_door(symbol):
				errors.append("Неизвестный символ «%s» в клетке (%d, %d)." % [symbol, x, y])
			if x == 0 or y == 0 or x == width - 1 or y == height - 1:
				if symbol != "#":
					errors.append("Граница карты должна быть стеной: (%d, %d)." % [x, y])
	if "\n".join(rows).count("P") != 1:
		errors.append("На карте должен быть ровно один игрок P.")
	if "\n".join(rows).count("D") > 1:
		errors.append("На карте может быть только один непосредственный дракон D.")
	if "\n".join(rows).count("F") > 1:
		errors.append("На карте может быть только одна точка спавна дракона F.")
	if dragon_spawn_chance < 0.0 or dragon_spawn_chance > 1.0:
		errors.append("Шанс спавна дракона должен быть от 0 до 1.")

	var dragon_origins: Array[Vector2i] = _cells_of(rows, "D")
	dragon_origins.append_array(_cells_of(rows, "F"))
	for origin in dragon_origins:
		if not _dragon_origin_is_clear(origin):
			errors.append("Дракону в (%d, %d) нужно свободное место 2×2." % [origin.x, origin.y])

	for index in range(links.size()):
		var link: Dictionary = links[index]
		var button: Vector2i = link.get("button", Vector2i(-1, -1))
		var door: Vector2i = link.get("door", Vector2i(-1, -1))
		if _symbol_at(button) != "B":
			errors.append("Связь кнопки %d начинается не с B." % (index + 1))
		if not DoorArt.is_door(_symbol_at(door)):
			errors.append("Связь кнопки %d указывает не на дверь." % (index + 1))
	for index in range(plate_links.size()):
		var link: Dictionary = plate_links[index]
		var plate: Vector2i = link.get("plate", Vector2i(-1, -1))
		var door: Vector2i = link.get("door", Vector2i(-1, -1))
		if _symbol_at(plate) != "T":
			errors.append("Связь плиты %d начинается не с T." % (index + 1))
		if not DoorArt.is_door(_symbol_at(door)):
			errors.append("Связь плиты %d указывает не на дверь." % (index + 1))
	for index in range(sequence_links.size()):
		var link: Dictionary = sequence_links[index]
		for lever in link.get("levers", []):
			if _symbol_at(lever) != "L":
				errors.append("Последовательность %d: не все её точки — рычаги L." % (index + 1))
				break
		if not DoorArt.is_door(_symbol_at(link.get("door", Vector2i(-1, -1)))):
			errors.append("Последовательность %d указывает не на дверь." % (index + 1))
	for index in range(socket_links.size()):
		var link: Dictionary = socket_links[index]
		if _symbol_at(link.get("socket", Vector2i(-1, -1))) != "O":
			errors.append("Связь вентиля %d начинается не с гнезда O." % (index + 1))
		if not DoorArt.is_door(_symbol_at(link.get("door", Vector2i(-1, -1)))):
			errors.append("Связь вентиля %d указывает не на дверь." % (index + 1))
	for index in range(vent_links.size()):
		var link: Dictionary = vent_links[index]
		var first: Vector2i = link.get("first", Vector2i(-1, -1))
		var second: Vector2i = link.get("second", Vector2i(-1, -1))
		if _symbol_at(first) != "V" or _symbol_at(second) != "V" or first == second:
			errors.append("Связь вентиляции %d должна соединять две разные V." % (index + 1))
	for index in range(portal_switch_links.size()):
		var link: Dictionary = portal_switch_links[index]
		if _symbol_at(link.get("portal", Vector2i(-1, -1))) != "V":
			errors.append("Связь переключателя %d указывает не на V." % (index + 1))
		var switch_cell: Vector2i = link.get("switch", Vector2i(-1, -1))
		if _symbol_at(switch_cell) not in ["S", "L"]:
			errors.append("Связь рычага с порталом %d указывает не на рычаг." % (index + 1))
		elif sequence_links.any(func(l): return switch_cell in l.levers):
			errors.append("Рычаг %s и переключает портал, и открывает дверь — выбери что-то одно." % switch_cell)

	for index in range(goblin_routes.size()):
		var route: Dictionary = goblin_routes[index]
		var start: Vector2i = route.get("start", Vector2i(-1, -1))
		if _symbol_at(start) != "G":
			errors.append("Маршрут гоблина %d начинается не с G." % (index + 1))
		for point in route.get("points", []):
			if not point is Vector2i or not _route_cell_ok(point):
				errors.append("Маршрут гоблина %d содержит непроходимую точку." % (index + 1))
	for zone_name in ["patrol_avoid", "patrol_forbidden"]:
		var zone: Array[Vector2i] = patrol_avoid if zone_name == "patrol_avoid" else patrol_forbidden
		for cell in zone:
			if not _in_bounds(cell, width, height) or _symbol_at(cell) == "#":
				errors.append("Зона «%s» содержит клетку вне проходного поля." % zone_name)

	if not dragon_route.is_empty() and _dragon_route_anchor() == Vector2i(-1, -1):
		errors.append("Маршруту дракона нужен D или F на карте.")
	for point in dragon_route:
		if not _dragon_origin_is_clear(point):
			errors.append("Маршрут дракона содержит точку без свободного места 2×2.")

	for index in range(events.size()):
		var event: Dictionary = events[index]
		var trigger := str(event.get("trigger", ""))
		var action := str(event.get("action", ""))
		var source: Vector2i = event.get("source", Vector2i(-1, -1))
		var target: Vector2i = event.get("target", Vector2i(-1, -1))
		var expected_source := "I" if trigger == "item_picked" else "B" if trigger == "door_opened" else ""
		if expected_source.is_empty() or _symbol_at(source) != expected_source:
			errors.append("Событие %d имеет неверный источник." % (index + 1))
		if action == "spawn_item" and _symbol_at(target) not in [".", "I"]:
			errors.append("Событие предмета %d должно указывать на пол или I." % (index + 1))
		elif action == "open_doors" and not DoorArt.is_door(_symbol_at(target)):
			errors.append("Событие двери %d должно указывать на дверь." % (index + 1))
		elif action not in ["spawn_item", "open_doors"]:
			errors.append("Событие %d содержит неизвестное действие." % (index + 1))

	var logic_error := _validate_logic_scripts() if not rows.is_empty() else ""
	if not logic_error.is_empty():
		errors.append(logic_error)
	return errors


func _symbol_at(cell: Vector2i) -> String:
	if rows.is_empty() or not _in_bounds(cell, rows[0].length(), rows.size()):
		return ""
	return rows[cell.y][cell.x]


func _validate_map() -> void:
	var errors := _map_validation_errors()
	if errors.is_empty():
		validation_text.text = "Карта корректна. Можно сохранять и запускать."
		_status("Проверка пройдена: ошибок не найдено.")
	else:
		validation_text.text = "Найдено ошибок: %d\n\n%s" % [errors.size(), "\n".join(errors)]
		_status("Проверка не пройдена: %s" % errors[0])
	validation_dialog.popup_centered(Vector2i(680, 420))


func _build_logic_dialog() -> void:
	logic_dialog = AcceptDialog.new()
	logic_dialog.title = "Логика карты"
	logic_dialog.ok_button_text = "Готово"
	logic_dialog.min_size = Vector2i(820, 660)
	logic_dialog.max_size = Vector2i(1000, 660)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)

	var script_row := HBoxContainer.new()
	var script_label := Label.new()
	script_label.text = "Скрипт:"
	script_row.add_child(script_label)
	logic_script_select = OptionButton.new()
	logic_script_select.custom_minimum_size = Vector2(280, 1)
	logic_script_select.item_selected.connect(_select_logic_script)
	script_row.add_child(logic_script_select)
	script_row.add_child(_logic_button("＋", "Новый скрипт", _new_logic_script))
	script_row.add_child(_logic_button("−", "Удалить скрипт", _delete_logic_script))
	root.add_child(script_row)

	var trigger_row := HBoxContainer.new()
	var trigger_label := Label.new()
	trigger_label.text = "Когда:"
	trigger_row.add_child(trigger_label)
	logic_trigger_select = OptionButton.new()
	logic_trigger_select.add_item("Каждый ход", 0)
	logic_trigger_select.add_item("Поднят предмет", 1)
	logic_trigger_select.add_item("Открыта дверь", 2)
	logic_trigger_select.item_selected.connect(_change_logic_trigger)
	trigger_row.add_child(logic_trigger_select)
	logic_source_row = HBoxContainer.new()
	var source_label := Label.new()
	source_label.text = "Клетка:"
	logic_source_row.add_child(source_label)
	logic_source_x = SpinBox.new()
	logic_source_x.min_value = -1
	logic_source_x.max_value = 80
	logic_source_x.custom_minimum_size = Vector2(80, 1)
	logic_source_x.value_changed.connect(_change_logic_source)
	logic_source_row.add_child(logic_source_x)
	logic_source_y = SpinBox.new()
	logic_source_y.min_value = -1
	logic_source_y.max_value = 80
	logic_source_y.custom_minimum_size = Vector2(80, 1)
	logic_source_y.value_changed.connect(_change_logic_source)
	logic_source_row.add_child(logic_source_y)
	trigger_row.add_child(logic_source_row)
	root.add_child(trigger_row)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(380, 1)
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logic_block_list = ItemList.new()
	logic_block_list.custom_minimum_size = Vector2(380, 300)
	logic_block_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logic_block_list.item_selected.connect(_on_logic_block_selected)
	left.add_child(logic_block_list)
	var block_buttons := HBoxContainer.new()
	for entry in [["Если", "if"], ["Иначе", "else"], ["Пока", "while"], ["Действие", "action"], ["Конец", "end"]]:
		block_buttons.add_child(_logic_button(entry[0], "Добавить блок «%s»" % entry[0], _add_logic_block.bind(entry[1])))
	block_buttons.add_child(_logic_button("Удалить", "Удалить выбранный блок", _delete_logic_block))
	left.add_child(block_buttons)
	body.add_child(left)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	logic_block_title = Label.new()
	logic_block_title.text = "Выбери блок"
	right.add_child(logic_block_title)

	logic_cond_box = VBoxContainer.new()
	logic_cond_box.add_theme_constant_override("separation", 6)
	logic_cond_type = OptionButton.new()
	logic_cond_type.add_item("Флаг", 0)
	logic_cond_type.add_item("Предмет", 1)
	logic_cond_type.add_item("Счётчик", 2)
	logic_cond_type.add_item("Дверь открыта", 3)
	logic_cond_type.item_selected.connect(_sync_logic_block)
	logic_cond_box.add_child(_logic_row("Тип:", logic_cond_type))
	logic_cond_name = LineEdit.new()
	logic_cond_name.text_changed.connect(_sync_logic_block)
	logic_cond_name_row = _logic_row("Имя:", logic_cond_name)
	logic_cond_box.add_child(logic_cond_name_row)
	logic_cond_flag_value = OptionButton.new()
	logic_cond_flag_value.add_item("Включён", 0)
	logic_cond_flag_value.add_item("Выключен", 1)
	logic_cond_flag_value.item_selected.connect(_sync_logic_block)
	logic_cond_flag_row = _logic_row("Значение:", logic_cond_flag_value)
	logic_cond_box.add_child(logic_cond_flag_row)
	var counter_inner := HBoxContainer.new()
	logic_cond_op = OptionButton.new()
	for op in [">=", "==", "<=", ">", "<"]:
		logic_cond_op.add_item(op)
	logic_cond_op.item_selected.connect(_sync_logic_block)
	counter_inner.add_child(logic_cond_op)
	logic_cond_number = SpinBox.new()
	logic_cond_number.min_value = -999
	logic_cond_number.max_value = 999
	logic_cond_number.custom_minimum_size = Vector2(90, 1)
	logic_cond_number.value_changed.connect(_sync_logic_block)
	counter_inner.add_child(logic_cond_number)
	logic_cond_counter_row = _logic_row("Счётчик:", counter_inner)
	logic_cond_box.add_child(logic_cond_counter_row)
	var door_inner := HBoxContainer.new()
	logic_cond_door_x = SpinBox.new()
	logic_cond_door_x.min_value = -1
	logic_cond_door_x.max_value = 80
	logic_cond_door_x.custom_minimum_size = Vector2(80, 1)
	logic_cond_door_x.value_changed.connect(_sync_logic_block)
	door_inner.add_child(logic_cond_door_x)
	logic_cond_door_y = SpinBox.new()
	logic_cond_door_y.min_value = -1
	logic_cond_door_y.max_value = 80
	logic_cond_door_y.custom_minimum_size = Vector2(80, 1)
	logic_cond_door_y.value_changed.connect(_sync_logic_block)
	door_inner.add_child(logic_cond_door_y)
	logic_cond_door_row = _logic_row("Клетка:", door_inner)
	logic_cond_box.add_child(logic_cond_door_row)
	right.add_child(logic_cond_box)

	logic_act_box = VBoxContainer.new()
	logic_act_box.add_theme_constant_override("separation", 6)
	logic_act_type = OptionButton.new()
	logic_act_type.add_item("Флаг", 0)
	logic_act_type.add_item("Предмет", 1)
	logic_act_type.add_item("Открыть двери", 2)
	logic_act_type.add_item("Сообщение", 3)
	logic_act_type.add_item("Счётчик", 4)
	logic_act_type.item_selected.connect(_sync_logic_block)
	logic_act_box.add_child(_logic_row("Тип:", logic_act_type))
	logic_act_name = LineEdit.new()
	logic_act_name.text_changed.connect(_sync_logic_block)
	logic_act_name_row = _logic_row("Имя:", logic_act_name)
	logic_act_box.add_child(logic_act_name_row)
	logic_act_flag_value = OptionButton.new()
	logic_act_flag_value.add_item("Включить", 0)
	logic_act_flag_value.add_item("Выключить", 1)
	logic_act_flag_value.item_selected.connect(_sync_logic_block)
	logic_act_flag_row = _logic_row("Флаг:", logic_act_flag_value)
	logic_act_box.add_child(logic_act_flag_row)
	var doors_inner := HBoxContainer.new()
	logic_act_door_x = SpinBox.new()
	logic_act_door_x.min_value = -1
	logic_act_door_x.max_value = 80
	logic_act_door_x.custom_minimum_size = Vector2(80, 1)
	logic_act_door_x.value_changed.connect(_sync_logic_block)
	doors_inner.add_child(logic_act_door_x)
	logic_act_door_y = SpinBox.new()
	logic_act_door_y.min_value = -1
	logic_act_door_y.max_value = 80
	logic_act_door_y.custom_minimum_size = Vector2(80, 1)
	logic_act_door_y.value_changed.connect(_sync_logic_block)
	doors_inner.add_child(logic_act_door_y)
	logic_act_doors_row = _logic_row("Клетка:", doors_inner)
	logic_act_box.add_child(logic_act_doors_row)
	logic_act_message = LineEdit.new()
	logic_act_message.text_changed.connect(_sync_logic_block)
	logic_act_message_row = _logic_row("Текст:", logic_act_message)
	logic_act_box.add_child(logic_act_message_row)
	var delta_inner := HBoxContainer.new()
	logic_act_delta = SpinBox.new()
	logic_act_delta.min_value = -999
	logic_act_delta.max_value = 999
	logic_act_delta.value = 1
	logic_act_delta.custom_minimum_size = Vector2(90, 1)
	logic_act_delta.value_changed.connect(_sync_logic_block)
	delta_inner.add_child(logic_act_delta)
	logic_act_counter_row = _logic_row("Прибавка:", delta_inner)
	logic_act_box.add_child(logic_act_counter_row)
	right.add_child(logic_act_box)
	body.add_child(right)
	root.add_child(body)

	var hint := Label.new()
	hint.text = "Блоки идут сверху вниз. «Если» и «Пока» закрываются блоком «Конец»; «Иначе» ставится внутри «Если» до «Конца»."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(hint)
	logic_dialog.add_child(root)
	logic_dialog.visibility_changed.connect(_on_logic_visibility_changed)
	add_child(logic_dialog)
	_clear_logic_editor()


func _logic_button(text: String, hint: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.tooltip_text = hint
	button.pressed.connect(callback)
	return button


func _logic_row(text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(90, 1)
	row.add_child(label)
	row.add_child(control)
	return row


func _open_logic() -> void:
	_logic_snapshot = _snapshot()
	_refresh_logic_script_select()
	if logic_scripts.is_empty():
		_clear_logic_editor()
	else:
		var index := clampi(logic_script_select.selected, 0, logic_scripts.size() - 1)
		logic_script_select.select(index)
		_select_logic_script(index)
	logic_dialog.popup_centered(Vector2i(860, 680))


func _on_logic_visibility_changed() -> void:
	if logic_dialog.visible or _logic_snapshot.is_empty():
		return
	if logic_scripts != _logic_snapshot.get("logic_scripts", []):
		undo_stack.append(_logic_snapshot)
		if undo_stack.size() > 60:
			undo_stack.pop_front()
		redo_stack.clear()
		dirty = true
	_logic_snapshot = {}


func _clear_logic_editor() -> void:
	if logic_block_list == null:
		return
	logic_block_list.clear()
	logic_block_title.text = "Создай скрипт кнопкой ＋"
	logic_cond_box.hide()
	logic_act_box.hide()


func _refresh_logic_script_select() -> void:
	if logic_script_select == null:
		return
	var previous := logic_script_select.selected
	logic_script_select.clear()
	for script in logic_scripts:
		logic_script_select.add_item(str(script.get("name", "Скрипт")))
	if previous >= 0 and previous < logic_scripts.size():
		logic_script_select.select(previous)


func _current_logic_script() -> Dictionary:
	var index := logic_script_select.selected if logic_script_select != null else -1
	if index < 0 or index >= logic_scripts.size():
		return {}
	return logic_scripts[index]


func _new_logic_script() -> void:
	logic_scripts.append({
		"name": "Скрипт %d" % (logic_scripts.size() + 1),
		"trigger": "turn",
		"source": Vector2i(-1, -1),
		"blocks": [],
	})
	_refresh_logic_script_select()
	logic_script_select.select(logic_scripts.size() - 1)
	_select_logic_script(logic_scripts.size() - 1)
	_mark_logic_changed()


func _delete_logic_script() -> void:
	var index := logic_script_select.selected
	if index < 0 or index >= logic_scripts.size():
		return
	logic_scripts.remove_at(index)
	_refresh_logic_script_select()
	if logic_scripts.is_empty():
		_clear_logic_editor()
	else:
		var next := clampi(index, 0, logic_scripts.size() - 1)
		logic_script_select.select(next)
		_select_logic_script(next)
	_mark_logic_changed()


func _select_logic_script(index: int) -> void:
	if index < 0 or index >= logic_scripts.size():
		_clear_logic_editor()
		return
	_logic_sync = true
	var script: Dictionary = logic_scripts[index]
	match str(script.get("trigger", "turn")):
		"item_picked":
			logic_trigger_select.select(1)
		"door_opened":
			logic_trigger_select.select(2)
		_:
			logic_trigger_select.select(0)
	var source: Vector2i = script.get("source", Vector2i(-1, -1))
	logic_source_x.value = source.x
	logic_source_y.value = source.y
	_update_logic_source_visibility()
	_refresh_logic_block_list()
	_logic_sync = false


func _change_logic_trigger(index: int) -> void:
	if _logic_sync:
		return
	var script := _current_logic_script()
	if script.is_empty():
		return
	script["trigger"] = ["turn", "item_picked", "door_opened"][clampi(index, 0, 2)]
	if index == 0:
		script["source"] = Vector2i(-1, -1)
	else:
		script["source"] = Vector2i(int(logic_source_x.value), int(logic_source_y.value))
	_update_logic_source_visibility()
	_mark_logic_changed()


func _change_logic_source(_value: float) -> void:
	if _logic_sync:
		return
	var script := _current_logic_script()
	if script.is_empty() or str(script.get("trigger", "turn")) == "turn":
		return
	script["source"] = Vector2i(int(logic_source_x.value), int(logic_source_y.value))
	_mark_logic_changed()


func _update_logic_source_visibility() -> void:
	logic_source_row.visible = logic_trigger_select.selected != 0


func _refresh_logic_block_list() -> void:
	logic_block_list.clear()
	var script := _current_logic_script()
	if script.is_empty():
		return
	var depth := 0
	var blocks: Array = script.get("blocks", [])
	for index in range(blocks.size()):
		var block: Dictionary = blocks[index]
		var type := str(block.get("type", ""))
		var display_depth := depth - 1 if type in ["else", "end"] else depth
		display_depth = maxi(0, display_depth)
		logic_block_list.add_item("    ".repeat(display_depth) + _describe_logic_block(block))
		logic_block_list.set_item_metadata(index, index)
		if type in ["if", "while"]:
			depth += 1
		elif type == "end":
			depth = maxi(0, depth - 1)


func _add_logic_block(type: String) -> void:
	var script := _current_logic_script()
	if script.is_empty():
		_status("Сначала создай скрипт кнопкой ＋.")
		return
	var blocks: Array = script.get("blocks", [])
	match type:
		"if":
			blocks.append({"type": "if", "condition": {"kind": "flag", "name": "", "value": true}})
		"else":
			blocks.append({"type": "else"})
		"while":
			blocks.append({"type": "while", "condition": {"kind": "counter", "name": "visits", "op": "<", "value": 3}})
		"action":
			blocks.append({"type": "action", "action": {"kind": "message", "text": ""}})
		"end":
			blocks.append({"type": "end"})
	script["blocks"] = blocks
	_refresh_logic_block_list()
	logic_block_list.select(blocks.size() - 1)
	_on_logic_block_selected(blocks.size() - 1)
	_mark_logic_changed()


func _delete_logic_block() -> void:
	var script := _current_logic_script()
	if script.is_empty():
		return
	var selected := logic_block_list.get_selected_items()
	if selected.is_empty():
		return
	var index := int(logic_block_list.get_item_metadata(selected[0]))
	var blocks: Array = script.get("blocks", [])
	if index < 0 or index >= blocks.size():
		return
	blocks.remove_at(index)
	script["blocks"] = blocks
	_refresh_logic_block_list()
	if not blocks.is_empty():
		logic_block_list.select(clampi(index, 0, blocks.size() - 1))
		_on_logic_block_selected(clampi(index, 0, blocks.size() - 1))
	else:
		_on_logic_block_selected(-1)
	_mark_logic_changed()


func _selected_logic_block() -> Dictionary:
	var script := _current_logic_script()
	if script.is_empty() or logic_block_list == null:
		return {}
	var selected := logic_block_list.get_selected_items()
	if selected.is_empty():
		return {}
	var index := int(logic_block_list.get_item_metadata(selected[0]))
	var blocks: Array = script.get("blocks", [])
	if index < 0 or index >= blocks.size():
		return {}
	return blocks[index]


func _on_logic_block_selected(index: int) -> void:
	_logic_sync = true
	var block := _selected_logic_block()
	logic_cond_box.hide()
	logic_act_box.hide()
	if block.is_empty():
		logic_block_title.text = "Выбери блок"
	else:
		match str(block.get("type", "")):
			"if", "while":
				logic_block_title.text = "Условие «Если»" if str(block.get("type", "")) == "if" else "Цикл «Пока»"
				logic_cond_box.show()
				_load_condition_ui(block.get("condition", {}))
			"action":
				logic_block_title.text = "Действие"
				logic_act_box.show()
				_load_action_ui(block.get("action", {}))
			"else":
				logic_block_title.text = "Иначе"
			"end":
				logic_block_title.text = "Конец блока"
	_logic_sync = false


func _load_condition_ui(condition: Dictionary) -> void:
	var kind := str(condition.get("kind", "flag"))
	logic_cond_type.select({"flag": 0, "item": 1, "counter": 2, "door": 3}.get(kind, 0))
	logic_cond_name.text = str(condition.get("name", ""))
	logic_cond_flag_value.select(0 if bool(condition.get("value", true)) else 1)
	var ops := [">=", "==", "<=", ">", "<"]
	logic_cond_op.select(maxi(0, ops.find(str(condition.get("op", ">=")))))
	logic_cond_number.value = int(condition.get("value", 0))
	var cell: Vector2i = condition.get("cell", Vector2i(-1, -1))
	logic_cond_door_x.value = cell.x
	logic_cond_door_y.value = cell.y
	_update_condition_rows()


func _load_action_ui(action: Dictionary) -> void:
	var kind := str(action.get("kind", "flag"))
	logic_act_type.select({"flag": 0, "item": 1, "doors": 2, "message": 3, "counter": 4}.get(kind, 0))
	logic_act_name.text = str(action.get("name", ""))
	logic_act_flag_value.select(0 if bool(action.get("value", true)) else 1)
	var cell: Vector2i = action.get("cell", Vector2i(-1, -1))
	logic_act_door_x.value = cell.x
	logic_act_door_y.value = cell.y
	logic_act_message.text = str(action.get("text", ""))
	logic_act_delta.value = int(action.get("delta", 1))
	_update_action_rows()


func _update_condition_rows() -> void:
	var kind := logic_cond_type.selected
	logic_cond_name_row.visible = kind in [0, 1, 2]
	logic_cond_flag_row.visible = kind == 0
	logic_cond_counter_row.visible = kind == 2
	logic_cond_door_row.visible = kind == 3


func _update_action_rows() -> void:
	var kind := logic_act_type.selected
	logic_act_name_row.visible = kind in [0, 1, 4]
	logic_act_flag_row.visible = kind == 0
	logic_act_doors_row.visible = kind == 2
	logic_act_message_row.visible = kind == 3
	logic_act_counter_row.visible = kind == 4


func _sync_logic_block(_value = null) -> void:
	if _logic_sync:
		return
	var block := _selected_logic_block()
	if block.is_empty():
		return
	match str(block.get("type", "")):
		"if", "while":
			block["condition"] = _condition_from_ui()
			_update_condition_rows()
		"action":
			block["action"] = _action_from_ui()
			_update_action_rows()
		_:
			return
	_update_logic_block_text()
	_mark_logic_changed()


func _condition_from_ui() -> Dictionary:
	var kind := clampi(logic_cond_type.selected, 0, 3)
	var condition := {"kind": ["flag", "item", "counter", "door"][kind]}
	if kind == 3:
		condition["cell"] = Vector2i(int(logic_cond_door_x.value), int(logic_cond_door_y.value))
	else:
		condition["name"] = logic_cond_name.text.strip_edges()
	if kind == 0:
		condition["value"] = logic_cond_flag_value.selected == 0
	elif kind == 2:
		condition["op"] = [">=", "==", "<=", ">", "<"][clampi(logic_cond_op.selected, 0, 4)]
		condition["value"] = int(logic_cond_number.value)
	return condition


func _action_from_ui() -> Dictionary:
	var kind := clampi(logic_act_type.selected, 0, 4)
	var action := {"kind": ["flag", "item", "doors", "message", "counter"][kind]}
	match kind:
		0:
			action["name"] = logic_act_name.text.strip_edges()
			action["value"] = logic_act_flag_value.selected == 0
		1:
			action["name"] = logic_act_name.text.strip_edges()
		2:
			action["cell"] = Vector2i(int(logic_act_door_x.value), int(logic_act_door_y.value))
		3:
			action["text"] = logic_act_message.text
		4:
			action["name"] = logic_act_name.text.strip_edges()
			action["delta"] = int(logic_act_delta.value)
	return action


func _update_logic_block_text() -> void:
	var selected := logic_block_list.get_selected_items()
	if selected.is_empty():
		return
	var item := selected[0]
	var index := int(logic_block_list.get_item_metadata(item))
	var blocks: Array = _current_logic_script().get("blocks", [])
	if index < 0 or index >= blocks.size():
		return
	logic_block_list.set_item_text(item, "    ".repeat(_logic_depth_at(blocks, index)) + _describe_logic_block(blocks[index]))


func _logic_depth_at(blocks: Array, target: int) -> int:
	var depth := 0
	for index in range(target):
		var type := str(blocks[index].get("type", ""))
		if type in ["if", "while"]:
			depth += 1
		elif type == "end":
			depth = maxi(0, depth - 1)
	if str(blocks[target].get("type", "")) in ["else", "end"]:
		depth = maxi(0, depth - 1)
	return depth


func _describe_logic_block(block: Dictionary) -> String:
	match str(block.get("type", "")):
		"if":
			return "Если: " + _describe_condition(block.get("condition", {}))
		"while":
			return "Пока: " + _describe_condition(block.get("condition", {}))
		"else":
			return "Иначе"
		"end":
			return "Конец"
		"action":
			return "Действие: " + _describe_action(block.get("action", {}))
	return "?"


func _describe_condition(condition: Dictionary) -> String:
	match str(condition.get("kind", "flag")):
		"flag":
			return "флаг «%s» = %s" % [condition.get("name", ""), "вкл" if bool(condition.get("value", true)) else "выкл"]
		"item":
			return "есть предмет «%s»" % condition.get("name", "")
		"counter":
			return "счётчик «%s» %s %d" % [condition.get("name", ""), condition.get("op", ">="), int(condition.get("value", 0))]
		"door":
			var cell: Vector2i = condition.get("cell", Vector2i(-1, -1))
			return "дверь открыта (%d, %d)" % [cell.x, cell.y]
	return "?"


func _describe_action(action: Dictionary) -> String:
	match str(action.get("kind", "flag")):
		"flag":
			return "флаг «%s» = %s" % [action.get("name", ""), "вкл" if bool(action.get("value", true)) else "выкл"]
		"item":
			return "выдать «%s»" % action.get("name", "")
		"doors":
			var cell: Vector2i = action.get("cell", Vector2i(-1, -1))
			return "открыть двери (%d, %d)" % [cell.x, cell.y]
		"message":
			return "сообщение «%s»" % action.get("text", "")
		"counter":
			return "счётчик «%s» += %d" % [action.get("name", ""), int(action.get("delta", 1))]
	return "?"


func _mark_logic_changed() -> void:
	dirty = true
	_status("Логика изменена. Сохрани карту.")


func _validate_logic_scripts() -> String:
	var width := rows[0].length()
	var height := rows.size()
	for script_index in range(logic_scripts.size()):
		var script: Dictionary = logic_scripts[script_index]
		var stack: Array[String] = []
		var blocks: Array = script.get("blocks", [])
		for block_index in range(blocks.size()):
			var block: Dictionary = blocks[block_index]
			var type := str(block.get("type", ""))
			if type in ["if", "while"]:
				var condition: Dictionary = block.get("condition", {})
				var condition_kind := str(condition.get("kind", "flag"))
				if condition_kind in ["flag", "item", "counter"] and str(condition.get("name", "")).is_empty():
					return "Скрипт %d: у условия не задано имя." % (script_index + 1)
				if condition_kind == "door" and not _in_bounds(condition.get("cell", Vector2i(-1, -1)), width, height):
					return "Скрипт %d: дверь условия вне карты." % (script_index + 1)
				stack.append(type)
			elif type == "end":
				if stack.is_empty():
					return "Скрипт %d: лишний «Конец»." % (script_index + 1)
				stack.pop_back()
			elif type == "else":
				if stack.is_empty() or stack.back() != "if":
					return "Скрипт %d: «Иначе» вне условия." % (script_index + 1)
			elif type == "action":
				var action: Dictionary = block.get("action", {})
				var action_kind := str(action.get("kind", "flag"))
				if action_kind in ["flag", "item", "counter"] and str(action.get("name", "")).is_empty():
					return "Скрипт %d: у действия не задано имя." % (script_index + 1)
				if action_kind == "doors" and not _in_bounds(action.get("cell", Vector2i(-1, -1)), width, height):
					return "Скрипт %d: дверь действия вне карты." % (script_index + 1)
			else:
				return "Скрипт %d: неизвестный блок." % (script_index + 1)
		if not stack.is_empty():
			return "Скрипт %d: не закрыт блок." % (script_index + 1)
	return ""


func _open_resize() -> void:
	width_spin.value = rows[0].length()
	height_spin.value = rows.size()
	resize_dialog.popup_centered(Vector2i(380, 190))


func _apply_resize() -> void:
	var width := int(width_spin.value)
	var height := int(height_spin.value)
	if width == rows[0].length() and height == rows.size():
		return
	_push_history()
	var resized: Array[String] = []
	for y in range(height):
		var line: Array[String] = []
		for x in range(width):
			var symbol := "."
			if y < rows.size() and x < rows[y].length():
				symbol = rows[y][x]
			line.append(symbol)
		if y == 0 or y == height - 1:
			line.clear()
			for x in range(width):
				line.append("#")
		else:
			line[0] = "#"
			line[width - 1] = "#"
		resized.append("".join(line))
	var player_cells := _cells_of(resized, "P")
	if player_cells.is_empty():
		var placed := false
		for y in range(1, height - 1):
			for x in range(1, width - 1):
				if resized[y][x] == ".":
					resized[y] = _replace_cell(resized[y], x, "P")
					placed = true
					break
			if placed:
				break
	rows = resized
	links = links.filter(func(link): return _in_bounds(link.button, width, height) and _in_bounds(link.door, width, height))
	plate_links = plate_links.filter(func(link): return _in_bounds(link.plate, width, height) and _in_bounds(link.door, width, height))
	sequence_links = sequence_links.filter(func(link): return _in_bounds(link.door, width, height) and link.levers.all(func(l): return _in_bounds(l, width, height)))
	socket_links = socket_links.filter(func(link): return _in_bounds(link.socket, width, height) and _in_bounds(link.door, width, height))
	vent_links = vent_links.filter(func(link): return _in_bounds(link.first, width, height) and _in_bounds(link.second, width, height))
	events = events.filter(func(event): return _in_bounds(event.source, width, height) and _in_bounds(event.target, width, height))
	patrol_avoid = patrol_avoid.filter(func(cell): return _in_bounds(cell, width, height))
	patrol_forbidden = patrol_forbidden.filter(func(cell): return _in_bounds(cell, width, height))
	var kept_routes: Array[Dictionary] = []
	for route in goblin_routes:
		if not _in_bounds(route.start, width, height):
			continue
		var points: Array[Vector2i] = []
		for point in route.points:
			if _in_bounds(point, width, height):
				points.append(point)
		var kept := {"start": route.start, "points": points}
		if route.has("face"):
			kept["face"] = route.face
		kept_routes.append(kept)
	goblin_routes = kept_routes
	dragon_route = dragon_route.filter(func(point): return _in_bounds(point, width, height))
	if not _in_bounds(dragon_spawn_point, width, height):
		dragon_spawn_point = Vector2i(-1, -1)
	selected_button = Vector2i(-1, -1)
	dirty = true
	_refresh_canvas()
	_status("Размер карты: %d×%d. Сохрани изменения." % [width, height])


func _cells_of(source: Array[String], symbol: String) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y in range(source.size()):
		for x in range(source[y].length()):
			if source[y][x] == symbol:
				found.append(Vector2i(x, y))
	return found


func _find_cell(symbol: String) -> Vector2i:
	var found := _cells_of(rows, symbol)
	return found[0] if not found.is_empty() else Vector2i(-1, -1)


func _replace_cell(line: String, x: int, symbol: String) -> String:
	return line.substr(0, x) + symbol + line.substr(x + 1)


func _in_bounds(cell: Vector2i, width: int, height: int) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func _refresh_canvas() -> void:
	if rows.is_empty():
		return
	canvas.custom_minimum_size = Vector2(rows[0].length() * TILE, rows.size() * TILE)
	_update_canvas_size()
	canvas.queue_redraw()


func _update_canvas_size() -> void:
	if rows.is_empty() or scroll == null or center == null:
		return
	var map_size := Vector2(rows[0].length() * TILE, rows.size() * TILE)
	# Keep the drawing area at least viewport-sized so a small map sits in the middle.
	center.custom_minimum_size = Vector2(maxf(map_size.x, scroll.size.x), maxf(map_size.y, scroll.size.y))


func _center_view(announce := true) -> void:
	if scroll == null or center == null:
		return
	scroll.scroll_horizontal = int(maxf(0.0, (center.size.x - scroll.size.x) / 2.0))
	scroll.scroll_vertical = int(maxf(0.0, (center.size.y - scroll.size.y) / 2.0))
	if announce:
		_status("Карта по центру. Колесо — прокрутка, средняя кнопка — перетаскивание, стрелки — сдвиг.")


func _snapshot() -> Dictionary:
	return {
		"rows": rows.duplicate(),
		"links": links.duplicate(true),
		"plate_links": plate_links.duplicate(true),
		"sequence_links": sequence_links.duplicate(true),
		"socket_links": socket_links.duplicate(true),
		"vent_links": vent_links.duplicate(true),
		"portal_switch_links": portal_switch_links.duplicate(true),
		"goblin_routes": goblin_routes.duplicate(true),
		"dragon_route": dragon_route.duplicate(),
		"dragon_spawn_point": dragon_spawn_point,
		"dragon_spawn_chance": dragon_spawn_chance,
		"patrol_avoid": patrol_avoid.duplicate(),
		"patrol_forbidden": patrol_forbidden.duplicate(),
		"events": events.duplicate(true),
		"logic_scripts": logic_scripts.duplicate(true),
		"npc_type": npc_type,
	}


func _push_history() -> void:
	if _suspend_history:
		return
	undo_stack.append(_snapshot())
	if undo_stack.size() > 60:
		undo_stack.pop_front()
	redo_stack.clear()


func _restore(state: Dictionary) -> void:
	_suspend_history = true
	rows.assign(state.rows)
	links.assign(state.links.duplicate(true))
	plate_links.assign(state.plate_links.duplicate(true))
	sequence_links.assign(state.get("sequence_links", []).duplicate(true))
	socket_links.assign(state.get("socket_links", []).duplicate(true))
	vent_links.assign(state.vent_links.duplicate(true))
	portal_switch_links.assign(state.get("portal_switch_links", []).duplicate(true))
	goblin_routes.assign(state.goblin_routes.duplicate(true))
	dragon_route.assign(state.get("dragon_route", []))
	dragon_spawn_point = state.get("dragon_spawn_point", Vector2i(-1, -1))
	dragon_spawn_chance = float(state.get("dragon_spawn_chance", 0.1))
	patrol_avoid.assign(state.patrol_avoid)
	patrol_forbidden.assign(state.patrol_forbidden)
	events.assign(state.events.duplicate(true))
	logic_scripts.assign(state.get("logic_scripts", []).duplicate(true))
	npc_type = state.npc_type
	_sync_npc_select()
	if logic_dialog != null and logic_dialog.visible:
		_refresh_logic_script_select()
		if logic_scripts.is_empty():
			_clear_logic_editor()
		else:
			var index := clampi(logic_script_select.selected, 0, logic_scripts.size() - 1)
			logic_script_select.select(index)
			_select_logic_script(index)
	selected_button = Vector2i(-1, -1)
	_sequence_pending.clear()
	dirty = true
	_refresh_canvas()
	_suspend_history = false


func _undo() -> void:
	# Сначала отменяется недонабранная цепочка рычагов.
	if not _sequence_pending.is_empty():
		_sequence_pending.clear()
		selected_button = Vector2i(-1, -1)
		canvas.queue_redraw()
		_status("Набор рычагов сброшен.")
		return
	if undo_stack.is_empty():
		_status("Нечего отменять.")
		return
	redo_stack.append(_snapshot())
	_restore(undo_stack.pop_back())
	_status("Отменено. Ctrl+Y — повторить.")


func _redo() -> void:
	if redo_stack.is_empty():
		_status("Нечего повторять.")
		return
	undo_stack.append(_snapshot())
	_restore(redo_stack.pop_back())
	_status("Повторено.")


func _sync_npc_select() -> void:
	if npc_type_select == null:
		return
	for index in NPC_TYPES.size():
		if NPC_TYPES[index].id == npc_type:
			npc_type_select.select(index)
			return
	npc_type_select.select(0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		var step := TILE * (6 if event.shift_pressed else 2)
		match event.keycode:
			KEY_LEFT:
				scroll.scroll_horizontal -= step
			KEY_RIGHT:
				scroll.scroll_horizontal += step
			KEY_UP:
				scroll.scroll_vertical -= step
			KEY_DOWN:
				scroll.scroll_vertical += step
		get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_HOME:
		_center_view()
		get_viewport().set_input_as_handled()
		return
	if not (event.ctrl_pressed or event.meta_pressed):
		return
	if event.keycode == KEY_Z:
		if event.shift_pressed:
			_redo()
		else:
			_undo()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_Y:
		_redo()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_N:
		_open_new_map()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_S:
		_save()
		get_viewport().set_input_as_handled()


func _refresh_level_entries() -> void:
	level_entries.assign(LEVEL_SCENES.duplicate(true))
	var scanned: Array[Dictionary] = []
	_scan_level_dir("res://scenes/levels", scanned)
	_scan_level_dir(UserMaps.directory(), scanned)
	scanned.sort_custom(func(a, b): return String(a.name).naturalnocasecmp_to(String(b.name)) < 0)
	level_entries.append_array(scanned)
	if level_select != null:
		level_select.clear()
		for entry in level_entries:
			level_select.add_item(entry.name)
		current_level_index = clampi(current_level_index, 0, level_entries.size() - 1)
		level_select.select(current_level_index)


func _scan_level_dir(path: String, scanned: Array[Dictionary]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var file := dir.get_next()
	while not file.is_empty():
		var full := path.path_join(file)
		if dir.current_is_dir():
			if not file.begins_with("."):
				_scan_level_dir(full, scanned)
		elif (file.ends_with(".tscn") or file.ends_with("." + UserMaps.EXT)) and not _has_level_path(full):
			scanned.append({"name": file.get_basename(), "path": full})
		file = dir.get_next()
	dir.list_dir_end()


func _has_level_path(path: String) -> bool:
	for entry in level_entries:
		if entry.path == path:
			return true
	return false


func _register_level(path: String) -> int:
	for index in range(level_entries.size()):
		if level_entries[index].path == path:
			return index
	level_entries.append({"name": path.get_file().get_basename(), "path": path})
	if level_select != null:
		level_select.add_item(level_entries.back().name)
	return level_entries.size() - 1


func _select_level(index: int) -> void:
	# Несохранённые правки просто теряются: переключение не блокируем.
	var lost := dirty
	dirty = false
	_load_level(index)
	if lost:
		_status("Карта переключена, несохранённые правки прошлой карты отброшены.")


func _load_level(index: int) -> void:
	if index < 0 or index >= level_entries.size():
		return
	var target_path: String = level_entries[index].path
	var scene: Node
	if target_path.get_extension() == UserMaps.EXT:
		scene = UserMaps.instantiate(target_path)
	else:
		var source_path := target_path if ResourceLoader.exists(target_path) else BASE_SCENE_PATH
		var packed := ResourceLoader.load(source_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if packed != null:
			scene = packed.instantiate()
	if scene == null:
		_status("Не удалось открыть карту уровня.")
		return
	var board: GridBoard = scene.get_node("Board")
	rows.assign(board.layout.strip_edges().split("\n", false))
	dragon_spawn_point = _find_cell("F")
	dragon_spawn_chance = board.dragon_spawn_chance
	links.assign(board.button_links.duplicate(true))
	plate_links.assign(board.plate_links.duplicate(true))
	sequence_links.assign(board.sequence_links.duplicate(true))
	socket_links.assign(board.socket_links.duplicate(true))
	goblin_routes.assign(board.goblin_routes.duplicate(true))
	dragon_route.assign(board.dragon_route)
	patrol_avoid.assign(board.patrol_avoid)
	patrol_forbidden.assign(board.patrol_forbidden)
	events.assign(board.events.duplicate(true))
	logic_scripts.assign(board.logic_scripts.duplicate(true))
	portal_switch_links.assign(board.portal_switch_links.duplicate(true))
	npc_type = board.npc_type
	if npc_type.is_empty():
		var scene_npc := scene.get_node_or_null("CardArtist") as DialogueNPC
		if scene_npc != null and not scene_npc.speaker_id.is_empty():
			npc_type = scene_npc.speaker_id
	vent_links.clear()
	if board.vent_links_configured:
		vent_links.assign(board.vent_links.duplicate(true))
	else:
		var vents: Array[Vector2i] = []
		for y in range(rows.size()):
			for x in range(rows[y].length()):
				if rows[y][x] == "V":
					vents.append(Vector2i(x, y))
		for vent_index in range(0, vents.size() - 1, 2):
			vent_links.append({"first": vents[vent_index], "second": vents[vent_index + 1]})
	scene.free()
	current_scene_path = target_path
	current_level_index = index
	level_select.select(index)
	_sync_npc_select()
	dirty = false
	linking = false
	linking_vents = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	_sequence_pending.clear()
	selected_button = Vector2i(-1, -1)
	zone_mode = 0
	zone_select.select(0)
	undo_stack.clear()
	redo_stack.clear()
	_refresh_canvas()
	_center_view.call_deferred(false)


func _draw_map() -> void:
	var font := ThemeDB.fallback_font
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			var symbol := rows[y][x]
			var index := SYMBOLS.find(symbol)
			var rect := Rect2(x * TILE, y * TILE, TILE, TILE)
			if symbol == "#":
				canvas.draw_texture_rect(GridBoard.FLOOR_TILE, rect, false)
				canvas.draw_rect(rect, Color("#3a292d"))
				canvas.draw_texture_rect_region(WALL_AUTOTILE, rect, _wall_region(Vector2i(x, y)))
				continue
			var preview: Texture2D = DoorArt.CLOSED.get(symbol) if DoorArt.CLOSED.has(symbol) else MechanismArt.PREVIEWS.get(symbol)
			if preview:
				canvas.draw_texture_rect(GridBoard.FLOOR_TILE, rect, false)
				canvas.draw_texture_rect(preview, rect, false)
				if symbol == "O":
					GridBoard.draw_socket_hint(canvas, rect)
				continue
			canvas.draw_rect(rect, COLORS[index] if index >= 0 else Color.MAGENTA)
			canvas.draw_rect(rect, Color("#444653"), false)
			if symbol != "." and symbol != "#":
				canvas.draw_string(font, rect.position + Vector2(6, 18), symbol,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.BLACK)
	for cell in patrol_avoid:
		canvas.draw_rect(Rect2(Vector2(cell * TILE), Vector2.ONE * TILE), Color(0.95, 0.7, 0.15, 0.38))
	for cell in patrol_forbidden:
		canvas.draw_rect(Rect2(Vector2(cell * TILE), Vector2.ONE * TILE), Color(0.25, 0.75, 0.95, 0.45))
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			if rows[y][x] == "F":
				var center := Vector2(Vector2i(x, y) * TILE) + Vector2.ONE * TILE / 2
				canvas.draw_circle(center, TILE * 0.32, Color(1.0, 0.75, 0.22, 0.5))
				canvas.draw_arc(center, TILE * 0.32, 0.0, TAU, 20, Color("#ffe08a"), 2.0)
	for link in links:
		canvas.draw_line(Vector2(link.button * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.door * TILE) + Vector2.ONE * TILE / 2, Color("#60e8ff"), 3)
	for link in plate_links:
		canvas.draw_line(Vector2(link.plate * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.door * TILE) + Vector2.ONE * TILE / 2, Color("#a9e788"), 3)
	for link in socket_links:
		canvas.draw_line(Vector2(link.socket * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.door * TILE) + Vector2.ONE * TILE / 2, Color("#ffd166"), 3)
	var seq_font := ThemeDB.fallback_font
	var sequences: Array = sequence_links.duplicate()
	if not _sequence_pending.is_empty():
		sequences.append({"levers": _sequence_pending, "door": Vector2i(-1, -1)})
	for link in sequences:
		var levers: Array = link.levers
		for i in levers.size():
			var p := Vector2(levers[i] * TILE)
			if i > 0:
				canvas.draw_dashed_line(Vector2(levers[i - 1] * TILE) + Vector2.ONE * TILE / 2, p + Vector2.ONE * TILE / 2, Color("#ff9f43"), 2, 5)
			canvas.draw_circle(p + Vector2(TILE - 9, 9), 9, Color("#ff9f43"))
			canvas.draw_string(seq_font, p + Vector2(TILE - 14, 14), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.BLACK)
		if link.door != Vector2i(-1, -1) and not levers.is_empty():
			canvas.draw_line(Vector2(levers[-1] * TILE) + Vector2.ONE * TILE / 2,
				Vector2(link.door * TILE) + Vector2.ONE * TILE / 2, Color("#ff9f43"), 3)
	for link in vent_links:
		canvas.draw_line(Vector2(link.first * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.second * TILE) + Vector2.ONE * TILE / 2, Color("#e878ff"), 3)
	for link in portal_switch_links:
		canvas.draw_line(Vector2(link.switch * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.portal * TILE) + Vector2.ONE * TILE / 2, Color("#f5c542"), 3)
	for event in events:
		var event_color := Color("#ff9f68") if event.get("trigger") == "item_picked" else Color("#ffd166")
		var source: Vector2i = event.get("source", Vector2i(-1, -1))
		var target: Vector2i = event.get("target", Vector2i(-1, -1))
		canvas.draw_line(Vector2(source * TILE) + Vector2.ONE * TILE / 2,
			Vector2(target * TILE) + Vector2.ONE * TILE / 2, event_color, 3)
		canvas.draw_circle(Vector2(target * TILE) + Vector2.ONE * TILE / 2, 5, event_color)
	for route in goblin_routes:
		if route.has("face"):
			var center := Vector2(route.start * TILE) + Vector2.ONE * TILE / 2
			var dir := Vector2(route.face)
			var tip := center + dir * TILE * 0.9
			canvas.draw_line(center, tip, Color("#ffd166"), 3)
			canvas.draw_colored_polygon(PackedVector2Array([tip + dir * 6, tip + dir.orthogonal() * 6, tip - dir.orthogonal() * 6]), Color("#ffd166"))
		# Рисуем путь, которым гоблин реально пойдёт (обход стен);
		# красный пунктир — между точками пути нет.
		var previous: Vector2i = route.start
		var stops: Array = route.points.duplicate()
		stops.append(route.start)  # гоблин возвращается к началу
		for i in stops.size():
			var point: Vector2i = stops[i]
			if point != previous:
				var path := _route_path(previous, point)
				if path.is_empty():
					canvas.draw_dashed_line(Vector2(previous * TILE) + Vector2.ONE * TILE / 2,
						Vector2(point * TILE) + Vector2.ONE * TILE / 2, Color("#ff4d4d"), 2, 6)
				else:
					var line := PackedVector2Array()
					for cell in path:
						line.append(Vector2(cell * TILE) + Vector2.ONE * TILE / 2)
					var color := Color("#9bff83") if i < stops.size() - 1 else Color("#9bff83", 0.4)
					canvas.draw_polyline(line, color, 2)
			if i < stops.size() - 1:
				canvas.draw_circle(Vector2(point * TILE) + Vector2.ONE * TILE / 2, 4, Color("#9bff83"))
			previous = point
	if editing_dragon_route:
		# Где Дракон (2×2) помещается: подсвечиваем все клетки, которые он может занять.
		var room := {}
		for y in range(rows.size() - 1):
			for x in range(rows[0].length() - 1):
				var origin := Vector2i(x, y)
				if _dragon_origin_is_clear(origin):
					for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
						room[origin + offset] = true
		for cell in room:
			canvas.draw_rect(Rect2(Vector2(cell * TILE), Vector2.ONE * TILE), Color("#ff7d9c", 0.22))
	if not dragon_route.is_empty():
		var previous_dragon := _dragon_route_anchor()
		for point in dragon_route:
			canvas.draw_line(Vector2(previous_dragon * TILE) + Vector2.ONE * TILE / 2,
				Vector2(point * TILE) + Vector2.ONE * TILE / 2, Color("#ff7d9c"), 3)
			canvas.draw_circle(Vector2(point * TILE) + Vector2.ONE * TILE / 2, 5, Color("#ff7d9c"))
			previous_dragon = point
	if selected_button != Vector2i(-1, -1):
		canvas.draw_rect(Rect2(Vector2(selected_button * TILE), Vector2.ONE * TILE), Color.WHITE, false, 2)
	_draw_hover(font)


## Highlight the cell under the mouse and label it with its coordinates and
## symbol, so routes, logic sources and links can be authored precisely.
func _draw_hover(font: Font) -> void:
	if _hover_cell.y < 0 or _hover_cell.y >= rows.size() or _hover_cell.x < 0 or _hover_cell.x >= rows[_hover_cell.y].length():
		return
	var rect := Rect2(Vector2(_hover_cell * TILE), Vector2.ONE * TILE)
	canvas.draw_rect(rect, Color(1, 1, 1, 0.12))
	canvas.draw_rect(rect, Color(1, 0.95, 0.6, 0.9), false, 1.5)
	var caption := "%d,%d  %s" % [_hover_cell.x, _hover_cell.y, rows[_hover_cell.y][_hover_cell.x]]
	var at := rect.position + Vector2(2, -4)
	if at.y < 12:
		at.y = rect.end.y + 12
	canvas.draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.08, 0.05, 0.08))
	canvas.draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.95, 0.7))


func _wall_region(cell: Vector2i) -> Rect2:
	var mask := 0
	if _is_wall(cell + Vector2i.UP):
		mask |= 1
	if _is_wall(cell + Vector2i.RIGHT):
		mask |= 2
	if _is_wall(cell + Vector2i.DOWN):
		mask |= 4
	if _is_wall(cell + Vector2i.LEFT):
		mask |= 8
	var atlas_cell: Vector2i = GridBoard.WALL_MASK_CELLS.get(mask, Vector2i.ZERO)
	return Rect2(atlas_cell * GridBoard.WALL_TILE_SIZE, Vector2.ONE * GridBoard.WALL_TILE_SIZE)


func _is_wall(cell: Vector2i) -> bool:
	return cell.y >= 0 and cell.y < rows.size() and cell.x >= 0 and cell.x < rows[cell.y].length() and rows[cell.y][cell.x] == "#"


func _dragon_route_anchor() -> Vector2i:
	for symbol in ["D", "F"]:
		for y in range(rows.size()):
			for x in range(rows[y].length()):
				if rows[y][x] == symbol:
					return Vector2i(x, y)
	return dragon_route[0] if not dragon_route.is_empty() else Vector2i(-1, -1)


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		canvas.grab_focus()
	if event is InputEventMouseMotion:
		var hovered := Vector2i((event as InputEventMouseMotion).position / TILE)
		if hovered != _hover_cell:
			_hover_cell = hovered
			canvas.queue_redraw()
	# Middle-button drag pans the map; the wheel scrolls it (Shift — horizontally).
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mouse.pressed
			return
		if mouse.pressed and (mouse.button_index == MOUSE_BUTTON_WHEEL_UP or mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			var direction := -1 if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else 1
			var factor: float = mouse.factor if mouse.factor > 0.0 else 1.0
			var step := maxi(1, int(TILE * 3 * factor))
			if mouse.shift_pressed:
				scroll.scroll_horizontal += direction * step
			else:
				scroll.scroll_vertical += direction * step
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseMotion and _panning:
		var motion := event as InputEventMouseMotion
		scroll.scroll_horizontal -= int(motion.relative.x)
		scroll.scroll_vertical -= int(motion.relative.y)
		return
	var draw := false
	var erase := false
	if event is InputEventMouseButton:
		draw = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		erase = event.pressed and event.button_index == MOUSE_BUTTON_RIGHT
	elif event is InputEventMouseMotion:
		draw = event.button_mask & MOUSE_BUTTON_MASK_LEFT
		erase = event.button_mask & MOUSE_BUTTON_MASK_RIGHT
	if not draw and not erase:
		return
	var cell := Vector2i(event.position / TILE)
	if cell.y < 0 or cell.y >= rows.size() or cell.x < 0 or cell.x >= rows[0].length():
		return
	# One snapshot per press; drags keep painting inside the same undo step.
	if event is InputEventMouseButton and event.pressed:
		_push_history()
	if zone_mode != 0:
		if rows[cell.y][cell.x] == "#":
			return
		var before := [cell in patrol_avoid, cell in patrol_forbidden]
		patrol_avoid.erase(cell)
		patrol_forbidden.erase(cell)
		if not erase:
			if zone_mode == 1:
				patrol_avoid.append(cell)
			else:
				patrol_forbidden.append(cell)
		if before != [cell in patrol_avoid, cell in patrol_forbidden]:
			dirty = true
			canvas.queue_redraw()
		return
	if not event_mode.is_empty():
		if event is InputEventMouseButton and event.pressed:
			_edit_event(cell, erase)
		return
	if editing_route:
		if event is InputEventMouseButton and event.pressed:
			_edit_route(cell, erase)
		return
	if editing_dragon_route:
		if event is InputEventMouseButton and event.pressed:
			_edit_dragon_route(cell, erase)
		return
	if deleting_links:
		if event is InputEventMouseButton and event.pressed and draw:
			_delete_link_at(event.position)
		return
	if linking_portal_switch:
		if not event is InputEventMouseButton or not event.pressed:
			return
		if erase:
			portal_switch_links = portal_switch_links.filter(func(link): return link.portal != cell and link.switch != cell)
			selected_portal_switch = Vector2i(-1, -1)
			selected_portal_switch_kind = ""
			dirty = true
			canvas.queue_redraw()
			_status("Связь свича с порталом удалена.")
			return
		var kind := "switch" if rows[cell.y][cell.x] == "S" else "portal" if rows[cell.y][cell.x] == "V" else ""
		if kind.is_empty():
			return
		if selected_portal_switch == Vector2i(-1, -1):
			selected_portal_switch = cell
			selected_portal_switch_kind = kind
			_status("Теперь выбери портал." if kind == "switch" else "Теперь выбери переключатель.")
		elif selected_portal_switch_kind == kind:
			selected_portal_switch = cell
			_status("Нужна другая сторона: %s." % ("портал" if kind == "switch" else "переключатель"))
		else:
			var portal := cell if kind == "portal" else selected_portal_switch
			var switch_cell := cell if kind == "switch" else selected_portal_switch
			portal_switch_links = portal_switch_links.filter(func(link): return link.portal != portal)
			portal_switch_links.append({"portal": portal, "switch": switch_cell})
			selected_portal_switch = Vector2i(-1, -1)
			selected_portal_switch_kind = ""
			dirty = true
			_status("Свич подключён к порталу. Он переключит второй endpoint при включении.")
		canvas.queue_redraw()
		return
	if linking and link_kind in ["sequence", "socket", "any"]:
		if not event is InputEventMouseButton or not event.pressed:
			return
		# Каждая связь — отдельный шаг отмены (Ctrl+Z убирает её).
		var before := _snapshot()
		_link_mechanism(cell, erase)
		if _snapshot() != before:
			undo_stack.append(before)
			redo_stack.clear()
		canvas.queue_redraw()
		return
	if linking:
		if not event is InputEventMouseButton or not event.pressed:
			return
		if erase:
			if link_kind == "plate":
				plate_links = plate_links.filter(func(link): return link.plate != cell)
			else:
				links = links.filter(func(link): return link.button != cell)
			dirty = true
			selected_button = Vector2i(-1, -1)
			canvas.queue_redraw()
			_status("Связь кнопки удалена.")
			return
		var source_symbol := "T" if link_kind == "plate" else "B"
		if selected_button == Vector2i(-1, -1):
			if rows[cell.y][cell.x] == source_symbol:
				selected_button = cell
				_status("Теперь нажми на дверь.")
		elif DoorArt.is_door(rows[cell.y][cell.x]):
			var new_link := {"plate": selected_button, "door": cell} if link_kind == "plate" else {"button": selected_button, "door": cell}
			if link_kind == "plate":
				if not plate_links.has(new_link):
					plate_links.append(new_link)
			elif not links.has(new_link):
				links.append(new_link)
			dirty = true
			_status("Связь создана. Выбери ещё дверь или другую кнопку.")
		elif rows[cell.y][cell.x] == source_symbol:
			selected_button = cell
			_status("Теперь нажми на дверь.")
		canvas.queue_redraw()
		return
	if linking_vents:
		if not event is InputEventMouseButton or not event.pressed:
			return
		if erase:
			vent_links = vent_links.filter(func(link): return link.first != cell and link.second != cell)
			selected_button = Vector2i(-1, -1)
			dirty = true
			_status("Связь вентиляции удалена.")
		elif rows[cell.y][cell.x] == "V":
			if selected_button == Vector2i(-1, -1):
				selected_button = cell
				_status("Теперь выбери вторую вентиляцию.")
			elif selected_button != cell:
				var first := selected_button
				var new_link := {"first": first, "second": cell}
				var reverse_link := {"first": cell, "second": first}
				if new_link not in vent_links and reverse_link not in vent_links:
					vent_links.append(new_link)
				selected_button = Vector2i(-1, -1)
				dirty = true
				_status("Вентиляции связаны. Один портал может получить второй endpoint.")
		canvas.queue_redraw()
		return
	var value: String = "." if erase else SYMBOLS[selected]
	if cell.x == 0 or cell.y == 0 or cell.x == rows[0].length() - 1 or cell.y == rows.size() - 1:
		_status("Край карты оставляем закрытым стенами.")
		return
	if rows[cell.y][cell.x] == value:
		return
	if DoorArt.is_door(rows[cell.y][cell.x]) and DoorArt.is_door(value):
		rows[cell.y] = rows[cell.y].substr(0, cell.x) + value + rows[cell.y].substr(cell.x + 1)
		dirty = true
		canvas.queue_redraw()
		_status("Вид двери изменён.")
		return
	if value == "#":
		patrol_avoid.erase(cell)
		patrol_forbidden.erase(cell)
	if rows[cell.y][cell.x] == "F":
		dragon_spawn_point = Vector2i(-1, -1)
	links = links.filter(func(link): return link.button != cell and link.door != cell)
	plate_links = plate_links.filter(func(link): return link.plate != cell and link.door != cell)
	sequence_links = sequence_links.filter(func(link): return cell not in link.levers and link.door != cell)
	_sequence_pending.clear()
	socket_links = socket_links.filter(func(link): return link.socket != cell and link.door != cell)
	vent_links = vent_links.filter(func(link): return link.first != cell and link.second != cell)
	portal_switch_links = portal_switch_links.filter(func(link): return link.portal != cell and link.switch != cell)
	goblin_routes = goblin_routes.filter(func(route): return route.start != cell and cell not in route.points)
	dragon_route = dragon_route.filter(func(point): return point != cell)
	events = events.filter(func(event): return event.source != cell and event.target != cell)
	if value in ["P", "N", "D", "F"]:
		for y in range(rows.size()):
			rows[y] = rows[y].replace(value, ".")
	rows[cell.y] = rows[cell.y].substr(0, cell.x) + value + rows[cell.y].substr(cell.x + 1)
	if value == "F":
		dragon_spawn_point = cell
	dirty = true
	canvas.queue_redraw()
	_status("Есть несохранённые изменения.")


func _select(index: int) -> void:
	zone_mode = 0
	if zone_select != null:
		zone_select.select(0)
	selected = int(%Palette.get_item_metadata(index))
	linking = false
	linking_vents = false
	linking_portal_switch = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	selected_portal_switch = Vector2i(-1, -1)
	selected_portal_switch_kind = ""
	canvas.queue_redraw()


func _select_zone_mode(index: int) -> void:
	_select(selected)
	zone_mode = index
	zone_select.select(index)
	if index == 1:
		_status("Рисуй область редкого случайного брождения. ПКМ стирает.")
	elif index == 2:
		_status("Рисуй область, закрытую для случайного брождения. ПКМ стирает.")
	else:
		_status("Режим рисования клеток.")


func _select_npc_type(index: int) -> void:
	_push_history()
	npc_type = NPC_TYPES[index].id
	dirty = true
	_status("НПС выбран: %s. Сохрани карту." % NPC_TYPES[index].name)


func _start_linking() -> void:
	zone_mode = 0
	zone_select.select(0)
	linking = not linking if link_kind == "button" else true
	link_kind = "button"
	linking_vents = false
	linking_portal_switch = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	canvas.queue_redraw()
	_status("Режим связи: нажми кнопку, затем дверь. ПКМ на кнопке удаляет связь." if linking else "Режим рисования.")


func _link_mechanism(cell: Vector2i, erase: bool) -> void:
	var symbol := _symbol_at(cell)
	if link_kind == "any":
		_link_any(cell, symbol, erase)
		return
	if link_kind == "sequence":
		if erase:
			sequence_links = sequence_links.filter(func(link): return cell not in link.levers)
			_sequence_pending.erase(cell)
			dirty = true
			_status("Последовательность с этим рычагом удалена.")
		elif symbol == "L":
			if cell in _sequence_pending:
				_status("Этот рычаг уже в последовательности.")
				return
			_sequence_pending.append(cell)
			_status("Рычаг №%d. Ещё рычаг или дверь." % _sequence_pending.size())
		elif DoorArt.is_door(symbol):
			if _sequence_pending.size() < 2:
				_status("Нужно хотя бы два рычага, потом дверь.")
				return
			# Рычаг может быть только в одной последовательности.
			sequence_links = sequence_links.filter(func(link): return link.levers.all(func(l): return l not in _sequence_pending))
			sequence_links.append({"levers": _sequence_pending.duplicate(), "door": cell})
			_sequence_pending.clear()
			dirty = true
			_status("Последовательность создана. Можно набирать следующую.")
		return
	# socket
	if erase:
		socket_links = socket_links.filter(func(link): return link.socket != cell)
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Связь вентиля удалена.")
	elif symbol == "O":
		selected_button = cell
		_status("Теперь нажми на дверь.")
	elif DoorArt.is_door(symbol) and selected_button != Vector2i(-1, -1):
		socket_links = socket_links.filter(func(link): return link.socket != selected_button)
		socket_links.append({"socket": selected_button, "door": cell})
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Вентиль связан с дверью.")


## Одна связь на всё. Сначала источник, потом цель — что получится, решают символы:
## кнопка/плита/гнездо → дверь; рычаг → дверь (несколько рычагов подряд = порядок);
## рычаг ↔ портал = переключатель; портал ↔ портал = вентиляция. ПКМ — снять все связи клетки.
func _link_any(cell: Vector2i, symbol: String, erase: bool) -> void:
	var lever := symbol in ["L", "S"]
	if erase:
		links = links.filter(func(l): return l.button != cell and l.door != cell)
		plate_links = plate_links.filter(func(l): return l.plate != cell and l.door != cell)
		socket_links = socket_links.filter(func(l): return l.socket != cell and l.door != cell)
		sequence_links = sequence_links.filter(func(l): return cell not in l.levers and l.door != cell)
		vent_links = vent_links.filter(func(l): return l.first != cell and l.second != cell)
		portal_switch_links = portal_switch_links.filter(func(l): return l.portal != cell and l.switch != cell)
		_sequence_pending.clear()
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Связи этой клетки сняты.")
		return
	var source := selected_button
	var source_symbol := _symbol_at(source) if source != Vector2i(-1, -1) else ""
	if DoorArt.is_door(symbol):
		match source_symbol:
			"B":
				var link := {"button": source, "door": cell}
				if not links.has(link):
					links.append(link)
				_status("Кнопка → дверь. Можно нажать ещё дверь.")
			"T":
				var link := {"plate": source, "door": cell}
				if not plate_links.has(link):
					plate_links.append(link)
				_status("Плита → дверь. Можно нажать ещё дверь.")
			"O":
				socket_links = socket_links.filter(func(l): return l.socket != source)
				socket_links.append({"socket": source, "door": cell})
				selected_button = Vector2i(-1, -1)
				_status("Вентиль → дверь: вставить и провернуть — дверь откроется.")
			"L", "S":
				var levers := _sequence_pending.duplicate()
				# Тот же набор рычагов может открывать несколько дверей; другой
				# набор с этими рычагами заменяется.
				sequence_links = sequence_links.filter(func(l): return l.levers == levers or l.levers.all(func(x): return x not in levers))
				var link := {"levers": levers, "door": cell}
				if not sequence_links.has(link):
					sequence_links.append(link)
				var count := sequence_links.filter(func(l): return l.levers == levers).size()
				_status(("Рычаг → дверь" if levers.size() == 1 else "Рычаги по порядку (%d) → дверь" % levers.size()) + " (дверей: %d). Можно нажать ещё дверь." % count)
			_:
				_status("Сначала нажми, что открывает дверь: кнопку, плиту, рычаг или гнездо вентиля.")
				return
		dirty = true
		return
	if symbol == "V" and source_symbol in ["L", "S"] and _sequence_pending.size() == 1:
		portal_switch_links = portal_switch_links.filter(func(l): return l.portal != cell)
		portal_switch_links.append({"portal": cell, "switch": source})
		_sequence_pending.clear()
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Рычаг → портал: переключает, куда ведёт портал.")
		return
	if symbol == "V" and source_symbol == "V" and source != cell:
		if {"first": source, "second": cell} not in vent_links and {"first": cell, "second": source} not in vent_links:
			vent_links.append({"first": source, "second": cell})
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Порталы связаны.")
		return
	if lever and source_symbol in ["V"]:
		portal_switch_links = portal_switch_links.filter(func(l): return l.portal != source)
		portal_switch_links.append({"portal": source, "switch": cell})
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Рычаг → портал: переключает, куда ведёт портал.")
		return
	if lever and source_symbol in ["L", "S"] and not sequence_links.any(func(l): return l.levers == _sequence_pending):
		if cell in _sequence_pending:
			_status("Этот рычаг уже в цепочке.")
			return
		_sequence_pending.append(cell)
		_status("Рычаг №%d. Ещё рычаг или дверь." % _sequence_pending.size())
		return
	if symbol in ["B", "T", "O", "V"] or lever:
		selected_button = cell
		_sequence_pending.clear()
		if lever:
			_sequence_pending.append(cell)
		var next: String = {"B": "дверь", "T": "дверь", "O": "дверь", "V": "второй портал или рычаг"}.get(symbol, "дверь, портал или следующий рычаг (порядок)")
		_status("Выбрано. Теперь нажми %s." % next)
		return
	_status("Это не механизм. Начни с кнопки, плиты, рычага, гнезда или портала.")


func _start_kind_linking(kind: String) -> void:
	var enable := not linking if link_kind == kind else true
	_start_linking()
	link_kind = kind
	linking = enable
	_sequence_pending.clear()
	if not linking:
		_status("Режим рисования.")
	elif kind == "sequence":
		_status("Нажимай рычаги L в нужном порядке, потом дверь. ПКМ по рычагу удаляет его последовательность.")
	elif kind == "any":
		_status("Связать: нажми механизм (кнопка, плита, рычаг, гнездо, портал), потом цель. Несколько рычагов подряд — порядок. ПКМ снимает связи клетки.")
	else:
		_status("Нажми гнездо вентиля O, затем дверь. ПКМ по гнезду удаляет связь.")


func _start_plate_linking() -> void:
	var enable := not linking if link_kind == "plate" else true
	_start_linking()
	link_kind = "plate"
	linking = enable
	_status("Нажми плиту, затем дверь. ПКМ на плите удаляет связи." if linking else "Режим рисования.")


func _start_vent_linking() -> void:
	zone_mode = 0
	zone_select.select(0)
	linking_vents = not linking_vents
	linking = false
	linking_portal_switch = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	canvas.queue_redraw()
	_status("Нажми две вентиляции для связи. ПКМ удаляет связь." if linking_vents else "Режим рисования.")


func _start_portal_switch_linking() -> void:
	zone_mode = 0
	zone_select.select(0)
	linking_portal_switch = not linking_portal_switch
	linking = false
	linking_vents = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	selected_portal_switch = Vector2i(-1, -1)
	selected_portal_switch_kind = ""
	canvas.queue_redraw()
	_status("Нажми свич и портал. Два endpoint включают переключение, один ничего не меняет. ПКМ удаляет связь." if linking_portal_switch else "Режим рисования.")


func _start_deleting_links() -> void:
	zone_mode = 0
	zone_select.select(0)
	deleting_links = not deleting_links
	linking = false
	linking_vents = false
	linking_portal_switch = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	canvas.queue_redraw()
	_status("Нажми на линию связи, чтобы удалить её." if deleting_links else "Режим рисования.")


func _start_route_editing() -> void:
	zone_mode = 0
	zone_select.select(0)
	editing_route = not editing_route
	editing_dragon_route = false
	linking = false
	linking_vents = false
	linking_portal_switch = false
	deleting_links = false
	event_mode = ""
	route_start = Vector2i(-1, -1)
	selected_button = route_start
	canvas.queue_redraw()
	_status("Выбери гоблина, затем точки маршрута. ПКМ удаляет маршрут." if editing_route else "Режим рисования.")


func _start_dragon_route_editing() -> void:
	zone_mode = 0
	zone_select.select(0)
	editing_dragon_route = not editing_dragon_route
	editing_route = false
	linking = false
	linking_vents = false
	linking_portal_switch = false
	deleting_links = false
	event_mode = ""
	route_start = Vector2i(-1, -1)
	selected_button = route_start
	canvas.queue_redraw()
	_status("Выбери D, затем точки маршрута дракона. Маршрут зациклится." if editing_dragon_route else "Режим рисования.")


func _start_event_linking(trigger: String) -> void:
	zone_mode = 0
	zone_select.select(0)
	event_mode = "item_picked" if trigger == "item_picked" else "door_opened"
	linking = false
	linking_vents = false
	linking_portal_switch = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	selected_button = Vector2i(-1, -1)
	canvas.queue_redraw()
	var source_name := "предмет" if event_mode == "item_picked" else "кнопку"
	_status("Выбери %s, затем клетку появления или дверь." % source_name)


func _edit_event(cell: Vector2i, erase: bool) -> void:
	if erase:
		events = events.filter(func(event): return event.source != cell and event.target != cell)
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Событие удалено.")
	elif selected_button == Vector2i(-1, -1):
		var source_symbol := "I" if event_mode == "item_picked" else "B"
		if rows[cell.y][cell.x] == source_symbol:
			selected_button = cell
			_status("Теперь выбери клетку появления или дверь.")
	elif cell != selected_button and (rows[cell.y][cell.x] in [".", "I"] or DoorArt.is_door(rows[cell.y][cell.x])):
		var action := "open_doors" if DoorArt.is_door(rows[cell.y][cell.x]) else "spawn_item"
		events.append({
			"trigger": event_mode,
			"source": selected_button,
			"target": cell,
			"action": action,
		})
		selected_button = Vector2i(-1, -1)
		dirty = true
		_status("Событие создано. Можно выбрать следующую пару.")
	canvas.queue_redraw()


func _edit_route(cell: Vector2i, erase: bool) -> void:
	if erase:
		if rows[cell.y][cell.x] == "G":
			goblin_routes = goblin_routes.filter(func(route): return route.start != cell)
			if route_start == cell:
				route_start = Vector2i(-1, -1)
				selected_button = route_start
			dirty = true
			_status("Маршрут удалён: гоблин будет блуждать.")
	elif rows[cell.y][cell.x] == "G" and route_start == cell:
		_cycle_goblin_face(cell)
	elif rows[cell.y][cell.x] == "G":
		route_start = cell
		selected_button = cell
		_status("Нажимай на клетки по порядку. Гоблин вернётся к началу. Ещё клик по гоблину — направление взгляда часового.")
	elif route_start != Vector2i(-1, -1) and _route_cell_ok(cell):
		var found := false
		for route in goblin_routes:
			if route.start == route_start:
				route.points.append(cell)
				found = true
				break
		if not found:
			goblin_routes.append({"start": route_start, "points": [route_start, cell]})
		dirty = true
		_status("Точка добавлена. Ещё точка или другой гоблин; ПКМ по гоблину сбрасывает маршрут.")
	canvas.queue_redraw()


## Клик по уже выбранному гоблину: часовой (маршрут из одной точки)
## смотрит в одну сторону. Круг: крутится → ↑ → → → ↓ → ← → крутится.
func _cycle_goblin_face(cell: Vector2i) -> void:
	const ORDER := [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	const NAMES := ["крутится", "вверх", "вправо", "вниз", "влево"]
	var route: Dictionary = {}
	for existing in goblin_routes:
		if existing.start == cell:
			route = existing
			break
	if route.is_empty():
		route = {"start": cell, "points": [cell]}
		goblin_routes.append(route)
	route.points = [cell]
	var next_index := (ORDER.find(route.get("face", Vector2i.ZERO)) + 1) % ORDER.size()
	if next_index == 0:
		route.erase("face")
	else:
		route["face"] = ORDER[next_index]
	dirty = true
	_status("Часовой стоит на месте и смотрит: %s." % NAMES[next_index])


func _edit_dragon_route(cell: Vector2i, erase: bool) -> void:
	if erase:
		if route_start == cell or cell in dragon_route:
			dragon_route = dragon_route.filter(func(point): return point != cell)
			route_start = Vector2i(-1, -1) if route_start == cell else route_start
			selected_button = route_start
			dirty = true
			_status("Точка маршрута дракона удалена.")
	elif rows[cell.y][cell.x] in ["D", "F"]:
		route_start = cell
		selected_button = cell
		dragon_route.clear()
		dirty = true
		_status("Нажимай клетки по порядку. Маршрут дракона зациклится.")
	elif route_start != Vector2i(-1, -1) and _dragon_origin_is_clear(cell):
		if not dragon_route.has(cell):
			dragon_route.append(cell)
			dirty = true
			_status("Точка маршрута дракона добавлена.")
	elif route_start != Vector2i(-1, -1):
		_status("Здесь дракону не хватает свободного места 2×2.")
	canvas.queue_redraw()


func _dragon_origin_is_clear(origin: Vector2i) -> bool:
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		var point: Vector2i = origin + offset
		if point.y < 0 or point.y >= rows.size() or point.x < 0 or point.x >= rows[0].length():
			return false
		if rows[point.y][point.x] not in [".", "V", "I", "M", "T", "D", "F"]:
			return false
	return true


func _delete_link_at(point: Vector2) -> void:
	var best_distance := 9.0
	var best_index := -1
	var is_vent := false
	var is_portal_switch := false
	var is_event := false
	var is_plate := false
	for index in range(links.size()):
		var link := links[index]
		var start := Vector2(link.button * TILE) + Vector2.ONE * TILE / 2
		var end := Vector2(link.door * TILE) + Vector2.ONE * TILE / 2
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		if distance < best_distance:
			best_distance = distance
			best_index = index
			is_portal_switch = false
			is_vent = false
			is_event = false
	for index in range(plate_links.size()):
		var link := plate_links[index]
		var start := Vector2(link.plate * TILE) + Vector2.ONE * TILE / 2
		var end := Vector2(link.door * TILE) + Vector2.ONE * TILE / 2
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		if distance < best_distance:
			best_distance = distance
			best_index = index
			is_portal_switch = false
			is_plate = true
			is_vent = false
			is_event = false
	for index in range(vent_links.size()):
		var link := vent_links[index]
		var start := Vector2(link.first * TILE) + Vector2.ONE * TILE / 2
		var end := Vector2(link.second * TILE) + Vector2.ONE * TILE / 2
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		if distance < best_distance:
			best_distance = distance
			best_index = index
			is_vent = true
			is_portal_switch = false
			is_event = false
			is_plate = false
	for index in range(portal_switch_links.size()):
		var link := portal_switch_links[index]
		var start := Vector2(link.switch * TILE) + Vector2.ONE * TILE / 2
		var end := Vector2(link.portal * TILE) + Vector2.ONE * TILE / 2
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		if distance < best_distance:
			best_distance = distance
			best_index = index
			is_portal_switch = true
			is_vent = false
			is_event = false
			is_plate = false
	for index in range(events.size()):
		var event := events[index]
		var start := Vector2(event.source * TILE) + Vector2.ONE * TILE / 2
		var end := Vector2(event.target * TILE) + Vector2.ONE * TILE / 2
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		if distance < best_distance:
			best_distance = distance
			best_index = index
			is_event = true
			is_portal_switch = false
			is_plate = false
	# Рычаги (цепочка и → дверь) и вентиль → дверь.
	var mech_kind := ""
	var mech_index := -1
	for index in range(sequence_links.size()):
		var chain: Array = sequence_links[index].levers.duplicate()
		chain.append(sequence_links[index].door)
		for i in range(chain.size() - 1):
			var start := Vector2(chain[i] * TILE) + Vector2.ONE * TILE / 2
			var end := Vector2(chain[i + 1] * TILE) + Vector2.ONE * TILE / 2
			var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
			if distance < best_distance:
				best_distance = distance
				mech_kind = "sequence"
				mech_index = index
	for index in range(socket_links.size()):
		var start := Vector2(socket_links[index].socket * TILE) + Vector2.ONE * TILE / 2
		var end := Vector2(socket_links[index].door * TILE) + Vector2.ONE * TILE / 2
		var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, start, end))
		if distance < best_distance:
			best_distance = distance
			mech_kind = "socket"
			mech_index = index
	if mech_kind != "":
		_push_history()
		if mech_kind == "sequence":
			sequence_links.remove_at(mech_index)
		else:
			socket_links.remove_at(mech_index)
		_sequence_pending.clear()
		dirty = true
		canvas.queue_redraw()
		_status("Связь удалена. Сохрани карту.")
		return
	if best_index == -1:
		_status("Рядом нет линии связи.")
		return
	_push_history()
	if is_plate:
		plate_links.remove_at(best_index)
	elif is_event:
		events.remove_at(best_index)
	elif is_vent:
		vent_links.remove_at(best_index)
	elif is_portal_switch:
		portal_switch_links.remove_at(best_index)
	else:
		links.remove_at(best_index)
	dirty = true
	canvas.queue_redraw()
	_status("Связь удалена. Сохрани карту.")


func _save() -> void:
	# A route left over from a deleted dragon can't be fixed by the user anymore:
	# drop it instead of blocking the save.
	if not dragon_route.is_empty() and _find_cell("D") == Vector2i(-1, -1) and _find_cell("F") == Vector2i(-1, -1):
		dragon_route.clear()
	var validation_errors: Array[String] = []
	for error in _map_validation_errors():
		if error not in validation_errors:
			validation_errors.append(error)
	if not validation_errors.is_empty():
		validation_text.text = "Найдено ошибок: %d\n\n%s" % [validation_errors.size(), "\n".join(validation_errors)]
		validation_dialog.popup_centered(Vector2i(680, 420))
		_status("Карта не сохранена: %s" % validation_errors[0])
		return
	var map := "\n".join(rows)
	for symbol in ["P"]:
		if map.count(symbol) != 1:
			_status("Нужен ровно один объект: " + symbol)
			return
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			if rows[y][x] in ["D", "F"]:
				if y + 1 >= rows.size() or x + 1 >= rows[y].length():
					_status("Дракону нужно свободное место 2×2.")
					return
				for offset in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
					if rows[y + offset.y][x + offset.x] != ".":
						_status("Дракону нужно свободное место 2×2.")
						return
	var logic_error := _validate_logic_scripts()
	if not logic_error.is_empty():
		_status(logic_error)
		return
	var is_user_map := current_scene_path.get_extension() == UserMaps.EXT
	var source_path := current_scene_path if not is_user_map and ResourceLoader.exists(current_scene_path) else BASE_SCENE_PATH
	var packed := ResourceLoader.load(source_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var scene := packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	dragon_spawn_point = _find_cell("F")
	scene.get_node("Board").layout = map
	scene.get_node("Board").button_links = links.duplicate(true)
	scene.get_node("Board").plate_links = plate_links.duplicate(true)
	scene.get_node("Board").sequence_links = sequence_links.duplicate(true)
	scene.get_node("Board").socket_links = socket_links.duplicate(true)
	scene.get_node("Board").vent_links = vent_links.duplicate(true)
	scene.get_node("Board").vent_links_configured = true
	scene.get_node("Board").portal_switch_links = portal_switch_links.duplicate(true)
	scene.get_node("Board").goblin_routes = goblin_routes.duplicate(true)
	scene.get_node("Board").dragon_route.assign(dragon_route)
	scene.get_node("Board").dragon_spawn_point = dragon_spawn_point
	scene.get_node("Board").dragon_spawn_chance = dragon_spawn_chance
	scene.get_node("Board").patrol_avoid.assign(patrol_avoid)
	scene.get_node("Board").patrol_forbidden.assign(patrol_forbidden)
	scene.get_node("Board").events = events.duplicate(true)
	scene.get_node("Board").logic_scripts = logic_scripts.duplicate(true)
	scene.get_node("Board").npc_type = npc_type
	var result: Error
	if is_user_map:
		result = UserMaps.save_board(current_scene_path, scene.get_node("Board"))
	else:
		var output := PackedScene.new()
		result = output.pack(scene)
		if result == OK:
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(current_scene_path.get_base_dir()))
			result = ResourceSaver.save(output, current_scene_path)
	scene.free()
	if result != OK:
		_status("Ошибка сохранения: %s" % error_string(result))
		return
	dirty = false
	var saved_name: String = level_entries[current_level_index].name if current_level_index < level_entries.size() else current_scene_path.get_file()
	_status("Сохранено: %s" % saved_name)


## Save, then launch the map exactly as a player would see it.
func _play_test() -> void:
	_save()
	if dirty:
		return
	if current_scene_path.get_extension() == UserMaps.EXT:
		var packed := UserMaps.playable(current_scene_path)
		if packed == null:
			_status("Не удалось открыть карту для игры.")
			return
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(current_scene_path)


func _status(message: String) -> void:
	status.text = message


func _return_to_menu() -> void:
	if dirty:
		_status("Сначала сохрани текущую карту.")
		return
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")
