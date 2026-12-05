extends Node2D

const KeyBindings = preload("res://gameplay/input_bindings.gd")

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
var proximity_turns: Dictionary = {}
var catch_overlay: Control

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

var npcs: Array[DialogueNPC] = []


var _step_sound_cell := Vector2i.ZERO


func _ready() -> void:
	KeyBindings.refresh()
	Sound.play_for_scene(scene_file_path)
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
		for route in board.goblin_routes:
			if route.get("start") == board.goblin_starts[index]:
				goblins[index].patrol_route.assign(route.get("points", []))
				break
		goblins[index].place_at(board.goblin_starts[index])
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
		"%s/%s/%s/%s — шаг   Shift + направление — рывок   %s — действие   %s — ждать   %s — заново   %s — темп"
		% [
			OS.get_keycode_string(KeyBindings.key_for("move_up")),
			OS.get_keycode_string(KeyBindings.key_for("move_left")),
			OS.get_keycode_string(KeyBindings.key_for("move_down")),
			OS.get_keycode_string(KeyBindings.key_for("move_right")),
			OS.get_keycode_string(KeyBindings.key_for("interact")),
			OS.get_keycode_string(KeyBindings.key_for("wait")),
			OS.get_keycode_string(KeyBindings.key_for("restart")),
			OS.get_keycode_string(KeyBindings.key_for("toggle_speed")),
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
	npc.speaker_id = profile.id
	npc.display_name = profile.name
	var chibi := npc.get_node_or_null("Chibi") as Sprite2D
	if chibi != null:
		chibi.texture = load(profile.texture)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key.pressed or dialogue.visible:
		return
	if key.echo and not _is_movement_key(key):
		return
	if KeyBindings.matches(key, "restart"):
		get_tree().reload_current_scene()
		return
	if KeyBindings.matches(key, "toggle_speed"):
		KeyBindings.toggle_fast_mode()
		_update_status()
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
	if dragon != null and next_cell in dragon.next_cells(board):
		_advance_turn(false)
		return
	if board.is_walkable(next_cell) and not _has_goblin(next_cell):
		var previous_cell := player.cell
		player.move_to(next_cell)
		_leave_mire(previous_cell, next_cell)
		_collect_item_on_entry(next_cell)
		_enter_mire(next_cell)
		dash_steps_left = maxi(0, dash_steps_left - 1)
		_advance_turn(true)
	else:
		_advance_turn(false)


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
	player.move_to(destination)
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
	catch_overlay.z_index = 100
	catch_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(catch_overlay)
	var vignette := ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = preload("res://ui/catch_vignette.gdshader")
	vignette.material = material
	catch_overlay.add_child(vignette)
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
	elif target in board.buttons:
		_toggle_doors(target)
	elif target in board.items or player.cell in board.items:
		if _collect_item(target if target in board.items else player.cell):
			_advance_turn(false)
	elif target in board.vents or player.cell in board.vents:
		_use_vent(target if target in board.vents else player.cell)
	elif target in board.npc_cells:
		_talk_to_npc_at(target)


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
	board.queue_redraw()
	_update_inventory()
	_run_events("item_picked", cell)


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
		elif target not in board.items and board.is_walkable(target):
			board.items.append(target)
		board.queue_redraw()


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
		opened_any = opened_any or opening
	_refresh_pressure_doors()
	if opened_any:
		_run_events("door_opened", button)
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
		icon.texture = board.item_texture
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
	Sound.play_closet()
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
	Sound.play_closet()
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
		if (active_hideout == null and player.cell == plate) or _has_goblin(plate) or (dragon != null and plate in dragon.occupied):
			pressed.append(plate)
	board.pressed_plates = pressed
	for link in board.plate_links:
		var chain := board.door_chain(link.get("door", Vector2i(-1, -1)))
		for cell in chain:
			if cell not in controlled:
				controlled.append(cell)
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


func _advance_turn(player_moved := true) -> void:
	if player_moved and player.cell != _step_sound_cell:
		Sound.play_step()
	_step_sound_cell = player.cell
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
		if player.cell != previous_player_cell:
			_leave_mire(previous_player_cell, player.cell)
			_collect_item_on_entry(player.cell)
			if player.cell in board.mire:
				mire_until_turn = turns
	for goblin in goblins:
		occupied.erase(goblin.cell)
		board.set_occupied_cells(occupied)
		var previous_cell := goblin.cell
		goblin.take_turn(player.cell, board, player_moved, player_facing, player_hidden)
		if not player_hidden and goblin.cell == player.cell:
			goblin.move_to(previous_cell)
		occupied.append(goblin.cell)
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
	camera.follow(player.position)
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
	_dragon_spawn_pending = false
	Sound.play_dragon()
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
