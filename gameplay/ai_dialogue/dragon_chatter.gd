class_name DragonChatter
extends Node2D
## Живая болтовня Дракона на ходу. Иногда (случайно) он говорит «Хм…»,
## а тем временем ИИ пишет ему пару фраз: случайная болтовня, иногда
## мелкая полезная деталь. Одна повторная попытка; после второй ошибки —
## рык или «неважно». Ничего не блокирует и в сохранение не попадает.

const Tasks = preload("res://gameplay/ai_dialogue/story_tasks.gd")
const CHANCE := 0.12
const COOLDOWN_STEPS := 10
const SHOW_SECONDS := 4.5
const GIVE_UP := ["Ррр…", "Кха-кха. Неважно.", "А, неважно.", "Хм. Забыл, что хотел сказать."]

var level_name := ""
var _cooldown := 4
var _busy := false
var _label: Label
var _hide_at := 0.0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	_random.randomize()
	z_index = 600
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color("2a1a10"))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(240, 0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.93, 0.82, 0.95)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	_label.add_theme_stylebox_override("normal", style)
	_label.position = Vector2(-120, -GridBoard.TILE_SIZE * 2.6)
	_label.hide()
	add_child(_label)


func _process(_delta: float) -> void:
	if _label.visible and Time.get_ticks_msec() / 1000.0 > _hide_at:
		_label.hide()


## Вызывается после каждого шага Дракона.
func on_step() -> void:
	if _busy:
		return
	_cooldown -= 1
	if _cooldown > 0 or _random.randf() > CHANCE:
		return
	_cooldown = COOLDOWN_STEPS
	_talk()


func _talk() -> void:
	var ai_run := get_node_or_null("/root/AiRun")
	if ai_run == null or not ai_run.enabled or ai_run.provider == null:
		return
	_busy = true
	_say("Хм…", 30.0)
	var case: Dictionary = ai_run.case()
	var task := chatter_task(case, level_name)
	var text := ""
	for attempt in 2:
		var raw: Dictionary = await ai_run.provider.chatter(task)
		var checked := preload("res://gameplay/ai_dialogue/dialogue_contract.gd").validate_response(raw, task)
		if checked.valid:
			var parts: Array = checked.dialogue.lines.map(func(l): return str(l.text))
			text = " ".join(parts.slice(0, 2))
			break
	if not is_inside_tree():
		return
	if text.is_empty():
		text = GIVE_UP[_random.randi_range(0, GIVE_UP.size() - 1)]
	_say(text, SHOW_SECONDS)
	_busy = false


func _say(text: String, seconds: float) -> void:
	_label.text = text
	_label.show()
	_hide_at = Time.get_ticks_msec() / 1000.0 + seconds


## Задача для живой реплики Дракона (её же зовёт тестовая комната).
static func chatter_task(case: Dictionary, where: String) -> Dictionary:
	return {
		"task_id": "dragon_chatter",
		"speaker_id": "dragon",
		"style": Tasks.STYLES.dragon,
		"context": {
			"where": where,
			"instructions": "Дракон идёт по цирку и бормочет себе под нос. Начни с продолжения паузы «Хм…». 1–2 короткие фразы: болтовня о делах, золоте, артистах. Иногда — мелкая полезная деталь.",
			"knowledge": Tasks.knowledge_of("dragon", case) if not case.is_empty() else {},
		},
		"required_terms": [],
		"required_facts": [],
		"line_count": 0,
		"max_line_chars": 140,
	}
