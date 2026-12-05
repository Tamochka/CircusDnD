extends Node
## Линейная кампания: порядок уровней, открытие, рекорды ходов.
## Автозагрузка `Campaign`. Прогресс хранится в user://campaign.cfg.

const SAVE_PATH := "user://campaign.cfg"
## Включи, чтобы в меню были открыты все уровни (для тестов).
const UNLOCK_ALL := false
const DIR := "res://scenes/levels/campaign/"

## Каждый уровень: id, name, path, tier (tutorial — короткое безопасное знакомство с
## механикой; medium — основная масса, механики комбинируются; hard — редкие большие
## уровни с кучей опасностей), par (мягкая цель ходов, 0 — нет; минимум считает tests/level_solver_test.gd), finale (финальное испытание акта).
const SEGMENTS := [
	{
		"id": "doll",
		"title": "Акт I · Кукла",
		"levels": [
			{"id": "doll_1", "name": "Шкаф", "path": DIR + "doll_1.tscn", "tier": "tutorial", "par": 0},
			{"id": "doll_2", "name": "Рывок", "path": DIR + "doll_2.tscn", "tier": "tutorial", "par": 0},
			{"id": "doll_3", "name": "Дозорный", "path": DIR + "doll_3.tscn", "tier": "medium", "par": 34},
			{"id": "doll_4", "name": "Две смены", "path": DIR + "doll_4.tscn", "tier": "medium", "par": 42},
			{"id": "doll_5", "name": "Сквозняк", "path": DIR + "doll_5.tscn", "tier": "medium", "par": 30},
			{"id": "doll_6", "name": "Гардероб", "path": DIR + "doll_6.tscn", "tier": "medium", "par": 40},
			{"id": "doll_final", "name": "Испытание Куклы", "path": DIR + "doll_final.tscn", "tier": "hard", "par": 70, "finale": true},
		],
	},
	{
		"id": "beppi",
		"title": "Акт II · Бэппи",
		"levels": [
			{"id": "beppi_1", "name": "Кнопки и двери", "path": DIR + "beppi_1.tscn", "tier": "tutorial", "par": 36},
			{"id": "beppi_2", "name": "Нажимные плиты", "path": DIR + "beppi_2.tscn", "tier": "tutorial", "par": 20},
			{"id": "beppi_3", "name": "Паутина", "path": DIR + "beppi_3.tscn", "tier": "medium", "par": 28},
			{"id": "beppi_4", "name": "Память кнопок", "path": DIR + "beppi_4.tscn", "tier": "medium", "par": 380},
			{"id": "beppi_5", "name": "Две беды", "path": DIR + "beppi_5.tscn", "tier": "medium", "par": 330},
			{"id": "beppi_6", "name": "Склад", "path": DIR + "beppi_6.tscn", "tier": "medium", "par": 240},
			{"id": "beppi_7", "name": "Кулисы", "path": DIR + "beppi_7.tscn", "tier": "hard", "par": 195},
			{"id": "beppi_surprise", "name": "Сюрприз для клоуна", "path": DIR + "beppi_surprise.tscn", "tier": "medium", "par": 0},
			{"id": "beppi_final", "name": "Испытание Бэппи", "path": DIR + "beppi_final.tscn", "tier": "hard", "par": 55, "finale": true},
		],
	},
	{
		"id": "magician",
		"title": "Акт III · Фокусница",
		"levels": [
			{"id": "magician_1", "name": "Порталы", "path": DIR + "magician_1.tscn", "tier": "tutorial", "par": 13},
			{"id": "magician_2", "name": "Переключатели", "path": DIR + "magician_2.tscn", "tier": "medium", "par": 105},
			{"id": "magician_3", "name": "Ловкость рук", "path": DIR + "magician_3.tscn", "tier": "medium", "par": 120},
			{"id": "magician_4", "name": "Зеркальный зал", "path": DIR + "magician_4.tscn", "tier": "medium", "par": 28},
			{"id": "magician_5", "name": "Двойное дно", "path": DIR + "magician_5.tscn", "tier": "medium", "par": 30},
			{"id": "magician_6", "name": "Антракт", "path": DIR + "magician_6.tscn", "tier": "medium", "par": 40},
			{"id": "magician_final", "name": "Испытание Фокусницы", "path": DIR + "magician_final.tscn", "tier": "hard", "par": 200, "finale": true},
		],
	},
]

var _config := ConfigFile.new()


func _ready() -> void:
	_config.load(SAVE_PATH)


