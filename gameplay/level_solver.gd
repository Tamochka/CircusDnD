class_name LevelSolver
extends RefCounted
## Точный решатель уровня без гоблинов и дракона: BFS по состояниям
## (клетка, взгляд, перезарядка рывка, застревание в паутине, кнопочные двери,
## переключатели). Повторяет правила playground.gd: каждое действие — один ход,
## выход засчитывается нажатием действия на клетке E или лицом к ней (без хода).
## Гоблины не моделируются, поэтому для уровней с ними результат — нижняя граница.

const DASH_RECHARGE := 5
const MAX_STATES := 3000000
const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const DIR_NAMES := ["↑", "→", "↓", "←"]

var board: GridBoard
var chains: Array = []  # Array of Array[Vector2i]: цепочки дверей под кнопками.
var button_chains := {}  # кнопка -> Array[int] индексов цепочек
var plate_doors := {}  # клетка двери -> Array[Vector2i] плит
var free_doors := {}  # двери-метрономы: считаются открытыми
var door_chain_index := {}  # клетка двери -> индекс кнопочной цепочки
var switches: Array[Vector2i] = []
## Клетки, которые видит (обзор 3, сторож крутится — во все стороны) или слышит
## (путь ≤ 2) неподвижный сторож. Решатель туда не ступает.
var danger := {}


func _init(target: GridBoard) -> void:
	board = target
	switches = board.switch_cells.duplicate()
	for route in board.goblin_routes:
		var points: Array = route.get("points", [])
		if points.size() != 1:
			continue
		var post: Vector2i = points[0]
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var cell := post + Vector2i(dx, dy)
				if not board.bounds.has_point(cell):
					continue
				if board.has_clear_sight(post, cell) or (absi(dx) + absi(dy) <= 2 and board.path_length(post, cell) <= 2):
					danger[cell] = true
	# Рычаги по порядку: для решателя — как кнопка последнего рычага
	# (остальные проверяются на достижимость не строго). Метроном — ждём такт.
	var links: Array = board.button_links.duplicate()
	for link in board.sequence_links:
		var order: Array = link.get("levers", [])
		if not order.is_empty():
			links.append({"button": order.back(), "door": link.get("door")})
	for link in board.metronome_links:
		for cell in board.door_chain(link.get("door", Vector2i(-1, -1))):
			free_doors[cell] = true
	for link in links:
		var button: Vector2i = link.get("button", Vector2i(-1, -1))
		var chain := board.door_chain(link.get("door", Vector2i(-1, -1)))
		if chain.is_empty():
			continue
		var index := -1
		for i in chains.size():
			if chain[0] in chains[i]:
				index = i
		if index < 0:
			index = chains.size()
			chains.append(chain)
			for cell in chain:
				door_chain_index[cell] = index
		var list: Array = button_chains.get(button, [])
		if index not in list:
			list.append(index)
		button_chains[button] = list
	for link in board.plate_links:
		for cell in board.door_chain(link.get("door", Vector2i(-1, -1))):
			var plates: Array = plate_doors.get(cell, [])
			plates.append(link.get("plate"))
			plate_doors[cell] = plates


## Возвращает {"solved": bool, "turns": int, "actions": PackedStringArray, "states": int}.
## goal: клетка, к которой надо прийти (по умолчанию выход); для рычагов —
## клетка рычага: цель — стоять рядом и дёрнуть (+1 ход).
## reach: цель — встать на клетку goal (подобрать предмет), а не дёрнуть её.
func solve(goal := Vector2i(-1, -1), start_latched := 0, from_cell := Vector2i(-1, -1), reach := false) -> Dictionary:
	var lever_goal := goal != Vector2i(-1, -1) and not reach
	if goal == Vector2i(-1, -1):
		goal = board.exit_cell
	if reach:
		lever_goal = false
	var origin := board.player_start if from_cell == Vector2i(-1, -1) else from_cell
	var start := _pack(origin, 2, 0, 0, start_latched, 0)
	var parent := {start: -1}
	var label := {start: ""}
	var queue: Array[int] = [start]
	var head := 0
	while head < queue.size():
		var state: int = queue[head]
		head += 1
		var s := _unpack(state)
		if _is_goal(s, goal, lever_goal):
			var actions := PackedStringArray()
			var cells: Array[Vector2i] = []
			var cursor := state
			while parent[cursor] != -1:
				actions.append(label[cursor])
				cells.append(_unpack(cursor).cell)
				cursor = parent[cursor]
			actions.reverse()
			cells.append(origin)
			cells.reverse()
			var turns := actions.size()
			if lever_goal:
				turns += 1
				actions.append("дёрнуть")
			return {"solved": true, "turns": turns, "actions": actions, "cells": cells, "states": parent.size()}
		if parent.size() > MAX_STATES:
			break
		for step in _successors(s):
			var key: int = step[0]
			if parent.has(key):
				continue
			parent[key] = state
			label[key] = step[1]
			queue.append(key)
	return {"solved": false, "turns": -1, "actions": PackedStringArray(), "cells": [], "states": parent.size()}


