extends Node2D

const KeyBindings = preload("res://gameplay/input_bindings.gd")
const GridFX = preload("res://gameplay/fx.gd")

const DASH_RECHARGE_STEPS := 5
@export_range(1, 10) var capture_turns := 3

var turns := 0
var caught := false
var dash_steps_left := 0
var mire_until_turn := -1
var _latched_doors: Array[Vector2i] = []
var goblins: Array[GridGoblin] = []
var hideouts: Dictionary[Vector2i, GridHideout] = {}
var switches: Dictionary[Vector2i, ColorSwitch] = {}
var active_hideout: GridHideout
var dragon: GridDragon
var _dragon_spawn_pending := false
var _random := RandomNumberGenerator.new()
var inventory: Array[String] = []
var inventory_label: Label
var inventory_icons: HBoxContainer
var logic_flags: Dictionary = {}
var logic_counters: Dictionary = {}
var logic_message: Label
var _logic_running := false
var _logic_message_tween: Tween
var proximity_turns: Dictionary = {}
var catch_overlay: Control
var _last_player_cell := Vector2i(-1, -1)
var _caught_fx_played := false

var _hideout_exit: Vector2i
var _hideout_exit_direction := Vector2i.ZERO

@onready var board: GridBoard = $Board
@onready var player: GridActor = $Player
@onready var switch: ColorSwitch = $ColorSwitch
@onready var npc: DialogueNPC = $CardArtist
@onready var camera := $Camera
@onready var hud: CanvasLayer = $HUD
@onready var status: Label = $HUD/Panel/Margin/Rows/Status
@onready var dialogue: DialoguePanel = $DialogueLayer/DialoguePanel
@onready var _sound := get_node_or_null("/root/Sound")

var npcs: Array[DialogueNPC] = []
## Клетка, на которой последний раз звучал шаг: шаг звучит только при смене клетки.
var _step_sound_cell := Vector2i(-9999, -9999)


func _ready() -> void:
	KeyBindings.refresh()
	if _sound != null:
		_sound.play_for_scene(scene_file_path)
	_random.randomize()
	player.place_at(board.player_start)
	_step_sound_cell = player.cell
	goblins.assign($Goblins.get_children())
	while goblins.size() < board.goblin_starts.size():
		var added: GridGoblin
		if goblins.is_empty():
			# A map may define goblins without carrying a template node in its scene.
			added = GridGoblin.new()
		else:
			added = goblins[0].duplicate() as GridGoblin
		$Goblins.add_child(added)
		goblins.append(added)
	while goblins.size() > board.goblin_starts.size():
		var removed := goblins.pop_back() as GridGoblin
		removed.queue_free()
	for index in range(goblins.size()):
		goblins[index].patrol_zone = board.bounds
		goblins[index].patrol_route.clear()
		goblins[index].fixed_facing = Vector2i.ZERO
		for route in board.goblin_routes:
			if route.get("start") == board.goblin_starts[index]:
				goblins[index].patrol_route.assign(route.get("points", []))
				goblins[index].fixed_facing = route.get("face", Vector2i.ZERO)
				break
		goblins[index].apply_sight_balance()
		goblins[index].place_at(board.goblin_starts[index])
		if goblins[index].fixed_facing != Vector2i.ZERO:
			goblins[index].face(goblins[index].fixed_facing)
		goblins[index].prepare(board)
	for cell in board.hideout_cells:
		var hideout := GridHideout.new()
		hideout.place_at(cell)
		$Hideouts.add_child(hideout)
		hideouts[cell] = hideout
	for index in range(board.switch_cells.size()):
		var item := switch if index == 0 else switch.duplicate() as ColorSwitch
		if index > 0:
			add_child(item)
		item.position = GridBoard.center_of(board.switch_cells[index])
		switches[board.switch_cells[index]] = item
	switch.visible = not switches.is_empty()
	if board.dragon_start != Vector2i(-1, -1):
		_dragon_spawn_pending = true
		_try_spawn_dragon()
	elif board.dragon_spawn_point != Vector2i(-1, -1) and _random.randf() < board.dragon_spawn_chance:
		_dragon_spawn_pending = true
		_try_spawn_dragon()
	inventory_label = Label.new()
	inventory_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	inventory_label.position = Vector2(-380, 12)
	inventory_label.size = Vector2(360, 40)
	inventory_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hud.add_child(inventory_label)
	inventory_label.hide()
	inventory_icons = HBoxContainer.new()
	inventory_icons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	inventory_icons.position = Vector2(-80, 24)
	inventory_icons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	inventory_icons.add_theme_constant_override("separation", 6)
	hud.add_child(inventory_icons)
	logic_message = Label.new()
	logic_message.set_anchors_preset(Control.PRESET_CENTER_TOP)
	logic_message.position = Vector2(-320, 84)
	logic_message.size = Vector2(640, 44)
	logic_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logic_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	logic_message.add_theme_font_size_override("font_size", 20)
	logic_message.add_theme_color_override("font_color", Color("f4dfbd"))
	hud.add_child(logic_message)
	logic_message.hide()
	_style_hud()
	_create_catch_overlay()
	_update_inventory()
	npcs = [npc]
	while npcs.size() < board.npc_cells.size():
		var added := npcs[0].duplicate() as DialogueNPC
		add_child(added)
		npcs.append(added)
	while npcs.size() > maxi(1, board.npc_cells.size()):
		var removed := npcs.pop_back() as DialogueNPC
		removed.queue_free()
	if board.npc_cells.is_empty():
		npc.hide()
	else:
		for index in range(board.npc_cells.size()):
			npcs[index].position = GridBoard.center_of(board.npc_cells[index])
			npcs[index].show()
	_configure_npc()
	_latched_doors.assign(board.open_doors)
	_refresh_pressure_doors()
	camera.start_at(player.position, Vector2(board.bounds.size) * GridBoard.TILE_SIZE)
	dialogue.visibility_changed.connect(_update_hud_visibility)
	$HUD/Panel/Margin/Rows/Controls.text = (
		"%s/%s/%s/%s — шаг   Shift + направление — рывок   %s — действие   %s — ждать   %s — заново"
		% [
			OS.get_keycode_string(KeyBindings.key_for("move_up")),
			OS.get_keycode_string(KeyBindings.key_for("move_left")),
			OS.get_keycode_string(KeyBindings.key_for("move_down")),
			OS.get_keycode_string(KeyBindings.key_for("move_right")),
			OS.get_keycode_string(KeyBindings.key_for("interact")),
			OS.get_keycode_string(KeyBindings.key_for("wait")),
			OS.get_keycode_string(KeyBindings.key_for("restart")),
		]
	)
	_update_status()


