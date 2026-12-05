extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene
	var path := "user://editor_logic_test.tscn"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	editor.logic_scripts.clear()
	editor._open_logic()
	check(editor.logic_dialog.visible, "logic dialog opens")
	editor.logic_dialog.hide()
	editor._new_logic_script()
	check(editor.logic_scripts.size() == 1, "new script created")
	check(editor.logic_script_select.item_count == 1, "script appears in the list")

	# if flag "door_open" then set flag "seen" end
	editor._add_logic_block("if")
	editor.logic_cond_type.select(0)
	editor.logic_cond_name.text = "door_open"
	editor.logic_cond_flag_value.select(0)
	editor._sync_logic_block()
	editor._add_logic_block("action")
	editor.logic_act_type.select(0)
	editor.logic_act_name.text = "seen"
	editor.logic_act_flag_value.select(0)
	editor._sync_logic_block()
	editor._add_logic_block("end")

	var script: Dictionary = editor.logic_scripts[0]
	var blocks: Array = script.get("blocks", [])
	check(blocks.size() == 3, "three blocks added")
	check(str(blocks[0].get("type", "")) == "if", "first block is if")
	check(str(blocks[0].get("condition", {}).get("name", "")) == "door_open", "condition name is stored")
	check(str(blocks[1].get("action", {}).get("name", "")) == "seen", "action name is stored")
	check(editor._validate_logic_scripts().is_empty(), "balanced script validates")

	# An extra end must be rejected before saving.
	editor._add_logic_block("end")
	check(not editor._validate_logic_scripts().is_empty(), "extra end is rejected")
	editor._delete_logic_block()
	check(editor._validate_logic_scripts().is_empty(), "deleting the extra end fixes validation")

	editor.current_scene_path = path
	editor._save()
	check(not editor.dirty, "map with logic saves")
	var packed := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	check(packed != null, "saved logic map loads")
	if packed != null:
		var scene := packed.instantiate()
		var board: GridBoard = scene.get_node("Board")
		check(board.logic_scripts.size() == 1, "logic scripts survive save")
		if board.logic_scripts.size() == 1:
			var saved: Dictionary = board.logic_scripts[0]
			check(str(saved.get("trigger", "")) == "turn", "trigger survives save")
			check(saved.get("blocks", []).size() == 3, "blocks survive save")
		scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("Editor logic: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
