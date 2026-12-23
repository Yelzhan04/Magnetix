extends Node
## Autoload: звук игры.
## Шины: Master → Music / SFX / UI / Ambient, у каждой своя громкость (сохраняется в SaveManager).
##
## Музыка мира — AudioStreamSynchronized из трёх петель одинаковой длины: основная
## (music_<мир>.ogg), слой «напряжения» (drive_<мир>.ogg) и слой событий (peak_<мир>.ogg).
## Громкость слоёв меняется в игре (set_intensity: комбо; set_event: события), поэтому музыка
## «разгоняется» без перезапуска. Изредка слышен далёкий голос мира (world_life).
## Опасность (последнее сердце) — фильтр низких частот на шине Music (set_danger).
## Смена мира — перекрёстное затухание двух плееров; повторный запуск того же мира
## (быстрый рестарт) музыку не перезапускает. Фон мира (ambient/amb_<мир>.ogg) — своя шина.
##
## Звуки — пул плееров; один и тот же звук не чаще раза в MIN_GAP мс и не больше
## MAX_VOICES копий одновременно (10 монет за кадр не «трещат»).
## compose_districts.py создаёт музыку, фон и локальные варианты игровых эффектов.
const LOCAL_EVENTS := ["coin", "orb", "land", "crusher", "phase", "gate_open",
	"zap", "explosion", "damage", "whoosh", "blade", "pulse"]
var _district_sfx := {}
var _crossfade: Tween
var _amb_fade: Tween
var _victory_fade: Tween

const SFX_DIR := "res://assets/audio/sfx/"
const AMB_DIR := "res://assets/audio/ambient/"
const SFX_NAMES := [
	"switch_n", "switch_s", "whoosh", "land", "death", "finish", "ui_tap",
	"coin", "orb", "crystal", "health", "shield", "shield_break", "damage", "heart_break",
	"explosion", "victory", "game_over", "powerup", "star", "laser_warn", "laser_on", "zap",
	"crusher", "blade", "gate_open", "crumble", "pulse", "speed", "slowmo", "phase", "magnet",
	"combo", "near_miss", "alarm", "ui_open",
	"attract", "repel", "respawn", "perfect", "combo_break", "pause", "resume",
	# v8: свой звук смены полярности в каждом мире (у Классики — общий switch_n / switch_s)
	"switch_n_scifi", "switch_s_scifi", "switch_n_popart", "switch_s_popart",
	"switch_n_artdeco", "switch_s_artdeco", "switch_n_brick", "switch_s_brick",
	# предупреждения, события уровня и механизмы (assets/audio/gen_warn_sfx.py)
	"warn_mine", "warn_tnt", "warn_electric", "warn_cargo", "warn_flip",
	"mech_wake", "mech_tick", "mech_gear", "mech_crane", "mech_slide", "mech_clank",
	"ev_storm", "ev_laser", "ev_chaos", "ev_gravity", "ev_time", "ev_overload", "ev_bonus", "ev_end",
	# INFINITE RUN (assets/audio/gen_run_sfx.py)
	"run_lane", "run_turn", "run_jump", "run_stage", "run_gate", "run_over",
	"run_record", "run_crash", "run_fall", "run_bump", "run_wind", "run_check", "run_stamp",
	"run_break_neon", "run_break_space", "run_break_toon", "run_break_deco", "run_break_plastic",
	# голоса миров: далёкие звуки и знак перехода (assets/audio/gen_world_sfx.py)
	"far_classic", "far_scifi", "far_popart", "far_artdeco", "far_brick",
	"world_classic", "world_scifi", "world_popart", "world_artdeco", "world_brick",
	"run_event_neon", "run_event_space", "run_event_toon", "run_event_deco", "run_event_plastic",
]
## Эти звуки идут в шину UI (своя громкость «Интерфейс»).
const UI_SOUNDS := ["ui_tap", "ui_open", "pause", "resume", "star"]
const POOL_SIZE := 16
const UI_POOL := 4
const MIN_GAP := {"coin": 45, "zap": 60, "crumble": 50, "explosion": 50, "land": 60,
		"repel": 170, "attract": 120, "mech_wake": 900}   # частые смены полюса и частые механизмы сливаются в один звук
const MAX_VOICES := 3
## Важность звука, когда все плееры заняты: предупреждение об опасности не обрывается никогда
## менее важным, а фоновый механизм уступает место всему. Остальные звуки — действия игрока (1).
const DANGER_SOUNDS: Array[String] = ["laser_warn", "warn_mine", "warn_tnt", "warn_electric", "warn_cargo", "warn_flip",
	"mech_gear", "damage", "heart_break", "shield_break", "death", "game_over", "run_crash", "run_fall"]
