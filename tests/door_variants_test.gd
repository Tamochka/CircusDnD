extends SceneTree

const UserMaps = preload("res://gameplay/user_maps.gd")
const KeyBindings = preload("res://gameplay/input_bindings.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func click(editor: Control, cell: Vector2i) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = Vector2(cell * editor.TILE) + Vector2.ONE * 10
	editor.canvas.gui_input.emit(event)


func paint(editor: Control, symbol: String, cell: Vector2i) -> void:
	var palette := editor.get_node("%Palette") as OptionButton
	# Пункты палитры хранят индекс символа в метаданных (часть пунктов скрыта).
	var index := -1
	for i in palette.item_count:
		if palette.get_item_metadata(i) == editor.SYMBOLS.find(symbol):
			index = i
	palette.select(index)
	palette.item_selected.emit(index)
	click(editor, cell)


func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor := current_scene
	editor.rows.assign(["#########", "#PB.....#", "#.......#", "#.......#", "#########"])
	for list in [editor.links, editor.plate_links, editor.events, editor.goblin_routes, editor.dragon_route, editor.patrol_avoid, editor.patrol_forbidden, editor.vent_links]:
		list.clear()
	var cell := Vector2i(1, 2)
	for x in range(1, 5):
		paint(editor, ["1", "2", "3", "X"][x - 1], Vector2i(x, 2))
	editor._start_linking()
	click(editor, Vector2i(2, 1))
	click(editor, cell)
	paint(editor, "2", cell)
	paint(editor, "1", cell)
	check(editor.links.size() == 1, "changing artwork retains the button link")
	editor.current_scene_path = "user://door_variants_test.tscn"
	editor._save()
	var saved := ResourceLoader.load(editor.current_scene_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if saved == null:
		quit(1)
		return
	var level := saved.instantiate()
	var board := level.get_node("Board") as GridBoard
	check(board.layout.contains("#123X...#"), "all four palette choices survive saving")
	var custom_path := "user://door_variants_test.circusmap"
	check(UserMaps.save_board(custom_path, board) == OK, "custom map saves")
	check(UserMaps.read_map(custom_path).get("layout") == board.layout, "custom map accepts fixed and random doors")
	editor.queue_free()
	root.add_child(level)
	await process_frame
	var styles := board.door_styles.duplicate()
	check(styles.size() == 4 and styles.get(cell) == "1" and styles.get(Vector2i(2, 2)) == "2" and styles.get(Vector2i(3, 2)) == "3", "fixed designs load in game")
	check(GridBoard.DoorArt.CLOSED.has(styles.get(Vector2i(4, 2))), "generic door resolves at level start")
	level.player.facing = Vector2i.RIGHT
	var interact := InputEventKey.new()
	interact.pressed = true
	interact.physical_keycode = KeyBindings.key_for("interact")
	for opened in [true, false, true]:
		level._unhandled_key_input(interact)
		for door in board.doors:
			check((door in board.open_doors) == opened, "button toggles the linked chain")
			check(board.is_wall(door) != opened, "walkability follows the sprite state")
		check(board.door_styles == styles, "door styles stay fixed on interaction")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://door_variants_test.tscn"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(custom_path))
	print("Door variants: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
