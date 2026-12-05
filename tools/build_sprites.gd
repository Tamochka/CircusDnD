extends SceneTree
## Одноразовая сборка спрайтов (запуск: godot --headless --path . -s tools/build_sprites.gd -- <лист_иконок>)
## 1) Режет лист иконок 3x3, убирает белый фон, кладёт 96x96 в assets/world/props.
## 2) Собирает спрайты куклы и клоуна (Бэппи) в один атлас + AtlasTexture .tres.
##    Эмоции одного персонажа на общем холсте обрезаются общей рамкой,
##    чтобы при смене эмоции портрет не прыгал.

const PROPS := "res://assets/world/props/"
const ICONS := [
	["button", "button_pressed", "valve"],
	["plate", "plate_down", "web"],
	["lever_off", "lever_on", "web_torn"],
]
const ATLAS_PNG := "res://assets/characters/doll_clown_atlas.png"
const ATLAS_DIRS := ["res://assets/characters/doll/", "res://assets/characters/beppi/"]
const MAX_PORTRAIT_H := 760
const ATLAS_W := 4096
const PAD := 2


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_icons(args[0])
	if ATLAS_DIRS.all(func(d): return DirAccess.get_files_at(d).has("chibi.png")):
		_atlas()  # исходники лежат в art_sources/sprites_backup — верните их в папки для пересборки
	quit()


func _icons(sheet_path: String) -> void:
	var sheet := Image.load_from_file(sheet_path)
	sheet.convert(Image.FORMAT_RGBA8)
	var cell := sheet.get_size() / 3
	for row in 3:
		for col in 3:
			var img := sheet.get_region(Rect2i(col * cell.x, row * cell.y, cell.x, cell.y))
			_key_white(img)
			var used := img.get_used_rect()
			img = img.get_region(used)
			var side := 256 if ICONS[row][col] == "valve" else 96  # вентиль крупно рисуется в мини-игре
			var s := side * 0.92 / maxf(used.size.x, used.size.y)
			img.resize(maxi(1, roundi(used.size.x * s)), maxi(1, roundi(used.size.y * s)), Image.INTERPOLATE_LANCZOS)
			var out := Image.create(side, side, false, Image.FORMAT_RGBA8)
			out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (Vector2i(side, side) - img.get_size()) / 2)
			out.save_png(ProjectSettings.globalize_path(PROPS + ICONS[row][col] + ".png"))
			print("icon ", ICONS[row][col])


## Белый -> прозрачный, с мягким краем по светлоте/насыщенности.
func _key_white(img: Image) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var whiteness := minf(minf(c.r, c.g), c.b)
			if whiteness > 0.86:
				var a := clampf((1.0 - whiteness) / 0.10, 0.0, 1.0)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, c.a * a))


func _atlas() -> void:
	# Собираем исходники, группируем по размеру холста внутри папки.
	var groups := {}
	for dir in ATLAS_DIRS:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".png"):
				continue
			var path: String = dir + f
			var img := Image.load_from_file(ProjectSettings.globalize_path(path))
			img.convert(Image.FORMAT_RGBA8)
			var key := "%s|%dx%d" % [dir, img.get_width(), img.get_height()]
			if not groups.has(key):
				groups[key] = []
			groups[key].append({"path": path, "img": img})
	var pieces := []
	for key in groups:
		var items: Array = groups[key]
		var rect := Rect2i()
		for it in items:
			var u: Rect2i = it.img.get_used_rect()
			rect = u if not rect.has_area() else rect.merge(u)
		if String(items[0].path).get_file().begins_with("chibi"):
			rect = Rect2i(Vector2i.ZERO, items[0].img.get_size())  # чиби стоят в клетке — холст не режем
		var scale := minf(1.0, float(MAX_PORTRAIT_H) / rect.size.y)
		for it in items:
			var img: Image = it.img.get_region(rect)
			if scale < 1.0:
				img.resize(roundi(rect.size.x * scale), roundi(rect.size.y * scale), Image.INTERPOLATE_LANCZOS)
			pieces.append({"path": it.path, "img": img})
	# Полочная упаковка, высокие сначала.
	pieces.sort_custom(func(a, b): return a.img.get_height() > b.img.get_height())
	var x := 0
	var y := 0
	var shelf := 0
	for p in pieces:
		var sz: Vector2i = p.img.get_size()
		if x + sz.x > ATLAS_W:
			x = 0
			y += shelf + PAD
			shelf = 0
		p.pos = Vector2i(x, y)
		x += sz.x + PAD
		shelf = maxi(shelf, sz.y)
	var atlas := Image.create(ATLAS_W, y + shelf, false, Image.FORMAT_RGBA8)
	for p in pieces:
		atlas.blit_rect(p.img, Rect2i(Vector2i.ZERO, p.img.get_size()), p.pos)
	atlas.save_png(ProjectSettings.globalize_path(ATLAS_PNG))
	print("atlas ", atlas.get_size())
	for p in pieces:
		var tres: String = p.path.get_basename() + ".tres"
		var text := "[gd_resource type=\"AtlasTexture\" load_steps=2 format=3]\n\n"
		text += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1\"]\n\n[resource]\natlas = ExtResource(\"1\")\n" % ATLAS_PNG
		text += "region = Rect2(%d, %d, %d, %d)\n" % [p.pos.x, p.pos.y, p.img.get_width(), p.img.get_height()]
		var f := FileAccess.open(tres, FileAccess.WRITE)
		f.store_string(text)
		print("piece ", tres, " ", p.img.get_size())
