extends Node
## Autoload: звуки и музыка. Звуки — пул плееров, чтобы они не обрывали друг друга.
## Две шины: Music и SFX — у каждой своя громкость в настройках (сохраняется в SaveManager).
## Сейчас в assets/audio процедурные плейсхолдеры (gen_audio.py, gen_sfx2.py) —
## дизайнер может заменить файлы с теми же именами.

const SFX_DIR := "res://assets/audio/sfx/"
const SFX_NAMES := [
	"switch_n", "switch_s", "whoosh", "land", "death", "finish", "ui_tap",
	"coin", "orb", "crystal", "health", "shield", "shield_break", "damage", "heart_break",
	"explosion", "victory", "game_over", "powerup", "star", "laser_warn", "laser_on", "zap",
	"crusher", "blade", "gate_open", "crumble", "pulse", "speed", "slowmo", "phase", "magnet",
	"combo", "near_miss", "alarm", "ui_open",
]
const POOL_SIZE := 14
const MUSIC_BASE_DB := -7.0

var sfx_enabled := true
var music_enabled := true
var music_volume := 0.8
var sfx_volume := 1.0

var _sfx := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _music_path := ""
var _duck := 0.0
var _last_played := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("Music")
	_ensure_bus("SFX")
	for n in SFX_NAMES:
		var path: String = SFX_DIR + n + ".wav"
		if ResourceLoader.exists(path):
			_sfx[n] = load(path)
		else:
			push_warning("[Audio] нет звука %s" % path)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_pool.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music"
	_music.volume_db = MUSIC_BASE_DB
	add_child(_music)
	set_music_volume(float(SaveManager.get_setting("music_volume", 0.8)), false)
	set_sfx_volume(float(SaveManager.get_setting("sfx_volume", 1.0)), false)
	play_music(TrackStyles.current().music_path)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, &"Master")


## Громкость музыки 0..1 (0 — выключена).
func set_music_volume(v: float, save: bool = true) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	music_enabled = music_volume > 0.001
	var i := AudioServer.get_bus_index("Music")
	AudioServer.set_bus_mute(i, not music_enabled)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(music_volume, 0.001)))
	if music_enabled and _music and not _music.playing and _music.stream:
		_music.play()
	if save:
		SaveManager.set_setting("music_volume", music_volume)


## Громкость звуков 0..1 (0 — выключены).
func set_sfx_volume(v: float, save: bool = true) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	sfx_enabled = sfx_volume > 0.001
	var i := AudioServer.get_bus_index("SFX")
	AudioServer.set_bus_mute(i, not sfx_enabled)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(sfx_volume, 0.001)))
	if save:
		SaveManager.set_setting("sfx_volume", sfx_volume)


## Сменить музыкальную петлю (у каждого стиля трассы своя) с плавным переходом.
func play_music(path: String) -> void:
	if path == _music_path and _music.playing:
		return
	_music_path = path
	var stream := load(path) as AudioStreamOggVorbis
	if stream == null:
		push_warning("[Audio] нет музыки: %s" % path)
		return
	stream = stream.duplicate()
	stream.loop = true
	if _music.playing:
		var tw := create_tween()
		tw.tween_property(_music, "volume_db", -40.0, 0.35)
		await tw.finished
	_music.stream = stream
	_music.volume_db = -30.0
	_music.play()
	create_tween().tween_property(_music, "volume_db", MUSIC_BASE_DB - _duck, 0.5)


## Проиграть звук. pitch_jitter — случайный разброс высоты, чтобы повторы не надоедали.
## Один и тот же звук не чаще раза в 30 мс (иначе 10 монет за кадр «трещат»).
func play(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0, pitch_jitter: float = 0.04) -> void:
	if not sfx_enabled or not _sfx.has(sfx_name):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sfx_name, -1000)) < 30:
		return
	_last_played[sfx_name] = now
	var p := _pool[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = _sfx[sfx_name]
	p.volume_db = volume_db
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_jitter, pitch_jitter))
	p.play()


func has_sfx(sfx_name: String) -> bool:
	return _sfx.has(sfx_name)


## Приглушить музыку (например, на экране смерти или паузы) и вернуть обратно.
func duck_music(duck: bool, amount: float = 10.0) -> void:
	_duck = amount if duck else 0.0
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", MUSIC_BASE_DB - _duck, 0.3)


## Старый переключатель «звук вкл/выкл» (кнопка в меню): выключает и музыку, и звуки.
func toggle_sound() -> bool:
	var on := not (sfx_enabled or music_enabled)
	set_music_volume(0.8 if on else 0.0)
	set_sfx_volume(1.0 if on else 0.0)
	return on


func vibrate(ms: int = 15) -> void:
	if OS.has_feature("mobile") and bool(SaveManager.get_setting("vibration", true)):
		Input.vibrate_handheld(ms)


## Остановить все звуки (выход из игры: иначе движок жалуется на незакрытые потоки).
func stop_all() -> void:
	for p in _pool:
		p.stop()
		p.stream = null
	if _music:
		_music.stop()
		_music.stream = null


func _exit_tree() -> void:
	stop_all()
