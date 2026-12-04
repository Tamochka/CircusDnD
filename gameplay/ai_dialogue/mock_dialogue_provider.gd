class_name MockDialogueProvider
extends RefCounted

var _responses: Dictionary = {}
var calls: Dictionary = {}

func set_responses(task_id: String, responses: Array) -> void:
	_responses[task_id] = responses.duplicate(true)

func generate(task: Dictionary) -> Dictionary:
	var task_id := str(task.get("task_id", ""))
	calls[task_id] = int(calls.get(task_id, 0)) + 1
	var queue: Array = _responses.get(task_id, [])
	if queue.is_empty():
		return {"error": "mock_no_response"}
	var response: Variant = queue.pop_front()
	_responses[task_id] = queue
	return response if response is Dictionary else {"error": "mock_invalid_response"}
