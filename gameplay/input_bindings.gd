extends Node

const PATH := "user://circus_dnd_settings.cfg"
const DEFAULTS := {
	"move_up": KEY_W,
	"move_down": KEY_S,
	"move_left": KEY_A,
	"move_right": KEY_D,
	"interact": KEY_E,
	"wait": KEY_SPACE,
	"restart": KEY_R,
	"toggle_speed": KEY_F,
}
const SMOOTH_MOVE_SECONDS := 0.24

static var _keys: Dictionary = {}
static var fast_mode := false


static func refresh() -> void:
	_keys = DEFAULTS.duplicate()
	fast_mode = false
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	for action in DEFAULTS:
		if config.has_section_key("keys", action):
			_keys[action] = int(config.get_value("keys", action))
	fast_mode = bool(config.get_value("gameplay", "fast_mode", false))


static func key_for(action: String) -> int:
	if _keys.is_empty():
		refresh()
	return int(_keys.get(action, DEFAULTS.get(action, KEY_NONE)))


static func matches(event: InputEventKey, action: String) -> bool:
	var arrows := {"move_up": KEY_UP, "move_down": KEY_DOWN, "move_left": KEY_LEFT, "move_right": KEY_RIGHT}
	return event.physical_keycode == key_for(action) or (arrows.has(action) and event.physical_keycode == arrows[action])


static func set_key(action: String, keycode: int) -> void:
	if action not in DEFAULTS:
		return
	_keys[action] = keycode
	var config := ConfigFile.new()
	config.load(PATH)
	for name in DEFAULTS:
		config.set_value("keys", name, key_for(name))
	config.set_value("gameplay", "fast_mode", fast_mode)
	config.save(PATH)


static func set_fast_mode(enabled: bool) -> void:
	fast_mode = enabled
	var config := ConfigFile.new()
	config.load(PATH)
	for action in DEFAULTS:
		config.set_value("keys", action, key_for(action))
	config.set_value("gameplay", "fast_mode", fast_mode)
	config.save(PATH)


static func toggle_fast_mode() -> bool:
	set_fast_mode(not fast_mode)
	return fast_mode


static func move_duration() -> float:
	return 0.0 if fast_mode else SMOOTH_MOVE_SECONDS
