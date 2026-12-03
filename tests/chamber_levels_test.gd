extends SceneTree

const MENU := "res://ui/main_menu.tscn"
const NAMES := ["Кукла", "Бэппи", "Фокусница", "Тест механик"]
const PATHS := ["doll", "beppi", "magician", "test_mechanics"]

var game
var failures := 0
var bindings


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func press(code: int, dash := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.shift_pressed = dash
	for down in [true, false]:
		event.pressed = down
		root.push_input(event, true)


func action(name: String) -> void:
	press(bindings.key_for(name))


# Each token is a direction with an optional repeat count, e.g. "up right:3".
func walk(route: String) -> void:
	var keys := {
		"up": bindings.key_for("move_up"),
		"right": bindings.key_for("move_right"),
		"down": bindings.key_for("move_down"),
		"left": bindings.key_for("move_left"),
	}
	for token in route.split(" "):
		var parts := token.split(":")
		var direction := parts[0].trim_prefix("dash-")
		var steps := int(parts[1]) if parts.size() == 2 else 1
		for step in range(steps):
			press(keys[direction], parts[0].begins_with("dash-"))


func at(x: int, y: int) -> void:
	check(game.player.cell == Vector2i(x, y), "%s: expected (%d, %d), reached %s on turn %d; caught=%s" % [
		game.name, x, y, game.player.cell, game.turns, game.caught])


func use() -> void:
	action("interact")


func talk() -> void:
	use()
	check(game.dialogue.visible, "Conversation opened")
	# Bounded even when a broken input binding leaves the panel open.
	for line in range(8):
		if not game.dialogue.visible:
			break
		use()
	check(not game.dialogue.visible, "Conversation closed")


func start_story() -> void:
	talk()
	check(game.requested and not game.board.exit_open, "Assignment received")
	walk("left down:2")
	use()
	check(current_scene == game and not game.board.exit_open, "Exit stays locked before delivery")
	walk("up:2 right")
	at(game.board.player_start.x, game.board.player_start.y)


func finish_story() -> void:
	check(game.item_name in game.inventory, "Quest item collected")
	talk()
	check(game.board.exit_open and game.inventory.is_empty(), "NPC accepted the item")
	walk("left down:2")
	use()


func doll() -> void:
	start_story()
	walk("up right:3")
	# The nearest cabinet is above the gallery.
	walk("up")
	use()
	check(game.active_hideout != null and not game.player.visible, "Entered first cabinet")
	action("wait")
	use()
	check(game.active_hideout == null and game.player.visible, "Left first cabinet")
	walk("dash-right right:5 dash-right right:5")
	at(19, 5)
	use()
	check(game.active_hideout != null and game.item_name in game.inventory, "Recovered comb from inside the cabinet")
	for turn in range(9):
		action("wait")
	use()
	walk("left dash-left left:5 dash-left left:6")
	at(3, 5)
	walk("down right")
	finish_story()


func beppi() -> void:
	start_story()
	walk("up:2 right:2")
	use()
	check(game.board.open_doors.size() == 3, "One button opened both first shutters")
	walk("left down:3 right:7")
	at(10, 8)
	walk("up right")
	use()
	check(game.board.is_walkable(Vector2i(14, 9)) and not game.board.is_walkable(Vector2i(7, 9)), "Middle button exchanged chained shutters")
	walk("down right:7")
	at(17, 8)
	use()
	walk("left:7 up")
	walk("right")
	use()
	walk("down left:7 up right")
	finish_story()


func magician() -> void:
	start_story()
	walk("down:2 right:6")
	use()
	at(18, 12)
	use()
	at(9, 13)
	walk("up:4")
	use()
	at(3, 6)
	walk("up:5 right:7 down")
	use()
	at(15, 6)
	walk("up:3 right:4")
	use()
	walk("left:4 down:3")
	use()
	at(10, 2)
	walk("up left:2 dash-left left:3 down:5")
	use()
	at(9, 9)
	walk("left:6 down:2 right")
	at(3, 11)
	finish_story()


func sandbox() -> void:
	check(game.goblins.size() >= 3 and game.dragon != null, "Sandbox actors loaded")
	for vent in game.board.vents:
		var paired: Vector2i = game.board.vent_destination(vent)
		check(paired != vent and game.board.vent_destination(paired) == vent, "Reciprocal sandbox vents")
	var goblin_start: Vector2i = game.goblins[0].cell
	walk("right")
	at(4, 6)
	check(game.turns == 1 and game.goblins[0].cell != goblin_start, "Step advances turn and patrol")
	use()
	check(game.inventory.size() == 1, "Sandbox pickup entered inventory")
	walk("dash-right")
	at(6, 6)
	check(game.dash_steps_left == game.DASH_RECHARGE_STEPS, "Dash moves two cells")
	walk("up:3")
	var camera_start: Vector2 = game.camera.position
	use()
	at(26, 15)
	await create_timer(0.4).timeout
	check(game.camera.position.x > camera_start.x, "Camera followed the player across the sandbox")
	use()
	at(6, 3)
	# Isolate the collision and capture checks from route timing in this sandbox.
	game.player.place_at(game.dragon.cell + Vector2i.UP)
	var before_collision: Vector2i = game.player.cell
	walk("down")
	check(game.player.cell == before_collision and game.player.cell not in game.dragon.occupied, "Dragon footprint blocks movement")
	for cell in game.dragon.occupied:
		check(not game.board.is_walkable(cell), "Whole moving footprint is solid")
	var guard = game.goblins[0]
	guard.random_chase_chance = 0
	game.player.place_at(guard.cell + Vector2i.UP)
	for turn in range(1, game.capture_turns + 1):
		action("wait")
		check(game.caught == (turn == game.capture_turns), "Delayed capture turn %d" % turn)
	action("restart")


# Two frames also let a missing scene change fail an assertion instead of hanging.
func finish_transition() -> void:
	await process_frame
	await process_frame


func open_levels_for_test(menu) -> void:
	# Skip the decorative fly-in; level navigation is the behavior under test.
	menu._inside_circus = true
	menu._transitioning = false
	menu._show_levels()


func _run() -> void:
	bindings = root.get_node("InputBindings")
	change_scene_to_file(MENU)
	await finish_transition()
	for index in range(NAMES.size()):
		var menu = current_scene
		var play: Button = menu.content.get_child(2)
		play.pressed.emit()
		var button: Button = menu.content.get_child(index + 1)
		check(button.text == NAMES[index], "Level selection label")
		button.pressed.emit()
		await finish_transition()
		game = current_scene
		check(game.scene_file_path == "res://scenes/levels/%s.tscn" % PATHS[index], "Correct scene opened")
		for guard in game.goblins:
			guard._random.seed = 42
		match index:
			0: doll()
			1: beppi()
			2: magician()
			3: await sandbox()
		if failures:
			quit(1)
			return
		await finish_transition()
		if index == 3:
			game = current_scene
			check(game.turns == 0 and not game.caught and game.inventory.is_empty(), "Restart resets sandbox")
			walk("left down:2")
			use()
			await finish_transition()
		check(current_scene.scene_file_path == MENU, "Exit returns to menu")
		if failures:
			quit(1)
			return
		print("PASS ", NAMES[index])
	quit(1 if failures else 0)
