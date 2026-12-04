class_name AiDialogueRunStore
extends RefCounted

const VERSION := 1
const MAX_BYTES := 2 * 1024 * 1024

static func save(path: String, state: Dictionary) -> Error:
	var validation := _validate_state(state)
	if not validation.valid:
		return ERR_INVALID_DATA
	var text := JSON.stringify({"version": VERSION, "run": state}, "\t")
	if text.to_utf8_buffer().size() > MAX_BYTES:
		return ERR_OUT_OF_MEMORY
	var directory_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if directory_error != OK:
		return directory_error
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		return write_error
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path))

static func load_run(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var contents := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(contents)
	if not (parsed is Dictionary):
		return {}
	if int(parsed.get("version", -1)) != VERSION:
		return {}
	var raw_state: Variant = parsed.get("run", null)
	if not (raw_state is Dictionary):
		return {}
	var state: Dictionary = raw_state
	var validation := _validate_state(state)
	return state if validation.valid else {}

static func _validate_state(state: Dictionary) -> Dictionary:
	if not (state.get("run_id", null) is String) or str(state.run_id).is_empty():
		return {"valid": false}
	var seed_type := typeof(state.get("seed", null))
	if seed_type not in [TYPE_INT, TYPE_FLOAT]:
		return {"valid": false}
	if state.get("mode", "") not in ["ai", "fallback"]:
		return {"valid": false}
	var episode_type := typeof(state.get("episode", null))
	if episode_type not in [TYPE_INT, TYPE_FLOAT] or int(state.episode) < 0:
		return {"valid": false}
	if not (state.get("tasks", null) is Dictionary) or not (state.get("dialogue_packages", null) is Dictionary):
		return {"valid": false}
	return {"valid": true}
