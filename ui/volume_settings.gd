extends RefCounted


static func add_sliders(shell: VBoxContainer, ink: Color, track_color: Color, width: float) -> HSlider:
	var music := _add_slider(shell, "Музыка", Sound.MUSIC_BUS, ink, track_color, width)
	_add_slider(shell, "Звуки", Sound.SFX_BUS, ink, track_color, width)
	return music


static func _add_slider(shell: VBoxContainer, title: String, bus: StringName, ink: Color, track_color: Color, width: float) -> HSlider:
	var row := HBoxContainer.new()
	row.custom_minimum_size.x = width
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.add_theme_constant_override("separation", 16)
	shell.add_child(row)

	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 112
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", ink)
	row.add_child(label)

	var slider := HSlider.new()
	slider.name = bus
	slider.accessibility_name = title
	slider.custom_minimum_size.y = 32
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.max_value = 100.0
	slider.step = 1.0
	slider.value = Sound.volume_percent(bus)
	var track := StyleBoxFlat.new()
	track.bg_color = track_color
	track.set_content_margin_all(3)
	track.set_corner_radius_all(3)
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = Color("451c1c")
	var highlight := fill.duplicate() as StyleBoxFlat
	highlight.bg_color = Color("b32121")
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", highlight)
	row.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size.x = 68
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", 22)
	value_label.add_theme_color_override("font_color", ink)
	value_label.text = "%d%%" % int(slider.value)
	row.add_child(value_label)
	var update := func(value: float) -> void: value_label.text = "%d%%" % int(value)
	slider.value_changed.connect(update)
	slider.value_changed.connect(Sound.set_volume_percent.bind(bus))
	return slider
