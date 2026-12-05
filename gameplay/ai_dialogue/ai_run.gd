extends Node
## Автозагрузка `AiRun`: ИИ-диалоги одного прохождения.
##
## Новое прохождение: сид → роли и «дело» → задачи по всем узлам сценариев →
## генерация в фоне (ближайшая сцена первой), пока игрок в туториале.
## Готовые реплики сразу пишутся в user://ai_run.json, после этого сеть
## не нужна. Пока игрок не видел ни одной ИИ-реплики, при сбоях прохождение
## тихо переходит на канон (авторские диалоги). После — повторяем, пока
## игрок не выберет «подождать» или «заново по канону».

const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const Module = preload("res://gameplay/ai_dialogue/dialogue_generation_module.gd")
const Provider = preload("res://gameplay/ai_dialogue/http_dialogue_provider.gd")
const RunStore = preload("res://gameplay/ai_dialogue/dialogue_run_store.gd")
const Tasks = preload("res://gameplay/ai_dialogue/story_tasks.gd")

const SAVE_PATH := "user://ai_run.json"
## По одной задаче: бесплатный Groq режет по токенам в минуту.
const PARALLEL := 1
## Сколько неудач подряд до начала сюжета, прежде чем уйти в канон.
const FAILS_BEFORE_CANON := 3
const MAX_BACKOFF := 20.0

signal mode_changed(mode: String)
signal task_ready(task_id: String)

var module := Module.new()
var provider: Object
var enabled := true
## Отдельный экземпляр (тестовая комната): свой файл, роли кампании не трогает.
var save_path := SAVE_PATH
var apply_to_campaign := true
## Автозапуск в _ready (автозагрузка). Тестовая комната запускает сама.
var autostart := true
## Тихо уходить в канон при сбоях (в тестовой комнате выключено — видим ошибки).
var auto_canon := true
var _running := 0
var _failures := 0
var _not_before := {}  # task_id → время (мс), раньше которого не повторять
var _urgent := ""
## Общая пауза очереди после «слишком часто» (429): растёт 10 → 20 → 40 → 60 с.
var _pause_until := 0
var _pause_step := 0.0


func _ready() -> void:
	# В тестовых скриптах (-s) сцены нет — ничего не трогаем.
	if not autostart:
		return
	await get_tree().process_frame
	if get_tree().current_scene == null:
		enabled = false
		return
	provider = Provider.new(get_tree(), str(ProjectSettings.get_setting("ai_dialogue/backend_url", "")))
	if not resume():
		new_run()


func _process(_delta: float) -> void:
	if enabled and module.state.get("mode", "") == "ai":
		_pump()


# --- Прохождение -------------------------------------------------------------

## Новое прохождение. canon = роли канона и авторские диалоги без ИИ.
func new_run(canon := false, seed_value := -1) -> void:
	if seed_value < 0:
		seed_value = randi()
	var case := Tasks.deal_case(seed_value, canon)
	_apply_roles(case.roles)
	module = Module.new()
	module.provider = provider
	module.configure_run("run-%d-%d" % [Time.get_unix_time_from_system(), seed_value], seed_value)
	module.state["case"] = case
	module.state["story_started"] = false
	module.state["flags"] = {}
	if canon:
		module.state.mode = "fallback"
	else:
		for task in Tasks.build_all(case):
			module.register_task(task)
	_failures = 0
	_not_before.clear()
	if provider != null and provider.has_method("reset_pass"):
		provider.reset_pass()
	save_episode()
	mode_changed.emit(module.state.mode)


func resume() -> bool:
	var loaded := RunStore.load_run(save_path)
	if loaded.is_empty() or not loaded.has("case"):
		return false
	module = Module.new()
	module.provider = provider
	module.state = loaded
	_apply_roles(loaded.case.roles)
	# Задачи, оборванные на полуслове, снова в очередь.
	for id in module.state.tasks:
		var record: Dictionary = module.state.tasks[id]
		if record.status in ["generating", "retryable_error"]:
			record.status = "pending"
	return true


## Генеральное сохранение: сид, роли, дело, режим, флаги и готовые реплики.
func save_episode(episode := -1) -> void:
	if not enabled or module.state.is_empty():
		return
	if episode >= 0:
		module.state.episode = episode
	var campaign := get_node_or_null("/root/Campaign")
	if campaign != null:
		module.state["flags"] = campaign.flags()
	RunStore.save(save_path, module.state)


## Игрок увидел ИИ-текст: дальше молча откатиться на канон нельзя.
func mark_story_started() -> void:
	if not module.state.get("story_started", false):
		module.state.story_started = true
		save_episode()


func story_started() -> bool:
	return bool(module.state.get("story_started", false))


func mode() -> String:
	return str(module.state.get("mode", "fallback"))


func case() -> Dictionary:
	return module.state.get("case", {})


## Тихий переход на канон (только пока сюжет не начат).
func switch_to_canon() -> void:
	module.switch_to_fallback()
	module.state.case = Tasks.deal_case(int(module.state.seed), true)
	_apply_roles(module.state.case.roles)
	save_episode()
	mode_changed.emit("fallback")


## «Начать заново по канону»: прогресс сюжета сбрасывается.
func restart_canon() -> void:
	var campaign := get_node_or_null("/root/Campaign")
	if campaign != null:
		campaign.reset()
	new_run(true)
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")