func _is_goal(s: Dictionary, goal: Vector2i, lever_goal: bool) -> bool:
	var facing_cell: Vector2i = s.cell + DIRS[s.facing]
	if lever_goal:
		# Дёрнуть можно и застряв в паутине.
		return facing_cell == goal
	return s.cell == goal or (goal == board.exit_cell and facing_cell == goal)


func _door_open(cell: Vector2i, player: Vector2i, latched: int) -> bool:
	if free_doors.has(cell):
		return true
	if door_chain_index.has(cell) and latched & (1 << int(door_chain_index[cell])):
		return true
	if cell == player:
		return true
	for plate in plate_doors.get(cell, []):
		if plate == player:
			return true
	return false


## Можно ли закончить ход на клетке: проходима и не под взглядом сторожа.
## Над опасной клеткой рывок пролетает — сторож замечает только место остановки.
func _standable(cell: Vector2i, player: Vector2i, latched: int) -> bool:
	return not danger.has(cell) and _walkable(cell, player, latched)


func _walkable(cell: Vector2i, player: Vector2i, latched: int) -> bool:
	if not board.bounds.has_point(cell):
		return false
	if cell in board.doors:
		return _door_open(cell, player, latched)
	var tile := board._rows[cell.y][cell.x]
	return tile not in ["#", "H", "S", "N", "B", "L", "O"]


func _successors(s: Dictionary) -> Array:
	var result := []
	var cell: Vector2i = s.cell
	var stuck: bool = s.stuck
	var cd: int = s.cd
	var latched: int = s.latched
	var sw: int = s.switches
	for d in 4:
		var dir := DIRS[d]
		if stuck:
			result.append([_pack(cell, d, cd, 0, latched, sw), "ждать" + DIR_NAMES[d]])
			continue
		var next := cell + dir
		# Рывок.
		if cd == 0 and _walkable(next, cell, latched):
			var dest := next
			var ok := true
			if next not in board.mire:
				dest = next + dir
				ok = _standable(dest, cell, latched)
			else:
				ok = not danger.has(next)
			if ok:
				result.append([_pack(dest, d, DASH_RECHARGE, 1 if dest in board.mire else 0, latched, sw), "рывок" + DIR_NAMES[d]])
		if _standable(next, cell, latched):
			result.append([_pack(next, d, maxi(0, cd - 1), 1 if next in board.mire else 0, latched, sw), DIR_NAMES[d]])
		else:
			result.append([_pack(cell, d, cd, 0, latched, sw), "лицом" + DIR_NAMES[d]])
	# Действие: порядок как в _try_interact.
	var target: Vector2i = cell + DIRS[s.facing]
	if target in switches:
		var bit := 1 << switches.find(target)
		result.append([_pack(cell, s.facing, cd, 0, latched, sw ^ bit), "щёлк"])
	elif button_chains.has(target):
		var new_latched := latched
		var blocked := false
		for index in button_chains[target]:
			var bit := 1 << int(index)
			if latched & bit and cell in chains[index]:
				blocked = true
			new_latched ^= bit
		if not blocked:
			result.append([_pack(cell, s.facing, cd, 0, new_latched, sw), "кнопка"])
	elif not stuck and (target in board.vents or cell in board.vents):
		var source := target if target in board.vents else cell
		var states := {}
		for i in switches.size():
			states[switches[i]] = bool(sw & (1 << i))
		var dest := PortalRouter.destination(source, board.vent_links, board.portal_switch_links, states)
		if dest != PortalRouter.INVALID_CELL and _standable(dest, cell, latched):
			result.append([_pack(dest, s.facing, cd, 1 if dest in board.mire else 0, latched, sw), "портал"])
	return result


func _pack(cell: Vector2i, facing: int, cd: int, stuck: int, latched: int, sw: int) -> int:
	return cell.x | (cell.y << 8) | (facing << 16) | (cd << 18) | (stuck << 21) | (sw << 22) | (latched << 38)


func _unpack(key: int) -> Dictionary:
	return {
		"cell": Vector2i(key & 0xff, (key >> 8) & 0xff),
		"facing": (key >> 16) & 3,
		"cd": (key >> 18) & 7,
		"stuck": bool((key >> 21) & 1),
		"switches": (key >> 22) & 0xffff,
		"latched": key >> 38,
	}
