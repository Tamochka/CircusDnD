class_name StealthBot
extends RefCounted
## Простой «осторожный игрок» для оценки уровней с живыми гоблинами.
## Идёт кратчайшим путём, не наступает туда, где его увидят; если опасно —
## прячется в соседний шкаф и пережидает, иначе отступает или стоит.
## Это оценка проходимости, а не доказательство: люди играют и лучше, и хуже.

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var level: Node
var board: GridBoard


func _init(target: Node) -> void:
	level = target
	board = level.board


## Идёт к клетке goal. Возвращает false, если пойман или кончились ходы.
func go_to(goal: Vector2i, budget := 400) -> bool:
	var used := 0
	while used < budget:
		if level.caught:
			return false
		if level.player.cell == goal:
			return true
		used += 1
		if level.active_hideout != null:
			if _safe_to_leave():
				level._try_interact()
				if level.active_hideout != null:
					level._advance_turn(false)
			else:
				level._advance_turn(false)
			continue
		var threat := _threat_distance(level.player.cell)
		if threat <= 6:
			# Гоблин близко: к ближайшему шкафу, если успеваем, иначе прочь.
			var hide := _nearest_hideout_step(threat)
			if hide != Vector2i(-1, -1):
				if hide == level.player.cell:
					var cabinet := _adjacent_hideout()
					if level.player.facing != cabinet - level.player.cell:
						level._try_move(cabinet - level.player.cell)
					level._try_interact()
				else:
					level._try_move(hide - level.player.cell)
				continue
			var away := _flee_step()
			if away != Vector2i(-1, -1):
				level._try_move(away - level.player.cell)
			else:
				level._advance_turn(false)
			continue
		var path := _path(level.player.cell, goal)
		if path.size() < 2:
			level._advance_turn(false)
			continue
		var next: Vector2i = path[1]
		if _danger(next):
			level._advance_turn(false)
		else:
			level._try_move(next - level.player.cell)
	return false


func _danger(cell: Vector2i) -> bool:
	for goblin in level.goblins:
		var delta: Vector2i = (goblin.cell - cell).abs()
		if delta.x + delta.y <= 2:
			return true
		if goblin.sees(cell, board):
			return true
		# Куда гоблин шагнёт следующим — оттуда тоже посмотрит.
		if goblin.next_patrol_cell != goblin.cell:
			var ahead: Vector2i = (goblin.next_patrol_cell - cell).abs()
			if ahead.x + ahead.y <= 2:
				return true
	return false


func _safe_to_leave() -> bool:
	for goblin in level.goblins:
		if goblin.is_alerted():
			return false
	return _threat_distance(level.player.cell) >= 7


## Путевое расстояние до ближайшего гоблина (без учёта занятости клеток).
## Считаются только гоблины, которые идут к нам или подняли тревогу:
## стоящий на посту сторож опасен лишь взглядом (см. _danger).
func _threat_distance(from: Vector2i) -> int:
	var best := 999
	var dist := _distances(from)
	for goblin in level.goblins:
		if not dist.has(goblin.cell):
			continue
		var approaching: bool = goblin.is_alerted()
		if goblin.next_patrol_cell != goblin.cell and dist.has(goblin.next_patrol_cell):
			approaching = approaching or dist[goblin.next_patrol_cell] < dist[goblin.cell]
		if approaching:
			best = mini(best, dist[goblin.cell])
	return best


func _distances(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for d in DIRS:
			var next: Vector2i = cell + d
			if dist.has(next) or not board.is_walkable(next):
				continue
			dist[next] = dist[cell] + 1
			queue.append(next)
	return dist


## Следующая клетка к ближайшему свободному шкафу, если дойдём раньше гоблина.
func _nearest_hideout_step(threat: int) -> Vector2i:
	if _adjacent_hideout() != Vector2i(-1, -1):
		return level.player.cell
	var dist := _distances(level.player.cell)
	var best_cell := Vector2i(-1, -1)
	var best := 999
	for cabinet in level.hideouts:
		for d in DIRS:
			var front: Vector2i = cabinet + d
			if dist.has(front) and dist[front] < best and dist[front] + 2 < threat:
				best = dist[front]
				best_cell = front
	if best_cell == Vector2i(-1, -1):
		return best_cell
	var path := _path(level.player.cell, best_cell)
	return path[1] if path.size() >= 2 else Vector2i(-1, -1)


func _flee_step() -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_score := _threat_distance(level.player.cell)
	for d in DIRS:
		var cell: Vector2i = level.player.cell + d
		if not board.is_walkable(cell) or level._has_goblin(cell):
			continue
		var score := _threat_distance(cell)
		if score > best_score:
			best_score = score
			best = cell
	return best


func _adjacent_hideout() -> Vector2i:
	for d in DIRS:
		var cell: Vector2i = level.player.cell + d
		if level.hideouts.has(cell) and not level._has_goblin(level.player.cell):
			return cell
	return Vector2i(-1, -1)


func _path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var parent := {from: from}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if cell == to:
			break
		for d in DIRS:
			var next: Vector2i = cell + d
			if parent.has(next) or not board.is_walkable(next) or level._has_goblin(next):
				continue
			parent[next] = cell
			queue.append(next)
	var path: Array[Vector2i] = []
	if not parent.has(to):
		return path
	var cursor := to
	while cursor != from:
		path.push_front(cursor)
		cursor = parent[cursor]
	path.push_front(from)
	return path
