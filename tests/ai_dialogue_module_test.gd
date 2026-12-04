extends SceneTree

const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const Module = preload("res://gameplay/ai_dialogue/dialogue_generation_module.gd")
const MockProvider = preload("res://gameplay/ai_dialogue/mock_dialogue_provider.gd")

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func run() -> void:
	var task := Contract.build_task(
		"doll_intro",
		"doll",
		{"role": "victim", "scene": "doll_chambers"},
		"capricious and theatrical",
		["Кукла", "Фокусница"],
		["doll_is_victim"],
		["Мы поговорим позже."]
	)
	var invalid := Contract.validate_response({
		"lines": ["Мне всё надоело."],
		"covered_facts": [],
	}, task)
	check(not invalid.valid, "validator rejects missing terms and facts")

	var provider := MockProvider.new()
	provider.set_responses("doll_intro", [
		{"lines": ["Мне всё надоело."], "covered_facts": []},
		{"lines": [{"text": "Кукла вспоминает слово «Фокусница».", "emotion": 2}], "covered_facts": ["doll_is_victim"]},
	])
	var module := Module.new()
	module.provider = provider
	module.configure_run("run-1", 42, 1)
	check(module.register_task(task), "task registers")
	await module.request_task("doll_intro")
	check(module.state.tasks.doll_intro.status == "retryable_error", "invalid response is retryable")
	check(provider.calls.doll_intro == 1, "first request is sent once")
	await module.retry_task("doll_intro")
	check(module.state.tasks.doll_intro.status == "ready", "second request becomes ready")
	check(module.get_dialogue("doll_intro").source == "ai", "ready dialogue comes from AI")
	check(provider.calls.doll_intro == 2, "retry sends exactly one more request")

	var save_path := "user://ai_dialogue_module_test.json"
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	check(module.save(save_path) == OK, "run state saves atomically")
	var restored := Module.new()
	check(restored.restore(save_path), "run state restores")
	check(restored.state.run_id == "run-1" and restored.state.seed == 42, "restore keeps run identity")
	check(restored.get_dialogue("doll_intro").source == "ai", "restore keeps generated dialogue")

	var fallback_task := Contract.build_task(
		"dragon_idle",
		"dragon",
		{"scene": "performance_sector"},
		"rambling and good-natured",
		[],
		[],
		["Хм...", "Неважно."]
	)
	check(module.register_task(fallback_task), "fallback task registers")
	module.switch_to_fallback()
	check(module.state.mode == "fallback", "fallback mode is global")
	check(module.get_dialogue("doll_intro").source == "fallback", "AI package is not mixed into fallback")
	check(module.get_dialogue("dragon_idle").lines.size() == 2, "fallback lines remain available")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	print("AI dialogue module: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
