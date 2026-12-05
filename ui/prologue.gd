extends Control
## Пролог по docs/script/opening.md: ремарки — титрами по центру,
## реплики — обычным окном диалога. Esc — пропустить. В конце — акт I.

const AiLoading = preload("res://ui/ai_loading.gd")
const PANEL := preload("res://ui/dialogue/dialogue_panel.tscn")
const NEXT_SCENE := "res://scenes/levels/campaign/doll_1.tscn"
const PORTRAITS := {
	"doll": "res://assets/characters/doll/emotion_expressive.png",
	"doll_kind": "res://assets/characters/doll/emotion_kind.png",
	"magician": "res://assets/characters/magician/portrait_smirk.png",
}
const NAMES := {
	"magician": "Фокусница", "doll": "Кукла", "doll_kind": "Кукла",
	"twins": "Близнецы", "dragon": "Дракон",
}
const BEATS := [
	{"bg": "outside", "stage": "Звонок. Перед выступлением Огонёк идёт убирать сцену."},
	{"stage": "Гоблины с инструментами уходят с центра, оставляя мусор. Последний на прощание даёт Огоньку под зад."},
	{"stage": "Огонёк терпит и убирает всё, что ему оставили."},
	{"bg": "inside", "stage": "Из покоев Дракона выходит труппа Цирка DnD."},
	{"say": [["magician", "Дорогу Фокуснице. Сегодня Фокуснице зажигать."]]},
	{"say": [["doll", "Ах, огонёк, вижу, ты снова идёшь чистить наши покои. Ох-хох."],
		["doll", "Жду от тебя внимательной уборки — такого же внимания, как и всегда, огонёк."]]},
	{"stage": "Близнецы идут в ногу. Один шаг на двоих."},
	{"say": [["twins", "Ты слышал, как они вчера кричали?"], ["twins", "Нам. Нам кричали."]]},
	{"stage": "Кукла оборачивается на них. Долго смотрит.\nLu молча проходит мимо, не глядя на Огонька."},
	{"stage": "Последним выходит Дракон. Подбородок задран, в мыслях он считает золото."},
	{"say": [["dragon", "Слушайте все, повторять не буду."],
		["dragon", "Я уезжаю. Дела, сделки, новые рабы — сами себя не купят."],
		["dragon", "За старшую — Фокусница."],
		["dragon", "Испортите мне шоу — продам. Вместе с эльфом. Ясно?!"]]},
	{"stage": "Все занимают места. Шоу начинается. Огонёк подметает за кулисами."},
	{"bg": "rope", "stage": "Номер близнецов. Зал ревёт."},
	# Кадры с Куклой — без слов: всё говорит взгляд.
	{"bg": "doll_watch", "stage": ""},
	# Только взгляд уходит в сторону — без затемнения, кадр в кадр.
	{"bg": "doll_scissors", "glance": true, "stage": ""},
	{"bg": "rope", "stage": "Зал ахает."},
	{"stage": "Музыка не заканчивается. Она обрывается."},
	{"bg": "dark", "stage": "Тишина. Зрители уходят и уносят золото."},
	{"bg": "inside", "stage": "Фокусница стоит в кулисах. Она видела всё.\nКукла встречается с ней взглядом. Фокусница молча уходит в свои покои."},
	{"stage": "Гоблины теперь цепляются ко всем, кто не артист. А Огонёк ниже даже гоблинов."},
	{"stage": "Проходит время. Все расходятся по покоям.\nОгонёк идёт чистить ринг, но у покоев Куклы слышит зов."},
	{"say": [["doll_kind", "Эй, огонёк, подойди-ка сюда."],
		["doll_kind", "Ты же всегда помогал мне, всегда смотрел на меня…"],
		["doll_kind", "Помоги мне ещё раз…"],
		["doll", "Сходи к Фокуснице. Узнай, что она скажет Дракону, когда он вернётся."],
		["doll_kind", "Только тихо, огонёк. Тихо."]]},
]
const BACKGROUNDS := {
	"outside": "res://assets/menu/circus_splash.png",
	"inside": "res://assets/story/prologue_arena.png",
	"rope": "res://assets/story/twin_tightrope.png",
	"doll_watch": "res://assets/story/doll_scissors_a.png",
	"doll_scissors": "res://assets/story/doll_scissors_b.png",
}

