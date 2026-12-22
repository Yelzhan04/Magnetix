extends Node
## Autoload: переходы между экранами и прогресс по уровням.
## У каждой из пяти трасс свои уровни — список в data/levels/index.json.
## Уровень открывается, когда пройден предыдущий уровень той же трассы.

signal state_changed(state: int)

enum State { PLAYING, PAUSED, DEAD, FINISHED }

const MENU_SCENE := "res://scenes/menus/TrackSelect.tscn"
const LEVELS_SCENE := "res://scenes/menus/LevelSelect.tscn"
const SKINS_SCENE := "res://scenes/menus/SkinShop.tscn"
const GAME_SCENE := "res://scenes/gameplay/Game.tscn"
const INFINITE_SCENE := "res://scenes/run/InfiniteRun.tscn"
const INDEX_PATH := "res://data/levels/index.json"

var state: State = State.PLAYING
## Выбранный стиль трассы (сохраняется в SaveManager).
var style_id := "classic"
## Номер уровня внутри трассы, с 0.
var level_index := 0
var current_level_path := ""
var current_level_id := ""
## Название текущей трассы на текущем языке (язык можно сменить на паузе).
var current_level_title: String:
	get:
		match mode:
			"endless": return Loc.t("ENDLESS_NAME")
			"daily": return Loc.t("DAILY_NAME")
			"infinite": return "INFINITE RUN"
		var info := level_info(TrackStyles.current().id, level_index)
		return level_title(info) if not info.is_empty() and current_level_path.ends_with(str(info["file"])) else ""
## Трасса → список уровней [{id, file, title}].
var levels := {}
## Попытки текущего уровня за эту сессию (сбрасываются при выборе уровня).
var attempts := 0
## Жетон текущего забега: награда за один забег начисляется один раз.
var run_token := ""
var _runs := 0
## v8: режим забега — "level" (уровень мира), "endless" (бесконечный), "daily" (задание дня).
var mode := "level"
## Данные режима: зерно бесконечного забега, задание дня и т. п.
var run_data := {}
var _skins_return := ""
var _quitting := false
## Идёт переход на уровень (экран загрузки закрывает экран): второй запрос в это время
## игнорируется — двойное нажатие не запускает уровень дважды и не перескакивает через уровень.
var _transition := false


func _ready() -> void:
	# Закрытие окна идёт через quit(): сначала гасим звук — чистый выход без предупреждений
	get_tree().auto_accept_quit = false
	get_window().size_changed.connect(_fit_screen)
	_fit_screen()
	_load_index()
	var saved := str(SaveManager.data.get("style", "classic"))
	style_id = saved if levels.has(saved) else "classic"
	TrackStyles.set_current(style_id)
	_select(style_id, 0)


## Планшет в портрете (iPad 3:4) шире телефона: игра занимает весь экран, без чёрных полос по
## бокам. Телефоны и очень широкие окна (компьютер, телефон боком) — как раньше.
const WIDEST_FULL := 0.8

func _fit_screen() -> void:
	var w := get_window()
	var ratio := float(w.size.x) / maxf(1.0, w.size.y)
	var aspect := Window.CONTENT_SCALE_ASPECT_EXPAND if ratio <= WIDEST_FULL else Window.CONTENT_SCALE_ASPECT_KEEP_WIDTH
	if w.content_scale_aspect != aspect:
		w.content_scale_aspect = aspect


## Веб: сообщить странице (web/shell.html), что первый экран нарисован, и она убрала
## свой экран загрузки. Если игра не позовёт, страница уберёт его сама через 12 с.
var _web_ready_sent := false


func notify_web_ready() -> void:
	if _web_ready_sent or not OS.has_feature("web"):
		return
	_web_ready_sent = true
	await get_tree().process_frame
	await get_tree().process_frame
	BootTrace.mark("menu_drawn")
	JavaScriptBridge.eval("window.mxReady && window.mxReady()", true)


func _load_index() -> void:
	levels.clear()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
	if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("styles")) != TYPE_DICTIONARY:
		push_error("[GameManager] %s повреждён" % INDEX_PATH)
		return
	for sid in parsed["styles"]:
		var list: Array[Dictionary] = []
		for e in parsed["styles"][sid]:
			if typeof(e) == TYPE_DICTIONARY and e.has("file"):
				list.append({"id": str(e.get("id", e["file"])), "file": str(e["file"])})
		levels[str(sid)] = list


## Название уровня на языке игры: LEVEL_<id> в locale/content.csv.
static func level_title(info: Dictionary) -> String:
	var key := "LEVEL_" + str(info.get("id", ""))
	return Loc.t(key) if Loc.has(key) else ""


func levels_of(style: String) -> Array:
	return levels.get(style, [])


func level_count(style: String) -> int:
	return levels_of(style).size()


func level_info(style: String, idx: int) -> Dictionary:
	var l := levels_of(style)
	return l[idx] if idx >= 0 and idx < l.size() else {}


