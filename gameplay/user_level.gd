extends "res://gameplay/playground.gd"

const UserMaps = preload("res://gameplay/user_maps.gd")
@export var user_map_path := ""

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not dialogue.visible:
		if event.physical_keycode == KEY_ESCAPE:
			get_tree().change_scene_to_file("res://ui/main_menu.tscn")
			return
		if KeyBindings.matches(event, "restart"):
			var scene := UserMaps.playable(user_map_path)
			if scene != null:
				get_tree().change_scene_to_packed(scene)
			return
	super(event)
