extends RefCounted

const FOLDER := "Пользовательские карты"
const EXT := "circusmap"
const BASE := "res://scenes/playground.tscn"
const FIELDS := ["layout", "button_links", "plate_links", "vent_links", "vent_links_configured", "portal_switch_links", "sequence_links", "socket_links", "goblin_routes", "dragon_route", "dragon_spawn_point", "dragon_spawn_chance", "patrol_avoid", "patrol_forbidden", "events", "logic_scripts", "npc_type"]
const DICTS := ["button_links", "plate_links", "vent_links", "portal_switch_links", "sequence_links", "socket_links", "goblin_routes", "events", "logic_scripts"]
const VECTORS := ["dragon_route", "patrol_avoid", "patrol_forbidden"]

static func directory() -> String:
	var base := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	return base.path_join(FOLDER)

static func ensure_directory() -> Error:
	return DirAccess.make_dir_recursive_absolute(directory())

static func paths() -> Array[String]:
	var result: Array[String] = []
	var dir := DirAccess.open(directory())
	if dir != null:
		for name in dir.get_files():
			if name.get_extension().to_lower() == EXT:
				result.append(directory().path_join(name))
	result.sort()
	return result

static func read_map(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 2 * 1024 * 1024:
		return {}
	var raw: Variant = file.get_var(false)
	if not raw is Dictionary or raw.get("version", 0) != 1 or not raw.get("board") is Dictionary:
		return {}
	var data: Dictionary = raw.board
	if not data.get("layout") is String:
		return {}
	var rows: PackedStringArray = data.layout.split("\n", false)
	if rows.size() < 5 or rows.size() > 80 or rows[0].length() < 5 or rows[0].length() > 80 or data.layout.count("P") != 1:
		return {}
	for row in rows:
		if row.length() != rows[0].length():
			return {}
		for c in row:
			if c not in ".#HGPSNDFXBVIEMT" and not GridBoard.DoorArt.is_door(c):
				return {}
	for key in DICTS + VECTORS:
		if not data.get(key, []) is Array:
			return {}
		for value in data.get(key, []):
			if key in DICTS and not value is Dictionary:
				return {}
			if key in VECTORS and not value is Vector2i:
				return {}
	if not data.get("npc_type", "") is String or not data.get("vent_links_configured", true) is bool:
		return {}
	if not data.get("dragon_spawn_point", Vector2i(-1, -1)) is Vector2i:
		return {}
	var dragon_spawn_chance = data.get("dragon_spawn_chance", 0.1)
	if typeof(dragon_spawn_chance) not in [TYPE_INT, TYPE_FLOAT] or float(dragon_spawn_chance) < 0.0 or float(dragon_spawn_chance) > 1.0:
		return {}
	for entry in data.get("button_links", []):
		if not entry.get("button") is Vector2i or not entry.get("door") is Vector2i:
			return {}
	for entry in data.get("plate_links", []):
		if not entry.get("plate") is Vector2i or not entry.get("door") is Vector2i:
			return {}
	for entry in data.get("vent_links", []):
		if not entry.get("first") is Vector2i or not entry.get("second") is Vector2i:
			return {}
	for entry in data.get("portal_switch_links", []):
		if not entry.get("portal") is Vector2i or not entry.get("switch") is Vector2i:
			return {}
	for entry in data.get("sequence_links", []):
		if not entry.get("door") is Vector2i or not entry.get("levers", []) is Array:
			return {}
		for lever in entry.get("levers", []):
			if not lever is Vector2i:
				return {}
	for entry in data.get("socket_links", []):
		if not entry.get("socket") is Vector2i or not entry.get("door") is Vector2i:
			return {}
	for entry in data.get("goblin_routes", []):
		if not entry.get("start") is Vector2i or not entry.get("points", []) is Array:
			return {}
		for point in entry.get("points", []):
			if not point is Vector2i:
				return {}
	for entry in data.get("events", []):
		if not entry.get("source") is Vector2i or not entry.get("target") is Vector2i:
			return {}
	for script in data.get("logic_scripts", []):
		if not script.get("blocks", []) is Array or not script.get("source", Vector2i(-1, -1)) is Vector2i:
			return {}
		for block in script.get("blocks", []):
			if not block is Dictionary:
				return {}
			for key in ["action", "condition"]:
				if block.has(key):
					if not block[key] is Dictionary:
						return {}
					if block[key].has("cell") and not block[key].cell is Vector2i:
						return {}
	return data

static func save_board(path: String, board: Node) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var data := {}
	for field in FIELDS:
		if field in board:
			data[field] = board.get(field)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var({"version": 1, "board": data}, false)
	err = file.get_error()
	file.close()
	if err != OK:
		DirAccess.remove_absolute(tmp)
		return err
	return DirAccess.rename_absolute(tmp, path)

static func instantiate(path: String) -> Node:
	var data := read_map(path)
	if data.is_empty():
		return null
	var packed := load(BASE) as PackedScene
	var scene := packed.instantiate(PackedScene.GEN_EDIT_STATE_MAIN)
	var board := scene.get_node("Board")
	for field in FIELDS:
		if data.has(field) and field in board:
			if field in DICTS or field in VECTORS:
				board.get(field).assign(data[field])
			else:
				board.set(field, data[field])
	return scene

static func playable(path: String) -> PackedScene:
	var scene := instantiate(path)
	if scene == null:
		return null
	scene.set_script(load("res://gameplay/user_level.gd"))
	scene.set("user_map_path", path)
	var packed := PackedScene.new()
	var error := packed.pack(scene)
	scene.free()
	return packed if error == OK else null
