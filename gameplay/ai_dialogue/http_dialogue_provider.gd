class_name HttpDialogueProvider
extends RefCounted

const DEFAULT_ENDPOINT := "http://127.0.0.1:8787/v1/dialogue/generate"

var _tree: SceneTree
var endpoint_url: String
var timeout_seconds := 120.0


func _init(scene_tree: SceneTree, url := "") -> void:
	_tree = scene_tree
	endpoint_url = url if not url.is_empty() else _environment_endpoint()


func generate(task: Dictionary) -> Dictionary:
	if _tree == null or not _tree.root:
		return {"error": "scene_tree_unavailable"}
	var request := HTTPRequest.new()
	request.timeout = timeout_seconds
	_tree.root.add_child(request)
	var error := request.request(
		endpoint_url,
		["Content-Type: application/json"],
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
		return {"error": "backend_http_%d" % response_code}
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		return {"error": "backend_invalid_json"}
	return parsed


func _environment_endpoint() -> String:
	var configured := OS.get_environment("AI_DIALOGUE_BACKEND_URL").strip_edges()
	return configured if not configured.is_empty() else DEFAULT_ENDPOINT
