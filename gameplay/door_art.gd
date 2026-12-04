extends RefCounted

# X is the original door tile. Numbered tiles pin the artwork in saved layouts.
const RANDOM := "X"
const NAMES := {"1": "С запиской", "2": "Двустворчатая", "3": "С тканью"}
const CLOSED := {
	"1": preload("res://assets/world/doors/note_closed.png"),
	"2": preload("res://assets/world/doors/double_closed.png"),
	"3": preload("res://assets/world/doors/cloth_closed.png"),
}
const OPEN := {
	"1": preload("res://assets/world/doors/note_open.png"),
	"2": preload("res://assets/world/doors/double_open.png"),
	"3": preload("res://assets/world/doors/cloth_open.png"),
}


static func is_door(symbol: String) -> bool:
	return symbol == RANDOM or CLOSED.has(symbol)
