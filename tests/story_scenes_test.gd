extends SceneTree
# Сюжетные сцены между актами: каждый сценарий проходится до конца по
# каждому первому выбору; у всех реплик есть текст; сцена-плеер открывается.

const CampaignData = preload("res://gameplay/campaign.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _walk(path: String, pick: int) -> int:
	var script := DialogueScript.load_file(path)
	check(script != null, "loads " + path)
	if script == null:
		return 0
	script.use_campaign = false
	var lines: Array[Dictionary] = script.start()
	var total := 0
	for _guard in 40:
		total += lines.size()
		for line in lines:
			check(not str(line.text).is_empty(), "line text in " + path)
		if lines.is_empty() or not lines[-1].has("choices"):
			break
		var count: int = lines[-1].choices.size()
		lines = script.choose(mini(pick, count - 1))
	return total


func _run() -> void:
	var paths: Array = CampaignData.STORY_AFTER.values()
	paths.append(CampaignData.FINALE)
	for path in paths:
		for pick in 4:
			check(_walk(path, pick) >= 3, "%s pick %d has lines" % [path, pick])
	for id in CampaignData.STORY_AFTER:
		check(not CampaignData.find(id).is_empty(), "story level exists: " + id)
	var Story = load("res://ui/story_scene.gd")
	Story.script_path = CampaignData.FINALE
	Story.next_path = "res://ui/main_menu.tscn"
	change_scene_to_file("res://ui/story_scene.tscn")
	await process_frame
	await process_frame
	check(current_scene != null and current_scene.panel.visible, "story scene opens dialogue")
	print("story_scenes_test: ", "OK" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
