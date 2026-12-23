extends Node
## Autoload: сохранение прогресса и настроек.
##  * атомарная запись: сначала save.tmp, затем замена save.json (старая копия → save.bak);
##  * контрольная сумма: повреждённый файл не загружается, берётся резервная копия;
##  * награды за уровень начисляются один раз (по уникальному жетону забега).

signal coins_changed(total: int)
signal skin_changed(id: String)
signal settings_changed

const DIR := "user://"
## Имена файлов. В режиме QA (`--autoplay`, `--test`) — отдельные файлы qa_*, чтобы тесты
## не трогали прогресс игрока.
var FILE := "save.json"
var TMP := "save.tmp"
var BAK := "save.bak"
const VERSION := 1
const SALT := "magnet-rush/save/v1"
const MAX_RUN_TOKENS := 64

var data: Dictionary = {}
var loaded_from := ""   # "main" / "backup" / "new" — для тестов и отладки


func _ready() -> void:
	BootTrace.mark("save_start")
	var args := OS.get_cmdline_user_args()
	if "--autoplay" in args or "--test" in args or "--qa-save" in args or "--qa-journey" in args:
		use_files("qa_save")
	load_game()
	Loc.start(Loc.setting())


## Сменить набор файлов сохранения (имя без расширения).
func use_files(base: String) -> void:
	FILE = base + ".json"
	TMP = base + ".tmp"
	BAK = base + ".bak"


## Веб и телефоны — «авто» (подстраивается под устройство), ПК — «высокое».
static func default_quality() -> String:
	return "auto" if OS.has_feature("web") or OS.has_feature("mobile") else "high"


static func defaults() -> Dictionary:
	return {
		"version": VERSION,
		"coins": 0,
		"orbs": 0,
		"crystals": 0,
		"total_score": 0,
		"levels": {},
		"skins_owned": ["default"],
		"skin": "default",
		"style": "classic",
		"settings": {"music_volume": 0.8, "sfx_volume": 1.0, "vibration": true, "quality": default_quality(), "quality_v": 4, "fps_overlay": false, "reduce_motion": false, "language": "auto"},
		"committed_runs": [],
		"stats": {"runs": 0, "wins": 0, "deaths": 0, "perfect_runs": 0, "best_combo": 0, "near_total": 0, "precise_total": 0},
		"achievements": {},
		"tutorial_done": false,
		"mech_seen": [],
		"bonus_seen": [],
		"worlds_met": [],   # миры, появление которых уже показали (WorldArrival)
		# v8: рекорды бесконечного забега по мирам {мир: {"best_m", "best_score"}} и задание дня
		"endless": {},
		"daily": {},
		# INFINITE RUN: рекорды и статистика режима, last — последние забеги {m, score, coins, speed}
		"infinite": {"best_m": 0, "best_score": 0, "coins": 0, "runs": 0, "max_speed": 0.0, "total_m": 0, "last": []},
		# Косметика, кроме шаров (шары — skins_owned/skin): купленное и надетое по категориям;
		# seen — новинки, которые игрок уже открывал в магазине
		"cosmetics": {"owned": [], "equipped": {}, "seen": []},
		# Награды коллекций миров, которые уже забрали (Collections)
		"collections": {"claimed": []},
		# Самое позднее виденное время (TimeGuard) и календарь подарков (DailyRewards)
		"clock": {"max_seen": 0},
		"calendar": {"last_day": -1, "streak": 0, "weeks": 0},
		# Реклама за награду: сколько наград сегодня и за что уже наградили (Ads)
		"ads": {"day": -1, "count": {}, "keys": []},
		# Покупки за деньги: обработанные транзакции и постоянные права (Store)
		"iap": {"transactions": [], "entitlements": []},
		# Задания дня и недели (Quests)
		"quests": {"day": -1, "week": -1, "daily": [], "weekly": [], "rerolls": 0, "chests": 0, "chest_week": -1},
		# Испытание недели INFINITE RUN (WeeklyRun)
		"weekly_run": {"week": -1, "best_m": 0, "best_score": 0, "runs": 0, "past": []},
		# Первый запуск показан; принятые документы {"terms": {"version", "date", "lang"}}; необязательные согласия
		"welcome_done": false,
		"legal": {},
		"consents": {},
	}


