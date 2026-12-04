class_name AiDialogueNPCAdapter
extends RefCounted

static func open_dialogue(npc: DialogueNPC, panel: DialoguePanel, package: Dictionary) -> void:
	if package.is_empty() or not (package.get("lines", []) is Array):
		npc.interact(panel)
		return
	var dialogue: Array[Dictionary] = []
	for line in package.get("lines", []):
		if not line is Dictionary:
			continue
		var text := str(line.get("text", "")).strip_edges()
		if text.is_empty():
			continue
		dialogue.append(_build_line(npc, text, int(line.get("emotion", 0))))
	if dialogue.is_empty():
		npc.interact(panel)
		return
	panel.open_dialogue(dialogue, npc.portrait, npc.portrait_rotation_degrees, npc.portrait_crop)


static func _build_line(npc: DialogueNPC, text: String, emotion_index: int) -> Dictionary:
	var line_portrait := npc.portrait
	if emotion_index >= 0 and emotion_index < npc.portrait_emotions.size():
		line_portrait = npc.portrait_emotions[emotion_index]
	return {
		"speaker_id": npc.speaker_id,
		"speaker_name": npc.display_name,
		"portrait_id": npc.speaker_id,
		"portrait": line_portrait,
		"text": text,
	}
