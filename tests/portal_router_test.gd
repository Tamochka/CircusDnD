extends SceneTree

const PortalRouter = preload("res://gameplay/portal_router.gd")
const UserMaps = preload("res://gameplay/user_maps.gd")

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var a := Vector2i(7, 1)
	var b := Vector2i(1, 3)
	var c := Vector2i(5, 3)
	var switch_cell := Vector2i(7, 3)
	var links: Array[Dictionary] = [
		{"first": a, "second": b},
		{"first": a, "second": c},
	]
	var switch_links: Array[Dictionary] = [{"portal": a, "switch": switch_cell}]

	check(PortalRouter.destination(a, links, switch_links, {switch_cell: false}) == b, "off selects first endpoint")
	check(PortalRouter.destination(a, links, switch_links, {switch_cell: true}) == c, "on selects second endpoint")
	check(PortalRouter.destination(b, links, switch_links, {switch_cell: true}) == a, "single endpoint ignores switch state")
	check(PortalRouter.destination(b, links, [{"portal": b, "switch": switch_cell}], {switch_cell: true}) == a, "switch on a single endpoint remains inert")
	check(PortalRouter.destination(c, links, switch_links, {switch_cell: false}) == a, "second endpoint returns to the switching portal")
	check(PortalRouter.destination(Vector2i(3, 3), links, switch_links, {switch_cell: true}) == Vector2i(-1, -1), "unlinked portal has no destination")

	var game = load("res://scenes/playground.tscn").instantiate()
	var board: GridBoard = game.get_node("Board")
	board.layout = "############\n#P.....V...#\n#..........#\n#V...V.S...#\n############"
	board.button_links.clear()
	board.plate_links.clear()
	board.vent_links = links
	board.vent_links_configured = true
	board.portal_switch_links = switch_links
	board.goblin_routes.clear()
	board.dragon_route.clear()
	board.events.clear()
	board.logic_scripts.clear()
	root.add_child(game)
	await process_frame

	check(board.validate_configuration().is_empty(), "switchable portal map validates")
	game.player.place_at(a)
	game._use_vent(a)
	check(game.player.cell == b, "game uses first endpoint while switch is off")
	game.player.place_at(a)
	game.switches[switch_cell].interact()
	game._use_vent(a)
	check(game.player.cell == c, "game uses second endpoint while switch is on")
	game.player.place_at(b)
	game._use_vent(b)
	check(game.player.cell == a, "portal with one connection is unaffected by switch")
	var custom_path := "user://switchable_portal_test.circusmap"
	check(UserMaps.save_board(custom_path, board) == OK, "portal switch links save to user map")
	var saved_data := UserMaps.read_map(custom_path)
	check(saved_data.get("portal_switch_links", []) == switch_links, "portal switch link survives user map serialization")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(custom_path))

	game.queue_free()
	print("Switchable portals: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