const DECOR_SOUNDS: Array[String] = ["mech_slide", "mech_clank", "mech_wake", "crumble", "run_stamp"]
const MUSIC_BASE_DB := -7.0
const AMB_BASE_DB := -14.0
## Далёкий голос мира: пауза между звуками, с, и громкость; после предупреждения молчит FAR_QUIET с.
const FAR_GAP := Vector2(11.0, 21.0)
const FAR_DB := -11.0
const FAR_QUIET := 1.5
const BUSES := ["Music", "SFX", "UI", "Ambient"]
## Громкости по умолчанию (0..1) и ключи настроек.
const VOLUMES := {"Master": 1.0, "Music": 0.8, "SFX": 1.0, "UI": 0.8, "Ambient": 0.6}
const SETTING_KEYS := {"Master": "master_volume", "Music": "music_volume", "SFX": "sfx_volume",
		"UI": "ui_volume", "Ambient": "ambient_volume"}
## Группы настроек: «Звуки» — игра и кнопки, «Музыка» — музыка и фон миров.
const SOUND_BUSES: Array[String] = ["SFX", "UI"]
const MUSIC_BUSES: Array[String] = ["Music", "Ambient"]
## Ступени громкости: доля обычной громкости шины. На слух каждая примерно вдвое громче прошлой.
const STEPS: Array[float] = [0.0, 0.25, 0.55, 1.0]

var sfx_enabled := true
var music_enabled := true
var music_volume := 0.8
var sfx_volume := 1.0
var volumes := VOLUMES.duplicate()

var _sfx := {}
var _pool: Array[AudioStreamPlayer] = []
var _ui_pool: Array[AudioStreamPlayer] = []
var _next := 0
var _ranks: Array[int] = []      # важность звука, который играет каждый плеер пула
var _ui_next := 0
var _music: Array[AudioStreamPlayer] = []
var _cur := 0
var _music_path := ""
var _amb: AudioStreamPlayer
var _amb_path := ""
var _duck := 0.0
var _duck_target := 0.0
var _last_played := {}
var _intensity := 0.0
var _intensity_target := 0.0
var _event := 0.0
var _event_target := 0.0
var _danger := 0.0
var _danger_target := 0.0
var _lowpass: AudioEffectLowPassFilter
var _lowpass_idx := -1


func _ready() -> void:
	BootTrace.mark("audio_start")
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in BUSES:
		_ensure_bus(b)
	_lowpass = AudioEffectLowPassFilter.new()
	_lowpass.cutoff_hz = 20000.0
	var mi := AudioServer.get_bus_index("Music")
	AudioServer.add_bus_effect(mi, _lowpass)
	_lowpass_idx = AudioServer.get_bus_effect_count(mi) - 1
	AudioServer.set_bus_effect_enabled(mi, _lowpass_idx, false)
	for n in SFX_NAMES:
		var path: String = SFX_DIR + n + ".wav"
		if ResourceLoader.exists(path):
			_sfx[n] = load(path)
		else:
			push_warning("[Audio] нет звука %s" % path)
	for i in POOL_SIZE:
		_pool.append(_player(&"SFX"))
		_ranks.append(0)
	for i in UI_POOL:
		_ui_pool.append(_player(&"UI"))
	for i in 2:
		var m := _player(&"Music")
		m.volume_db = -60.0
		_music.append(m)
	_amb = _player(&"Ambient")
	_amb.volume_db = -60.0
	_far = _player(&"Ambient")
	_wind = _player(&"SFX")
	_wind.volume_db = -60.0
	_drop_sliders()
	for bus in VOLUMES:
		set_volume(bus, float(SaveManager.get_setting(SETTING_KEYS[bus], VOLUMES[bus])), false)
	play_music(TrackStyles.current().music_path)
	BootTrace.mark("audio_done")
	_watch_page_visibility()


func _player(bus: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var i := AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus_name)
	AudioServer.set_bus_send(i, &"Master")


# --- Громкость ------------------------------------------------------------------------------

