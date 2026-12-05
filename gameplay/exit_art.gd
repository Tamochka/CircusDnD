extends RefCounted
## Оба кадра привязаны к верхней точке арки и нижней кромке порога.

const CLOSED := preload("res://assets/world/props/exit_closed.png")
const OPEN := preload("res://assets/world/props/exit_open.png")
const FRAME := Rect2(43, 9, 170, 204)


static func draw(canvas: CanvasItem, tile: Rect2, open: bool) -> void:
	var width := tile.size.y * FRAME.size.x / FRAME.size.y
	var dest := Rect2(tile.position + Vector2((tile.size.x - width) * 0.5, 0), Vector2(width, tile.size.y))
	canvas.draw_texture_rect_region(OPEN if open else CLOSED, dest, FRAME)
