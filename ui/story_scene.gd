extends Control
## Сюжетная сцена между актами: фон + сценарный диалог (DialogueScript JSON).
## Реплики пишет сценарий; если ИИ уже переписал слова (AiRun), берём их,
## но никогда не ждём ИИ — сюжет линейный и идёт сразу.
## Куда дальше — Campaign.get_meta("story_next") (путь сцены), по умолчанию меню.

const PANEL := preload("res://ui/dialogue/dialogue_panel.tscn")
const MENU := "res://ui/main_menu.tscn"
const PORTRAITS := {
	"doll": "res://assets/characters/doll/emotion_expressive.png",
	"clown": "res://assets/characters/beppi/portrait_new.png",
	"beppi": "res://assets/characters/beppi/portrait_new.png",
	"magician": "res://assets/characters/magician/portrait_smirk.png",
}
## Эмоции по говорящему: индекс "emotion" в сценарии.
const EMOTIONS := {
	"doll": [
		"res://assets/characters/doll/emotion_expressive.png",
		"res://assets/characters/doll/emotion_irritated.png",
		"res://assets/characters/doll/emotion_kind.png",
		"res://assets/characters/doll/emotion_fear.png",
	],
	"clown": [
		"res://assets/characters/beppi/portrait_new.png",
		"res://assets/characters/beppi/portrait_watchful.png",
		"res://assets/characters/beppi/portrait_coin.png",
	],
}
const NAMES := {
	"hero": "Огонёк", "doll": "Кукла", "clown": "Lu", "beppi": "Бэппи",
	"magician": "Фокусница", "dragon": "Дракон", "kaufmo": "Кауфмо", "twins": "Близнецы",
}
const BACKGROUND := "res://assets/menu/interior_schedule.png"

## Задать перед сменой сцены: какой сценарий и куда потом.
static var script_path := ""
static var next_path := ""

var panel: DialoguePanel
var _script: DialogueScript
var _done := false


## Несколько сцен подряд, затем меню.
static var _queue: Array = []


static func play_chain(tree: SceneTree, dialogues: Array) -> void:
	_queue = dialogues.slice(1)
	play(tree, dialogues[0], "")


static func play(tree: SceneTree, dialogue: String, then_path: String) -> void:
	script_path = dialogue
	next_path = then_path
	tree.change_scene_to_file("res://ui/story_scene.tscn")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	var art := TextureRect.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(art)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.02, 0.03, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	panel = PANEL.instantiate()
	layer.add_child(panel)
	panel.hide()
	panel.closed.connect(_finish)
	_script = DialogueScript.load_file(script_path) if not script_path.is_empty() else null
	var sound := get_node_or_null("/root/Sound")
	if sound != null:
		sound.play_for_story(script_path)
	if _script == null:
		_finish.call_deferred()
		return
	var bg := str(_script.data.get("background", BACKGROUND))
	art.texture = load(bg) if ResourceLoader.exists(bg) else load(BACKGROUND)
	var ai_run := get_node_or_null("/root/AiRun")
	if ai_run != null and ai_run.enabled:
		var ai: Dictionary = ai_run.lines_for(script_path)
		if ai.status == "ready":
			_script.overrides = ai.overrides
		elif ai.status == "waiting":
			# Сцена ещё пишется — загрузка, потом снова сюда.
			preload("res://ui/ai_loading.gd").open.call_deferred(get_tree(), "res://ui/story_scene.tscn", script_path)
			return
	var first := _convert(_script.start())
	if first.is_empty():
		_finish.call_deferred()
		return
	panel.choice_handler = func(index: int) -> Array: return _convert(_script.choose(index))
	panel.open_dialogue(first, first[0].portrait, 0.0, Rect2(0, 0, 1, 1))


# --- Финальный фокус: рука достаёт колоду, карты раскладываются веером.
# Игрок выбирает карту (мышь или ←/→ + E), она летит прямо в камеру и мимо;
# из глубины прилетает карта-нож лицом к зрителю. Затухание — и мы у колеса.

const HAND := preload("res://assets/story/card_hand.png")
const CARD_BACK := preload("res://assets/story/card_special.png")
const CARD_KNIFE := preload("res://assets/story/card_knife.png")
const WHEEL_SCENE := "res://scenes/minigames/knife_wheel_finale.tscn"
const FAN_COUNT := 5
const FAN_SPREAD := 0.62  # радиан от крайней до крайней карты
const CARD_SIZE := Vector2(150, 195)
## Рубашка нарисована с наклоном ~19° по часовой: выпрямляем её поворотом,
## а точку веера ставим в середину нижнего края самой карты (не картинки).
const CARD_TILT := 0.327
const CARD_PIVOT := Vector2(50, 175)
var _trick: Control
## 0 — достаём, 1 — веер (выбор), 2 — полёт, 3 — нож показан, 4 — уходим
var _trick_stage := 0
var _trick_hand: TextureRect
var _trick_cards: Array[TextureRect] = []
var _trick_pick := FAN_COUNT / 2
var _trick_card: TextureRect
var _trick_hint: Label
var _trick_black: ColorRect