## Уровень доступен: первый всегда, остальные — после прохождения предыдущего.
func is_unlocked(style: String, idx: int) -> bool:
	if idx <= 0:
		return true
	var prev := level_info(style, idx - 1)
	return not prev.is_empty() and bool(SaveManager.level_record(prev["id"]).get("completed", false))


## Сколько уровней мира пройдено.
func style_completed(style: String) -> int:
	var n := 0
	for l in levels_of(style):
		if SaveManager.level_record(l["id"]).get("completed", false):
			n += 1
	return n


## Сколько уровней предыдущего мира нужно пройти, чтобы открылся следующий.
const WORLD_UNLOCK_LEVELS := 2
## Временно (по просьбе от 25.11.2026): все миры открыты сразу, в каждом доступен первый уровень,
## следующие — по прохождению, как обычно. false — снова открывать миры по очереди.
const OPEN_ALL_WORLDS := true


## Мир открыт: первый всегда, остальные — когда в предыдущем пройдено WORLD_UNLOCK_LEVELS уровней
## (или все сразу, пока OPEN_ALL_WORLDS).
func is_world_unlocked(style: String) -> bool:
	if OPEN_ALL_WORLDS:
		return true
	var ids: Array[String] = []
	for st in TrackStyles.all():
		ids.append(st.id)
	var i := ids.find(style)
	if i <= 0:
		return true
	return style_completed(ids[i - 1]) >= mini(WORLD_UNLOCK_LEVELS, level_count(ids[i - 1]))


## Звёзды, собранные на трассе / максимум.
func style_stars(style: String) -> Vector2i:
	var got := 0
	for l in levels_of(style):
		got += SaveManager.level_stars(l["id"])
	return Vector2i(got, level_count(style) * 3)


func _select(style: String, idx: int) -> void:
	var info := level_info(style, idx)
	if info.is_empty():
		return
	level_index = idx
	current_level_id = info["id"]
	current_level_path = "res://data/levels/" + str(info["file"])


func select_style(id: String) -> void:
	if not levels.has(id):
		id = "classic"
	style_id = id
	TrackStyles.set_current(id)
	if str(SaveManager.data.get("style", "")) != id:
		SaveManager.data["style"] = id
		SaveManager.save_game()


## Экран выбора уровня для трассы.
func open_level_select(id: String) -> void:
	if _transition:
		return
	select_style(id)
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file(LEVELS_SCENE)


## Магазин скинов; «назад» возвращает на экран, с которого пришли.
func open_skins() -> void:
	var cur := get_tree().current_scene
	_skins_return = cur.scene_file_path if cur and cur.scene_file_path != "" else MENU_SCENE
	get_tree().paused = false
	get_tree().change_scene_to_file(SKINS_SCENE)


func close_skins() -> void:
	get_tree().change_scene_to_file(_skins_return if _skins_return != "" else MENU_SCENE)


## Совместимость со старым меню: выбор трассы ведёт к её уровням.
func play_style(id: String) -> void:
	open_level_select(id)


func play_level(style: String, idx: int) -> void:
	if _transition:
		return
	_transition = true
	mode = "level"
	run_data = {}
	select_style(style)
	_select(style, idx)
	attempts = 0
	Engine.time_scale = 1.0
	await _cover(false)
	_free_other_world_fonts(TrackStyles.current().id)
	AudioManager.play_music(TrackStyles.current().music_path)
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)
	_transition = false


## Бесконечный забег в мире style: трасса достраивается по ходу, конец — потеря всех сердец.
func play_endless(style: String) -> void:
	if _transition:
		return
	_transition = true
	mode = "endless"
	select_style(style)
	run_data = {"seed": randi()}
	current_level_id = "endless_" + style
	current_level_path = ""
	attempts = 0
	Engine.time_scale = 1.0
	await _cover(false)
	_free_other_world_fonts(TrackStyles.current().id)
	AudioManager.play_music(TrackStyles.current().music_path)
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)
	_transition = false


## INFINITE RUN: отдельный режим со своей сценой. Экран запуска, забег и итоги — внутри неё;
## уровни и выбранный мир не меняются.
func play_infinite() -> void:
	if _transition:
		return
	_transition = true
	mode = "infinite"
	run_data = {}
	attempts = 0
	Engine.time_scale = 1.0
	TrackStyles.set_current("classic")
	var best := int(SaveManager.infinite()["best_m"])
	await Loading.cover(TrackStyles.current(), "INFINITE RUN", Loc.t("ENDLESS_BEST", {"n": best}) if best > 0 else Loc.t("RUN_SUB"), false)
	get_tree().paused = false
	get_tree().change_scene_to_file(INFINITE_SCENE)
	_transition = false


## Задание дня: одна трасса на день, цель и награда (RunModes.daily_info).
func play_daily() -> void:
	if _transition:
		return
	_transition = true
	mode = "daily"
	var info := RunModes.daily_info()
	select_style(str(info["style"]))
	run_data = {"info": info, "level": RunModes.daily_level(info)}
	current_level_id = "daily_" + str(info["date"])
	current_level_path = ""
	attempts = 0
	Engine.time_scale = 1.0
	await _cover(false)
	_free_other_world_fonts(TrackStyles.current().id)
	AudioManager.play_music(TrackStyles.current().music_path)
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)
	_transition = false