func load_game() -> void:
	var d := _read(DIR + FILE)
	loaded_from = "main"
	if d.is_empty():
		d = _read(DIR + BAK)
		loaded_from = "backup" if not d.is_empty() else "new"
		if loaded_from == "backup":
			push_warning("[Save] основной файл повреждён — загружена резервная копия")
	if d.is_empty():
		d = _read_old_name_save()
		if not d.is_empty():
			loaded_from = "old_name"
	if d.is_empty():
		d = defaults()
		_migrate_old_settings(d)
	data = _merge(defaults(), d)
	# Счётчик собранных монет появился позже самой игры: у прежних сохранений он начинается с
	# того, что точно было, — кошелёк и цены купленного
	if not (d.get("stats", {}) as Dictionary).has("coins_earned"):
		var sum := coins()
		for it in Catalog.all():
			if Cosmetics.owns(str(it["id"])):
				sum += int(it["price"])
		data["stats"]["coins_earned"] = sum
	# v7: в вебе раньше по умолчанию стояло «low» — переводим на «авто» (один раз)
	if int(d.get("settings", {}).get("quality_v", 1)) < 2:
		if data["settings"].get("quality", "") == "low" and default_quality() == "auto":
			data["settings"]["quality"] = "auto"
		data["settings"]["quality_v"] = 2
	# v10: у «авто» две новые верхние ступени (полное разрешение + сглаживание) — выученная
	# ступень сдвигается на 2, а кто справлялся с прежней верхней, начинает с новой
	if int(data["settings"].get("quality_v", 1)) < 3:
		var lv := int(data["settings"].get("auto_level", 1))
		if data["settings"].has("auto_level"):
			data["settings"]["auto_level"] = 1 if lv <= 1 else lv + 2
		data["settings"]["quality_v"] = 3
	# 2.0: новая таблица из 6 ступеней (Stage3D.LEVELS) и режим «среднее»
	if int(data["settings"].get("quality_v", 1)) < 4:
		if data["settings"].has("auto_level"):
			var old := int(data["settings"]["auto_level"])
			data["settings"]["auto_level"] = [0, 1, 2, 3, 3, 4, 5][clampi(old, 0, 6)]
		data["settings"]["quality_v"] = 4


## Прочитать и проверить файл. Пустой словарь — файла нет или он повреждён.
func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	# JSON.new().parse не пишет ошибок в консоль: испорченный файл — штатная ситуация
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or typeof(json.data) != TYPE_DICTIONARY:
		push_warning("[Save] файл повреждён: %s" % path)
		return {}
	var parsed: Dictionary = json.data
	# Сумма считается по точному тексту данных, поэтому int/float после JSON не мешают
	var text := str(parsed.get("payload", ""))
	if text.is_empty() or str(parsed.get("checksum", "")) != _checksum(text):
		push_warning("[Save] контрольная сумма не совпала: %s" % path)
		return {}
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	return _fix_ints(json.data)


func _checksum(text: String) -> String:
	return (SALT + text).sha256_text()


## JSON превращает целые числа во float — возвращаем счётчикам тип int.
func _fix_ints(d: Dictionary) -> Dictionary:
	for k in ["coins", "orbs", "crystals", "total_score", "version"]:
		if d.has(k):
			d[k] = int(d[k])
	return d


## Недостающие ключи берём из значений по умолчанию (старые сохранения не ломаются).
func _merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in over:
		if out.has(k) and typeof(out[k]) == TYPE_DICTIONARY and typeof(over[k]) == TYPE_DICTIONARY and k != "levels":
			out[k] = _merge(out[k], over[k])
		else:
			out[k] = over[k]
	return out