## Громкость шины 0..1 (0 — выключена). bus: Master / Music / SFX / UI / Ambient.
func set_volume(bus: String, v: float, save: bool = true) -> void:
	v = clampf(v, 0.0, 1.0)
	volumes[bus] = v
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, v <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)) - (_duck if bus in ["Music", "Ambient"] else 0.0))
	match bus:
		"Music":
			music_volume = v
			music_enabled = v > 0.001
		"SFX":
			sfx_volume = v
			sfx_enabled = v > 0.001
	if save:
		SaveManager.set_setting(SETTING_KEYS[bus], v)


func get_volume(bus: String) -> float:
	return float(volumes.get(bus, 1.0))


func is_on(buses: Array[String]) -> bool:
	return buses.any(func(b: String) -> bool: return get_volume(b) > 0.001)


func switch_buses(buses: Array[String], on: bool) -> void:
	set_step(buses, STEPS.size() - 1 if on else 0)


## Громкость группы ступенями: 0 — выключено, 3 — обычная громкость игры.
func set_step(buses: Array[String], step: int) -> void:
	for b in buses:
		set_volume(b, VOLUMES[b] * STEPS[clampi(step, 0, STEPS.size() - 1)])


## На какой ступени группа сейчас (по самой громкой шине группы).
func step_of(buses: Array[String]) -> int:
	var k := 0.0
	for b in buses:
		k = maxf(k, get_volume(b) / float(VOLUMES[b]))
	if k <= 0.001:
		return 0
	var best := 1
	for i in range(1, STEPS.size()):
		if absf(STEPS[i] - k) < absf(STEPS[best] - k):
			best = i
	return best


## Старые ползунки: группа, где что-то слышно, один раз получает обычную громкость, а выключенная
## остаётся выключенной. Дальше игрок выбирает ступень сам.
func _drop_sliders() -> void:
	if bool(SaveManager.get_setting("sound_switches", false)):
		return
	var master := float(SaveManager.get_setting("master_volume", 1.0))
	for group: Array[String] in [SOUND_BUSES, MUSIC_BUSES]:
		var on := master > 0.001 and group.any(func(b: String) -> bool:
			return float(SaveManager.get_setting(SETTING_KEYS[b], VOLUMES[b])) > 0.001)
		switch_buses(group, on)
	set_volume("Master", 1.0)
	SaveManager.set_setting("sound_switches", true)


## Старые вызовы (настройки v6).
func set_music_volume(v: float, save: bool = true) -> void:
	set_volume("Music", v, save)


func set_sfx_volume(v: float, save: bool = true) -> void:
	set_volume("SFX", v, save)


# --- Музыка и фон -----------------------------------------------------------------------------

## Музыка мира по пути основной петли (music_<мир>.ogg). Тот же мир — без перезапуска.
## fade — длина перекрёстного затухания, с (INFINITE RUN меняет миры на ходу — дольше).
func play_music(path: String, fade: float = 0.8) -> void:
	if path == _music_path and _music[_cur].playing:
		return
	var base := load(path) as AudioStreamOggVorbis
	if base == null:
		push_warning("[Audio] нет музыки: %s" % path)
		return
	_kill_fades()
	_music_path = path
	var world := path.get_file().get_basename().trim_prefix("music_")
	_district_sfx.clear()
	for event in LOCAL_EVENTS:
		var file := "res://assets/audio/districts/%s/%s.wav" % [world, event]
		if ResourceLoader.exists(file):
			_district_sfx[event] = load(file)
	var stream: AudioStream = _with_loop(base)
	var drive_path := path.get_base_dir().path_join("drive_%s.ogg" % world)
	if ResourceLoader.exists(drive_path):
		var sync := AudioStreamSynchronized.new()
		sync.stream_count = 2
		sync.set_sync_stream(0, stream)
		sync.set_sync_stream(1, _with_loop(load(drive_path)))
		sync.set_sync_stream_volume(1, linear_to_db(maxf(_intensity, 0.001)))
		var peak_path := path.get_base_dir().path_join("peak_%s.ogg" % world)
		if ResourceLoader.exists(peak_path):
			sync.stream_count = 3
			sync.set_sync_stream(2, _with_loop(load(peak_path)))
			sync.set_sync_stream_volume(2, linear_to_db(maxf(_event * 1.4, 0.001)))
		stream = sync
	# Перекрёстное затухание: старый плеер гаснет, новый разгорается
	var old := _music[_cur]
	_cur = 1 - _cur
	var nw := _music[_cur]
	nw.stream = stream
	nw.volume_db = -40.0
	nw.play()
	var tw := create_tween().set_parallel()
	_crossfade = tw
	nw.pitch_scale = _tempo
	tw.tween_property(nw, "volume_db", MUSIC_BASE_DB, fade)
	if old.playing:
		play("whoosh", -12.0)
		tw.tween_property(old, "volume_db", -60.0, fade)
		tw.chain().tween_callback(old.stop)
	_play_ambient(AMB_DIR + "amb_%s.ogg" % world)