## Шрифты хранят нарисованные буквы каждого размера (кэш глифов). За сессию по пяти мирам он
## вырастал до ~60 МБ памяти и ~57 МБ текстур (замер QaJourney). Перед уровнем чистим кэш
## шрифтов других миров: нужные буквы дорисуются, когда понадобятся (это быстро).
func _free_other_world_fonts(style: String) -> void:
	var keep := {"res://assets/fonts/RussoOne-Regular.ttf": true}   # 3D-надписи на трассе (все миры)
	var cur := TrackStyles.by_id(style)
	if cur:
		keep[cur.font_path] = true
	for st in TrackStyles.all():
		if keep.has(st.font_path) or not ResourceLoader.has_cached(st.font_path):
			continue
		var f := load(st.font_path) as FontFile
		if f:
			# Только нарисованные размеры (текстуры букв); сам шрифт остаётся (clear_cache()
			# удалил бы и его — меню потом рисовало бы карточки этим шрифтом с ошибками)
			for ci in f.get_cache_count():
				for sz in f.get_size_cache_list(ci):
					f.remove_size_cache(ci, sz)
			keep[st.font_path] = true   # шрифт общий у нескольких миров — чистим один раз


## Экран загрузки уровня (Loading) закрывает экран до смены сцены, поэтому
## застывшего кадра меню, пока строится уровень, больше не видно.
func _cover(quick: bool) -> void:
	var st := TrackStyles.current()
	var line: String
	match mode:
		"endless":
			var best := SaveManager.endless_best(st.id)
			line = Loc.t("ENDLESS_LINE_BEST", {"n": best}) if best > 0 else Loc.t("ENDLESS_NAME")
		"daily":
			line = Loc.t("DAILY_NAME") + " · " + RunModes.goal_text(run_data.get("info", {}))
		_:
			line = Loc.t("LVL_LINE", {"n": level_index + 1, "title": current_level_title}) if current_level_title != "" else Loc.t("LVL_LINE_SHORT", {"n": level_index + 1})
	await Loading.cover(st, st.title, line, quick)


## QA: запустить уровень по пути к файлу (`-- --level=res://data/levels/x.json`).
func play_path(path: String) -> void:
	mode = "level"
	current_level_path = path
	current_level_id = path.get_file().get_basename()
	level_index = 0
	for sid in levels:
		var l: Array = levels[sid]
		for i in l.size():
			if "res://data/levels/" + str(l[i]["file"]) == path:
				style_id = sid
				TrackStyles.set_current(sid)
				_select(sid, i)


func has_next_level() -> bool:
	return mode == "level" and level_index + 1 < level_count(style_id)


func next_level() -> void:
	if has_next_level():
		play_level(style_id, level_index + 1)
	else:
		open_level_select(style_id)


func go_to_menu() -> void:
	if _transition:
		return
	mode = "level"
	Engine.time_scale = 1.0
	Loading.hide_now()
	get_tree().paused = false
	attempts = 0
	get_tree().change_scene_to_file(MENU_SCENE)


func start_level() -> void:
	if mode == "infinite":
		current_level_id = "infinite"
	attempts += 1
	_runs += 1
	run_token = "%s|%d|%d|%d" % [current_level_id, int(Time.get_unix_time_from_system()), Time.get_ticks_usec(), _runs]
	if mode != "infinite":
		Analytics.track("level_start", {"level_id": current_level_id, "world": style_id, "mode": mode})
	_set_state(State.PLAYING)


func set_paused(on: bool) -> void:
	get_tree().paused = on
	_set_state(State.PAUSED if on else State.PLAYING)


func on_player_died(_reason: String) -> void:
	_set_state(State.DEAD)


func on_level_finished() -> void:
	_set_state(State.FINISHED)


func restart() -> void:
	if _transition:
		return
	_transition = true
	Engine.time_scale = 1.0
	if mode == "endless":
		run_data["seed"] = randi()   # новый забег — новая трасса
	await _cover(true)
	get_tree().paused = false
	get_tree().reload_current_scene()
	_transition = false


func _set_state(s: State) -> void:
	state = s
	state_changed.emit(s)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit(0)


## Выход из игры (закрытие окна, QA и тесты): сначала гасим звук и даём аудиосерверу кадр закрыть потоки.
func quit(code: int = 0) -> void:
	if _quitting:
		return
	_quitting = true
	AudioManager.stop_all()
	# Аудиопоток закрывает остановленные звуки в реальном времени (при --fixed-fps кадры идут
	# быстрее реального времени), поэтому ждём по часам, а не по кадрам
	await get_tree().process_frame
	OS.delay_msec(120)
	await get_tree().process_frame
	get_tree().quit(code)