## v8: игра переименована в Magnetix. На ПК папка user:// зависит от названия проекта
## (…/app_userdata/<название>), поэтому прогресс ищем и в старой папке «MAGNET RUSH».
## В вебе и на телефонах путь от названия не зависит, там этот поиск ничего не находит.
const OLD_USER_DIR_NAME := "MAGNET RUSH"


func _read_old_name_save() -> Dictionary:
	if OS.has_feature("web") or OS.has_feature("mobile"):
		return {}
	var old_dir := OS.get_user_data_dir().get_base_dir().path_join(OLD_USER_DIR_NAME)
	if old_dir == OS.get_user_data_dir():
		return {}
	var d := _read(old_dir.path_join(FILE))
	if d.is_empty():
		d = _read(old_dir.path_join(BAK))
	return d


func _migrate_old_settings(d: Dictionary) -> void:
	# Прототип хранил выбранный стиль в settings.cfg
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		d["style"] = str(cfg.get_value("track", "style", "classic"))


func save_game() -> bool:
	data["version"] = VERSION
	var payload_text := JSON.stringify(data)
	var text := JSON.stringify({"payload": payload_text, "checksum": _checksum(payload_text)})
	var f := FileAccess.open(DIR + TMP, FileAccess.WRITE)
	if f == null:
		push_error("[Save] не удалось открыть %s: %s" % [TMP, FileAccess.get_open_error()])
		return false
	f.store_string(text)
	f.close()
	var dir := DirAccess.open(DIR)
	if dir == null:
		return false
	if dir.file_exists(FILE):
		dir.copy(DIR + FILE, DIR + BAK)
		dir.remove(FILE)
	var err := dir.rename(TMP, FILE)
	if err != OK:
		push_error("[Save] не удалось заменить файл сохранения: %d" % err)
		return false
	return true


## Игрок запускает игру впервые (прогресса ещё нет, приветствие не показано).
func is_new_player() -> bool:
	return not bool(data.get("welcome_done", false)) and int(data["stats"].get("runs", 0)) == 0 and (data["levels"] as Dictionary).is_empty() \
			and not bool(data.get("tutorial_done", false))


## «Удалить все данные игры»: сохранение с копиями, старые файлы настроек и картинки «Поделиться».
## После этого игра как после установки.
func wipe() -> void:
	var files: Array[String] = [DIR + FILE, DIR + TMP, DIR + BAK]
	var real := FILE == "save.json"   # проверки работают со своим файлом и чужого не трогают
	if real:
		files.append("user://settings.cfg")
		for f in DirAccess.get_files_at("user://shares") if DirAccess.dir_exists_absolute("user://shares") else PackedStringArray():
			files.append("user://shares/" + f)
	if real and not (OS.has_feature("web") or OS.has_feature("mobile")):
		var old_dir := OS.get_user_data_dir().get_base_dir().path_join(OLD_USER_DIR_NAME)
		if old_dir != OS.get_user_data_dir():
			files.append_array([old_dir.path_join(FILE), old_dir.path_join(BAK)])
	for f in files:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("try{localStorage.removeItem('mr_dpr_cap');localStorage.removeItem('mx_lang')}catch(e){}", true)
	data = defaults()
	loaded_from = "new"
	new_achievements.clear()
	Loc.start(Loc.AUTO)
	coins_changed.emit(0)
	skin_changed.emit("default")
	settings_changed.emit()


# --- Настройки -----------------------------------------------------------------

func get_setting(key: String, default: Variant = null) -> Variant:
	return data.get("settings", {}).get(key, default)


func set_setting(key: String, value: Variant) -> void:
	data["settings"][key] = value
	save_game()
	settings_changed.emit()


# --- Валюта и уровни ------------------------------------------------------------

func coins() -> int:
	return int(data.get("coins", 0))


func level_record(level_id: String) -> Dictionary:
	return data["levels"].get(level_id, {})


func level_stars(level_id: String) -> int:
	return int(level_record(level_id).get("stars", 0))


