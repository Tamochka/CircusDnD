extends Control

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
const TILE := 24
const SYMBOLS := [".", "#", "H", "G", "P", "S", "N", "D", "X", "B", "V", "I", "E", "M", "T", "1", "2", "3"]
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
var plate_links: Array[Dictionary] = []
var link_kind := "button"
var vent_links: Array[Dictionary] = []
var goblin_routes: Array[Dictionary] = []
var dragon_route: Array[Vector2i] = []
var patrol_avoid: Array[Vector2i] = []
var patrol_forbidden: Array[Vector2i] = []
var zone_mode := 0
var zone_select: OptionButton
var events: Array[Dictionary] = []
var linking := false
var linking_vents := false
var deleting_links := false
var editing_route := false
var editing_dragon_route := false
var event_mode := ""
var route_start := Vector2i(-1, -1)
var selected_button := Vector2i(-1, -1)
var current_scene_path := BASE_SCENE_PATH
var current_level_index := 3
var level_select: OptionButton
var npc_type := "card_artist"
var npc_type_select: OptionButton

@onready var canvas: Control = %Canvas
@onready var status: Label = %Status


func _ready() -> void:
	canvas.draw.connect(_draw_map)
	canvas.gui_input.connect(_map_input)
	%Palette.item_selected.connect(_select)
	%Save.pressed.connect(_save)
	%Palette.select(selected)
	for entry in ["Дракон (2×2)", "Дверь · случайная", "Кнопка дверей", "Вентиляция", "Предмет", "Выход", "Паутина", "Нажимная плита"]:
		%Palette.add_item(entry)
	for door_name in DoorArt.NAMES.values():
		%Palette.add_item("Дверь · " + door_name)
	var toolbar := %Save.get_parent()
	level_select = OptionButton.new()
	level_select.custom_minimum_size = Vector2(190, 1)
	for level in LEVEL_SCENES:
		level_select.add_item(level.name)
	level_select.item_selected.connect(_select_level)
	toolbar.add_child(level_select)
	toolbar.move_child(level_select, 0)
	status.reparent(toolbar.get_parent())
	var extra_toolbar := HBoxContainer.new()
	toolbar.get_parent().add_child(extra_toolbar)
	toolbar.get_parent().move_child(extra_toolbar, 1)
	toolbar.get_parent().move_child(status, 2)
	var npc_label := Label.new()
	npc_label.text = "НПС:"
	extra_toolbar.add_child(npc_label)
	npc_type_select = OptionButton.new()
	for npc_entry in NPC_TYPES:
		npc_type_select.add_item(npc_entry.name)
		npc_type_select.set_item_metadata(npc_type_select.item_count - 1, npc_entry.id)
	npc_type_select.item_selected.connect(_select_npc_type)
	extra_toolbar.add_child(npc_type_select)
	var zone_toolbar := HBoxContainer.new()
	toolbar.get_parent().add_child(zone_toolbar)
	toolbar.get_parent().move_child(zone_toolbar, 2)
	var zone_label := Label.new()
	zone_label.text = "Зоны патруля:"
	zone_toolbar.add_child(zone_label)
	zone_select = OptionButton.new()
	zone_select.add_item("Клетки")
	zone_select.add_item("Брожение реже")
	zone_select.add_item("Брожение запрещено")
	zone_select.item_selected.connect(_select_zone_mode)
	zone_toolbar.add_child(zone_select)
	var link_button := Button.new()
	link_button.text = "Связать кнопку и дверь"
	%Save.get_parent().add_child(link_button)
	link_button.pressed.connect(_start_linking)
	var plate_button := Button.new()
	plate_button.text = "Связать плиту и дверь"
	extra_toolbar.add_child(plate_button)
	plate_button.pressed.connect(_start_plate_linking)
	var vent_link_button := Button.new()
	vent_link_button.text = "Связать вентиляции"
	extra_toolbar.add_child(vent_link_button)
	vent_link_button.pressed.connect(_start_vent_linking)
	var delete_link_button := Button.new()
	delete_link_button.text = "Удалить связь"
	extra_toolbar.add_child(delete_link_button)
	delete_link_button.pressed.connect(_start_deleting_links)
	var route_button := Button.new()
	route_button.text = "Маршрут гоблина"
	extra_toolbar.add_child(route_button)
	route_button.pressed.connect(_start_route_editing)
	var item_event_button := Button.new()
	item_event_button.text = "Событие предмета"
	extra_toolbar.add_child(item_event_button)
	item_event_button.pressed.connect(func(): _start_event_linking("item_picked"))
	var door_event_button := Button.new()
	door_event_button.text = "Событие двери"
	extra_toolbar.add_child(door_event_button)
	door_event_button.pressed.connect(func(): _start_event_linking("door_opened"))
	_load_level(current_level_index)
	_status("Выбери объект и рисуй мышью. Правая кнопка стирает.")


func _select_level(index: int) -> void:
	if dirty:
		level_select.select(current_level_index)
		_status("Сначала сохрани текущую карту.")
		return
	_load_level(index)


