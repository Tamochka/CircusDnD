extends Camera2D

@export var dead_zone_cells := Vector2(6, 4)

var _map_size: Vector2


func _ready() -> void:
	get_viewport().size_changed.connect(_fit_map_after_resize)


func start_at(target: Vector2, map_size: Vector2) -> void:
	_map_size = map_size
	position = _clamp_to_map(target)
	reset_smoothing()


func follow(target: Vector2) -> void:
	var half_zone := dead_zone_cells * GridBoard.TILE_SIZE / 2.0
	var offset := target - position
	position = _clamp_to_map(position + offset - offset.clamp(-half_zone, half_zone))


func _clamp_to_map(target: Vector2) -> Vector2:
	var half_view := get_viewport_rect().size / zoom / 2.0
	var low := half_view.min(_map_size / 2.0)
	return target.clamp(low, _map_size - low)


func _fit_map_after_resize() -> void:
	if _map_size != Vector2.ZERO:
		position = _clamp_to_map(position)
		reset_smoothing()