## Бонусы победы: первое прохождение, каждая новая звезда, новый рекорд очков.
const FIRST_CLEAR_BONUS := 50
const STAR_UP_BONUS := 20
const RECORD_BONUS := 15
## Достижения, открытые последним забегом (их показывает экран итогов и забирает take_new_achievements).
var new_achievements: Array = []


func take_new_achievements() -> Array:
	var a := new_achievements
	new_achievements = []
	return a


## Начислить награды за пройденный уровень. Повторный вызов с тем же жетоном ничего не делает.
## В result дописываются "bonuses" ({вид: монеты}) и "bonus_coins" (всё сверх монет забега,
## включая награды за достижения).
func commit_run(token: String, level_id: String, result: Dictionary) -> bool:
	var tokens: Array = data["committed_runs"]
	if token.is_empty() or token in tokens:
		return false
	var balance_before := coins()
	tokens.append(token)
	while tokens.size() > MAX_RUN_TOKENS:
		tokens.pop_front()
	data["coins"] = coins() + int(result.get("coins", 0))
	data["orbs"] = int(data["orbs"]) + int(result.get("orbs", 0))
	data["crystals"] = int(data["crystals"]) + int(result.get("crystals", 0))
	data["total_score"] = int(data["total_score"]) + int(result.get("score", 0))
	var rec: Dictionary = data["levels"].get(level_id, {})
	var bonuses := {}
	if not rec.get("completed", false):
		bonuses["first_clear"] = FIRST_CLEAR_BONUS
	else:
		var up := int(result.get("stars", 0)) - int(rec.get("stars", 0))
		if up > 0:
			bonuses["stars_up"] = STAR_UP_BONUS * up
		if int(result.get("score", 0)) > int(rec.get("best_score", 0)):
			bonuses["record"] = RECORD_BONUS
	var extra := 0
	for k in bonuses:
		extra += int(bonuses[k])
	data["coins"] = coins() + extra
	rec["completed"] = true
	rec["stars"] = maxi(int(rec.get("stars", 0)), int(result.get("stars", 0)))
	rec["best_score"] = maxi(int(rec.get("best_score", 0)), int(result.get("score", 0)))
	var t := float(result.get("time", 0.0))
	if t > 0.0 and (not rec.has("best_time") or t < float(rec["best_time"])):
		rec["best_time"] = t
	data["levels"][level_id] = rec
	var st: Dictionary = data["stats"]
	st["wins"] = int(st.get("wins", 0)) + 1
	if result.get("perfect", false):
		st["perfect_runs"] = int(st.get("perfect_runs", 0)) + 1
	st["best_combo"] = maxi(int(st.get("best_combo", 0)), int(result.get("max_combo", 0)))
	_quests({"levels": 1, "perfect": 1 if result.get("perfect", false) else 0}, result)
	var before := coins()
	new_achievements.append_array(Achievements.check(data))
	extra += coins() - before
	result["bonuses"] = bonuses
	result["bonus_coins"] = extra
	_coin_event("coin_earn", "level", coins() - balance_before)
	save_game()
	coins_changed.emit(coins())
	return true


## Учесть забег (и проигранный тоже): попытки, Near Miss, точные переключения, лучшее комбо.
## После поражения сразу проверяем достижения (Near Miss и комбо засчитываются всегда).
func record_attempt(died: bool, res: Dictionary = {}) -> void:
	var st: Dictionary = data["stats"]
	st["runs"] = int(st.get("runs", 0)) + 1
	if died:
		st["deaths"] = int(st.get("deaths", 0)) + 1
	st["near_total"] = int(st.get("near_total", 0)) + int(res.get("near_misses", 0))
	st["precise_total"] = int(st.get("precise_total", 0)) + int(res.get("precise", 0))
	st["best_combo"] = maxi(int(st.get("best_combo", 0)), int(res.get("max_combo", 0)))
	if died:
		var before := coins()
		new_achievements.append_array(Achievements.check(data))
		if coins() != before:
			_coin_event("coin_earn", "achievement", coins() - before)
			coins_changed.emit(coins())
	save_game()