var panel: DialoguePanel
var _art: TextureRect
## Верхний слой для смены кадра без затемнения (перевод взгляда).
var _art_over: TextureRect
var _shade: ColorRect
var _caption: Label
var _hint: Label
var _index := -1
## Кадры-иллюстрации: не затемняем их и пишем ремарку внизу, чтобы не закрыть лица.
const ART_FRAMES := ["rope", "doll_watch", "doll_scissors"]
var _busy := false
var _waiting_dialogue := false
var _finished := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	_art = TextureRect.new()
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(_art)
	_art_over = TextureRect.new()
	_art_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art_over.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_over.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art_over.modulate.a = 0.0
	add_child(_art_over)
	_shade = ColorRect.new()
	_shade.color = Color(0.05, 0.02, 0.03, 0.55)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)
	_caption = Label.new()
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.offset_left = 140
	_caption.offset_right = -140
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.add_theme_font_size_override("font_size", 30)
	_caption.add_theme_color_override("font_color", Color("f3e6c8"))
	_caption.add_theme_color_override("font_outline_color", Color("1a0c10"))
	_caption.add_theme_constant_override("outline_size", 8)
	add_child(_caption)
	_hint = Label.new()
	_hint.text = "Пробел — дальше   ·   Esc — пропустить пролог"
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -460
	_hint.offset_top = -40
	_hint.offset_right = -20
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	add_child(_hint)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	panel = PANEL.instantiate()
	layer.add_child(panel)
	panel.hide()
	panel.closed.connect(_on_dialogue_closed)
	_next()


func _unhandled_input(event: InputEvent) -> void:
	if _finished or event.is_echo() or not event.is_pressed():
		return
	if event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()
		return
	if _waiting_dialogue or _busy:
		return
	var go: bool = event.is_action("ui_accept") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT)
	if go:
		get_viewport().set_input_as_handled()
		_next()


func _next() -> void:
	_index += 1
	if _index >= BEATS.size():
		_finish()
		return
	var beat: Dictionary = BEATS[_index]
	_busy = true
	if beat.has("bg"):
		_frame_caption(str(beat.bg) in ART_FRAMES)
	if beat.has("bg") and beat.get("glance", false):
		await _glance_to(str(beat.bg))
	elif beat.has("bg"):
		await _switch_background(str(beat.bg))
	if beat.has("say"):
		_caption.text = ""
		_waiting_dialogue = true
		var lines: Array[Dictionary] = []
		for pair in beat.say:
			lines.append({
				"speaker_id": pair[0], "speaker_name": NAMES.get(pair[0], pair[0]),
				"portrait_id": pair[0], "portrait": _portrait(pair[0]), "text": pair[1],
			})
		panel.use_backdrops = false  # у пролога свои фоны сцены
		panel.open_dialogue(lines, _portrait(beat.say[0][0]), 0.0, Rect2(0, 0, 1, 1))
	else:
		_caption.text = str(beat.stage)
		_caption.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_property(_caption, "modulate:a", 1.0, 0.45)
		await tween.finished
	_busy = false


func _switch_background(name: String) -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_art, "modulate:a", 0.0, 0.35)
	# Старая ремарка не должна висеть над новым кадром.
	tween.tween_property(_caption, "modulate:a", 0.0, 0.25)
	await tween.finished
	if BACKGROUNDS.has(name):
		_art.texture = load(BACKGROUNDS[name])
		tween = create_tween()
		tween.tween_property(_art, "modulate:a", 1.0, 0.5)
		await tween.finished
	else:
		_art.texture = null


func _frame_caption(art_frame: bool) -> void:
	var tween := create_tween()
	tween.tween_property(_shade, "color:a", 0.12 if art_frame else 0.55, 0.35)
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM if art_frame else VERTICAL_ALIGNMENT_CENTER
	_caption.offset_bottom = -70.0 if art_frame else 0.0


## Кадр в кадр: новый арт быстро проявляется поверх старого.
func _glance_to(name: String) -> void:
	_art_over.texture = load(BACKGROUNDS[name])
	_art_over.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(_art_over, "modulate:a", 1.0, 0.22)
	await tween.finished
	_art.texture = _art_over.texture
	_art_over.modulate.a = 0.0


func _on_dialogue_closed() -> void:
	_waiting_dialogue = false
	if not _finished:
		_next()


func _portrait(who: String) -> Texture2D:
	return load(PORTRAITS[who]) if PORTRAITS.has(who) else null


func _finish() -> void:
	if _finished:
		return
	_finished = true
	Campaign.set_flag("prologue_seen", 1)
	# Пролог пропустили, а ИИ ещё пишет диалоги — показываем загрузку.
	# Ждём только первую сюжетную сцену (покои Куклы), остальное допишется в фоне.
	const FIRST := "res://dialogue/doll_chamber.json"
	if AiLoading.needed(get_tree(), FIRST):
		AiLoading.open(get_tree(), NEXT_SCENE, FIRST)
		return
	get_tree().change_scene_to_file(NEXT_SCENE)
