extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func key(code: Key, shift := false, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo
	event.shift_pressed = shift
	return event


func _run() -> void:
	var game = load("res://scenes/playground.tscn").instantiate()
	var board = game.get_node("Board")
	board.layout = "####################\n#P.................#\n####################"
	board.vent_links.clear()
	board.button_links.clear()
	board.plate_links.clear()
	board.events.clear()
	board.logic_scripts.clear()
	root.add_child(game)
	await process_frame
	await process_frame
	var start: Vector2i = game.player.cell
	var right: Key = game.KeyBindings.key_for("move_right")
	var wait: Key = game.KeyBindings.key_for("wait")

	# Held Space repeats the wait like movement keys do.
	var turns: int = game.turns
	game._unhandled_key_input(key(wait))
	game._unhandled_key_input(key(wait, false, true))
	game._unhandled_key_input(key(wait, false, true))
	check(game.turns == turns + 3, "held wait repeats (turns %d -> %d)" % [turns, game.turns])

	# Held Shift+direction dashes, then walks while on cooldown.
	game._unhandled_key_input(key(right, true))
	check(game.player.cell == start + Vector2i(2, 0), "shift+right dashes two cells")
	check(game.dash_steps_left == game.DASH_RECHARGE_STEPS, "dash starts cooldown")
	for i in game.DASH_RECHARGE_STEPS:
		game._unhandled_key_input(key(right, true, true))
	check(game.player.cell == start + Vector2i(2 + game.DASH_RECHARGE_STEPS, 0), "held shift walks one cell per step on cooldown")
	check(game.dash_steps_left == 0, "cooldown finished")
	var sparks := 0
	for child in board.get_children():
		if child is CPUParticles2D:
			sparks += 1
	check(sparks > 0, "ready spark spawned")
	var before: Vector2i = game.player.cell
	game._unhandled_key_input(key(right, true, true))
	check(game.player.cell == before + Vector2i(2, 0), "held shift dashes again once recharged")

	game.queue_free()
	print("Dash controls: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