func _style_hud() -> void:
	var panel: PanelContainer = $HUD/Panel
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.105, 0.055, 0.075, 0.93)
	frame.border_color = Color(0.63, 0.45, 0.28, 0.9)
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(7)
	frame.shadow_color = Color(0.02, 0.01, 0.02, 0.4)
	frame.shadow_size = 6
	panel.add_theme_stylebox_override("panel", frame)
	panel.offset_left = 24
	panel.offset_top = 24
	status.add_theme_color_override("font_color", Color("f4dfbd"))
	status.add_theme_font_size_override("font_size", 17)
	inventory_label.add_theme_color_override("font_color", Color("e1b775"))
	inventory_label.add_theme_font_size_override("font_size", 16)
	var controls: Label = $HUD/Panel/Margin/Rows/Controls
	controls.hide()
	controls.add_theme_color_override("font_color", Color("c9ad99"))
	controls.add_theme_font_size_override("font_size", 15)


func _configure_npc() -> void:
	var profiles := {
		"card_artist": {"id": "card_artist", "name": "Карточный артист", "texture": "res://assets/characters/card_artist/chibi.png"},
		"doll": {"id": "doll", "name": "Кукла", "texture": "res://assets/characters/doll/chibi.png"},
		"beppi": {"id": "beppi", "name": "Бэппи", "texture": "res://assets/characters/beppi/chibi.png"},
		"magician": {"id": "magician", "name": "Фокусница", "texture": "res://assets/characters/card_artist/chibi.png"},
	}
	var profile: Dictionary = profiles.get(board.npc_type, {})
	if profile.is_empty():
		return
	for npc_instance in npcs:
		npc_instance.speaker_id = profile.id
		npc_instance.display_name = profile.name
		var chibi := npc_instance.get_node_or_null("Chibi") as Sprite2D
		if chibi != null:
			chibi.texture = load(profile.texture)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or dialogue.visible:
		return
	if key.echo and not _is_movement_key(key) and not KeyBindings.matches(key, "wait"):
		return
	if KeyBindings.matches(key, "restart"):
		get_tree().reload_current_scene()
		return
	if caught:
		return
	if active_hideout != null:
		if KeyBindings.matches(key, "move_up"):
			_select_hideout_exit(Vector2i.UP)
		elif KeyBindings.matches(key, "move_right"):
			_select_hideout_exit(Vector2i.RIGHT)
		elif KeyBindings.matches(key, "move_down"):
			_select_hideout_exit(Vector2i.DOWN)
		elif KeyBindings.matches(key, "move_left"):
			_select_hideout_exit(Vector2i.LEFT)
		elif KeyBindings.matches(key, "interact"):
			_try_interact()
		elif KeyBindings.matches(key, "wait"):
			_advance_turn(false)
		return
	if KeyBindings.matches(key, "move_up"):
		_try_move(Vector2i.UP, key.shift_pressed)
	elif KeyBindings.matches(key, "move_right"):
		_try_move(Vector2i.RIGHT, key.shift_pressed)
	elif KeyBindings.matches(key, "move_down"):
		_try_move(Vector2i.DOWN, key.shift_pressed)
	elif KeyBindings.matches(key, "move_left"):
		_try_move(Vector2i.LEFT, key.shift_pressed)
	elif KeyBindings.matches(key, "interact"):
		_try_interact()
	elif KeyBindings.matches(key, "wait"):
		_advance_turn(false)


