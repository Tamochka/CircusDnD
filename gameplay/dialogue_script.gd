class_name DialogueScript
extends RefCounted
## Исполнитель сценарных диалогов (оффлайн-режим) из JSON.
##
## Формат файла:
## {
##   "speaker": "doll",               — id говорящего по умолчанию
##   "start": "intro",                — первый узел (можно массив условных стартов, см. ниже)
##   "nodes": {
##     "intro": [ шаг, шаг, ... ]
##   }
## }
## Шаги (выполняются по порядку):
##   {"say": "текст", "emotion": 1, "speaker": "doll"}  — реплика
##   {"set": {"rep": "+1", "ushel": 1}}                 — флаги (строка "+N"/"-N" — прибавить)
##   {"goto": "node"}                                   — перейти в узел
##   {"if": "rep > 0", "goto": "node"}                  — условный переход
##   {"if": "role == 'target'", "then": [шаги], "else": [шаги]} — условный блок
##   {"choice": [{"text": "Да", "set": {...}, "goto": "yes"}, ...]} — выбор
##   {"end": true}                                      — конец
## У любого шага может быть "if": шаг выполнится, только если условие истинно.
## Условия — выражения Godot над флагами; доступны role (роль говорящего),
## role_<npc> (роли всех подозреваемых) и has(flag).
## "start" может быть массивом [{"if": "...", "node": "..."}, {"node": "..."}]
## — выбирается первый подходящий (например, повторный визит).

var data: Dictionary
var speaker := ""
var _queue: Array = []  # оставшиеся шаги текущего узла (стек фреймов не нужен: goto заменяет очередь)
var _pending_choice: Array = []
var _local := {}  # флаги без кампании (тесты)
var use_campaign := true
## Тексты реплик от ИИ: id реплики ("узел#номер") → текст. Структура,
## выборы и флаги остаются из сценария, меняются только слова.
var overrides: Dictionary = {}


static func load_file(path: String) -> DialogueScript:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Диалог не найден: " + path)
		return null
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not (parsed is Dictionary):
		push_error("Диалог не разобран: " + path)
		return null
	var script := DialogueScript.new()
	script.data = parsed
	annotate(script.data)
	script.speaker = str(parsed.get("speaker", ""))
	return script


## Проставляет каждой реплике стабильный id "узел#номер" (обход в глубину,
## включая then/else). По нему ИИ-тексты подменяют авторские.
static func annotate(script_data: Dictionary) -> void:
	var nodes: Dictionary = script_data.get("nodes", {})
	for node in nodes:
		var counter := [0]
		_annotate_steps(nodes[node], str(node), counter)


static func _annotate_steps(steps: Variant, node: String, counter: Array) -> void:
	if not (steps is Array):
		return
	for step in steps:
		if not (step is Dictionary):
			continue
		if step.has("say"):
			step["_id"] = "%s#%d" % [node, counter[0]]
			counter[0] += 1
		_annotate_steps(step.get("then", []), node, counter)
		_annotate_steps(step.get("else", []), node, counter)


## Начинает диалог. Возвращает реплики до первого выбора или конца.
func start() -> Array[Dictionary]:
	var start_value: Variant = data.get("start", "start")
	var node := ""
	if start_value is Array:
		for option in start_value:
			if not option.has("if") or check(str(option.if)):
				node = str(option.get("node", ""))
				break
	else:
		node = str(start_value)
	_jump(node)
	return _run()


## Выбирает вариант index последнего выбора. Возвращает следующие реплики.
func choose(index: int) -> Array[Dictionary]:
	if index < 0 or index >= _pending_choice.size():
		return []
	var option: Dictionary = _pending_choice[index]
	_pending_choice = []
	_apply_set(option.get("set", {}))
	if option.has("goto"):
		_jump(str(option.goto))
	elif option.has("then"):
		_queue = Array(option.then) + _queue
	return _run()


func _jump(node: String) -> void:
	var steps: Variant = data.get("nodes", {}).get(node, null)
	if steps == null:
		push_error("Узел диалога не найден: " + node)
		_queue = []
		return
	_queue = Array(steps).duplicate()


