extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func check_dialog(dialog: Window, label: String) -> void:
	var size := dialog.size
	var contents := dialog.get_contents_minimum_size()
	print("%s: size=%s min=%s max=%s contents=%s" % [label, size, dialog.min_size, dialog.max_size, contents])
	check(size.y >= dialog.min_size.y, label + " is not shorter than its minimum")
	check(size.y <= 900, label + " did not balloon on first open (y=%d)" % size.y)
	check(contents.y <= size.y + 1, label + " content is not clipped vertically")


func _run() -> void:
	change_scene_to_file("res://tools/map_editor.tscn")
	await process_frame
	await process_frame
	var editor = current_scene

	# First open of every dialog must already be correctly sized. Previously the
	# auto-wrapped hints reported a huge transient height and the popup grew to
	# several thousand pixels until it was reopened.
	editor._open_resize()
	await process_frame
	await process_frame
	check_dialog(editor.resize_dialog, "Resize first open")
	check(editor.resize_dialog.get_contents_minimum_size().x <= editor.resize_dialog.size.x + 1, "Resize content fits horizontally")
	editor.resize_dialog.hide()
	await process_frame

	editor._open_new_map()
	await process_frame
	await process_frame
	check_dialog(editor.new_dialog, "New map first open")
	check(editor.new_dialog.get_contents_minimum_size().x <= editor.new_dialog.size.x + 1, "New map content fits horizontally")
	editor.new_dialog.hide()
	await process_frame

	editor._open_logic()
	await process_frame
	await process_frame
	check_dialog(editor.logic_dialog, "Logic first open")
	check(editor.logic_dialog.get_contents_minimum_size().x <= editor.logic_dialog.size.x + 1, "Logic content fits horizontally")
	editor.logic_dialog.hide()
	await process_frame

	# Reopening must stay sane as well.
	editor._open_resize()
	await process_frame
	await process_frame
	check_dialog(editor.resize_dialog, "Resize second open")
	editor.resize_dialog.hide()

	print("Editor dialogs: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
