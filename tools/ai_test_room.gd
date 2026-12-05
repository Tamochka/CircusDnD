extends Control
## Тестовая комната ИИ-диалогов: раздать дело, сгенерировать все сцены
## через сервер и прогнать любую сцену в обычном окне диалога.
## Своё сохранение (user://ai_test_room.json), прогресс и роли кампании не трогает.

const AiRunScript = preload("res://gameplay/ai_dialogue/ai_run.gd")
const Tasks = preload("res://gameplay/ai_dialogue/story_tasks.gd")
const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const PANEL := preload("res://ui/dialogue/dialogue_panel.tscn")
const PORTRAITS := {
	"doll": "res://assets/characters/doll/emotion_expressive.png",
}
const EMOTIONS := {
	"doll": [
		"res://assets/characters/doll/emotion_expressive.png",
		"res://assets/characters/doll/emotion_irritated.png",
		"res://assets/characters/doll/emotion_kind.png",
		"res://assets/characters/doll/emotion_fear.png",
	],
}

var ai: Node
var panel: DialoguePanel
var _case_label: RichTextLabel
var _tasks: ItemList
var _view: RichTextLabel
var _ids: Array[String] = []
var _script: DialogueScript
var _refresh := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("1c1418")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	ai = AiRunScript.new()
	ai.autostart = false
	ai.apply_to_campaign = false
	ai.auto_canon = false
	ai.save_path = "user://ai_test_room.json"
	add_child(ai)
	ai.provider = preload("res://gameplay/ai_dialogue/http_dialogue_provider.gd").new(
		get_tree(), str(ProjectSettings.get_setting("ai_dialogue/backend_url", "")))

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16
	root.offset_top = 12
	root.offset_right = -16
	root.offset_bottom = -12
	add_child(root)

	var bar := HBoxContainer.new()
	root.add_child(bar)
	_button(bar, "Новое дело", func(): ai.new_run(false))
	_button(bar, "Канон", func(): ai.new_run(true))
	_button(bar, "Перегенерировать сцену", _regenerate)
	_button(bar, "Показать сцену", _show_selected)
	_button(bar, "Дракон болтает", _dragon)
	_button(bar, "В меню", func(): get_tree().change_scene_to_file("res://ui/main_menu.tscn"))

	_case_label = RichTextLabel.new()
	_case_label.bbcode_enabled = true
	_case_label.fit_content = true
	_case_label.custom_minimum_size.y = 70
	root.add_child(_case_label)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)
	_tasks = ItemList.new()
	_tasks.custom_minimum_size.x = 340
	_tasks.item_selected.connect(func(_i): _show_text())
	_tasks.item_activated.connect(func(_i): _show_selected())
	split.add_child(_tasks)
	_view = RichTextLabel.new()
	_view.bbcode_enabled = true
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(_view)

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	panel = PANEL.instantiate()
	layer.add_child(panel)
	panel.hide()

	if not ai.resume():
		ai.new_run(false)
	_update()


