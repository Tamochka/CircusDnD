extends SceneTree
# Записки: у каждой записки есть уровень, клетка находится и стоит на полу,
# заход на клетку сохраняет записку и открывает окно чтения.

const Notes = preload("res://gameplay/notes.gd")
const CampaignData = preload("res://gameplay/campaign.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var campaign = root.get_node("Campaign")
	var had := {}
	for entry in Notes.NOTES:
		had[entry.id] = campaign.has_note(entry.id)
	for entry in Notes.NOTES:
		var level: Dictionary = CampaignData.find(entry.level)
		check(not level.is_empty(), "%s: level %s exists" % [entry.id, entry.level])
		if level.is_empty():
			continue
		var game = load(level.path).instantiate()
		root.add_child(game)
		await process_frame
		check(game.note_cell != Vector2i(-1, -1), "%s: note placed" % entry.id)
		check(game.board.is_walkable(game.note_cell), "%s: note on floor %s" % [entry.id, game.note_cell])
		game._collect_item_on_entry(game.note_cell)
		check(campaign.has_note(entry.id), "%s: saved" % entry.id)
		check(game._note_panel != null, "%s: reading panel shown" % entry.id)
		print(entry.id, " at ", game.note_cell)
		game.queue_free()
		await process_frame
	# Не портим сохранение игрока.
	for id in had:
		if not had[id]:
			campaign._config.erase_section_key("notes", id)
	campaign._config.save(CampaignData.SAVE_PATH)
	print("notes_test: ", "OK" if failures == 0 else "FAILED")
	quit(failures)
