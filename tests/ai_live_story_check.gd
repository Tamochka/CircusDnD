extends SceneTree
# Живой прогон: AiRun пишет все сюжетные сцены через сервер. Не входит в
# обычный набор (*_test.gd): нужен интернет. Печатает прогресс и примеры.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var ai = root.get_node("AiRun")
	ai.save_path = "user://ai_run_live_check.json"
	ai.apply_to_campaign = false
	ai.enabled = true
	ai.provider = preload("res://gameplay/ai_dialogue/http_dialogue_provider.gd").new(self, str(ProjectSettings.get_setting("ai_dialogue/backend_url", "")))
	ai.new_run(false, 42)
	var start := Time.get_ticks_msec()
	var last := Vector2i(-1, -1)
	while Time.get_ticks_msec() - start < 240000:
		await create_timer(2.0).timeout
		var p: Vector2i = ai.progress()
		if p != last:
			print("progress %d/%d  mode=%s  %ds" % [p.x, p.y, ai.mode(), (Time.get_ticks_msec() - start) / 1000])
			last = p
		if ai.mode() == "fallback" or (p.y > 0 and p.x >= p.y):
			break
	ai.mark_story_started()
	for path in ["res://dialogue/lu_backstage.json", "res://dialogue/magician_witness.json", "res://dialogue/dragon_return.json", "res://dialogue/doll_chamber.json"]:
		var r: Dictionary = ai.lines_for(path)
		print("== ", path.get_file(), " ", r.status, " lines=", r.overrides.size())
		var shown := 0
		for id in r.overrides:
			print("   ", id, ": ", r.overrides[id])
			shown += 1
			if shown >= 4:
				break
	quit(0)