func _apply_roles(roles: Dictionary) -> void:
	if not apply_to_campaign:
		return
	var campaign := get_node_or_null("/root/Campaign")
	if campaign == null:
		return
	for npc in roles:
		campaign.set_role(npc, roles[npc])


# --- Реплики для диалога -----------------------------------------------------

## Для сценария: {"status": "ready"|"fallback"|"waiting", "overrides": {id: текст}}.
## waiting — ИИ-текста ещё нет; эта сцена становится первой в очереди.
func lines_for(script_path: String) -> Dictionary:
	if not enabled or mode() == "fallback":
		return {"status": "fallback", "overrides": {}}
	var prefix := script_path.get_file().get_basename() + ":"
	var overrides := {}
	var waiting := false
	for id in module.state.tasks:
		if not str(id).begins_with(prefix):
			continue
		var record: Dictionary = module.state.tasks[id]
		var package: Dictionary = module.state.dialogue_packages.get(id, {})
		if package.is_empty():
			waiting = true
			_urgent = id
			_not_before.erase(id)
			continue
		var ids: Array = record.task.get("line_ids", [])
		for i in mini(ids.size(), package.lines.size()):
			overrides[ids[i]] = str(package.lines[i].text)
	if waiting:
		# Пока сюжет не начат, ждать незачем — играем канон.
		if auto_canon and not story_started() and _failures >= FAILS_BEFORE_CANON:
			switch_to_canon()
			return {"status": "fallback", "overrides": {}}
		return {"status": "waiting", "overrides": {}}
	return {"status": "ready", "overrides": overrides}


## Прогресс одной сцены (по имени файла сценария); заодно поднимает её
## задачи в начало очереди.
func progress_for(script_path: String) -> Vector2i:
	var prefix := script_path.get_file().get_basename() + ":"
	var done := 0
	var total := 0
	for id in module.state.get("tasks", {}):
		if not str(id).begins_with(prefix):
			continue
		total += 1
		if module.state.tasks[id].status == "ready":
			done += 1
		elif _urgent.is_empty():
			_urgent = id
			_not_before.erase(id)
	return Vector2i(done, total)


func progress() -> Vector2i:
	var done := 0
	for id in module.state.get("tasks", {}):
		if module.state.tasks[id].status == "ready":
			done += 1
	return Vector2i(done, module.state.get("tasks", {}).size())


# --- Очередь -----------------------------------------------------------------

func _pump() -> void:
	if Time.get_ticks_msec() < _pause_until:
		return
	while _running < PARALLEL:
		var id := _next_task()
		if id.is_empty():
			return
		_run_task(id)


func _next_task() -> String:
	var now := Time.get_ticks_msec()
	var best := ""
	var best_priority := 1 << 30
	for id in module.state.tasks:
		var record: Dictionary = module.state.tasks[id]
		if record.status not in ["pending", "retryable_error"]:
			continue
		if int(_not_before.get(id, 0)) > now:
			continue
		var priority := 0 if id == _urgent else _priority(record.task)
		if priority < best_priority:
			best = id
			best_priority = priority
	return best


## Ближайший акт — раньше. Акты, которые уже пройдены, — в конец.
func _priority(task: Dictionary) -> int:
	var campaign := get_node_or_null("/root/Campaign")
	var segment := str(task.get("segment", ""))
	var current := 0
	var index := 0
	if campaign != null:
		for i in campaign.SEGMENTS.size():
			var seg: Dictionary = campaign.SEGMENTS[i]
			if seg.id == segment:
				index = i
			var done := true
			for level in seg.levels:
				if not campaign.is_completed(level.id):
					done = false
			if done:
				current = i + 1
	var distance := index - current
	return 1 + (distance if distance >= 0 else 100 - distance)


func _run_task(id: String) -> void:
	_running += 1
	module.state.tasks[id].status = "generating"
	if provider != null and provider.has_method("ensure_pass"):
		var ok: bool = await provider.ensure_pass(str(module.state.run_id))
		if not ok:
			_on_failed(id, ["no_run_pass", str(provider.get("pass_error"))])
			_running -= 1
			return
	await module.request_task(id)
	_running -= 1
	if mode() == "fallback":
		return
	var record: Dictionary = module.state.tasks.get(id, {})
	if record.get("status", "") == "ready":
		_failures = 0
		_pause_step = 0.0
		if _urgent == id:
			_urgent = ""
		save_episode()
		task_ready.emit(id)
	else:
		_on_failed(id, record.get("last_errors", []))


func _on_failed(id: String, errors: Array) -> void:
	# «Слишком часто» — не поломка: просто ждём дольше, в канон не уходим.
	if str(errors).contains("429"):
		_pause_step = clampf(_pause_step * 2.0, 10.0, 60.0)
		_pause_until = Time.get_ticks_msec() + int(_pause_step * 1000.0)
	else:
		_failures += 1
	var record: Dictionary = module.state.tasks.get(id, {})
	record.status = "retryable_error"
	var attempts := int(record.get("attempts", 1))
	var backoff := minf(MAX_BACKOFF, pow(2.0, attempts))
	_not_before[id] = Time.get_ticks_msec() + int(backoff * 1000.0)
	push_warning("AI dialogue %s failed: %s" % [id, errors])
	if auto_canon and not story_started() and _failures >= FAILS_BEFORE_CANON * 2:
		switch_to_canon()
