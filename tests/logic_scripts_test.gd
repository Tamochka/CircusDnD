extends SceneTree

var failures := 0
var game


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func block(type: String, data := {}) -> Dictionary:
	var result := {"type": type}
	result.merge(data, true)
	return result


func _run() -> void:
	change_scene_to_file("res://scenes/playground.tscn")
	await process_frame
	await process_frame
	game = current_scene
	check(game != null, "playground loaded")

	# if/else on a counter: the flag only appears from the second turn.
	game.board.logic_scripts.assign([{
		"name": "visits",
		"trigger": "turn",
		"source": Vector2i(-1, -1),
		"blocks": [
			block("action", {"action": {"kind": "counter", "name": "visits", "delta": 1}}),
			block("if", {"condition": {"kind": "counter", "name": "visits", "op": ">=", "value": 2}}),
			block("action", {"action": {"kind": "flag", "name": "ready", "value": true}}),
			block("else"),
			block("action", {"action": {"kind": "message", "text": "Ждём"}}),
			block("end"),
		],
	}])
	game._run_logic("turn", Vector2i.ZERO)
	check(int(game.logic_counters.get("visits", 0)) == 1, "counter action runs")
	check(not bool(game.logic_flags.get("ready", false)), "if is skipped on the first turn")
	check(game.logic_message.visible and game.logic_message.text == "Ждём", "else branch runs")
	game.logic_message.text = "before"
	game._run_logic("turn", Vector2i.ZERO)
	check(int(game.logic_counters.get("visits", 0)) == 2, "counter keeps growing")
	check(bool(game.logic_flags.get("ready", false)), "if branch runs")
	check(game.logic_message.text == "before", "else branch is skipped")

	# while repeats its body and stops on the condition.
	game.board.logic_scripts.assign([{
		"name": "loop",
		"trigger": "turn",
		"source": Vector2i(-1, -1),
		"blocks": [
			block("while", {"condition": {"kind": "counter", "name": "loop", "op": "<", "value": 3}}),
			block("action", {"action": {"kind": "counter", "name": "loop", "delta": 1}}),
			block("end"),
		],
	}])
	game._run_logic("turn", Vector2i.ZERO)
	check(int(game.logic_counters.get("loop", 0)) == 3, "while stops at the limit")

	# Item trigger with a source cell and an inventory action.
	game.board.logic_scripts.assign([{
		"name": "pickup",
		"trigger": "item_picked",
		"source": Vector2i(3, 3),
		"blocks": [
			block("action", {"action": {"kind": "item", "name": "ключ"}}),
			block("action", {"action": {"kind": "message", "text": "Найден ключ"}}),
		],
	}])
	game._run_logic("item_picked", Vector2i(4, 4))
	check("ключ" not in game.inventory, "item trigger ignores other cells")
	game._run_logic("item_picked", Vector2i(3, 3))
	check("ключ" in game.inventory, "item action adds to inventory")
	check(game.logic_message.text == "Найден ключ", "item message is shown")

	# Door condition and action on a real door cell.
	var doors: Array[Vector2i] = []
	doors.assign(game.board.doors)
	if not doors.is_empty():
		var door: Vector2i = doors[0]
		game.board.logic_scripts.assign([
			{
				"name": "open",
				"trigger": "turn",
				"source": Vector2i(-1, -1),
				"blocks": [block("action", {"action": {"kind": "doors", "cell": door}})],
			},
			{
				"name": "check",
				"trigger": "turn",
				"source": Vector2i(-1, -1),
				"blocks": [
					block("if", {"condition": {"kind": "door", "cell": door}}),
					block("action", {"action": {"kind": "flag", "name": "opened", "value": true}}),
					block("end"),
				],
			},
		])
		game._run_logic("turn", Vector2i.ZERO)
		check(door in game.board.open_doors, "door action opens the chain")
		check(bool(game.logic_flags.get("opened", false)), "door condition sees the open door")
	else:
		print("SKIP door checks: the sandbox has no doors")

	print("Logic scripts: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
