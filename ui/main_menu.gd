extends Control

const DIALOGUE_SCENE := preload("res://ui/dialogue/dialogue_panel.tscn")
const CARD_PORTRAIT := preload("res://assets/characters/card_artist/portrait.jpg")

var content: VBoxContainer
var dialogue: DialoguePanel

var level_data := [
	{
		"title": "Уровень 1 · Комнаты Куклы",
		"character": "Кукла",
		"mechanic": "Новая механика · шкафчики и укрытия",
		"intro": [
			["Кукла", "Огонёк... ты пришёл. Хорошо. Хоть кто-то ещё умеет смотреть на меня."],
			["Кукла", "В моих комнатах всё закончилось слишком рано. Найди, где спрятали мой коврик, и принеси его мне."],
			["Кукла", "За шкафчиками следи внимательнее. Иногда лучше переждать чужой шаг внутри, чем снова попасться на глаза."],
			["Кукла", "Сделаешь это для меня? Тогда я скажу Дракону, что ты был со мной и выполнял поручение."],
		],
		"outro": [
			["Кукла", "Ты вернулся... и принёс мой коврик. Видишь? Я знала, что ты умеешь быть полезным."],
			["Кукла", "Я приму твою услугу. Если тебя спросят, ты всё это время танцевал для меня. Не забудь улыбаться."],
		],
	},
	{
		"title": "Уровень 2 · Тихая сцена Бэппи",
		"character": "Бэппи",
		"mechanic": "Новая механика · кнопки и двери",
		"intro": [
			["Бэппи", "Не шуми. Я давно перестал любить, когда на меня смотрят."],
			["Бэппи", "За сценой заело несколько дверей. Найди кнопку, открой проход и принеси мне старую бутафорскую маску."],
			["Бэппи", "Не геройствуй. Нажал кнопку — подожди, пока механизм закончит говорить вместо тебя."],
			["Бэппи", "Сделаешь? Я подтвержу, что ты всё время был здесь. Это будет моё маленькое, очень не смешное алиби для тебя."],
		],
		"outro": [
			["Бэппи", "Маска у тебя. Забавно. Раньше я сам прятал лицо за шутками, теперь вот помогаю прятаться тебе."],
			["Бэппи", "Я принимаю твою работу. Скажу, что ты открывал двери по моему приказу. Постарайся не испортить эту шутку."],
		],
	},
	{
		"title": "Уровень 3 · Фокусы Фокусницы",
		"character": "Фокусница",
		"mechanic": "Новая механика · вентиляции-порталы",
		"intro": [
			["Фокусница", "Тише. Ответ уже рядом, но он спрятан в вопросе, который ты пока не задал."],
			["Фокусница", "Вентиляции перепутали сцену и закулисье. Пройди через них, забери карту и не наступи туда, где тебя уже ждут."],
			["Фокусница", "Что короче дороги, но ведёт дальше? Портал. Что открывает путь, не двигаясь? Знание."],
			["Фокусница", "Верни карту. Тогда я засчитаю твой проход как часть моего фокуса, а не как очередную кражу из подземелья."],
		],
		"outro": [
			["Фокусница", "Карта цела. Ты использовал вентиляции и не потерялся. Уже больше, чем я ожидала от случайного помощника."],
			["Фокусница", "Задание принято. Я скажу, что ты был частью номера. Не заставляй меня повторять это дважды."],
		],
	},
	{
		"title": "Уровень 4 · Аукцион",
		"character": "Без ведущего",
		"mechanic": "Финальный уровень",
		"intro": [
			["Система", "Четвёртая дверь ведёт к аукциону. Здесь поручение должен закончить сам тот, кто хочет выбраться."],
		],
		"outro": [
			["Система", "Финальный уровень пока находится в разработке."],
		],
	},
]


func _ready() -> void:
	dialogue = DIALOGUE_SCENE.instantiate() as DialoguePanel
	add_child(dialogue)
	_show_main()


func _clear_content() -> void:
	if content != null:
		content.queue_free()
	content = null


func _make_shell(title: String, subtitle: String) -> VBoxContainer:
	_clear_content()
	content = VBoxContainer.new()
	content.position = Vector2(150, 78)
	content.size = Vector2(980, 560)
	content.add_theme_constant_override("separation", 18)
	add_child(content)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 52)
	heading.add_theme_color_override("font_color", Color("#f2d7c4"))
	content.add_child(heading)
	var subheading := Label.new()
	subheading.text = subtitle
	subheading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subheading.add_theme_font_size_override("font_size", 20)
	subheading.add_theme_color_override("font_color", Color("#aaa5b4"))
	content.add_child(subheading)
	return content


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(360, 56)
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(callback)
	return button


func _show_main() -> void:
	var shell := _make_shell("CIRCUS DND", "Подземный цирк. Тихий шаг. Один шанс выбраться.")
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1, 42)
	shell.add_child(spacer)
	var play := _button("Play", _show_levels)
	shell.add_child(play)
	shell.add_child(_button("Option", _show_options))
	shell.add_child(_button("Exit", func(): get_tree().quit()))
	var hint := Label.new()
	hint.text = "WASD / стрелки — движение   E — действие   Space — ждать"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", Color("#777481"))
	shell.add_child(hint)


func _show_levels() -> void:
	var shell := _make_shell("ВЫБОР УРОВНЯ", "Выбери поручение. Карты подключим позже.")
	for index in range(level_data.size()):
		var data: Dictionary = level_data[index]
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(1, 68)
		row.add_theme_constant_override("separation", 12)
		var level := _button("%d  %s" % [index + 1, data.title], func(): _show_level_detail(index))
		level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(level)
		var character := Label.new()
		character.text = "%s\n%s" % [data.character, data.mechanic]
		character.custom_minimum_size = Vector2(300, 1)
		character.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		character.add_theme_color_override("font_color", Color("#c4bdc9"))
		row.add_child(character)
		shell.add_child(row)
	shell.add_child(_button("Назад", _show_main))
	shell.add_child(_button("Выход", func(): get_tree().quit()))


func _show_level_detail(index: int) -> void:
	var data: Dictionary = level_data[index]
	var shell := _make_shell(data.title, "%s · %s" % [data.character, data.mechanic])
	var description := Label.new()
	description.text = "Диалог персонажа и поручение уровня"
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.add_theme_font_size_override("font_size", 21)
	description.add_theme_color_override("font_color", Color("#c4bdc9"))
	shell.add_child(description)
	shell.add_child(_button("Задание", func(): _open_dialogue(data.intro, data.character)))
	shell.add_child(_button("Приём задания", func(): _open_dialogue(data.outro, data.character)))
	shell.add_child(_button("Назад к уровням", _show_levels))


func _show_options() -> void:
	var shell := _make_shell("OPTION", "Настройки прототипа")
	var text := Label.new()
	text.text = "Управление\nWASD / стрелки — шаг\nShift + направление — рывок\nE — действие\nSpace — ждать\nR — заново"
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 24)
	text.add_theme_color_override("font_color", Color("#ded8df"))
	shell.add_child(text)
	shell.add_child(_button("Назад", _show_main))


func _open_dialogue(lines: Array, character: String) -> void:
	var prepared: Array[Dictionary] = []
	for entry in lines:
		prepared.append({
			"speaker_name": entry[0],
			"speaker_id": character,
			"text": entry[1],
		})
	var portrait: Texture2D = CARD_PORTRAIT if character == "Фокусница" else null
	dialogue.open_dialogue(prepared, portrait, -90.0, Rect2(0.23, 0.06, 0.61, 0.405))
