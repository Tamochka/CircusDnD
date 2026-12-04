class_name PortalRouter
extends RefCounted

const INVALID_CELL := Vector2i(-1, -1)


## Returns destinations in database order. The first entry is the default route.
static func destinations(source: Vector2i, links: Array[Dictionary]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for link in links:
		var first: Vector2i = link.get("first", INVALID_CELL)
		var second: Vector2i = link.get("second", INVALID_CELL)
		if source == first and second not in result:
			result.append(second)
		elif source == second and first not in result:
			result.append(first)
	return result


## A switch only changes the route for the portal it is linked to. Portals with
## zero or one destination always behave as ordinary portals, regardless of
## switch state. With two destinations, off selects the first database entry;
## on selects the second.
static func destination(
	source: Vector2i,
	links: Array[Dictionary],
	switch_links: Array[Dictionary],
	switch_states: Dictionary,
) -> Vector2i:
	var options := destinations(source, links)
	if options.is_empty():
		return INVALID_CELL
	if options.size() == 1:
		return options[0]
	var switch_cell := switch_for(source, switch_links)
	var switched := switch_cell != INVALID_CELL and bool(switch_states.get(switch_cell, false))
	return options[1] if switched else options[0]


static func switch_for(source: Vector2i, switch_links: Array[Dictionary]) -> Vector2i:
	for link in switch_links:
		if link.get("portal", INVALID_CELL) == source:
			return link.get("switch", INVALID_CELL)
	return INVALID_CELL