func _button(parent: Node, text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	parent.add_child(b)


func _process(delta: float) -> void:
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.5
		_update()


func _update() -> void:
	var case: Dictionary = ai.case()
	if case.is_empty():
		return
	var p: Vector2i = ai.progress()
	var roles := []
	for npc in case.roles:
		roles.append("%s — %s" % [Tasks.NAMES.get(npc, npc), case.roles[npc]])
	_case_label.text = "[b]Сид[/b] %d   [b]Режим[/b] %s   [b]Готово[/b] %d/%d   [b]Сервер[/b] %s\n[b]Роли[/b] %s\n[b]Виновник[/b] %s: %s ([i]%s[/i])" % [
		case.seed, ai.mode(), p.x, p.y, ai.provider.endpoint_url.get_slice("/v1", 0),
		", ".join(roles), Tasks.NAMES.get(case.culprit, ""), case.method.how, case.motive]
	var selected := _selected_id()
	var ids: Array[String] = []
	for id in ai.module.state.tasks:
		ids.append(str(id))
	ids.sort()
	if ids != _ids:
		_ids = ids
		_tasks.clear()
		for id in ids:
			_tasks.add_item(id)
	for i in _ids.size():
		var record: Dictionary = ai.module.state.tasks[_ids[i]]
		var mark: String = {"ready": "✔", "generating": "…", "retryable_error": "✖", "cancelled": "—"}.get(record.status, "·")
		_tasks.set_item_text(i, "%s  %s  (%d)" % [mark, _ids[i], int(record.attempts)])
		if _ids[i] == selected:
			_tasks.select(i)


func _selected_id() -> String:
	var picked := _tasks.get_selected_items()
	return _ids[picked[0]] if not picked.is_empty() and picked[0] < _ids.size() else ""


func _show_text() -> void:
	var id := _selected_id()
	if id.is_empty():
		return
	var record: Dictionary = ai.module.state.tasks[id]
	var task: Dictionary = record.task
	var package: Dictionary = ai.module.state.dialogue_packages.get(id, {})
	var out := "[b]%s[/b]  статус: %s\nобязательные: %s   запрещённые: %s\n" % [
		id, record.status, task.required_terms, task.get("forbidden_terms", [])]
	if not record.get("last_errors", []).is_empty():
		out += "[color=#e88]ошибки: %s[/color]\n" % [record.last_errors]
	var draft: Array = task.context.draft
	for i in draft.size():
		out += "\n[color=#8a8078]%d. %s: %s[/color]" % [i + 1, draft[i].speaker, draft[i].text]
		if not package.is_empty() and i < package.lines.size():
			out += "\n[color=#e8d8b0]   → %s[/color]" % package.lines[i].text
	_view.text = out


func _regenerate() -> void:
	var id := _selected_id()
	if id.is_empty():
		return
	ai.module.state.dialogue_packages.erase(id)
	ai.module.state.tasks[id].status = "pending"
	ai._not_before.erase(id)
	ai._urgent = id


## Прогоняет выбранный узел в обычном окне диалога: реплики ИИ, выборы из сценария.
func _show_selected() -> void:
	var id := _selected_id()
	if id.is_empty() or panel.visible:
		return
	var file := id.get_slice(":", 0)
	var node := id.get_slice(":", 1)
	var path := Tasks.DIALOGUE_DIR + file + ".json"
	_script = DialogueScript.load_file(path)
	if _script == null:
		return
	_script.use_campaign = false
	var case: Dictionary = ai.case()
	for npc in case.roles:
		_script._local["role_" + npc] = case.roles[npc]
	_script.overrides = _overrides(file)
	_script._jump(node)
	var lines := _panel_lines(_script._run())
	if lines.is_empty():
		return
	panel.choice_handler = func(index: int) -> Array: return _panel_lines(_script.choose(index))
	var speaker := _script.speaker
	panel.open_dialogue(lines, _portrait(speaker), 0.0, Rect2(0, 0, 1, 1))


func _overrides(file: String) -> Dictionary:
	var result := {}
	for id in ai.module.state.tasks:
		if not str(id).begins_with(file + ":"):
			continue
		var package: Dictionary = ai.module.state.dialogue_packages.get(id, {})
		var ids: Array = ai.module.state.tasks[id].task.get("line_ids", [])
		for i in mini(ids.size(), package.get("lines", []).size()):
			result[ids[i]] = str(package.lines[i].text)
	return result


func _panel_lines(raw: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for line in raw:
		var who := str(line.speaker)
		var portrait := _portrait(who)
		var emotion := int(line.get("emotion", -1))
		var list: Array = EMOTIONS.get(who, [])
		if emotion >= 0 and emotion < list.size():
			portrait = load(list[emotion])
		var entry := {
			"speaker_id": who,
			"speaker_name": DialogueNPC.SPEAKER_NAMES.get(who, who),
			"portrait_id": who,
			"portrait": portrait,
			"text": line.text,
		}
		if line.has("choices"):
			entry["choices"] = line.choices
		out.append(entry)
	return out


func _portrait(who: String) -> Texture2D:
	return load(PORTRAITS[who]) if PORTRAITS.has(who) else null


func _dragon() -> void:
	if panel.visible:
		return
	_view.text = "Дракон думает…"
	var task := DragonChatter.chatter_task(ai.case(), "тестовая комната")
	var text := ""
	var errors := []
	for attempt in 2:
		var raw: Dictionary = await ai.provider.chatter(task)
		var checked := Contract.validate_response(raw, task)
		if checked.valid:
			text = " ".join(checked.dialogue.lines.map(func(l): return str(l.text)))
			break
		errors.append(checked.errors)
	if text.is_empty():
		text = "Кха-кха. Неважно."
	_view.text = "[b]Дракон[/b]: %s\n[color=#e88]%s[/color]" % [text, errors if not errors.is_empty() else ""]
	var line := {"speaker_id": "dragon", "speaker_name": "Дракон", "portrait_id": "dragon", "portrait": null, "text": text}
	panel.open_dialogue([line] as Array[Dictionary], null, 0.0, Rect2(0, 0, 1, 1))
