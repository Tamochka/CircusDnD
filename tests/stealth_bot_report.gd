extends SceneTree
## Оценка уровней с гоблинами: сколько раз из RUNS осторожный бот проходит уровень.
## Запуск: godot --headless -s res://tests/stealth_bot_report.gd -- doll_final doll_3
## Без аргументов — все уровни кампании с гоблинами.

const CampaignData = preload("res://gameplay/campaign.gd")
const RUNS := 30


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var wanted := Array(OS.get_cmdline_user_args()).filter(func(a): return not a.begins_with("--"))
	for info in CampaignData.all_levels():
		if not wanted.is_empty() and info.id not in wanted:
			continue
		var wins := 0
		var turns_total := 0
		var goblin_count := 0
		for run in RUNS:
			var level: Node = (load(info.path) as PackedScene).instantiate()
			root.add_child(level)
			await process_frame
			await process_frame
			level.dialogue.hide()
			goblin_count = level.goblins.size()
			var bot := StealthBot.new(level)
			var ok := true
			if not str(level.get("item_name")).is_empty() and not level.quest_item_cells.is_empty():
				level._talk_to_npc()
				level.dialogue.hide()
				ok = bot.go_to(level.quest_item_cells[0]) and bot.go_to(level.board.player_start)
				if ok:
					level._talk_to_npc()
					level.dialogue.hide()
			ok = ok and bot.go_to(level.board.exit_cell)
			if OS.get_cmdline_user_args().has("--why") and not ok:
				print("  ", info.id, " caught=", level.caught, " cell=", level.player.cell, " turns=", level.turns, " hidden=", level.active_hideout != null, " inv=", level.inventory)
			if ok and level.board.exit_open and not level.caught:
				wins += 1
				turns_total += level.turns
			level.queue_free()
			await process_frame
		if goblin_count == 0:
			continue
		var avg := float(turns_total) / maxi(wins, 1)
		print("%-15s бот прошёл %2d/%d   средне ходов %.0f" % [info.id, wins, RUNS, avg])
	quit(0)