func _kill_fades() -> void:
	# A pending callback must never stop a player reused for the next district.
	for fade in [_crossfade, _amb_fade, _victory_fade]:
		if fade != null and fade.is_valid():
			fade.kill()


func _with_loop(s: AudioStream) -> AudioStream:
	if s is AudioStreamOggVorbis:
		var d := (s as AudioStreamOggVorbis).duplicate() as AudioStreamOggVorbis
		d.loop = true
		return d
	return s


func _play_ambient(path: String) -> void:
	if path == _amb_path and _amb.playing:
		return
	_amb_path = path
	if not ResourceLoader.exists(path):
		_amb.stop()
		return
	var tw := create_tween()
	_amb_fade = tw
	if _amb.playing:
		tw.tween_property(_amb, "volume_db", -60.0, 0.5)
	tw.tween_callback(func() -> void:
		_amb.stream = _with_loop(load(path))
		_amb.play())
	tw.tween_property(_amb, "volume_db", AMB_BASE_DB, 1.0)


## Напряжение музыки 0..1: громкость слоя drive (комбо, события). Меняется плавно.
func set_intensity(k: float) -> void:
	_intensity_target = clampf(k, 0.0, 1.0)


## Идёт событие уровня или забега: вступает третий слой музыки.
func set_event(on: bool) -> void:
	_event_target = 1.0 if on else 0.0


## Темп музыки: 1 — как записана. INFINITE RUN чуть поднимает его вместе со скоростью.
var _tempo := 1.0


func set_tempo(k: float) -> void:
	_tempo = clampf(k, 0.8, 1.25)
	for m in _music:
		m.pitch_scale = _tempo


## Ветер скорости: k — громкость 0..1, fast — высота. Вызывать каждый кадр; без вызовов стихает.
var _wind: AudioStreamPlayer
var _wind_db := -60.0


func set_wind(k: float, fast: float) -> void:
	if not _wind.playing:
		if k <= 0.0 or not _sfx.has("run_wind"):
			return
		if _wind.stream == null:
			var w := (_sfx["run_wind"] as AudioStreamWAV).duplicate() as AudioStreamWAV
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
			w.loop_end = int(w.get_length() * w.mix_rate)
			_wind.stream = w
		_wind.play()
	_wind_db = linear_to_db(maxf(0.0015, k)) if sfx_enabled else -60.0
	_wind.pitch_scale = 0.8 + 0.6 * fast


## Далёкий голос мира: поезд за домами, эхо портала, трибуны, колокол, пресс в соседнем цехе.
## Звучит редко, на своём плеере в шине фона, и замолкает, как только рядом звучит предупреждение:
## спутать его с опасностью нельзя. Вызывать каждый кадр, пока идёт забег.
var _far: AudioStreamPlayer
var _far_t := 7.0


func world_life(delta: float) -> void:
	_far_t -= delta
	if _far_t > 0.0 or _far.playing or _warned_ago() < FAR_QUIET:
		return
	_far_t = randf_range(FAR_GAP.x, FAR_GAP.y)
	var s: AudioStream = _sfx.get("far_" + _music_path.get_file().get_basename().trim_prefix("music_"))
	if s == null:
		return
	_far.stream = s
	_far.volume_db = FAR_DB + randf_range(-3.0, 0.0)
	_far.pitch_scale = randf_range(0.92, 1.06)
	_far.play()


## Сколько секунд назад прозвучало последнее предупреждение об опасности.
var _warned_ms := -100000


func _warned_ago() -> float:
	return (Time.get_ticks_msec() - _warned_ms) / 1000.0


## Опасность (последнее сердце): музыка «глохнет» фильтром, звуки остаются чёткими.
func set_danger(on: bool) -> void:
	_danger_target = 1.0 if on else 0.0


