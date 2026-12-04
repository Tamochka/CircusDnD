class_name AiDialogueGenerationModule
extends RefCounted

signal task_state_changed(task_id: String, state: String, attempt: int)
signal task_ready(task_id: String, dialogue: Dictionary)
signal task_retryable_error(task_id: String, errors: Array)
signal switched_to_fallback

const Contract = preload("res://gameplay/ai_dialogue/dialogue_contract.gd")
const RunStore = preload("res://gameplay/ai_dialogue/dialogue_run_store.gd")

var provider: Object
var state: Dictionary = {}

func configure_run(run_id: String, seed: int, episode: int = 0) -> void:
	state = {
		"run_id": run_id,
		"seed": seed,
		"episode": episode,
		"mode": "ai",
		"tasks": {},
		"dialogue_packages": {},
	}

func register_task(task: Dictionary) -> bool:
	var task_id := str(task.get("task_id", ""))
	if task_id.is_empty() or state.is_empty():
		return false
	state.tasks[task_id] = {
		"task": task.duplicate(true),
		"status": "pending",
		"attempts": 0,
		"last_errors": [],
	}
	return true

func request_task(task_id: String) -> void:
	if state.get("mode", "") == "fallback" or not state.tasks.has(task_id):
		return
	var record: Dictionary = state.tasks[task_id]
	var task: Dictionary = record.task
	record.status = "generating"
	record.attempts = int(record.attempts) + 1
	task_state_changed.emit(task_id, record.status, record.attempts)
	if provider == null or not provider.has_method("generate"):
		record.status = "retryable_error"
		record.last_errors = ["provider_unavailable"]
		task_retryable_error.emit(task_id, record.last_errors)
		return
	var raw: Variant = await provider.generate(task)
	if state.get("mode", "") == "fallback":
		return
	var checked := Contract.validate_response(raw, task)
	if checked.valid:
		record.status = "ready"
		record.last_errors = []
		state.dialogue_packages[task_id] = checked.dialogue
		task_state_changed.emit(task_id, record.status, record.attempts)
		task_ready.emit(task_id, checked.dialogue)
	else:
		record.status = "retryable_error"
		record.last_errors = checked.errors
		task_state_changed.emit(task_id, record.status, record.attempts)
		task_retryable_error.emit(task_id, record.last_errors)

func retry_task(task_id: String) -> void:
	await request_task(task_id)

func switch_to_fallback() -> void:
	if state.get("mode", "") == "fallback":
		return
	state.mode = "fallback"
	state.dialogue_packages.clear()
	for task_id in state.tasks:
		var record: Dictionary = state.tasks[task_id]
		if record.status != "ready":
			record.status = "cancelled"
	switched_to_fallback.emit()

func get_dialogue(task_id: String) -> Dictionary:
	if not state.tasks.has(task_id):
		return {}
	if state.get("mode", "") == "fallback":
		var fallback: Array = state.tasks[task_id].task.get("fallback_lines", [])
		return {
			"speaker_id": str(state.tasks[task_id].task.get("speaker_id", "")),
			"lines": _fallback_lines(fallback),
			"source": "fallback",
		}
	return state.dialogue_packages.get(task_id, {})

func save(path: String) -> Error:
	return RunStore.save(path, state)

func restore(path: String) -> bool:
	var loaded := RunStore.load_run(path)
	if loaded.is_empty():
		return false
	state = loaded
	return true

func _fallback_lines(lines: Array) -> Array:
	var normalized: Array = []
	for line in lines:
		normalized.append({"text": str(line), "emotion": 0})
	return normalized