func _run() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var guard := 0
	while not _queue.is_empty():
		guard += 1
		if guard > 2000:
			push_error("Диалог зациклился")
			break
		var step: Dictionary = _queue.pop_front()
		if step.has("then") or step.has("else"):
			var branch: Variant = step.get("then", []) if check(str(step.get("if", "true"))) else step.get("else", [])
			_queue = Array(branch) + _queue
			continue
		if step.has("if") and not check(str(step.if)):
			continue
		if step.has("set"):
			_apply_set(step.set)
		if step.has("say"):
			out.append({
				"speaker": str(step.get("speaker", speaker)),
				"text": str(overrides.get(step.get("_id", ""), step.say)),
				"emotion": int(step.get("emotion", -1)),
			})
		if step.has("choice"):
			_pending_choice = []
			for option in step.choice:
				if not option.has("if") or check(str(option.if)):
					_pending_choice.append(option)
			var labels: Array = _pending_choice.map(func(o): return str(o.get("text", "…")))
			if out.is_empty():
				out.append({"speaker": speaker, "text": str(step.get("prompt", "")), "emotion": -1})
			out[-1]["choices"] = labels
			return out
		if step.has("goto"):
			_jump(str(step.goto))
			continue
		if step.get("end", false):
			_queue = []
			break
	return out


func is_waiting_choice() -> bool:
	return not _pending_choice.is_empty()


func get_flag(name: String) -> Variant:
	if use_campaign and Engine.get_main_loop() != null and _campaign() != null:
		return _campaign().get_flag(name, 0)
	return _local.get(name, 0)


func set_flag(name: String, value: Variant) -> void:
	if use_campaign and _campaign() != null:
		_campaign().set_flag(name, value)
	else:
		_local[name] = value


func _campaign() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Campaign") if tree != null else null


func _apply_set(values: Variant) -> void:
	if not (values is Dictionary):
		return
	for key in values:
		var value: Variant = values[key]
		if value is String and (value.begins_with("+") or value.begins_with("-")) and value.substr(1).is_valid_int():
			set_flag(key, int(get_flag(key)) + int(value))
		else:
			set_flag(key, value)


## Проверяет условие. Неизвестные флаги = 0.
func check(condition: String) -> bool:
	if condition.strip_edges().is_empty():
		return true
	var names := PackedStringArray()
	var values := []
	var flag_values := {}
	if use_campaign and _campaign() != null:
		flag_values = _campaign().flags()
	else:
		flag_values = _local.duplicate()
	# Любой идентификатор из условия, которого нет среди флагов, считаем 0.
	var regex := RegEx.create_from_string("[A-Za-z_][A-Za-z0-9_]*")
	for m in regex.search_all(condition):
		var word := m.get_string()
		if word in ["and", "or", "not", "true", "false", "has", "role"] or word.begins_with("role_") or flag_values.has(word):
			continue
		if condition.find("'" + word) >= 0 or condition.find("\"" + word) >= 0:
			continue  # слово внутри строки
		flag_values[word] = 0
	for key in flag_values:
		names.append(key)
		values.append(flag_values[key])
	names.append("role")
	values.append(_role_of(speaker))
	for npc in ["doll", "clown", "magician"]:
		names.append("role_" + npc)
		values.append(_role_of(npc))
	var expression := Expression.new()
	if expression.parse(condition.replace("has(", "has_flag("), names) != OK:
		push_error("Условие диалога: %s — %s" % [condition, expression.get_error_text()])
		return false
	var result: Variant = expression.execute(values, self)
	if expression.has_execute_failed():
		push_error("Условие диалога не выполнилось: " + condition)
		return false
	return bool(result)


func has_flag(name: String) -> bool:
	return int(get_flag(name)) != 0


func _role_of(npc: String) -> String:
	if use_campaign and _campaign() != null:
		return _campaign().role_of(npc)
	return str(_local.get("role_" + npc, ""))
