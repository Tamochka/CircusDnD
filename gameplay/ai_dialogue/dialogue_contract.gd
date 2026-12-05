class_name AiDialogueContract
extends RefCounted

const VERSION := 1
## Самая длинная реплика, которая влезает в окно диалога.
const MAX_LINE_CHARS := 160

static func build_task(
	task_id: String,
	speaker_id: String,
	context: Dictionary,
	style: String,
	required_terms: Array,
	required_facts: Array,
	fallback_lines: Array
) -> Dictionary:
	return {
		"version": VERSION,
		"task_id": task_id,
		"speaker_id": speaker_id,
		"context": context.duplicate(true),
		"style": style,
		"required_terms": required_terms.duplicate(),
		"required_facts": required_facts.duplicate(),
		"fallback_lines": fallback_lines.duplicate(),
	}

static func normalize_response(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {"valid": false, "errors": ["response_is_not_object"]}
	if raw.has("error"):
		return {"valid": false, "errors": [str(raw.get("error"))]}
	if not (raw.get("lines", null) is Array):
		return {"valid": false, "errors": ["lines_is_not_array"]}

	var lines: Array = []
	for entry in raw.lines:
		if entry is String:
			if entry.strip_edges().is_empty():
				return {"valid": false, "errors": ["line_is_empty"]}
			lines.append({"text": entry, "emotion": 0})
			continue
		if not (entry is Dictionary) or not (entry.get("text", null) is String):
			return {"valid": false, "errors": ["line_has_invalid_shape"]}
		var text := str(entry.text).strip_edges()
		if text.is_empty():
			return {"valid": false, "errors": ["line_is_empty"]}
		var line := {"text": text, "emotion": int(entry.get("emotion", 0))}
		if entry.has("n"):
			line["n"] = int(entry.n)
		lines.append(line)

	if lines.is_empty():
		return {"valid": false, "errors": ["lines_is_empty"]}
	return {
		"valid": true,
		"lines": lines,
		"covered_facts": raw.get("covered_facts", []),
	}

static func validate_response(raw: Variant, task: Dictionary) -> Dictionary:
	var normalized := normalize_response(raw)
	if not normalized.valid:
		return normalized

	var all_text := ""
	for line in normalized.lines:
		all_text += "\n" + str(line.text).to_lower()

	var errors: Array[String] = []
	var expected := int(task.get("line_count", 0))
	if expected > 0 and normalized.lines.size() != expected:
		errors.append("line_count:%d!=%d" % [normalized.lines.size(), expected])
	# Нумерация: реплика i должна заменять реплику черновика i (ловим перестановки).
	if expected > 0:
		for i in normalized.lines.size():
			var number := int(normalized.lines[i].get("n", i + 1))
			if number != i + 1:
				errors.append("line_order")
				break
	# Переписать, а не скопировать: больше половины реплик дословно — брак.
	var draft: Array = task.get("context", {}).get("draft", []) if task.get("context", {}) is Dictionary else []
	if expected > 0 and draft.size() == normalized.lines.size():
		var same := 0
		for i in draft.size():
			if str(draft[i].get("text", "")).strip_edges() == str(normalized.lines[i].text):
				same += 1
		if same * 2 > draft.size():
			errors.append("copied_draft")
	var max_chars := int(task.get("max_line_chars", MAX_LINE_CHARS))
	for line in normalized.lines:
		if str(line.text).length() > max_chars:
			errors.append("line_too_long")
			break
	for term in task.get("forbidden_terms", []):
		var banned := str(term).strip_edges().to_lower()
		if not banned.is_empty() and all_text.contains(banned):
			errors.append("forbidden_term:%s" % term)
	for term in task.get("required_terms", []):
		var required := str(term).strip_edges().to_lower()
		if not required.is_empty() and not all_text.contains(required):
			errors.append("missing_term:%s" % term)

	var covered_facts: Array = normalized.get("covered_facts", [])
	for fact in task.get("required_facts", []):
		if fact not in covered_facts:
			errors.append("missing_fact:%s" % fact)

	if not errors.is_empty():
		return {"valid": false, "errors": errors}
	return {
		"valid": true,
		"dialogue": {
			"speaker_id": str(task.get("speaker_id", "")),
			"lines": normalized.lines,
			"source": "ai",
		},
	}