func _try_move(direction: Vector2i, dash_requested := false) -> void:
	if active_hideout != null:
		return
	player.face(direction)
	if turns <= mire_until_turn:
		_advance_turn(false)
		return
	var next_cell := player.cell + direction
	if dash_requested and dash_steps_left == 0 and _try_dash(direction):
		return
	if _has_goblin(next_cell):
		_advance_turn(false)
		return
	if next_cell in board.crates:
		var beyond := next_cell + direction
		if not _has_goblin(beyond) and board.push_crate(next_cell, direction):
			GridFX.dust(board, GridBoard.center_of(beyond), 0.8)
			if beyond not in board.crates:
				_show_logic_message("Ящик ухнул в яму. Теперь здесь можно пройти.")
			var from_cell := player.cell
			player.move_to(next_cell)
			_leave_mire(from_cell, next_cell)
			_tick_dash_recharge()
			_advance_turn(true)
		else:
			_advance_turn(false)
		return
	if dragon != null and next_cell in dragon.next_cells(board):
		_advance_turn(false)
		return
	if board.is_walkable(next_cell) and not _has_goblin(next_cell):
		var previous_cell := player.cell
		player.move_to(next_cell)
		GridFX.dust(board, GridBoard.center_of(previous_cell), 0.6)
		_leave_mire(previous_cell, next_cell)
		_collect_item_on_entry(next_cell)
		_enter_mire(next_cell)
		_tick_dash_recharge()
		_advance_turn(true)
	else:
		_advance_turn(false)


## Counts down the dash cooldown and flashes a small spark when it is ready.
func _tick_dash_recharge() -> void:
	if dash_steps_left == 0:
		return
	dash_steps_left -= 1
	if dash_steps_left == 0:
		GridFX.ready_spark(board, GridBoard.center_of(player.cell) + Vector2(0, -20))


func _try_dash(direction: Vector2i) -> bool:
	if dash_steps_left > 0:
		return false
	var first := player.cell + direction
	var second := first + direction
	if dragon != null and (first in dragon.next_cells(board) or (first not in board.mire and second in dragon.next_cells(board))):
		return false
	if _has_goblin(first):
		return false
	if not board.is_walkable(first):
		return false
	if first not in board.mire and _has_goblin(second):
		return false
	if first not in board.mire and not board.is_walkable(second):
		return false
	var destination := first if first in board.mire else second
	var previous_cell := player.cell
	var dash_sprite := player.get_node_or_null("PlayerVisual/AnimatedSprite") as CanvasItem
	player.move_to(destination)
	GridFX.dust(board, GridBoard.center_of(previous_cell), 1.6)
	if dash_sprite:
		GridFX.afterimage(board, dash_sprite, GridBoard.center_of(previous_cell) + dash_sprite.position)
		GridFX.afterimage(board, dash_sprite, GridBoard.center_of(first) + dash_sprite.position)
	_leave_mire(previous_cell, destination)
	_collect_item_on_entry(first)
	if destination == second:
		_collect_item_on_entry(second)
	_enter_mire(destination)
	dash_steps_left = DASH_RECHARGE_STEPS
	_advance_turn(true)
	return true


func _is_movement_key(key: InputEventKey) -> bool:
	return (
		KeyBindings.matches(key, "move_up")
		or KeyBindings.matches(key, "move_right")
		or KeyBindings.matches(key, "move_down")
		or KeyBindings.matches(key, "move_left")
	)


func _touches_goblin(cell: Vector2i) -> bool:
	for goblin in goblins:
		var delta := (goblin.cell - cell).abs()
		if delta.x + delta.y <= 1:
			return true
	return false


