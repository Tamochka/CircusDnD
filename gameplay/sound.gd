extends Node
## Музыка и звуки. Автозагрузка `Sound`.
## Музыка выбирается по акту кампании и плавно сменяется между сценами;
## если трек тот же, он не перезапускается.

const MUSIC_DIR := "res://assets/audio/music/"
const SFX_DIR := "res://assets/audio/sfx/"
const SETTINGS_PATH := preload("res://gameplay/input_bindings.gd").PATH
const MUSIC_BUS := &"Music"
const SFX_BUS := &"SFX"

## Трек акта (по id сегмента из Campaign.SEGMENTS).
const SEGMENT_MUSIC := {
	"doll": MUSIC_DIR + "doll_theme.mp3",
	"beppi": MUSIC_DIR + "lu_theme.mp3",
	"magician": MUSIC_DIR + "magician_theme.mp3",
}
## Отдельные треки для конкретных уровней (перекрывают трек акта).
const LEVEL_MUSIC := {
	"magician_final": MUSIC_DIR + "magician_finale.mp3",
}
const MENU_MUSIC := MUSIC_DIR + "main_menu.mp3"
## Играет, пока на уровне Дракон.
const DRAGON_MUSIC := MUSIC_DIR + "dragon_zone.mp3"
## Сюжетные сцены (ui/story_scene) по файлу сценария.
const STORY_MUSIC := {
	"res://dialogue/doll_chamber.json": MUSIC_DIR + "doll_chamber.mp3",
	"res://dialogue/lu_backstage.json": MUSIC_DIR + "lu_theme.mp3",
	"res://dialogue/magician_witness.json": MUSIC_DIR + "magician_theme.mp3",
	"res://dialogue/dragon_return.json": MUSIC_DIR + "credits.mp3",
}
## Старые карты-технодемки вне кампании.
const SCENE_MUSIC := {
	"res://scenes/levels/doll.tscn": MUSIC_DIR + "doll_theme.mp3",
	"res://scenes/levels/beppi.tscn": MUSIC_DIR + "lu_theme.mp3",
	"res://scenes/levels/magician.tscn": MUSIC_DIR + "magician_theme.mp3",
}

const STEP_COUNT := 7
const MUSIC_DB := -10.0
const STEP_DB := -14.0
const CLOSET_DB := -6.0
const FADE_TIME := 1.2
const SILENT_DB := -60.0

var current_music := ""

var _music_a := AudioStreamPlayer.new()
var _music_b := AudioStreamPlayer.new()
var _active: AudioStreamPlayer
var _fade: Tween
var _steps: Array[AudioStream] = []
var _step_player := AudioStreamPlayer.new()
var _closet_player := AudioStreamPlayer.new()
var _last_step := -1
## В headless (тесты) звук не играем: фиктивный драйвер не отпускает потоки до выхода.
var _enabled := DisplayServer.get_name() != "headless"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	for bus in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		_apply_volume(bus, clampf(float(config.get_value("audio", bus, 100.0)), 0.0, 100.0))
	for player in [_music_a, _music_b]:
		player.bus = MUSIC_BUS
		player.volume_db = SILENT_DB
		add_child(player)
	_active = _music_a
	for index in STEP_COUNT:
		_steps.append(load(SFX_DIR + "step_%d.wav" % (index + 1)))
	_step_player.bus = SFX_BUS
	_step_player.volume_db = STEP_DB
	_step_player.max_polyphony = 2
	add_child(_step_player)
	_closet_player.stream = load(SFX_DIR + "closet.wav")
	_closet_player.bus = SFX_BUS
	_closet_player.volume_db = CLOSET_DB
	add_child(_closet_player)


func volume_percent(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus)
	return 0.0 if AudioServer.is_bus_mute(index) else roundf(db_to_linear(AudioServer.get_bus_volume_db(index)) * 100.0)


func set_volume_percent(percent: float, bus: StringName) -> void:
	percent = clampf(percent, 0.0, 100.0)
	_apply_volume(bus, percent)
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("audio", bus, percent)
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_warning("Sound: %s" % error_string(error))


func _apply_volume(bus: StringName, percent: float) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(percent / 100.0, 0.0001)))
	AudioServer.set_bus_mute(index, percent == 0.0)


## Трек для сцены уровня; пустая строка — тишина.
static func music_for_scene(scene_path: String) -> String:
	if SCENE_MUSIC.has(scene_path):
		return SCENE_MUSIC[scene_path]
	for segment in Campaign.SEGMENTS:
		for level in segment.levels:
			if level.path == scene_path:
				return LEVEL_MUSIC.get(level.id, SEGMENT_MUSIC.get(segment.id, ""))
	return ""


func play_for_scene(scene_path: String) -> void:
	play_music(music_for_scene(scene_path))


## Сюжетная сцена: свой трек или, если его нет, продолжаем текущий.
func play_for_story(script_path: String) -> void:
	if STORY_MUSIC.has(script_path):
		play_music(STORY_MUSIC[script_path])


func play_menu() -> void:
	play_music(MENU_MUSIC)


func play_dragon() -> void:
	play_music(DRAGON_MUSIC)


func play_music(path: String) -> void:
	if path == current_music:
		return
	current_music = path
	if not _enabled:
		return
	var outgoing := _active
	if path.is_empty():
		_crossfade(outgoing, null)
		return
	var stream := load(path) as AudioStream
	if stream == null:
		push_warning("Sound: нет трека %s" % path)
		_crossfade(outgoing, null)
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	var incoming := _music_b if _active == _music_a else _music_a
	incoming.stream = stream
	incoming.volume_db = SILENT_DB
	incoming.play()
	_active = incoming
	_crossfade(outgoing, incoming)


func stop_music() -> void:
	play_music("")


func play_step() -> void:
	if not _enabled:
		return
	var index := randi() % STEP_COUNT
	if index == _last_step:
		index = (index + 1) % STEP_COUNT
	_last_step = index
	_step_player.stream = _steps[index]
	_step_player.pitch_scale = randf_range(0.94, 1.06)
	_step_player.play()


func play_closet() -> void:
	if not _enabled:
		return
	_closet_player.pitch_scale = randf_range(0.96, 1.04)
	_closet_player.play()


func _crossfade(_outgoing: AudioStreamPlayer, incoming: AudioStreamPlayer) -> void:
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = create_tween().set_parallel(true)
	if incoming != null:
		_fade.tween_property(incoming, "volume_db", MUSIC_DB, FADE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Глушим всё, кроме нового трека: прошлый фейд мог прерваться на полпути.
	var fading: Array[AudioStreamPlayer] = []
	for player in [_music_a, _music_b]:
		if player != incoming and player.playing:
			fading.append(player)
			_fade.tween_property(player, "volume_db", SILENT_DB, FADE_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if not fading.is_empty():
		_fade.chain().tween_callback(func():
			for player in fading:
				if player != _active or current_music.is_empty():
					player.stop())


func _exit_tree() -> void:
	# Без этого при выходе играющий трек остаётся «в использовании».
	if _fade != null and _fade.is_valid():
		_fade.kill()
	for player in [_music_a, _music_b, _step_player, _closet_player]:
		player.stop()
		player.stream = null
