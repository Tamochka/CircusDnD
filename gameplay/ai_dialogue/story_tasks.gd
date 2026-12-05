class_name AiStoryTasks
extends RefCounted
## Собирает задачи для ИИ из сценарных диалогов (res://dialogue/*.json).
## Одна задача = один узел сценария. ИИ переписывает только слова реплик,
## которые активны при текущих ролях; число реплик, порядок, говорящие,
## выборы и флаги остаются из сценария.

const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const DIALOGUE_DIR := "res://dialogue/"

## Роли канона: под них написаны авторские (запасные) диалоги.
const CANON_ROLES := {"doll": "target", "clown": "victim", "magician": "witness"}

const NAMES := {
	"doll": "Кукла", "clown": "Lu", "magician": "Фокусница",
	"dragon": "Дракон", "hero": "Огонёк", "beppi": "Бэппи",
}

## Ключевые имена, которые если есть в черновике, должны остаться буквально.
const KEY_TERMS := ["Фокусница", "Дракон", "Кукла", "Lu", "огонёк", "Беппи", "Бэппи", "Кауфмо", "близнец"]

const ROLE_MEANING := {
	"target": "виновник: сорвал номер близнецов, скрывает это и переводит подозрение на других",
	"victim": "подставленный: невиновен, но против него есть улика, нервничает",
	"witness": "свидетель: видел или слышал часть правды, говорит её в своём стиле",
}

const STYLES := {
	"doll": "капризная ревнивая танцовщица-кукла, театральная, ласково-снисходительна к герою, зовёт его «огонёк», боится стать ненужной",
	"clown": "надломленный озорник Lu: пугливый, шепчет, редкие колкие шутки про свой глаз, на «ты», боится Фокусницы",
	"magician": "Фокусница: говорит загадками и полунамёками, высокомерна, путает имя клоуна («Беппи, или как его там»)",
	"dragon": "Дракон, директор цирка: самовлюблённый, болтливый, считает золото, к рабу обращается свысока",
	"hero": "Огонёк, эльф-раб: короткие покорные фразы",
}

## Способы срыва номера (у каждого свои) и что о них могли слышать.
const METHODS := {
	"doll": [
		{"id": "oil", "how": "смазала канат маслом для сочленений", "heard": "скрип, потом тишина"},
		{"id": "scissors", "how": "подрезала канат ножницами и воткнула их в столб за кулисами", "heard": "щёлк — и канат запел, как струна"},
	],
	"clown": [
		{"id": "music", "how": "оборвал музыку посреди номера", "heard": "музыка не закончилась, а оборвалась"},
		{"id": "slime", "how": "разлил липкую жижу на ринге", "heard": "шлепок, и кто-то не смог встать"},
	],
	"magician": [
		{"id": "smoke", "how": "пустила порошок дыма, и близнецы потеряли друг друга", "heard": "запахло серой, всё в дыму"},
		{"id": "mirage", "how": "подменила канат миражом", "heard": "они шагнули в пустоту"},
	],
}

const MOTIVES := {
	"doll": ["зависть к овациям близнецов", "страх стать ненужной и уйти на аукцион"],
	"clown": ["шутка зашла слишком далеко", "месть за насмешки"],
	"magician": ["близнецы украли у неё финал программы", "проверяла, кто её подставит"],
}


## Раздаёт роли и «дело» по сиду. canon = роли канона (запасной режим).
static func deal_case(seed_value: int, _canon := true) -> Dictionary:
	# Игра линейная: роли и способ всегда канонические, ИИ меняет только слова.
	var canon := true
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var roles := CANON_ROLES.duplicate()
	if not canon:
		var pool := ["target", "victim", "witness"]
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap = pool[i]
			pool[i] = pool[j]
			pool[j] = swap
		roles = {"doll": pool[0], "clown": pool[1], "magician": pool[2]}
	var culprit := ""
	for npc in roles:
		if roles[npc] == "target":
			culprit = npc
	var methods: Array = METHODS[culprit]
	var motives: Array = MOTIVES[culprit]
	var method: Dictionary = methods[0] if canon else methods[rng.randi_range(0, methods.size() - 1)]
	return {
		"seed": seed_value,
		"canon": canon,
		"roles": roles,
		"culprit": culprit,
		"method": method,
		"motive": motives[0] if canon else motives[rng.randi_range(0, motives.size() - 1)],
	}