func _catch_player() -> void:
	caught = true
	_update_status()


func _create_catch_overlay() -> void:
	catch_overlay = Control.new()
	catch_overlay.name = "CatchOverlay"
	catch_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catch_overlay.z_index = 1000
	catch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(catch_overlay)
	var vignette := ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = preload("res://ui/catch_vignette.gdshader")
	vignette.material = material
	catch_overlay.add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.color = Color(0.05, 0.0, 0.02, 0.55)
	catch_overlay.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catch_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 18)
	center.add_child(rows)
	var title := Label.new()
	title.name = "DeathTitle"
	title.text = "ТЕБЯ ПОЙМАЛИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color("e04a4a"))
	title.add_theme_color_override("font_outline_color", Color("1a0508"))
	title.add_theme_constant_override("outline_size", 12)
	rows.add_child(title)
	var hint := Label.new()
	hint.text = "Гоблин утащил тебя обратно.  %s — попробовать снова" % OS.get_keycode_string(KeyBindings.key_for("restart"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 24)
	hint.add_theme_color_override("font_color", Color("f4dfbd"))
	rows.add_child(hint)
	catch_overlay.visible = false


func _try_interact() -> void:
	if active_hideout != null:
		_exit_hideout()
		return
	var target := player.cell + player.facing
	if turns <= mire_until_turn and (hideouts.has(target) or target in board.vents or player.cell in board.vents):
		_advance_turn(false)
		return
	if hideouts.has(target):
		_enter_hideout(hideouts[target])
	elif switches.has(target):
		switches[target].interact()
		_advance_turn(false)
	elif target in board.levers and _sequence_for(target) >= 0:
		_press_sequence(target)
	elif target in board.levers:
		_pull_lever(target)
	elif target in board.buttons:
		_toggle_doors(target)
	elif target in board.items or player.cell in board.items:
		if _collect_item(target if target in board.items else player.cell):
			_advance_turn(false)
	elif target in board.vents or player.cell in board.vents:
		_use_vent(target if target in board.vents else player.cell)
	elif target in board.npc_cells:
		_talk_to_npc_at(target)


var _sequence_progress := {}


func _sequence_for(button: Vector2i) -> int:
	for i in board.sequence_links.size():
		if button in board.sequence_links[i].get("levers", []):
			return i
	return -1


func _press_sequence(button: Vector2i) -> void:
	var index := _sequence_for(button)
	var link: Dictionary = board.sequence_links[index]
	var order: Array = link.get("levers", [])
	var done := int(_sequence_progress.get(index, 0))
	if done >= order.size():
		_advance_turn(false)
		return
	if order[done] == button:
		done += 1
		board.lit_buttons.append(button)
		board.pull_lever(button)
		GridFX.ring(board, GridBoard.center_of(button), Color(0.5, 1.0, 0.5), 16.0)
		if done == order.size():
			# Один набор рычагов может открывать несколько дверей.
			for other in board.sequence_links:
				if other.get("levers", []) != order:
					continue
				var chain := board.door_chain(other.get("door", Vector2i(-1, -1)))
				for cell in chain:
					if cell not in _latched_doors:
						_latched_doors.append(cell)
				board.set_door_state(chain, true)
			_show_logic_message("Щёлк-щёлк-щёлк. Где-то открылась дверь.")
	else:
		for b in order:
			board.lit_buttons.erase(b)
			board.pulled_levers.erase(b)
		done = 0
		GridFX.ring(board, GridBoard.center_of(button), Color(1.0, 0.35, 0.3), 16.0)
		_show_logic_message("Не тот порядок. Рычаги с лязгом вернулись назад.")
	_sequence_progress[index] = done
	board.queue_redraw()
	_advance_turn(false)


func _pull_lever(cell: Vector2i) -> void:
	if board.pull_lever(cell):
		GridFX.ring(board, GridBoard.center_of(cell), Color(1.0, 0.8, 0.4))
		GridFX.shake(camera, 2.0, 0.2)
		_show_logic_message("Щёлк. Где-то в глубине цирка сдвинулся механизм.")
	_advance_turn(false)


func _talk_to_npc() -> void:
	npc.interact(dialogue)


func _talk_to_npc_at(cell: Vector2i) -> void:
	var index := board.npc_cells.find(cell)
	if index < 0 or index >= npcs.size():
		return
	if index == 0:
		_talk_to_npc()
	else:
		npcs[index].interact(dialogue)


func _enter_mire(cell: Vector2i) -> void:
	if cell in board.mire:
		mire_until_turn = turns + 1


func _leave_mire(from_cell: Vector2i, to_cell: Vector2i) -> void:
	if from_cell != to_cell and board.collapse_trapdoor(from_cell):
		GridFX.dust(board, GridBoard.center_of(from_cell), 1.4)
		GridFX.shake(camera, 2.0, 0.15)
	if from_cell != to_cell and from_cell in board.mire:
		board.mark_mire_torn(from_cell)


func _collect_item_on_entry(cell: Vector2i) -> void:
	if cell in board.items:
		_collect_item(cell)


func _collect_item(cell: Vector2i) -> bool:
	_store_item(cell, "Пазл %d" % (inventory.size() + 1))
	return true


func _store_item(cell: Vector2i, item: String) -> void:
	board.items.erase(cell)
	inventory.append(item)
	GridFX.sparkle(board, GridBoard.center_of(cell), "+ " + item)
	board.queue_redraw()
	_update_inventory()
	_run_events("item_picked", cell)
	_run_logic("item_picked", cell)


func _run_events(trigger: String, source: Vector2i) -> void:
	for event in board.events.duplicate(true):
		if event.get("trigger", "") != trigger or event.get("source", Vector2i(-1, -1)) != source:
			continue
		var target: Vector2i = event.get("target", Vector2i(-1, -1))
		if event.get("action", "spawn_item") == "open_doors":
			var chain := board.door_chain(target)
			if not chain.is_empty():
				for cell in chain:
					if cell not in _latched_doors:
						_latched_doors.append(cell)
				board.set_door_state(chain, true)
				_run_events("door_opened", target)
				_run_logic("door_opened", target)
		elif target not in board.items and board.is_walkable(target):
			board.items.append(target)
		board.queue_redraw()


func _run_logic(trigger: String, source: Vector2i) -> void:
	if _logic_running or board.logic_scripts.is_empty():
		return
	_logic_running = true
	for script in board.logic_scripts:
		if str(script.get("trigger", "")) != trigger:
			continue
		var expected: Vector2i = script.get("source", Vector2i(-1, -1))
		if expected != Vector2i(-1, -1) and expected != source:
			continue
		_run_logic_blocks(script.get("blocks", []))
	_logic_running = false


func _run_logic_blocks(blocks: Array) -> void:
	var index := 0
	var guard := 0
	while index < blocks.size() and guard < 400:
		guard += 1
		var block: Dictionary = blocks[index]
		match str(block.get("type", "")):
			"action":
				_run_logic_action(block.get("action", {}))
				index += 1
			"if":
				if _logic_condition_met(block.get("condition", {})):
					index += 1
				else:
					index = _logic_find(blocks, index, ["else", "end"]) + 1
			"else":
				index = _logic_find(blocks, index, ["end"]) + 1
			"while":
				if _logic_condition_met(block.get("condition", {})):
					index += 1
				else:
					index = _logic_find(blocks, index, ["end"]) + 1
			"end":
				var opener := _logic_opener(blocks, index)
				if opener >= 0 and str(blocks[opener].get("type", "")) == "while":
					index = opener
				else:
					index += 1
			_:
				index += 1


## Finds the end/else that belongs to the block at `start`, skipping nested blocks.
func _logic_find(blocks: Array, start: int, wanted: Array) -> int:
	var depth := 0
	for index in range(start + 1, blocks.size()):
		var block_type := str(blocks[index].get("type", ""))
		if block_type in ["if", "while"]:
			depth += 1
		elif block_type == "end":
			if depth == 0:
				return index
			depth -= 1
		elif block_type == "else" and depth == 0 and "else" in wanted:
			return index
	return blocks.size()


func _logic_opener(blocks: Array, end_index: int) -> int:
	var depth := 0
	for index in range(end_index - 1, -1, -1):
		var block_type := str(blocks[index].get("type", ""))
		if block_type == "end":
			depth += 1
		elif block_type in ["if", "while"]:
			if depth == 0:
				return index
			depth -= 1
	return -1


func _logic_condition_met(condition: Dictionary) -> bool:
	match str(condition.get("kind", "flag")):
		"flag":
			return bool(logic_flags.get(str(condition.get("name", "")), false)) == bool(condition.get("value", true))
		"item":
			return str(condition.get("name", "")) in inventory
		"counter":
			var value := int(logic_counters.get(str(condition.get("name", "")), 0))
			var target := int(condition.get("value", 0))
			match str(condition.get("op", ">=")):
				">":
					return value > target
				"==":
					return value == target
				"<=":
					return value <= target
				"<":
					return value < target
				_:
					return value >= target
		"door":
			var cell: Vector2i = condition.get("cell", Vector2i(-1, -1))
			for door in board.door_chain(cell):
				if door in board.open_doors:
					return true
	return false


func _run_logic_action(action: Dictionary) -> void:
	match str(action.get("kind", "flag")):
		"flag":
			logic_flags[str(action.get("name", ""))] = bool(action.get("value", true))
		"item":
			var item := str(action.get("name", ""))
			if not item.is_empty() and item not in inventory:
				inventory.append(item)
				_update_inventory()
		"doors":
			var cell: Vector2i = action.get("cell", Vector2i(-1, -1))
			var chain := board.door_chain(cell)
			if not chain.is_empty():
				for door in chain:
					if door not in _latched_doors:
						_latched_doors.append(door)
				board.set_door_state(chain, true)
				board.queue_redraw()
		"message":
			_show_logic_message(str(action.get("text", "")))
		"counter":
			var counter := str(action.get("name", ""))
			logic_counters[counter] = int(logic_counters.get(counter, 0)) + int(action.get("delta", 1))


func _show_logic_message(text: String) -> void:
	if text.is_empty() or logic_message == null:
		return
	logic_message.text = text
	logic_message.modulate.a = 1.0
	logic_message.show()
	if _logic_message_tween != null and _logic_message_tween.is_valid():
		_logic_message_tween.kill()
	_logic_message_tween = create_tween()
	_logic_message_tween.tween_interval(2.6)
	_logic_message_tween.tween_property(logic_message, "modulate:a", 0.0, 0.4)
	_logic_message_tween.tween_callback(logic_message.hide)


func _use_vent(source: Vector2i) -> void:
	var destination := board.vent_destination(source, _portal_switch_states())
	if destination == Vector2i(-1, -1):
		return
	if dragon != null and destination in dragon.next_cells(board):
		return
	if _has_goblin(destination):
		return
	if not board.is_walkable(destination):
		return
	var facing := player.facing
	var previous_cell := player.cell
	GridFX.swirl(board, GridBoard.center_of(previous_cell))
	GridFX.swirl(board, GridBoard.center_of(destination))
	player.move_to(destination)
	_leave_mire(previous_cell, destination)
	player.face(facing)
	_collect_item_on_entry(destination)
	_enter_mire(destination)
	_advance_turn(true)


func _portal_switch_states() -> Dictionary:
	var states := {}
	for cell in board.switch_cells:
		if switches.has(cell):
			states[cell] = switches[cell].is_on
	return states


func _toggle_doors(button: Vector2i) -> void:
	board.animate_button(button)
	GridFX.ring(board, GridBoard.center_of(button), Color(0.6, 0.9, 1.0), 16.0)
	var chains: Array[Array] = []
	var seen: Array[Vector2i] = []
	for link in board.button_links:
		if link.get("button") == button:
			var target: Vector2i = link.get("door", Vector2i(-1, -1))
			if target not in seen:
				var chain := board.door_chain(target)
				if not chain.is_empty():
					chains.append(chain)
					seen.append_array(chain)
	if chains.is_empty():
		return
	for chain in chains:
		if chain[0] in _latched_doors:
			for cell in chain:
				if cell == player.cell or _has_goblin(cell) or cell in board.dragon_cells:
					return
	var opened_any := false
	for chain in chains:
		var cells: Array[Vector2i] = []
		cells.assign(chain)
		var opening := cells[0] not in _latched_doors
		for cell in cells:
			if opening and cell not in _latched_doors:
				_latched_doors.append(cell)
			elif not opening:
				_latched_doors.erase(cell)
		board.set_door_state(cells, opening)
		for door_cell in cells:
			GridFX.dust(board, GridBoard.center_of(door_cell), 1.2)
		opened_any = opened_any or opening
	_refresh_pressure_doors()
	if opened_any:
		_run_events("door_opened", button)
		_run_logic("door_opened", button)
	_advance_turn(false)


func _update_inventory() -> void:
	for child in inventory_icons.get_children():
		child.queue_free()
	inventory_icons.visible = not inventory.is_empty()
	for item in inventory:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(56, 56)
		slot.tooltip_text = item
		var frame := StyleBoxFlat.new()
		frame.bg_color = Color("1b0e13")
		frame.border_color = Color("b08a54")
		frame.set_border_width_all(2)
		frame.set_corner_radius_all(5)
		frame.set_content_margin_all(5)
		slot.add_theme_stylebox_override("panel", frame)
		var icon := TextureRect.new()
		# Как на карте: без своей текстуры предмет — вентиль.
		icon.texture = board.item_texture if board.item_texture != null else GridBoard.MechanismArt.VALVE_ITEM
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.add_child(icon)
		inventory_icons.add_child(slot)


func _enter_hideout(hideout: GridHideout) -> void:
	_hideout_exit = player.cell
	_hideout_exit_direction = player.cell - hideout.cell
	active_hideout = hideout
	hideout.set_occupied(true)
	player.move_to(hideout.cell)
	_step_sound_cell = hideout.cell
	if _sound != null:
		_sound.play_closet()
	player.hide()
	_advance_turn(false)


func _select_hideout_exit(direction: Vector2i) -> void:
	if active_hideout == null:
		return
	var candidate := active_hideout.cell + direction
	if not board.is_walkable(candidate):
		return
	_hideout_exit_direction = direction
	_hideout_exit = candidate
	_update_status()


func _exit_hideout() -> void:
	if not board.is_walkable(_hideout_exit):
		return
	if _has_goblin(_hideout_exit):
		return
	active_hideout.set_occupied(false)
	active_hideout = null
	player.move_to(_hideout_exit)
	_step_sound_cell = _hideout_exit
	if _sound != null:
		_sound.play_closet()
	_collect_item_on_entry(_hideout_exit)
	_enter_mire(_hideout_exit)
	player.show()
	_advance_turn(true)


func _has_goblin(cell: Vector2i) -> bool:
	for goblin in goblins:
		if goblin.cell == cell:
			return true
	return false


func _refresh_pressure_doors() -> void:
	var controlled: Array[Vector2i] = []
	var pressed: Array[Vector2i] = []
	for plate in board.plates:
		if (active_hideout == null and player.cell == plate) or _has_goblin(plate) or plate in board.crates or (dragon != null and plate in dragon.occupied):
			pressed.append(plate)
	board.pressed_plates = pressed
	for link in board.plate_links:
		var chain := board.door_chain(link.get("door", Vector2i(-1, -1)))
		for cell in chain:
			if cell not in controlled:
				controlled.append(cell)
	board.metronome_turn = turns
	if not board.metronome_links.is_empty():
		board.queue_redraw()
	for link in board.metronome_links:
		var period := maxi(1, int(link.get("period", 3)))
		var open := ((turns + int(link.get("offset", 0))) / period) % 2 == 0
		for cell in board.door_chain(link.get("door", Vector2i(-1, -1))):
			var one: Array[Vector2i] = [cell]
			if open or cell in _latched_doors:
				board.set_door_state(one, true)
			elif not ((active_hideout == null and player.cell == cell) or _has_goblin(cell)):
				board.set_door_state(one, false)
	for cell in controlled:
		var powered := cell in _latched_doors
		for link in board.plate_links:
			if link.get("plate", Vector2i(-1, -1)) in pressed and cell in board.door_chain(link.get("door", Vector2i(-1, -1))):
				powered = true
				break
		# Never close a door on an actor; retry when it moves away.
		if not powered and ((active_hideout == null and player.cell == cell) or _has_goblin(cell) or (dragon != null and cell in dragon.occupied)):
			powered = true
		var one: Array[Vector2i] = [cell]
		board.set_door_state(one, powered)


## Глубина: кто ниже на экране, тот впереди. Иначе голова соседа снизу
## рисуется поверх ног героя.
func _process(_delta: float) -> void:
	_sort_actor(player, 1)
	for goblin in goblins:
		_sort_actor(goblin, 0)
	for other in npcs:
		_sort_actor(other, 0)
	if npc != null:
		_sort_actor(npc, 0)
	for hideout in hideouts.values():
		_sort_actor(hideout, 0)


func _sort_actor(actor: Node2D, bias: int) -> void:
	if actor != null and is_instance_valid(actor):
		actor.z_index = 2 + int(floor(actor.global_position.y / GridBoard.TILE_SIZE)) * 2 + bias


func _advance_turn(player_moved := true) -> void:
	if player.cell != _step_sound_cell:
		_step_sound_cell = player.cell
		if _sound != null:
			_sound.play_step()
	var dragon_spawned := _try_spawn_dragon()
	_refresh_pressure_doors()
	turns += 1
	var player_facing := player.facing if player_moved else Vector2i.ZERO
	var occupied: Array[Vector2i] = []
	for goblin in goblins:
		occupied.append(goblin.cell)
	var player_hidden := active_hideout != null
	if dragon != null and not dragon_spawned:
		var previous_player_cell := player.cell
		dragon.take_turn(board, player, player_hidden, goblins)
		var chatter := dragon.get_node_or_null("Chatter")
		if chatter != null:
			chatter.on_step()
		if player.cell != previous_player_cell:
			_leave_mire(previous_player_cell, player.cell)
			_collect_item_on_entry(player.cell)
			if player.cell in board.mire:
				mire_until_turn = turns
	board.set_occupied_cells(occupied)
	for goblin in goblins:
		board.release_occupied_cell(goblin.cell)
		var previous_cell := goblin.cell
		# Герой замер рядом с гоблином, который уже стоял вплотную: гоблин
		# шагает на его клетку и ловит сразу, не дожидаясь отсчёта поимки.
		if (
			not player_hidden
			and player.cell == _last_player_cell
			and proximity_turns.has(goblin)
			and goblin.is_alerted()
		):
			goblin.face((player.cell - goblin.cell).sign())
			goblin.move_to(player.cell)
			caught = true
			board.occupy_cell(goblin.cell)
			continue
		goblin.take_turn(player.cell, board, player_moved, player_facing, player_hidden)
		if not player_hidden and goblin.cell == player.cell:
			goblin.move_to(previous_cell)
		board.occupy_cell(goblin.cell)
	board.set_occupied_cells([])
	_refresh_pressure_doors()
	for goblin in goblins:
		var delta := (goblin.cell - player.cell).abs()
		if not player_hidden and delta.x + delta.y <= 1:
			proximity_turns[goblin] = int(proximity_turns.get(goblin, 0)) + 1
			if proximity_turns[goblin] >= capture_turns:
				caught = true
		else:
			proximity_turns.erase(goblin)
	_last_player_cell = player.cell
	_run_logic("turn", player.cell)
	camera.follow(GridBoard.center_of(player.cell))
	if caught and not _caught_fx_played:
		_caught_fx_played = true
		GridFX.shake(camera, 7.0, 0.45)
		GridFX.ring(board, GridBoard.center_of(player.cell), Color(1.0, 0.3, 0.3), 30.0)
	_update_status()


func _try_spawn_dragon() -> bool:
	if not _dragon_spawn_pending or dragon != null:
		return false
	var origin := board.dragon_start if board.dragon_start != Vector2i(-1, -1) else board.dragon_spawn_point
	if origin == Vector2i(-1, -1):
		_dragon_spawn_pending = false
		return false
	# An authored D is an immediate spawn. F keeps the old hidden-spawn gate.
	if board.dragon_start == Vector2i(-1, -1) and not _dragon_start_hidden():
		return false
	dragon = GridDragon.new()
	add_child(dragon)
	dragon.set_route(board.dragon_route)
	dragon.place_at(origin, board)
	var chatter := DragonChatter.new()
	chatter.name = "Chatter"
	chatter.level_name = str(get("level_info").get("name", "")) if get("level_info") is Dictionary else ""
	dragon.add_child(chatter)
	_dragon_spawn_pending = false
	if _sound != null:
		_sound.play_dragon()
	return true


func _dragon_start_hidden() -> bool:
	var origin := board.dragon_start if board.dragon_start != Vector2i(-1, -1) else board.dragon_spawn_point
	if origin == Vector2i(-1, -1) or active_hideout != null:
		return true
	var delta := origin - player.cell
	var outside_view := maxi(absi(delta.x), absi(delta.y)) > 8
	return outside_view or not board.has_clear_sight(player.cell, origin)


func _update_hud_visibility() -> void:
	hud.visible = not dialogue.visible


func _update_status() -> void:
	var alerted := 0
	for goblin in goblins:
		if goblin.is_alerted():
			alerted += 1
	var state := "Гоблины настороже: %d/%d" % [alerted, goblins.size()]
	var danger := 0
	for count in proximity_turns.values():
		danger = maxi(danger, int(count))
	if danger > 0:
		state += " · Поимка: %d/%d" % [danger, capture_turns]
	if caught:
		state = "Тебя поймали! Нажми %s" % OS.get_keycode_string(KeyBindings.key_for("restart"))
	elif active_hideout != null:
		if _has_goblin(_hideout_exit):
			state = "Выход занят · направление — выбрать выход · %s — выйти" % OS.get_keycode_string(KeyBindings.key_for("interact"))
		else:
			state = "В укрытии · направление — выбрать выход · %s — выйти" % OS.get_keycode_string(KeyBindings.key_for("interact"))
	var dash_state := "готов" if dash_steps_left == 0 else "шагов: %d" % dash_steps_left
	if catch_overlay != null:
		catch_overlay.visible = caught
	status.text = "Ход %d  ·  Рывок: %s" % [turns, dash_state]
