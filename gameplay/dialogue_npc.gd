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

var _shadow_revealed := false


func interact(panel: DialoguePanel) -> void:
	var dialogue: Array[Dictionary] = []
	for line_index in range(lines.size()):
		var line_portrait := portrait
		if line_index < emotion_by_line.size():
			var emotion_index := emotion_by_line[line_index]
			if emotion_index >= 0 and emotion_index < portrait_emotions.size():
				line_portrait = portrait_emotions[emotion_index]
		dialogue.append({
			"speaker_id": speaker_id,
			"speaker_name": display_name,
			"portrait_id": speaker_id,
			"portrait": line_portrait,
			"text": lines[line_index],
		})
	var entrance_portrait := shadow_portrait if not _shadow_revealed else null
	_shadow_revealed = true
	panel.open_dialogue(dialogue, portrait, portrait_rotation_degrees, portrait_crop, entrance_portrait)