func _play_card_trick() -> void:
	panel.hide()
	_trick = Control.new()
	_trick.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	layer.add_child(_trick)
	var view := get_viewport_rect().size
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.01, 0.02, 0.0)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trick.add_child(shade)
	# Колода: карты стопкой в щепоти, низ карт — точка веера.
	var grip := Vector2(view.x * 0.5, view.y * 0.78)
	for i in FAN_COUNT:
		var card := TextureRect.new()
		card.texture = CARD_BACK
		card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		card.size = CARD_SIZE
		card.pivot_offset = CARD_PIVOT
		card.rotation = -CARD_TILT
		card.position = grip - card.pivot_offset + Vector2(i * 1.5, -i * 1.5)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_entered.connect(func() -> void: _hover_card(i))
		card.gui_input.connect(func(event: InputEvent) -> void:
			if _trick_stage == 1 and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				_trick_pick = i
				_throw_card())
		_trick.add_child(card)
		_trick_cards.append(card)
	_trick_hand = TextureRect.new()
	_trick_hand.texture = HAND
	_trick_hand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_trick_hand.size = Vector2(170, 318)
	_trick_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Щепоть руки (кончики пальцев) — у низа колоды.
	var hand_rest := grip + Vector2(-80, -70)
	_trick_hand.position = hand_rest
	_trick.add_child(_trick_hand)
	_trick_hint = Label.new()
	_trick_hint.text = "Выбери карту"
	_trick_hint.add_theme_font_size_override("font_size", 24)
	_trick_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_trick_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_trick_hint.offset_top = 40
	_trick_hint.offset_left = -200
	_trick_hint.offset_right = 200
	_trick_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trick_hint.hide()
	_trick.add_child(_trick_hint)
	_trick_black = ColorRect.new()
	_trick_black.color = Color(0, 0, 0, 0)
	_trick_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_trick_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trick.add_child(_trick_black)

	# 1) Рука с колодой поднимается из-под кадра.
	var rise := Vector2(0, view.y * 0.5)
	_trick_hand.position += rise
	for card in _trick_cards:
		card.position += rise
	var tween := create_tween().set_parallel(true)
	tween.tween_property(shade, "color:a", 0.55, 0.5)
	tween.tween_property(_trick_hand, "position", hand_rest, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for card in _trick_cards:
		tween.tween_property(card, "position", card.position - rise, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 2) Пауза — и веер: карты поворачиваются вокруг щепоти по очереди.
	# chain(): пауза идёт после подъёма, веер — после паузы (а не параллельно им).
	tween.chain().tween_interval(0.25)
	for i in FAN_COUNT:
		var t := float(i) / float(FAN_COUNT - 1) - 0.5
		var card := _trick_cards[i]
		var target_pos := grip - card.pivot_offset
		var step := tween.chain() if i == 0 else tween
		step.tween_property(card, "rotation", t * FAN_SPREAD - CARD_TILT, 0.45).set_delay(i * 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(card, "position", target_pos, 0.45).set_delay(i * 0.06)
	tween.chain().tween_callback(func() -> void:
		_trick_stage = 1
		_trick_hint.show()
		_hover_card(_trick_pick))


func _hover_card(index: int) -> void:
	if _trick_stage != 1:
		return
	_trick_pick = clampi(index, 0, FAN_COUNT - 1)
	for i in FAN_COUNT:
		var card := _trick_cards[i]
		var lift := 26.0 if i == _trick_pick else 0.0
		var t := float(i) / float(FAN_COUNT - 1) - 0.5
		var grip := Vector2(get_viewport_rect().size.x * 0.5, get_viewport_rect().size.y * 0.78)
		var target := grip - card.pivot_offset + Vector2.UP.rotated(t * FAN_SPREAD) * lift
		card.create_tween().tween_property(card, "position", target, 0.12)
		card.modulate = Color(1.12, 1.08, 1.0) if i == _trick_pick else Color(0.82, 0.8, 0.8)


## Выбранная карта летит прямо в камеру и проносится мимо.
func _throw_card() -> void:
	if _trick_stage != 1:
		return
	_trick_stage = 2
	_trick_hint.hide()
	var view := get_viewport_rect().size
	var card := _trick_cards[_trick_pick]
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trick.move_child(card, _trick_black.get_index() - 1)
	# Остальной веер и рука уходят вниз.
	var tween := create_tween().set_parallel(true)
	for i in FAN_COUNT:
		if i != _trick_pick:
			var other := _trick_cards[i]
			tween.tween_property(other, "position:y", other.position.y + view.y * 0.6, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(_trick_hand, "position:y", _trick_hand.position.y + view.y * 0.6, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# Выбранная карта летит рубашкой к зрителю, без подмены текстуры.
	# Смена точки вращения без скачка: сдвигаем карту на разницу.
	var shift := card.pivot_offset - CARD_SIZE * 0.5
	card.position += shift - shift.rotated(card.rotation)
	card.pivot_offset = CARD_SIZE * 0.5
	tween.tween_property(card, "position", view * 0.5 - CARD_SIZE * 0.5 + Vector2(60, -40), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(card, "scale", Vector2.ONE * 9.0, 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_property(card, "rotation", card.rotation + 0.9, 0.55)
	tween.tween_property(card, "modulate:a", 0.0, 0.18).set_delay(0.4)
	tween.set_parallel(false)
	tween.tween_interval(0.45)
	tween.tween_callback(_reveal_knife_card)


## Из глубины кадра прилетает карта-нож лицом к зрителю.
func _reveal_knife_card() -> void:
	var view := get_viewport_rect().size
	_trick_card = TextureRect.new()
	_trick_card.texture = CARD_KNIFE
	_trick_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_trick_card.size = Vector2(340, 340)
	_trick_card.pivot_offset = _trick_card.size * 0.5
	_trick_card.position = view * 0.5 - _trick_card.pivot_offset + Vector2(0, -20)
	_trick_card.scale = Vector2.ONE * 0.04
	_trick_card.rotation = -TAU * 2.0
	_trick_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_trick.add_child(_trick_card)
	_trick.move_child(_trick_card, _trick_black.get_index() - 1)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_trick_card, "scale", Vector2.ONE, 0.75).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_trick_card, "rotation", -CARD_TILT, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.set_parallel(false)
	tween.tween_callback(func() -> void:
		_trick_stage = 3
		_trick_hint.text = "ЛКМ / E"
		_trick_hint.show())


## Сцена затухает — и мы перед клоуном на колесе.
func _to_wheel() -> void:
	if _trick_stage != 3:
		return
	_trick_stage = 4
	_trick_hint.hide()
	_done = true
	_queue.clear()
	script_path = ""
	next_path = ""
	var tween := create_tween()
	tween.tween_property(_trick_black, "color:a", 1.0, 0.9)
	tween.tween_interval(0.25)
	tween.tween_callback(func() -> void: get_tree().change_scene_to_file(WHEEL_SCENE))


func _advance_trick() -> void:
	match _trick_stage:
		1:
			_throw_card()
		3:
			_to_wheel()


func _unhandled_input(event: InputEvent) -> void:
	if _trick != null:
		var pressed_key: bool = event is InputEventKey and event.pressed and not event.echo
		if pressed_key and _trick_stage == 1 and (event.is_action("ui_left") or event.physical_keycode == KEY_A):
			get_viewport().set_input_as_handled()
			_hover_card(_trick_pick - 1)
			return
		if pressed_key and _trick_stage == 1 and (event.is_action("ui_right") or event.physical_keycode == KEY_D):
			get_viewport().set_input_as_handled()
			_hover_card(_trick_pick + 1)
			return
		# Клик по самой карте ловит её gui_input; клик мимо работает после фокуса (нож).
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _trick_stage == 3
		var key: bool = pressed_key and (event.physical_keycode == KEY_E or event.is_action("ui_accept"))
		if click or key:
			get_viewport().set_input_as_handled()
			_advance_trick()
		return
	# Esc пропускает сцену (сюжетные флаги из выборов тогда не ставятся).
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish()


func _convert(raw: Array[Dictionary]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for line in raw:
		var who := str(line.speaker)
		var entry := {
			"speaker_id": who,
			"speaker_name": NAMES.get(who, who),
			"portrait_id": who,
			"portrait": _portrait(who, int(line.get("emotion", -1))),
			"text": line.text,
		}
		if line.has("choices"):
			entry["choices"] = line.choices
		result.append(entry)
	return result


func _portrait(who: String, emotion: int) -> Texture2D:
	var list: Array = EMOTIONS.get(who, [])
	if emotion >= 0 and emotion < list.size():
		return load(list[emotion])
	return load(PORTRAITS[who]) if PORTRAITS.has(who) else null


func _finish() -> void:
	if _done:
		return
	if _script != null and bool(_script.data.get("card_trick", false)) and _trick == null:
		_play_card_trick()
		return
	_done = true
	if not _queue.is_empty():
		var following: String = _queue.pop_front()
		script_path = following
		get_tree().reload_current_scene()
		return
	var target := next_path if not next_path.is_empty() else MENU
	script_path = ""
	next_path = ""
	get_tree().change_scene_to_file(target)
