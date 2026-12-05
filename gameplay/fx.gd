extends RefCounted
## Small, self-cleaning visual effects. Every helper spawns nodes under `parent`
## (normally the Board, so effects live in world space) and frees them itself,
## so gameplay code can fire-and-forget without touching turn logic.

const DUST_COLOR := Color(0.86, 0.78, 0.66, 0.75)
const SPARK_COLOR := Color(1.0, 0.86, 0.36)


static func _particles(parent: Node, at: Vector2, amount: int, color: Color, lifetime: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = at
	p.z_index = 500
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = amount
	p.lifetime = lifetime
	p.color = color
	var fade := Gradient.new()
	fade.set_color(0, color)
	fade.set_color(1, Color(color, 0.0))
	p.color_ramp = fade
	parent.add_child(p)
	p.emitting = true
	parent.get_tree().create_timer(lifetime + 0.2).timeout.connect(p.queue_free)
	return p


## Soft puff of dust at the feet of something that just moved.
static func dust(parent: Node, at: Vector2, strength := 1.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _particles(parent, at + Vector2(0, 10), int(6 * strength) + 2, DUST_COLOR, 0.45)
	p.direction = Vector2.UP
	p.spread = 80.0
	p.gravity = Vector2(0, 40)
	p.initial_velocity_min = 12.0 * strength
	p.initial_velocity_max = 30.0 * strength
	p.scale_amount_min = 2.0
	p.scale_amount_max = 5.0 * strength


## Golden sparkle burst plus a floating caption (item pickups, rewards).
static func sparkle(parent: Node, at: Vector2, caption := "") -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _particles(parent, at, 18, SPARK_COLOR, 0.7)
	p.spread = 180.0
	p.gravity = Vector2(0, 60)
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 90.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 3.5
	if not caption.is_empty():
		float_text(parent, at + Vector2(0, -18), caption, SPARK_COLOR)


static func float_text(parent: Node, at: Vector2, text: String, color := Color.WHITE) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var label := Label.new()
	label.text = text
	label.z_index = 510
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.1))
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", 11)
	label.position = at - Vector2(40, 8)
	label.size = Vector2(80, 16)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 22, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, 0.9).set_delay(0.35)
	tween.chain().tween_callback(label.queue_free)


## Tiny cyan spark above the hero: the dash is charged again.
static func ready_spark(parent: Node, at: Vector2) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var p := _particles(parent, at, 10, Color(0.55, 0.95, 1.0), 0.45)
	p.spread = 180.0
	p.gravity = Vector2(0, -20)
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 50.0
	p.scale_amount_min = 1.5
	p.scale_amount_max = 2.5
	ring(parent, at, Color(0.55, 0.95, 1.0), 10.0)


## Expanding ring (levers, buttons, mechanisms).
static func ring(parent: Node, at: Vector2, color := Color(0.6, 0.9, 1.0), radius := 22.0) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var node := _Ring.new()
	node.position = at
	node.color = color
	node.max_radius = radius
	node.z_index = 500
	parent.add_child(node)


## Swirl used for vents/portals: a ring plus a spiral of particles.
static func swirl(parent: Node, at: Vector2) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	ring(parent, at, Color(0.7, 0.5, 1.0), 18.0)
	var p := _particles(parent, at, 14, Color(0.75, 0.6, 1.0, 0.9), 0.5)
	p.spread = 180.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 25.0
	p.orbit_velocity_min = 0.6
	p.orbit_velocity_max = 1.2
	p.scale_amount_min = 2.0
	p.scale_amount_max = 3.0


## Short afterimage of a sprite-bearing node (dash trail).
static func afterimage(parent: Node, source: CanvasItem, from: Vector2) -> void:
	if parent == null or source == null or not parent.is_inside_tree():
		return
	var ghost := source.duplicate(0) as CanvasItem
	if ghost == null:
		return
	ghost.set_script(null)
	ghost.position = from
	ghost.modulate = Color(0.7, 0.85, 1.0, 0.55)
	ghost.z_index = source.z_index - 1
	parent.add_child(ghost)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, 0.3)
	tween.tween_callback(ghost.queue_free)


## Camera shake through Camera2D.offset; restores the original offset.
static func shake(camera: Camera2D, strength := 6.0, duration := 0.35) -> void:
	if camera == null or not camera.is_inside_tree():
		return
	var base := Vector2.ZERO
	var tween := camera.create_tween()
	var steps := 8
	for i in steps:
		var falloff := 1.0 - float(i) / steps
		var jitter := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * falloff
		tween.tween_property(camera, "offset", base + jitter, duration / steps)
	tween.tween_property(camera, "offset", base, 0.05)


class _Ring extends Node2D:
	var color := Color.WHITE
	var max_radius := 22.0
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta / 0.45
		if t >= 1.0:
			queue_free()
			return
		queue_redraw()

	func _draw() -> void:
		var eased := 1.0 - pow(1.0 - t, 3.0)
		draw_arc(Vector2.ZERO, 4.0 + max_radius * eased, 0, TAU, 32, Color(color, 1.0 - t), 2.5 * (1.0 - t) + 0.5)
