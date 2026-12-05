extends Camera2D

const KeyBindings = preload("res://gameplay/input_bindings.gd")

## Tighter dead zone keeps the same look-ahead (~4 cells vertically) at the
## closer zoom, so threats ahead stay on screen.
@export var dead_zone_cells := Vector2(4, 2)
const ZOOM := 2.9
@export_range(0.05, 1.0, 0.01) var pan_duration := 0.26

var _map_size: Vector2
var _destination: Vector2
var _pan: Tween


func _ready() -> void:
	zoom = Vector2(ZOOM, ZOOM)
	get_viewport().size_changed.connect(_fit_map_after_resize)


func start_at(target: Vector2, map_size: Vector2) -> void:
	_map_size = map_size
	_snap_to(_clamp_to_map(target))


func follow(target: Vector2) -> void:
	var half_zone := dead_zone_cells * GridBoard.TILE_SIZE / 2.0
	var inset := (half_zone - Vector2.ONE * GridBoard.TILE_SIZE).max(Vector2.ZERO)
	var offset := target - _destination
	var next_center := _destination
	# Insert the player one tile inside the opposite edge of the new dead zone.
	if absf(offset.x) > half_zone.x:
		next_center.x = target.x + signf(offset.x) * inset.x
	if absf(offset.y) > half_zone.y:
		next_center.y = target.y + signf(offset.y) * inset.y
	next_center = _clamp_to_map(next_center)
	if next_center.is_equal_approx(_destination):
		return
	if _pan != null:
		_pan.kill()
	_destination = next_center
	if KeyBindings.fast_mode:
		position = _destination
		_pan = null
		return
	_pan = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pan.tween_property(self, "position", _destination, pan_duration)


func _clamp_to_map(target: Vector2) -> Vector2:
	var half_view := get_viewport_rect().size / zoom / 2.0
	var low := half_view.min(_map_size / 2.0)
	return target.clamp(low, _map_size - low)


func _fit_map_after_resize() -> void:
	if _map_size != Vector2.ZERO:
		_snap_to(_clamp_to_map(_destination))


func _snap_to(target: Vector2) -> void:
	if _pan != null:
		_pan.kill()
		_pan = null
	_destination = target
	position = target
