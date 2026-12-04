extends SceneTree

const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const Module = preload("res://gameplay/ai_dialogue/dialogue_generation_module.gd")
const MockProvider = preload("res://gameplay/ai_dialogue/mock_dialogue_provider.gd")
const NPCAdapter = preload("res://gameplay/ai_dialogue/dialogue_npc_adapter.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	change_scene_to_file("res://scenes/playground.tscn")
	await process_frame
	await process_frame
	var game = current_scene
	check(game != null and game.npc != null, "playground creates a dialogue NPC")
	check(game != null and game.dialogue != null, "playground creates a dialogue window")
	if game == null or game.npc == null or game.dialogue == null:
		quit(1)
		return

	var task := Contract.build_task(
		"card_artist_intro",
		"card_artist",
		{"role": "witness", "scene": "playground"},
		"quiet and observant",
		["Карточный артист", "свидетель"],
		["card_artist_is_witness"],
		["Тише. За кулисами слышно каждый шаг."]
	)
	var provider := MockProvider.new()
	provider.set_responses("card_artist_intro", [{
		"lines": [{
			"text": "Карточный артист видел всё: я свидетель.",
			"emotion": 0,
		}],
		"covered_facts": ["card_artist_is_witness"],
	}])
	var module := Module.new()
	module.provider = provider
	module.configure_run("window-run", 7, 0)
	check(module.register_task(task), "integration task registers")
	await module.request_task("card_artist_intro")
	check(module.state.tasks.card_artist_intro.status == "ready", "integration task becomes ready")

	NPCAdapter.open_dialogue(game.npc, game.dialogue, module.get_dialogue("card_artist_intro"))
	await process_frame
	var line: Label = game.dialogue.get_node("%Line")
	var speaker: Label = game.dialogue.get_node("%Speaker")
	check(game.dialogue.visible, "generated package opens the real dialogue window")
	check(line.text == "Карточный артист видел всё: я свидетель.", "generated text reaches the dialogue label")
	check(speaker.text == "Карточный артист", "NPC identity reaches the dialogue label")

	game.dialogue.hide()
	game.queue_free()
	print("AI dialogue window: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
