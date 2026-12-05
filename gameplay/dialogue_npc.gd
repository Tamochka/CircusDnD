class_name DialogueNPC
extends Node2D

@export var speaker_id: String
@export var display_name: String
@export var portrait: Texture2D
@export var shadow_portrait: Texture2D
@export var portrait_rotation_degrees := 0.0
@export var portrait_crop := Rect2(0.0, 0.0, 1.0, 0.55)
@export var portrait_emotions: Array[Texture2D] = []
@export var emotion_by_line: PackedInt32Array
@export var lines: PackedStringArray
## Сценарный диалог (JSON, см. gameplay/dialogue_script.gd). Если задан,
## заменяет lines: ветки, выборы, флаги, роли.
@export_file("*.json") var script_path := ""

## Имена прочих говорящих в сценарии (реплики без портрета).
const SPEAKER_NAMES := {
	"hero": "Огонёк", "doll": "Кукла", "clown": "Lu", "beppi": "Бэппи",
	"magician": "Фокусница", "dragon": "Дракон", "kaufmo": "Кауфмо",
}
var _script: DialogueScript

# Idle frames share one atlas and change slowly to keep background motion calm.
const IDLE_ATLAS := "res://assets/characters/animation/chibi_idle_atlas.png"
const IDLE_FRAME_SECONDS := 0.8
const IDLE_ROWS := {
	"doll": {"row": 0, "frames": [0, 1, 2, 1]},
	"beppi": {"row": 1, "frames": [0, 1, 2, 3, 2, 1]},
	"card_artist": {"row": 2, "frames": [0, 1, 2, 1]},
	"magician": {"row": 2, "frames": [0, 1, 2, 1]},
}
var _idle_sprite: Sprite2D
var _idle_sequence: Array = []
var _idle_row := 0
var _idle_index := 0
var _idle_time := 0.0
var _shadow_revealed := false


func _ready() -> void:
	# The level assigns its NPC profile after child nodes enter the tree.
	_setup_idle.call_deferred()


func _setup_idle() -> void:
	_idle_sprite = get_node_or_null("Chibi") as Sprite2D
	var profile: Dictionary = IDLE_ROWS.get(speaker_id, {})
	if _idle_sprite == null or profile.is_empty():
		return
	var atlas := load(IDLE_ATLAS) as Texture2D
	if atlas == null:
		return
	_idle_sprite.texture = atlas
	_idle_sprite.region_enabled = true
	_idle_sprite.region_filter_clip_enabled = true
	_idle_row = profile.row
	_idle_sequence = profile.frames
	_set_idle_frame()


func _process(delta: float) -> void:
	if _idle_sprite == null or _idle_sequence.is_empty() or not is_visible_in_tree():
		return
	_idle_time += delta
	if _idle_time >= IDLE_FRAME_SECONDS:
		_idle_time = fmod(_idle_time, IDLE_FRAME_SECONDS)
		_idle_index = (_idle_index + 1) % _idle_sequence.size()
		_set_idle_frame()


func _set_idle_frame() -> void:
	_idle_sprite.region_rect = Rect2(int(_idle_sequence[_idle_index]) * 256, _idle_row * 256, 256, 256)


func interact(panel: DialoguePanel) -> void:
	if not script_path.is_empty():
		_script = DialogueScript.load_file(script_path)
		if _script != null:
			if _script.speaker.is_empty():
				_script.speaker = speaker_id
			var ai_run := get_node_or_null("/root/AiRun")
			if ai_run != null and ai_run.enabled:
				var ai: Dictionary = ai_run.lines_for(script_path)
				if ai.status == "waiting":
					_show_waiting(panel, ai_run)
					return
				_script.overrides = ai.overrides
				if not ai.overrides.is_empty():
					ai_run.mark_story_started()
			var first := _script_lines(_script.start())
			if first.is_empty():
				return
			panel.choice_handler = func(index: int) -> Array: return _script_lines(_script.choose(index))
			var entrance := shadow_portrait if not _shadow_revealed else null
			_shadow_revealed = true
			panel.open_dialogue(first, portrait, portrait_rotation_degrees, portrait_crop, entrance)
			return
	var dialogue: Array[Dictionary] = []
	for line_index in range(lines.size()):
		var line_portrait := portrait
		if line_index < emotion_by_line.size():
			var emotion_index := emotion_by_line[line_index]
			if emotion_index >= 0 and emotion_index < portrait_emotions.size():
				line_portrait = portrait_emotions[emotion_index]
		dialogue.append({
			"speaker_id": speaker_id,
			"speaker_name": get_meta("first_line_name", display_name) if line_index == 0 else display_name,
			"portrait_id": speaker_id,
			"portrait": line_portrait,
			"text": lines[line_index],
		})
	var entrance_portrait := shadow_portrait if not _shadow_revealed else null
	_shadow_revealed = true
	panel.open_dialogue(dialogue, portrait, portrait_rotation_degrees, portrait_crop, entrance_portrait)


## ИИ ещё пишет реплики этой сцены: ждём только её (она уже первая в очереди).
func _show_waiting(panel: DialoguePanel, ai_run: Node) -> void:
	var started: bool = ai_run.story_started()
	var options := ["Подождать", "Начать заново по канону" if started else "Играть авторскую версию"]
	var line := {
		"speaker_id": speaker_id,
		"speaker_name": display_name,
		"portrait_id": speaker_id,
		"portrait": portrait,
		"text": "…%s собирается с мыслями. Подойди чуть позже." % display_name,
		"choices": options,
	}
	panel.choice_handler = func(index: int) -> Array:
		if index == 1:
			if started:
				ai_run.restart_canon.call_deferred()
			else:
				ai_run.switch_to_canon()
		return []
	panel.open_dialogue([line] as Array[Dictionary], portrait, portrait_rotation_degrees, portrait_crop)


func _script_lines(raw: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for line in raw:
		var own: bool = line.speaker == speaker_id or line.speaker == _script.speaker
		var line_portrait: Texture2D = null
		if own:
			line_portrait = portrait
			var emotion: int = line.get("emotion", -1)
			if emotion >= 0 and emotion < portrait_emotions.size():
				line_portrait = portrait_emotions[emotion]
		var entry := {
			"speaker_id": line.speaker,
			"speaker_name": display_name if own else SPEAKER_NAMES.get(line.speaker, line.speaker),
			"portrait_id": line.speaker,
			"portrait": line_portrait,
			"text": line.text,
		}
		if line.has("choices"):
			entry["choices"] = line.choices
		result.append(entry)
	return result