static func all_levels() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for segment in SEGMENTS:
		for level in segment.levels:
			var entry: Dictionary = level.duplicate()
			entry["segment"] = segment.id
			entry["segment_title"] = segment.title
			entry["index"] = result.size()
			result.append(entry)
	return result


static func find_by_path(path: String) -> Dictionary:
	for level in all_levels():
		if level.path == path:
			return level
	return {}


static func find(id: String) -> Dictionary:
	for level in all_levels():
		if level.id == id:
			return level
	return {}


static func next_level(id: String) -> Dictionary:
	var levels := all_levels()
	for index in range(levels.size() - 1):
		if levels[index].id == id:
			return levels[index + 1]
	return {}


func is_completed(id: String) -> bool:
	return bool(_config.get_value("completed", id, false))


func is_unlocked(id: String) -> bool:
	if UNLOCK_ALL or int(get_flag("unlock_all", 0)) == 1:
		return true
	var levels := all_levels()
	for index in range(levels.size()):
		if levels[index].id == id:
			return index == 0 or is_completed(levels[index - 1].id)
	return false


## Вся кампания пройдена (каждый уровень хотя бы раз).
func is_campaign_complete() -> bool:
	for level in all_levels():
		if not is_completed(level.id):
			return false
	return true


## Раздел «Вне программы» в меню: открывается после полного прохождения
## (или вместе с кодом «GameJam»; show_extras — для тестов).
var show_extras := false


func extras_open() -> bool:
	return show_extras or UNLOCK_ALL or int(get_flag("unlock_all", 0)) == 1 or is_campaign_complete()


func best_turns(id: String) -> int:
	return int(_config.get_value("best_turns", id, -1))


func complete_level(id: String, turns: int) -> Dictionary:
	var previous := best_turns(id)
	var record := previous < 0 or turns < previous
	_config.set_value("completed", id, true)
	if record:
		_config.set_value("best_turns", id, turns)
	_config.save(SAVE_PATH)
	# Генеральное сохранение прохождения после каждого эпизода.
	var ai_run := get_node_or_null("/root/AiRun")
	if ai_run != null:
		ai_run.save_episode(_completed_count())
	return {"best": turns if record else previous, "record": record, "first_time": previous < 0}


func _completed_count() -> int:
	return _config.get_section_keys("completed").size() if _config.has_section("completed") else 0


func has_note(id: String) -> bool:
	return bool(_config.get_value("notes", id, false))


func collect_note(id: String) -> void:
	_config.set_value("notes", id, true)
	_config.save(SAVE_PATH)


func reset() -> void:
	_config = ConfigFile.new()
	_config.save(SAVE_PATH)
	# Новое прохождение — новое дело и новые ИИ-диалоги.
	var ai_run := get_node_or_null("/root/AiRun")
	if ai_run != null and ai_run.enabled:
		ai_run.new_run()


# --- Сюжетные флаги и роли --------------------------------------------------
## Роли расследования. Игра линейная: роли всегда канонические
## (Кукла — виновница, Фокусница — свидетель, Lu — подставленный).
## ИИ только переписывает слова реплик, сюжет не меняется.
const ROLES := ["target", "victim", "witness"]
const SUSPECTS := ["doll", "clown", "magician"]
const CANON_ROLES := {"doll": "target", "clown": "victim", "magician": "witness"}

## Сюжетные сцены между актами: после уровня → сценарий (res://dialogue/).
const STORY_AFTER := {
	"doll_final": "res://dialogue/doll_chamber.json",
	"beppi_final": "res://dialogue/lu_backstage.json",
	"magician_final": "res://dialogue/magician_witness.json",
}
## Финал после сцены Фокусницы.
const FINALE := "res://dialogue/dragon_return.json"


func get_flag(name: String, default: Variant = 0) -> Variant:
	return _config.get_value("flags", name, default)


func set_flag(name: String, value: Variant) -> void:
	_config.set_value("flags", name, value)
	_config.save(SAVE_PATH)


func flags() -> Dictionary:
	var result := {}
	if _config.has_section("flags"):
		for key in _config.get_section_keys("flags"):
			result[key] = _config.get_value("flags", key)
	return result


## Роль персонажа ("target" / "victim" / "witness") — всегда по канону.
func role_of(npc: String) -> String:
	return CANON_ROLES.get(npc, "")


## Оставлено для совместимости: раздаёт канонические роли.
func deal_roles(_seed_value := -1) -> void:
	for npc in CANON_ROLES:
		_config.set_value("roles", npc, CANON_ROLES[npc])
	_config.save(SAVE_PATH)


func set_role(npc: String, role: String) -> void:
	_config.set_value("roles", npc, role)
	_config.save(SAVE_PATH)
