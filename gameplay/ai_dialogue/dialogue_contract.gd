class_name AiDialogueContract
extends RefCounted

const VERSION := 1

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
		lines.append({
			"text": text,
			"emotion": int(entry.get("emotion", 0)),
		})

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
