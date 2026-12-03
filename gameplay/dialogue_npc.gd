class_name DialogueNPC
extends Node2D

@export var speaker_id: String
@export var display_name: String
@export var portrait: Texture2D
@export var portrait_rotation_degrees := 0.0
@export var portrait_crop := Rect2(0.0, 0.0, 1.0, 0.55)
@export var lines: PackedStringArray


func interact(panel: DialoguePanel) -> void:
	var dialogue: Array[Dictionary] = []
	for line in lines:
		dialogue.append({
			"speaker_id": speaker_id,
			"speaker_name": display_name,
			"portrait_id": speaker_id,
			"text": line,
		})
	panel.open_dialogue(dialogue, portrait, portrait_rotation_degrees, portrait_crop)
