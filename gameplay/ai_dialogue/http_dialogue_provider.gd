class_name HttpDialogueProvider
extends RefCounted

const DEFAULT_ENDPOINT := "http://127.0.0.1:8787/v1/dialogue/generate"

var _tree: SceneTree
var endpoint_url: String
var timeout_seconds := 120.0
## Пропуск на прохождение от сервера (лимит задач на один забег).
var run_pass := ""
## Почему не дали пропуск (код ответа), для логов и паузы очереди.
var pass_error := ""


func _init(scene_tree: SceneTree, url := "") -> void:
	_tree = scene_tree
	# Переменная окружения AI_DIALOGUE_BACKEND_URL важнее настройки проекта
	# (удобно гонять игру на локальный сервер).
	var env_url := OS.get_environment("AI_DIALOGUE_BACKEND_URL").strip_edges()
	endpoint_url = env_url if not env_url.is_empty() else (url if not url.is_empty() else DEFAULT_ENDPOINT)


func generate(task: Dictionary) -> Dictionary:
	return await _post(endpoint_url, task, timeout_seconds)


func _post(url: String, task: Dictionary, timeout: float) -> Dictionary:
	if _tree == null or not _tree.root:
		return {"error": "scene_tree_unavailable"}
	var request := HTTPRequest.new()
	request.timeout = timeout
	_tree.root.add_child(request)
	var error := request.request(
		url,
		_headers(),
		HTTPClient.METHOD_POST,
		JSON.stringify(task)
	)
	if error != OK:
		request.queue_free()
		return {"error": "backend_request_failed:%s" % error}
	var result: Array = await request.request_completed
	request.queue_free()
	var response_code := int(result[1])
	var body: PackedByteArray = result[3]
	if response_code < 200 or response_code >= 300:
		var reason: Variant = JSON.parse_string(body.get_string_from_utf8())
		var detail := str(reason.get("error", "")) if reason is Dictionary else ""
		return {"error": "backend_http_%d:%s" % [response_code, detail]}
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		return {"error": "backend_invalid_json"}
	return parsed


func reset_pass() -> void:
	run_pass = ""


## Берёт пропуск у сервера один раз на прохождение. false — сервер недоступен.
func ensure_pass(run_id: String) -> bool:
	if not run_pass.is_empty():
		return true
	if _tree == null or not _tree.root:
		return false
	var request := HTTPRequest.new()
	request.timeout = 20.0
	_tree.root.add_child(request)
	var url := endpoint_url.replace("/v1/dialogue/generate", "/v1/run/start")
	if request.request(url, ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"run_id": run_id})) != OK:
		request.queue_free()
		return false
	var result: Array = await request.request_completed
	request.queue_free()
	if int(result[1]) != 200:
		pass_error = "backend_http_%d" % int(result[1])
		return false
	var parsed: Variant = JSON.parse_string((result[3] as PackedByteArray).get_string_from_utf8())
	if parsed is Dictionary and str(parsed.get("pass", "")) != "":
		run_pass = str(parsed.pass)
		return true
	return false


## Короткая живая реплика (болтовня Дракона): без пропуска, короткий таймаут.
func chatter(task: Dictionary, timeout := 8.0) -> Dictionary:
	return await _post(endpoint_url.replace("/v1/dialogue/generate", "/v1/dialogue/chatter"), task, timeout)


func _headers() -> PackedStringArray:
	var headers := PackedStringArray(["Content-Type: application/json"])
	if not run_pass.is_empty():
		headers.append("Authorization: Bearer " + run_pass)
	return headers


func _environment_endpoint() -> String:
	var configured := OS.get_environment("AI_DIALOGUE_BACKEND_URL").strip_edges()
	return configured if not configured.is_empty() else DEFAULT_ENDPOINT
