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
const INDEX_PATH := "res://data/levels/index.json"

var state: State = State.PLAYING
## Выбранный стиль трассы (сохраняется в SaveManager).
var style_id := "classic"
## Номер уровня внутри трассы, с 0.
var level_index := 0
var current_level_path := ""
var current_level_id := ""
var current_level_title := ""
## Трасса → список уровней [{id, file, title}].
var levels := {}
## Попытки текущего уровня за эту сессию (сбрасываются при выборе уровня).
var attempts := 0
## Жетон текущего забега: награда за один забег начисляется один раз.
var run_token := ""
var _runs := 0
var _skins_return := ""
var _quitting := false


func _ready() -> void:
	# Закрытие окна идёт через quit(): сначала гасим звук — чистый выход без предупреждений
	get_tree().auto_accept_quit = false
	_load_index()
	var saved := str(SaveManager.data.get("style", "classic"))
	style_id = saved if levels.has(saved) else "classic"
	TrackStyles.set_current(style_id)
	_select(style_id, 0)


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
				list.append({"id": str(e.get("id", e["file"])), "file": str(e["file"]), "title": str(e.get("title", ""))})
		levels[str(sid)] = list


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


## Мир открыт: первый всегда, остальные — когда в предыдущем пройдено WORLD_UNLOCK_LEVELS уровней.
func is_world_unlocked(style: String) -> bool:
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
	current_level_title = info["title"]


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
	select_style(style)
	_select(style, idx)
	attempts = 0
	AudioManager.play_music(TrackStyles.current().music_path)
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().change_scene_to_file(GAME_SCENE)


## QA: запустить уровень по пути к файлу (`-- --level=res://data/levels/x.json`).
func play_path(path: String) -> void:
	current_level_path = path
	current_level_id = path.get_file().get_basename()
	current_level_title = ""
	level_index = 0
	for sid in levels:
		var l: Array = levels[sid]
		for i in l.size():
			if "res://data/levels/" + str(l[i]["file"]) == path:
				style_id = sid
				TrackStyles.set_current(sid)
				_select(sid, i)


func has_next_level() -> bool:
	return level_index + 1 < level_count(style_id)


func next_level() -> void:
	if has_next_level():
		play_level(style_id, level_index + 1)
	else:
		open_level_select(style_id)


func go_to_menu() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	attempts = 0
	get_tree().change_scene_to_file(MENU_SCENE)


func start_level() -> void:
	attempts += 1
	_runs += 1
	run_token = "%s|%d|%d|%d" % [current_level_id, int(Time.get_unix_time_from_system()), Time.get_ticks_usec(), _runs]
	_set_state(State.PLAYING)


func set_paused(on: bool) -> void:
	get_tree().paused = on
	_set_state(State.PAUSED if on else State.PLAYING)


func on_player_died(_reason: String) -> void:
	_set_state(State.DEAD)


func on_level_finished() -> void:
	_set_state(State.FINISHED)


func restart() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene()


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