## Победа: музыка затихает под фанфару и через пару секунд возвращается.
func victory_sting(perfect: bool) -> void:
	set_intensity(0.0)
	set_event(false)
	set_danger(false)
	play("victory", -1.0)
	if perfect:
		get_tree().create_timer(0.55, true, false, true).timeout.connect(func() -> void: play("perfect", -3.0))
	var m := _music[_cur]
	var tw := create_tween()
	if _victory_fade and _victory_fade.is_valid():
		_victory_fade.kill()
	_victory_fade = tw
	tw.tween_property(m, "volume_db", MUSIC_BASE_DB - 14.0, 0.2)
	tw.tween_interval(2.2)
	tw.tween_property(m, "volume_db", MUSIC_BASE_DB, 1.2)


func _process(delta: float) -> void:
	# Pause attenuation is independent of player crossfades and saved volume.
	if not is_equal_approx(_duck, _duck_target):
		_duck = move_toward(_duck, _duck_target, 34.0 * delta)
		for bus in ["Music", "Ambient"]:
			var gain := linear_to_db(maxf(float(volumes[bus]), 0.001))
			AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), gain - _duck)
	if not is_equal_approx(_intensity, _intensity_target):
		_intensity = move_toward(_intensity, _intensity_target, delta * (1.2 if _intensity_target > _intensity else 0.5))
		var s := _music[_cur].stream as AudioStreamSynchronized
		if s:
			s.set_sync_stream_volume(1, linear_to_db(maxf(_intensity, 0.001)))
	if not is_equal_approx(_event, _event_target):
		_event = move_toward(_event, _event_target, delta * (1.4 if _event_target > _event else 0.7))
		var s3 := _music[_cur].stream as AudioStreamSynchronized
		if s3 and s3.stream_count > 2:
			s3.set_sync_stream_volume(2, linear_to_db(maxf(_event * 1.4, 0.001)))
	if _far.playing and _warned_ago() < FAR_QUIET:   # рядом опасность: далёкий звук уступает
		_far.volume_db -= 60.0 * delta
		if _far.volume_db < -45.0:
			_far.stop()
	if _wind.playing:
		_wind.volume_db = move_toward(_wind.volume_db, -60.0 if get_tree().paused else _wind_db, delta * 60.0)
		_wind_db = move_toward(_wind_db, -60.0, delta * 60.0)   # сцена ушла и больше не зовёт set_wind
		if _wind.volume_db <= -59.0 and _wind_db <= -59.0:
			_wind.stop()
	if not is_equal_approx(_danger, _danger_target):
		_danger = move_toward(_danger, _danger_target, delta * 1.5)
		var mi := AudioServer.get_bus_index("Music")
		AudioServer.set_bus_effect_enabled(mi, _lowpass_idx, _danger > 0.01)
		_lowpass.cutoff_hz = lerpf(20000.0, 700.0, sqrt(_danger))


# --- Звуки ---------------------------------------------------------------------------------------

## Проиграть звук. pitch_jitter — случайный разброс высоты, чтобы повторы не надоедали.
## Звук смены полярности текущего мира (к синему — N, к красному — S).
func switch_sound(to_blue: bool) -> String:
	var base := "switch_n" if to_blue else "switch_s"
	var own: String = base + "_" + TrackStyles.current().id
	return own if _sfx.has(own) else base


## QA (`--audio-audit`): счётчики по каждому звуку — сыграно, отброшено защитой от
## наложения (MIN_GAP), отброшено лимитом голосов, сыграно на паузе, неизвестное имя.
var audit := {}
var _audit_on := "--audio-audit" in OS.get_cmdline_user_args()


func _count(sfx_name: String, what: String) -> void:
	if not _audit_on:
		return
	if not audit.has(sfx_name):
		audit[sfx_name] = {"played": 0, "gap": 0, "voices": 0, "paused": 0, "missing": 0}
	audit[sfx_name][what] += 1


## QA: итог аудита одной строкой на звук.
func audit_report() -> String:
	var lines: Array[String] = []
	var names := audit.keys()
	names.sort()
	for n in names:
		var a: Dictionary = audit[n]
		lines.append("AUDIO: %s played=%d gap_drop=%d voice_drop=%d paused=%d missing=%d" % [n, a["played"], a["gap"], a["voices"], a["paused"], a["missing"]])
	return "\n".join(lines)