## Что знает персонаж о деле. Свидетель — только услышанное, виновник —
## правду (но обязан её скрывать), подставленный — ничего сверх своей роли.
static func knowledge_of(npc: String, case: Dictionary) -> Dictionary:
	var role := str(case.roles.get(npc, ""))
	var known := {
		"who": NAMES.get(npc, npc),
		"own_role": ROLE_MEANING.get(role, "не подозреваемый"),
		"event": "во время шоу сиамские близнецы сорвались с каната, Дракон в отъезде, за главную Фокусница",
	}
	if role == "target":
		known["secret_truth"] = "это сделал(а) ты: %s; мотив: %s. Не признавайся." % [case.method.how, case.motive]
	elif role == "witness":
		known["what_you_noticed"] = case.method.heard
	elif npc == "dragon":
		# Дракону всё равно, проболтается — пасхалка.
		known["rumours"] = "говорят, виноват(а) %s: %s" % [NAMES.get(case.culprit, ""), case.method.how]
	return known


## Все задачи всех сценариев для данного дела.
static func build_all(case: Dictionary) -> Array[Dictionary]:
	var tasks: Array[Dictionary] = []
	var dir := DirAccess.open(DIALOGUE_DIR)
	if dir == null:
		return tasks
	for file in dir.get_files():
		if file.get_extension() == "json":
			tasks.append_array(build_for_file(DIALOGUE_DIR + file, case))
	return tasks


static func build_for_file(path: String, case: Dictionary) -> Array[Dictionary]:
	var tasks: Array[Dictionary] = []
	var script := DialogueScript.load_file(path)
	if script == null:
		return tasks
	script.use_campaign = false
	for npc in case.roles:
		script._local["role_" + npc] = case.roles[npc]
	var nodes: Dictionary = script.data.get("nodes", {})
	for node in nodes:
		var draft: Array = []
		_collect(nodes[node], script, draft)
		if draft.is_empty():
			continue
		tasks.append(_task_for(path, str(node), script.speaker, draft, case))
	return tasks


static func task_id(path: String, node: String) -> String:
	return "%s:%s" % [path.get_file().get_basename(), node]


## Активные при этих ролях реплики узла по порядку. Условия на флаги
## неизвестны заранее — такие реплики берём все.
static func _collect(steps: Variant, script: DialogueScript, out: Array) -> void:
	if not (steps is Array):
		return
	for step in steps:
		if not (step is Dictionary):
			continue
		var condition := str(step.get("if", ""))
		var role_condition := condition.contains("role")
		if step.has("then") or step.has("else"):
			if role_condition:
				_collect(step.get("then", []) if script.check(condition) else step.get("else", []), script, out)
			else:
				_collect(step.get("then", []), script, out)
				_collect(step.get("else", []), script, out)
			continue
		if role_condition and not script.check(condition):
			continue
		if step.has("say"):
			var line := {"id": step._id, "speaker": str(step.get("speaker", script.speaker)), "text": str(step.say)}
			if step.has("choice"):
				line["followed_by_choice"] = step.choice.map(func(o): return str(o.get("text", "")))
			out.append(line)


static func _task_for(path: String, node: String, speaker: String, draft: Array, case: Dictionary) -> Dictionary:
	var draft_text := ""
	var speakers := {}
	for line in draft:
		draft_text += "\n" + str(line.text)
		speakers[line.speaker] = true
	var terms: Array = []
	for term in KEY_TERMS:
		if draft_text.contains(term):
			terms.append(term)
	# Имя виновника не должно появиться там, где автор его не называл.
	var forbidden: Array = []
	var culprit_name := str(NAMES.get(case.culprit, ""))
	if speaker != "dragon" and not culprit_name.is_empty() and not draft_text.contains(culprit_name) and speaker != case.culprit:
		forbidden.append(culprit_name)
	var styles := {}
	for who in speakers:
		styles[who] = STYLES.get(who, "")
	var context := {
		"scene": node,
		"instructions": "Перепиши каждую реплику черновика своими словами под стиль и роль. Ровно столько же реплик, в том же порядке, те же говорящие. У каждой реплики ответа поле n — номер реплики черновика, которую она заменяет. Смысл и то, к чему ведёт реплика перед выбором, сохраняй.",
		"draft": _numbered(draft),
		"knowledge": knowledge_of(speaker, case),
		"styles": styles,
		"hero": "эльф-раб, низшая каста, уборщик",
	}
	var fallback := draft.map(func(l): return str(l.text))
	var task := Contract.build_task(task_id(path, node), speaker, context, str(STYLES.get(speaker, "")), terms, [], fallback)
	task["line_count"] = draft.size()
	task["line_ids"] = draft.map(func(l): return str(l.id))
	task["forbidden_terms"] = forbidden
	task["max_line_chars"] = Contract.MAX_LINE_CHARS
	task["segment"] = path.get_file().get_basename().get_slice("_", 0)
	return task


static func _numbered(draft: Array) -> Array:
	var out: Array = []
	for i in draft.size():
		var line: Dictionary = draft[i]
		out.append({"n": i + 1, "speaker": line.speaker, "text": line.text, "choice_after": line.get("followed_by_choice", [])})
	return out
