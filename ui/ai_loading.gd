extends Control
## Загрузка ИИ-диалогов: полоса заполняется по готовым сценам, над ней
## вправо идёт Огонёк, за ним по мере заполнения — гоблины, а замыкают
## шествие большой гоблин и Дракон. Готово (или ИИ недоступен) — дальше.

const P := "res://assets/characters/"
const HERO := [preload(P + "player/right_walk.png"), preload(P + "player/right_idle.png")]
const GOBLIN := [preload(P + "goblin/side_walk_right.png"), preload(P + "goblin/side_idle_right.png")]
const DRAGON := [preload(P + "dragon/side_walk_right.png"), preload(P + "dragon/side_idle_right.png")]
const GOBLINS := 5
const MENU := "res://ui/main_menu.tscn"

## Куда после загрузки и какую сцену ждём (пусто — все).
static var next_path := ""
static var focus_script := ""

var _bar: ProgressBar
var _label: Label
var _walkers: Array[TextureRect] = []  # [герой, гоблины…, большой гоблин, дракон]
var _shown := 0.0
var _time := 0.0
var _leaving := false


static func open(tree: SceneTree, then_path: String, script := "") -> void:
	next_path = then_path
	focus_script = script
	tree.change_scene_to_file("res://ui/ai_loading.tscn")


## Нужна ли загрузка: ИИ включён, пишет и ещё не закончил.
static func needed(tree: SceneTree, script := "") -> bool:
	var ai := tree.root.get_node_or_null("AiRun")
	if ai == null or not ai.enabled or ai.mode() == "fallback":
		return false
	var p: Vector2i = ai.progress_for(script) if not script.is_empty() else ai.progress()
	return p.y > 0 and p.x < p.y


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("140a0e")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_bar.custom_minimum_size = Vector2(760, 22)
	_bar.position = Vector2(-380, 60)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("c9a45c")
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = Color("2a1216")
	back.border_color = Color("6b4a2c")
	back.set_border_width_all(2)
	back.set_corner_radius_all(6)
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	add_child(_bar)
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_label.position = Vector2(-380, 100)
	_label.size = Vector2(760, 40)
	_label.add_theme_color_override("font_color", Color("f4dfbd"))
	_label.add_theme_font_size_override("font_size", 20)
	add_child(_label)
	var skip := Button.new()
	skip.text = "Играть без ИИ"
	skip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	skip.position += Vector2(-200, -60)
	skip.pressed.connect(_skip)
	add_child(skip)
	_add_walker(HERO, 1.0)
	for i in GOBLINS:
		_add_walker(GOBLIN, 0.9)
	_add_walker(GOBLIN, 1.8)  # большой гоблин
	_add_walker(DRAGON, 2.2)


func _add_walker(frames: Array, scale_factor: float) -> void:
	var walker := TextureRect.new()
	walker.texture = frames[0]
	walker.set_meta("frames", frames)
	walker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	walker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	walker.size = Vector2(64, 64) * scale_factor
	walker.visible = false
	add_child(walker)
	_walkers.append(walker)


func _process(delta: float) -> void:
	_time += delta
	var ai := get_node_or_null("/root/AiRun")
	var p := Vector2i(1, 1)
	if ai != null and ai.enabled and ai.mode() != "fallback":
		p = ai.progress_for(focus_script) if not focus_script.is_empty() else ai.progress()
	var target := 1.0 if p.y == 0 else float(p.x) / float(p.y)
	_shown = move_toward(_shown, target, delta * 0.5)
	_bar.value = _shown * 100.0
	_label.text = "Артисты репетируют реплики… %d / %d" % [p.x, p.y]
	_place_walkers()
	if _shown >= 0.999 and not _leaving:
		_leaving = true
		get_tree().create_timer(0.6).timeout.connect(_go)


## Огонёк — на краю заполнения; за ним вереница. Чем больше заполнено,
## тем длиннее хвост; последними появляются большой гоблин и Дракон.
func _place_walkers() -> void:
	var bar_rect := _bar.get_global_rect()
	var head := bar_rect.position.x + bar_rect.size.x * _shown
	var x := head
	for i in _walkers.size():
		var walker := _walkers[i]
		# i-й идёт, когда заполнено больше i/(n) полосы (герой — всегда).
		var appear := float(i) / float(_walkers.size())
		walker.visible = i == 0 or _shown > appear * 0.95
		if i > 0:
			x -= walker.size.x * 0.75 + 6.0
		var frames: Array = walker.get_meta("frames")
		walker.texture = frames[int((_time + i * 0.17) * 5.0) % frames.size()]
		walker.position = Vector2(x - walker.size.x * 0.5, bar_rect.position.y - walker.size.y - 4 + sin(_time * 10.0 + i) * 1.5)


func _skip() -> void:
	var ai := get_node_or_null("/root/AiRun")
	if ai != null and not ai.story_started():
		ai.switch_to_canon()
	_go()


func _go() -> void:
	get_tree().change_scene_to_file(next_path if not next_path.is_empty() else MENU)