## Бесконечный забег закончился (финиша нет): монеты сохраняются всегда, сверху — монеты за
## метры и бонус за новый рекорд мира. В res дописываются "bonus_coins", "record", "best_m".
func commit_endless(token: String, style: String, res: Dictionary) -> bool:
	var tokens: Array = data["committed_runs"]
	if token.is_empty() or token in tokens:
		return false
	var balance_before := coins()
	tokens.append(token)
	while tokens.size() > MAX_RUN_TOKENS:
		tokens.pop_front()
	_add_loot(res)
	var m := int(res.get("meters", 0))
	var all: Dictionary = data["endless"]
	var rec: Dictionary = all.get(style, {})
	var old_best := int(rec.get("best_m", 0))
	var extra := m / RunModes.METERS_PER_COIN
	res["record"] = m > old_best and m > 0
	if res["record"]:
		extra += RunModes.ENDLESS_RECORD_BONUS if old_best > 0 else 0
		rec["best_m"] = m
	rec["best_score"] = maxi(int(rec.get("best_score", 0)), int(res.get("score", 0)))
	all[style] = rec
	data["endless"] = all
	_quests({"endless_m": m}, res)
	data["coins"] = coins() + extra
	res["best_m"] = int(rec["best_m"]) if rec.has("best_m") else m
	var before := coins()
	new_achievements.append_array(Achievements.check(data))
	extra += coins() - before
	res["bonus_coins"] = extra
	_coin_event("coin_earn", "endless", coins() - balance_before)
	save_game()
	coins_changed.emit(coins())
	return true


## INFINITE RUN: сколько последних забегов показывает экран запуска.
const INFINITE_LAST := 8


## Итог забега INFINITE RUN: монеты и рекорды — один раз за забег. В res дописывается
## "record" и прежний рекорд "best_before". Рекорды других режимов не меняются.
func commit_infinite(token: String, res: Dictionary) -> bool:
	var tokens: Array = data["committed_runs"]
	if token.is_empty() or token in tokens:
		return false
	var balance_before := coins()
	tokens.append(token)
	while tokens.size() > MAX_RUN_TOKENS:
		tokens.pop_front()
	_add_loot(res)
	var rec: Dictionary = data["infinite"]
	var m := int(res.get("meters", 0))
	var before := int(rec["best_m"])
	res["best_before"] = before
	res["record"] = m > before
	rec["best_m"] = maxi(before, m)
	rec["best_score"] = maxi(int(rec["best_score"]), int(res.get("score", 0)))
	rec["coins"] = int(rec["coins"]) + int(res.get("coins", 0))
	rec["runs"] = int(rec["runs"]) + 1
	rec["max_speed"] = maxf(float(rec["max_speed"]), float(res.get("max_speed", 0.0)))
	rec["total_m"] = int(rec["total_m"]) + m
	var last: Array = rec["last"]
	last.append({"m": m, "score": int(res.get("score", 0)), "coins": int(res.get("coins", 0)), "speed": float(res.get("max_speed", 0.0))})
	while last.size() > INFINITE_LAST:
		last.pop_front()
	_quests({"infinite_m": m, "infinite_best": m, "gates": int(res.get("gates", 0))}, res)
	new_achievements.append_array(Achievements.check(data))
	_coin_event("coin_earn", "infinite", coins() - balance_before)
	save_game()
	coins_changed.emit(coins())
	return true


## Монеты, собранные после продолжения забега за рекламу. Рекорды, дистанция и задания
## по метрам не меняются: в таблицу идёт путь до первого удара.
func commit_continue(token: String, coins_gained: int) -> bool:
	var tokens: Array = data["committed_runs"]
	if token.is_empty() or token in tokens or coins_gained < 0:
		return false
	var balance_before := coins()
	tokens.append(token)
	data["coins"] = coins() + coins_gained
	data["infinite"]["coins"] = int(data["infinite"]["coins"]) + coins_gained
	_quests({}, {"coins": coins_gained})
	_coin_event("coin_earn", "infinite_continue", coins() - balance_before)
	save_game()
	coins_changed.emit(coins())
	return true


