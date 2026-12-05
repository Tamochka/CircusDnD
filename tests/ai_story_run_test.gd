extends SceneTree
## Пакет прохождения: дело по сиду, задачи из сценариев, проверка ответов,
## очередь с подменой реплик, откат на канон и сохранение без сети.

const Tasks = preload("res://gameplay/ai_dialogue/story_tasks.gd")
const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const AiRunScript = preload("res://gameplay/ai_dialogue/ai_run.gd")
const SCRIPT := "res://dialogue/doll_chamber.json"

var failures := 0


class EchoProvider:
	extends RefCounted
	var fail := false
	var calls := 0
	func generate(task: Dictionary) -> Dictionary:
		calls += 1
		await Engine.get_main_loop().process_frame
		if fail:
			return {"error": "offline"}
		var lines := []
		for i in int(task.get("line_count", 1)):
			lines.append({"text": "ИИ %s %d %s" % [task.task_id, i, " ".join(task.required_terms)], "emotion": 0})
		return {"lines": lines, "covered_facts": []}


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	var campaign := root.get_node("Campaign")
	var saved_roles := {}
	for npc in ["doll", "clown", "magician"]:
		saved_roles[npc] = campaign.role_of(npc)

	# Дело: игра линейная — при любом сиде роли канонические.
	check(Tasks.deal_case(7) == Tasks.deal_case(7), "same seed same case")
	for s in 20:
		check(Tasks.deal_case(s).roles == Tasks.CANON_ROLES, "roles are always canon")
	var canon := Tasks.deal_case(123, true)
	check(canon.roles == Tasks.CANON_ROLES and canon.culprit == "doll", "canon case")

	# Знания: свидетель не знает виновника.
	var case := Tasks.deal_case(5)
	var witness := ""
	for npc in case.roles:
		if case.roles[npc] == "witness":
			witness = npc
	var known := JSON.stringify(Tasks.knowledge_of(witness, case))
	check(not known.contains(Tasks.NAMES[case.culprit]) or witness == case.culprit, "witness context has no culprit name")

	# Задачи из сценария: id строк совпадают с разметкой сценария.
	var tasks := Tasks.build_for_file(SCRIPT, canon)
	check(not tasks.is_empty(), "tasks built from doll script")
	for task in tasks:
		check(task.line_count == task.line_ids.size() and task.line_count == task.fallback_lines.size(), "line ids match draft in " + task.task_id)

	# Проверка ответа: число реплик, длина, запрещённые слова.
	var t := {"task_id": "x", "speaker_id": "doll", "required_terms": [], "required_facts": [], "line_count": 2, "forbidden_terms": ["Фокусница"]}
	check(not Contract.validate_response({"lines": ["a"], "covered_facts": []}, t).valid, "wrong line count rejected")
	check(not Contract.validate_response({"lines": ["a", "Это Фокусница"], "covered_facts": []}, t).valid, "forbidden term rejected")
	check(not Contract.validate_response({"lines": ["a", "б".repeat(200)], "covered_facts": []}, t).valid, "long line rejected")
	check(Contract.validate_response({"lines": ["a", "b"], "covered_facts": []}, t).valid, "good answer accepted")
	check(not Contract.validate_response({"lines": [{"n": 2, "text": "a"}, {"n": 1, "text": "b"}], "covered_facts": []}, t).valid, "swapped lines rejected")
	check(Contract.validate_response({"lines": [{"n": 1, "text": "a"}, {"n": 2, "text": "b"}], "covered_facts": []}, t).valid, "numbered lines accepted")

	# Прохождение с очередью: всё сгенерировалось, реплики подменяются.
	var ai = AiRunScript.new()
	ai.enabled = false  # без автозапуска из _ready
	root.add_child(ai)
	await process_frame
	await process_frame
	ai.enabled = true
	var provider := EchoProvider.new()
	ai.provider = provider
	ai.new_run(false, 11)
	check(ai.mode() == "ai", "run starts in ai mode")
	check(ai.lines_for(SCRIPT).status == "waiting", "not ready before generation")
	for i in 200:
		await process_frame
		if ai.progress().x == ai.progress().y:
			break
	check(ai.progress().x == ai.progress().y and ai.progress().y > 0, "all tasks generated %s" % ai.progress())
	var ready: Dictionary = ai.lines_for(SCRIPT)
	check(ready.status == "ready" and not ready.overrides.is_empty(), "overrides ready")
	var script := DialogueScript.load_file(SCRIPT)
	script.overrides = ready.overrides
	var first := script.start()
	check(not first.is_empty() and str(first[0].text).begins_with("ИИ "), "dialogue shows AI text")
	ai.mark_story_started()

	# Восстановление без сети: пакет в файле.
	var restored = AiRunScript.new()
	restored.enabled = false
	root.add_child(restored)
	await process_frame
	await process_frame
	restored.enabled = true
	restored.provider = null
	check(restored.resume(), "resume from save")
	check(restored.lines_for(SCRIPT).status == "ready", "restored lines without network")
	check(restored.story_started(), "story_started persisted")

	# Сбои до начала сюжета → тихий канон.
	provider.fail = true
	ai.new_run(false, 99)
	for i in 600:
		await process_frame
		if ai.mode() == "fallback":
			break
	check(ai.mode() == "fallback", "falls back to canon before story start")
	check(campaign.role_of("doll") == "target" and campaign.role_of("magician") == "witness", "canon roles applied")

	ai.queue_free()
	restored.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AiRunScript.SAVE_PATH))
	for npc in saved_roles:
		campaign.set_role(npc, saved_roles[npc])
	print("AI story run: ", "PASS" if failures == 0 else "FAIL (%d)" % failures)
	quit(1 if failures else 0)
