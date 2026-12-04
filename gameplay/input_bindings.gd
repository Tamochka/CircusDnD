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
}

static var _keys: Dictionary = {}


static func refresh() -> void:
	_keys = DEFAULTS.duplicate()
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	for action in DEFAULTS:
		if config.has_section_key("keys", action):
			_keys[action] = int(config.get_value("keys", action))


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
	config.save(PATH)