func play(sfx_name: String, volume_db: float = 0.0, pitch: float = 1.0, pitch_jitter: float = 0.04) -> void:
	if not _sfx.has(sfx_name):
		_count(sfx_name, "missing")
		return
	var ui := sfx_name in UI_SOUNDS
	if not ui and not sfx_enabled:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sfx_name, -1000)) < int(MIN_GAP.get(sfx_name, 30)):
		_count(sfx_name, "gap")
		return
	var stream: AudioStream = _district_sfx.get(sfx_name, _sfx[sfx_name])
	var pool := _ui_pool if ui else _pool
	var voices := 0
	for q in pool:
		if q.playing and q.stream == stream:
			voices += 1
	if voices >= MAX_VOICES:
		_count(sfx_name, "voices")
		return
	var slot := -1
	if not ui:
		slot = pick_slot(rank_of(sfx_name))
		if slot < 0:
			_count(sfx_name, "voices")
			return
	_count(sfx_name, "played")
	if not ui and get_tree().paused:
		_count(sfx_name, "paused")
	_last_played[sfx_name] = now
	if sfx_name in DANGER_SOUNDS:
		_warned_ms = now
	var p: AudioStreamPlayer
	if ui:
		p = _ui_pool[_ui_next]
		_ui_next = (_ui_next + 1) % UI_POOL
	else:
		p = _pool[slot]
		_ranks[slot] = rank_of(sfx_name)
		_next = (slot + 1) % POOL_SIZE
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch * (1.0 + randf_range(-pitch_jitter, pitch_jitter))
	p.play()


## 2 — опасность, 1 — действие, 0 — фон.
static func rank_of(sfx_name: String) -> int:
	return 2 if sfx_name in DANGER_SOUNDS else (0 if sfx_name in DECOR_SOUNDS else 1)


## Плеер для звука: свободный, иначе самый старый из наименее важных. Более важный звук
## не прерывается: тогда -1, и новый звук пропускается.
func pick_slot(rank: int) -> int:
	var best := -1
	for i in POOL_SIZE:
		var q := (_next + i) % POOL_SIZE
		if not _pool[q].playing:
			return q
		if _ranks[q] <= rank and (best < 0 or _ranks[q] < _ranks[best]):
			best = q
	return best


func has_sfx(sfx_name: String) -> bool:
	return _sfx.has(sfx_name)


## Приглушить музыку (пауза, экран смерти) и вернуть обратно.
func duck_music(duck: bool, amount: float = 10.0) -> void:
	_duck_target = amount if duck else 0.0


## Старый переключатель «звук вкл/выкл»: выключает и музыку, и звуки.
func toggle_sound() -> bool:
	var on := not (sfx_enabled or music_enabled)
	set_music_volume(0.8 if on else 0.0)
	set_sfx_volume(1.0 if on else 0.0)
	return on


func vibrate(ms: int = 15) -> void:
	# В вебе на Android работает navigator.vibrate (на iPhone браузер вибрацию не даёт)
	if (OS.has_feature("mobile") or OS.has_feature("web_android")) and bool(SaveManager.get_setting("vibration", true)):
		Input.vibrate_handheld(ms)


## Веб: вкладку спрятали (другая вкладка, свернули браузер, заблокировали телефон) — звук
## выключается, вернулись — включается с теми же настройками громкости. Раньше музыка могла
## играть из фоновой вкладки, а игра в это время стояла.
var _vis_cb: JavaScriptObject
var _hidden_mute := false


func _watch_page_visibility() -> void:
	if not OS.has_feature("web"):
		return
	var doc := JavaScriptBridge.get_interface("document")
	if doc == null:
		return
	_vis_cb = JavaScriptBridge.create_callback(_on_visibility)
	doc.addEventListener("visibilitychange", _vis_cb)


func _on_visibility(_args: Array) -> void:
	var hidden := bool(JavaScriptBridge.eval("document.hidden", true))
	set_page_hidden(hidden)


## Спрятать/вернуть страницу (веб) или приложение: глушит общую шину, не трогая настройки.
func set_page_hidden(hidden: bool) -> void:
	if hidden == _hidden_mute:
		return
	_hidden_mute = hidden
	var i := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(i, hidden or float(volumes.get("Master", 1.0)) <= 0.001)
	if hidden:
		# Игра на уровне тоже должна встать на паузу (вкладка спрятана — шар не должен разбиться)
		var sc := get_tree().current_scene
		if sc and sc.has_method("_pause"):
			sc.call("_pause")


## Остановить все звуки (выход из игры: иначе движок жалуется на незакрытые потоки).
func stop_all() -> void:
	_kill_fades()
	for p in _pool + _ui_pool:
		p.stop()
		p.stream = null
	for m in _music:
		m.stop()
		m.stream = null
	for q in [_amb, _far, _wind]:
		if q:
			q.stop()
			q.stream = null


func _exit_tree() -> void:
	stop_all()
