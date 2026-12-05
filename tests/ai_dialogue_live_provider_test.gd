extends SceneTree

const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const Module = preload("res://gameplay/ai_dialogue/dialogue_generation_module.gd")
const HttpProvider = preload("res://gameplay/ai_dialogue/http_dialogue_provider.gd")
const NPCAdapter = preload("res://gameplay/ai_dialogue/dialogue_npc_adapter.gd")

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	# Живой тест: нужен сервер. Без AI_DIALOGUE_BACKEND_URL — пропуск.
	if OS.get_environment("AI_DIALOGUE_BACKEND_URL").strip_edges().is_empty():
		print("AI dialogue live provider: SKIP (задай AI_DIALOGUE_BACKEND_URL)")
		quit(0)
		return
	change_scene_to_file("res://scenes/playground.tscn")
	await process_frame
	await process_frame
	var game = current_scene
	check(game != null and game.npc != null and game.dialogue != null, "playground is ready for live dialogue")
	if game == null or game.npc == null or game.dialogue == null:
		quit(1)
		return

	var task := Contract.build_task(
		"doll_live_intro",
		"doll",
		{"role": "victim", "scene": "doll_chambers"},
		"капризная, театральная, говорит по-русски",
		["Кукла", "Фокусница"],
		["doll_is_victim"],
		["Тише. За кулисами слышно каждый шаг."]
	)
	var endpoint := OS.get_environment("AI_DIALOGUE_BACKEND_URL")
	var provider := HttpProvider.new(self, endpoint)
	var module := Module.new()
	module.provider = provider
	module.configure_run("live-provider-test", 99, 0)
	check(await provider.ensure_pass("live-provider-test"), "server gives a run pass")
	check(module.register_task(task), "live task registers")
	await module.request_task("doll_live_intro")
	check(module.state.tasks.doll_live_intro.status == "ready", "Groq package becomes ready")
	var package := module.get_dialogue("doll_live_intro")
	var lines: Array = package.get("lines", [])
	check(package.get("source", "") == "ai", "live package is marked as AI")
	check(lines.size() > 0, "live package contains lines")
	if lines.size() > 0:
		NPCAdapter.open_dialogue(game.npc, game.dialogue, package)
		await process_frame
		var line: Label = game.dialogue.get_node("%Line")
		check(game.dialogue.visible, "live package opens the real dialogue window")
		check(not line.text.strip_edges().is_empty(), "live text reaches the dialogue label")
	game.dialogue.hide()
	game.queue_free()
	print("AI dialogue live provider: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