func infinite() -> Dictionary:
	return data["infinite"]


func endless_best(style: String) -> int:
	return int((data["endless"] as Dictionary).get(style, {}).get("best_m", 0))


## Задание дня пройдено (финиш): монеты забега и — один раз в день, если цель выполнена, —
## награда дня. В res дописываются "bonus_coins", "daily_reward", "streak".
func commit_daily(token: String, res: Dictionary, goal_ok: bool) -> bool:
	var tokens: Array = data["committed_runs"]
	if token.is_empty() or token in tokens:
		return false
	var balance_before := coins()
	tokens.append(token)
	while tokens.size() > MAX_RUN_TOKENS:
		tokens.pop_front()
	_add_loot(res)
	var st: Dictionary = data["stats"]
	st["wins"] = int(st.get("wins", 0)) + 1
	if res.get("perfect", false):
		st["perfect_runs"] = int(st.get("perfect_runs", 0)) + 1
	var d: Dictionary = data.get("daily", {})
	d["best"] = maxi(int(d.get("best", 0)), int(res.get("score", 0)))
	var extra := 0
	res["daily_reward"] = 0
	if goal_ok and not bool(d.get("done", false)):
		var reward := RunModes.daily_reward(d)
		extra += reward
		res["daily_reward"] = reward
		d["done"] = true
		d["streak"] = int(d.get("streak", 0)) + 1
		d["last_done"] = str(d.get("date", ""))
	res["streak"] = int(d.get("streak", 0))
	data["daily"] = d
	_quests({"daily_done": 1 if goal_ok else 0, "perfect": 1 if res.get("perfect", false) else 0}, res)
	data["coins"] = coins() + extra
	var before := coins()
	new_achievements.append_array(Achievements.check(data))
	extra += coins() - before
	res["bonus_coins"] = extra
	_coin_event("coin_earn", "daily", coins() - balance_before)
	save_game()
	coins_changed.emit(coins())
	return true


## Задания, выполненные последним забегом (экран итогов показывает и забирает).
var new_quests: Array = []


func take_new_quests() -> Array:
	var a := new_quests
	new_quests = []
	return a


## Итоги забега — в прогресс заданий. Общие счётчики берутся из результата.
func _quests(extra: Dictionary, res: Dictionary) -> void:
	var m := {"coins": int(res.get("coins", 0)), "near": int(res.get("near_misses", 0)), "combo": int(res.get("max_combo", 0))}
	m.merge(extra)
	new_quests.append_array(Quests.apply(m))


func _coin_event(event: String, what: String, amount: int) -> void:
	if amount > 0:
		if event == "coin_earn":
			data["stats"]["coins_earned"] = int(data["stats"].get("coins_earned", 0)) + amount
		Analytics.track(event, {"source" if event == "coin_earn" else "sink": what, "amount": amount, "balance": coins()})


func _purchased(id: String, category: String, rarity: String, price: int) -> void:
	Analytics.track("skin_purchase", {"item_id": id, "category": category, "rarity": rarity, "price": price})
	_coin_event("coin_spend", "shop_" + category, price)


func _add_loot(res: Dictionary) -> void:
	data["coins"] = coins() + int(res.get("coins", 0))
	data["orbs"] = int(data["orbs"]) + int(res.get("orbs", 0))
	data["crystals"] = int(data["crystals"]) + int(res.get("crystals", 0))
	data["total_score"] = int(data["total_score"]) + int(res.get("score", 0))
	var st: Dictionary = data["stats"]
	st["best_combo"] = maxi(int(st.get("best_combo", 0)), int(res.get("max_combo", 0)))


# --- Скины -----------------------------------------------------------------------

func owns_skin(id: String) -> bool:
	return id in data["skins_owned"]


func current_skin() -> String:
	var id := str(data.get("skin", "default"))
	return id if owns_skin(id) else "default"