func _load_level(index: int) -> void:
	var target_path: String = LEVEL_SCENES[index].path
	var source_path := target_path if ResourceLoader.exists(target_path) else BASE_SCENE_PATH
	var packed := ResourceLoader.load(source_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if packed == null:
		_status("Не удалось открыть карту уровня.")
		return
	var scene := packed.instantiate()
	var board: GridBoard = scene.get_node("Board")
	rows.assign(board.layout.strip_edges().split("\n", false))
	links.assign(board.button_links.duplicate(true))
	plate_links.assign(board.plate_links.duplicate(true))
	goblin_routes.assign(board.goblin_routes.duplicate(true))
	dragon_route.assign(board.dragon_route)
	patrol_avoid.assign(board.patrol_avoid)
	patrol_forbidden.assign(board.patrol_forbidden)
	events.assign(board.events.duplicate(true))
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
	if npc_type_select != null:
		var npc_index := 0
		for option in NPC_TYPES.size():
			if NPC_TYPES[option].id == npc_type:
				npc_index = option
				break
		npc_type_select.select(npc_index)
	dirty = false
	linking = false
	linking_vents = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	zone_mode = 0
	zone_select.select(0)
	canvas.custom_minimum_size = Vector2(rows[0].length() * TILE, rows.size() * TILE)
	canvas.queue_redraw()


func _draw_map() -> void:
	var font := ThemeDB.fallback_font
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			var symbol := rows[y][x]
			var index := SYMBOLS.find(symbol)
			var rect := Rect2(x * TILE, y * TILE, TILE, TILE)
			var preview: Texture2D = DoorArt.CLOSED.get(symbol) if DoorArt.CLOSED.has(symbol) else MechanismArt.PREVIEWS.get(symbol)
			if preview:
				canvas.draw_texture_rect(GridBoard.FLOOR_TILE, rect, false)
				canvas.draw_texture_rect(preview, rect, false)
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
	for link in links:
		canvas.draw_line(Vector2(link.button * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.door * TILE) + Vector2.ONE * TILE / 2, Color("#60e8ff"), 3)
	for link in plate_links:
		canvas.draw_line(Vector2(link.plate * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.door * TILE) + Vector2.ONE * TILE / 2, Color("#a9e788"), 3)
	for link in vent_links:
		canvas.draw_line(Vector2(link.first * TILE) + Vector2.ONE * TILE / 2,
			Vector2(link.second * TILE) + Vector2.ONE * TILE / 2, Color("#e878ff"), 3)
	for event in events:
		var event_color := Color("#ff9f68") if event.get("trigger") == "item_picked" else Color("#ffd166")
		var source: Vector2i = event.get("source", Vector2i(-1, -1))
		var target: Vector2i = event.get("target", Vector2i(-1, -1))
		canvas.draw_line(Vector2(source * TILE) + Vector2.ONE * TILE / 2,
			Vector2(target * TILE) + Vector2.ONE * TILE / 2, event_color, 3)
		canvas.draw_circle(Vector2(target * TILE) + Vector2.ONE * TILE / 2, 5, event_color)
	for route in goblin_routes:
		var previous: Vector2i = route.start
		for point in route.points:
			if point != previous:
				canvas.draw_line(Vector2(previous * TILE) + Vector2.ONE * TILE / 2,
					Vector2(point * TILE) + Vector2.ONE * TILE / 2, Color("#9bff83"), 2)
			canvas.draw_circle(Vector2(point * TILE) + Vector2.ONE * TILE / 2, 4, Color("#9bff83"))
			previous = point
	if not dragon_route.is_empty():
		var previous_dragon: Vector2i = dragon_route[0]
		for y in range(rows.size()):
			for x in range(rows[y].length()):
				if rows[y][x] == "D":
					previous_dragon = Vector2i(x, y)
					break
		for point in dragon_route:
			canvas.draw_line(Vector2(previous_dragon * TILE) + Vector2.ONE * TILE / 2,
				Vector2(point * TILE) + Vector2.ONE * TILE / 2, Color("#ff7d9c"), 3)
			canvas.draw_circle(Vector2(point * TILE) + Vector2.ONE * TILE / 2, 5, Color("#ff7d9c"))
			previous_dragon = point
	if selected_button != Vector2i(-1, -1):
		canvas.draw_rect(Rect2(Vector2(selected_button * TILE), Vector2.ONE * TILE), Color.WHITE, false, 2)


func _map_input(event: InputEvent) -> void:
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
				vent_links = vent_links.filter(func(link): return link.first != first and link.second != first and link.first != cell and link.second != cell)
				vent_links.append({"first": first, "second": cell})
				selected_button = Vector2i(-1, -1)
				dirty = true
				_status("Вентиляции связаны. Выбери следующую пару.")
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
	links = links.filter(func(link): return link.button != cell and link.door != cell)
	plate_links = plate_links.filter(func(link): return link.plate != cell and link.door != cell)
	vent_links = vent_links.filter(func(link): return link.first != cell and link.second != cell)
	goblin_routes = goblin_routes.filter(func(route): return route.start != cell and cell not in route.points)
	dragon_route = dragon_route.filter(func(point): return point != cell)
	events = events.filter(func(event): return event.source != cell and event.target != cell)
	if value in ["P", "N", "D"]:
		for y in range(rows.size()):
			rows[y] = rows[y].replace(value, ".")
	rows[cell.y] = rows[cell.y].substr(0, cell.x) + value + rows[cell.y].substr(cell.x + 1)
	dirty = true
	canvas.queue_redraw()
	_status("Есть несохранённые изменения.")


func _select(index: int) -> void:
	zone_mode = 0
	if zone_select != null:
		zone_select.select(0)
	selected = index
	linking = false
	linking_vents = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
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
	npc_type = NPC_TYPES[index].id
	dirty = true
	_status("НПС выбран: %s. Сохрани карту." % NPC_TYPES[index].name)


func _start_linking() -> void:
	zone_mode = 0
	zone_select.select(0)
	linking = not linking if link_kind == "button" else true
	link_kind = "button"
	linking_vents = false
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	canvas.queue_redraw()
	_status("Режим связи: нажми кнопку, затем дверь. ПКМ на кнопке удаляет связь." if linking else "Режим рисования.")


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
	deleting_links = false
	editing_route = false
	editing_dragon_route = false
	event_mode = ""
	selected_button = Vector2i(-1, -1)
	canvas.queue_redraw()
	_status("Нажми две вентиляции для связи. ПКМ удаляет связь." if linking_vents else "Режим рисования.")


func _start_deleting_links() -> void:
	zone_mode = 0
	zone_select.select(0)
	deleting_links = not deleting_links
	linking = false
	linking_vents = false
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
	elif rows[cell.y][cell.x] == "G":
		route_start = cell
		selected_button = cell
		_status("Нажимай на клетки по порядку. Гоблин вернётся к началу.")
	elif route_start != Vector2i(-1, -1) and rows[cell.y][cell.x] in [".", "V", "I", "M", "T"]:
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


func _edit_dragon_route(cell: Vector2i, erase: bool) -> void:
	if erase:
		if route_start == cell or cell in dragon_route:
			dragon_route = dragon_route.filter(func(point): return point != cell)
			route_start = Vector2i(-1, -1) if route_start == cell else route_start
			selected_button = route_start
			dirty = true
			_status("Точка маршрута дракона удалена.")
	elif rows[cell.y][cell.x] == "D":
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
	canvas.queue_redraw()


func _dragon_origin_is_clear(origin: Vector2i) -> bool:
	for offset in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
		var point: Vector2i = origin + offset
		if point.y < 0 or point.y >= rows.size() or point.x < 0 or point.x >= rows[0].length():
			return false
		if rows[point.y][point.x] not in [".", "V", "I", "M", "T", "D"]:
			return false
	return true


func _delete_link_at(point: Vector2) -> void:
	var best_distance := 9.0
	var best_index := -1
	var is_vent := false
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
			is_plate = false
	if best_index == -1:
		_status("Рядом нет линии связи.")
		return
	if is_plate:
		plate_links.remove_at(best_index)
	elif is_event:
		events.remove_at(best_index)
	elif is_vent:
		vent_links.remove_at(best_index)
	else:
		links.remove_at(best_index)
	dirty = true
	canvas.queue_redraw()
	_status("Связь удалена. Сохрани карту.")


func _save() -> void:
	var map := "\n".join(rows)
	for symbol in ["P"]:
		if map.count(symbol) != 1:
			_status("Нужен ровно один объект: " + symbol)
			return
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			if rows[y][x] == "D":
				if y + 1 >= rows.size() or x + 1 >= rows[y].length():
					_status("Дракону нужно свободное место 2×2.")
					return
				for offset in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.ONE]:
					if rows[y + offset.y][x + offset.x] != ".":
						_status("Дракону нужно свободное место 2×2.")
						return
	var source_path := current_scene_path if ResourceLoader.exists(current_scene_path) else BASE_SCENE_PATH
	var packed := ResourceLoader.load(source_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	var scene := packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	scene.get_node("Board").layout = map
	scene.get_node("Board").button_links = links.duplicate(true)
	scene.get_node("Board").plate_links = plate_links.duplicate(true)
	scene.get_node("Board").vent_links = vent_links.duplicate(true)
	scene.get_node("Board").vent_links_configured = true
	scene.get_node("Board").goblin_routes = goblin_routes.duplicate(true)
	scene.get_node("Board").dragon_route.assign(dragon_route)
	scene.get_node("Board").patrol_avoid.assign(patrol_avoid)
	scene.get_node("Board").patrol_forbidden.assign(patrol_forbidden)
	scene.get_node("Board").events = events.duplicate(true)
	scene.get_node("Board").npc_type = npc_type
	var output := PackedScene.new()
	var result := output.pack(scene)
	scene.free()
	if result == OK:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/levels"))
		result = ResourceSaver.save(output, current_scene_path)
	if result != OK:
		_status("Ошибка сохранения: %s" % error_string(result))
		return
	dirty = false
	_status("Сохранено: %s" % LEVEL_SCENES[current_level_index].name)


func _status(message: String) -> void:
	status.text = message