func buy_skin(id: String, price: int) -> bool:
	if owns_skin(id):
		return true
	# Наградные и премиум-шары за монеты не продаются
	if not Catalog.for_coins(Catalog.item(id)) or coins() < price:
		return false
	data["coins"] = coins() - price
	data["skins_owned"].append(id)
	_purchased(id, "ball", str(Catalog.item(id).get("rarity", "")), price)
	save_game()
	coins_changed.emit(coins())
	return true


# --- Косметика -------------------------------------------------------------------

signal cosmetics_changed

## Начислить монеты (награды вне забегов). source — для аналитики.
func earn(amount: int, source: String) -> void:
	data["coins"] = coins() + amount
	_coin_event("coin_earn", source, amount)
	save_game()
	coins_changed.emit(coins())


func spend(amount: int, sink: String) -> bool:
	if amount < 0 or coins() < amount:
		return false
	data["coins"] = coins() - amount
	_coin_event("coin_spend", sink, amount)
	save_game()
	coins_changed.emit(coins())
	return true


## Выдать наградной предмет и сохранить.
func grant_item(id: String) -> bool:
	if not _own(id):
		return false
	save_game()
	cosmetics_changed.emit()
	return true


## Купить предмет за монеты. false — уже нельзя (нет такого, не продаётся, не хватает монет).
func buy_item(id: String) -> bool:
	var it := Catalog.item(id)
	if it.is_empty():
		return false
	if Cosmetics.owns(id):
		return true
	var price := int(it["price"])
	if not Catalog.for_coins(it) or coins() < price:
		return false
	data["coins"] = coins() - price
	_own(id)
	_purchased(id, str(it["cat"]), str(it["rarity"]), price)
	save_game()
	coins_changed.emit(coins())
	cosmetics_changed.emit()
	return true


## Докупить комплект: платятся только недостающие предметы (со скидкой), всё или ничего.
func buy_set(set_id: String) -> bool:
	var s := Catalog.set_by_id(set_id)
	if s.is_empty():
		return false
	var price := Catalog.set_price(set_id)
	var missing: Array = (s["items"] as Array).filter(func(id: String) -> bool: return not Cosmetics.owns(id))
	if missing.is_empty() or coins() < price:
		return false
	data["coins"] = coins() - price
	for id in missing:
		_own(str(id))
	_purchased("set_" + set_id if not set_id.begins_with("set_") else set_id, "set", "", price)
	save_game()
	coins_changed.emit(coins())
	cosmetics_changed.emit()
	return true


## Выдать предмет (награда, покупка). Повторная выдача ничего не меняет. Не сохраняет.
func _own(id: String) -> bool:
	if Cosmetics.owns(id) or Catalog.item(id).is_empty():
		return false
	if Catalog.item(id)["cat"] == "ball":
		data["skins_owned"].append(id)
	else:
		data["cosmetics"]["owned"].append(id)
	return true


## Надеть купленное. Пустой id снимает предмет категории (кроме шара).
func equip(cat: String, id: String) -> bool:
	if cat == "ball":
		return select_skin(id)
	if id != "" and (not Cosmetics.owns(id) or Catalog.item(id).get("cat", "") != cat):
		return false
	data["cosmetics"]["equipped"][cat] = id
	save_game()
	cosmetics_changed.emit()
	return true


## Новинку посмотрели: отметка «новое» пропадает.
func mark_seen(id: String) -> void:
	var seen: Array = data["cosmetics"]["seen"]
	if not id in seen:
		seen.append(id)
		save_game()


## Надеть всё купленное из комплекта.
func equip_set(set_id: String) -> void:
	for id in Catalog.set_by_id(set_id).get("items", []):
		if Cosmetics.owns(str(id)):
			equip(str(Catalog.item(str(id))["cat"]), str(id))


func select_skin(id: String) -> bool:
	if not owns_skin(id):
		return false
	data["skin"] = id
	save_game()
	skin_changed.emit(id)
	return true
