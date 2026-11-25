class_name RunModes
extends RefCounted
## v8: режимы «Бесконечный забег» и «Задание дня».
## Трасса собирается из блоков уровней мира (data/blocks). Каждый блок получает «ступень
## сложности» по номеру уровня, где он встречается: уровни 1–2 — ступень 0, 3–4 — 1, 5 — 2.
##  * Бесконечный: сначала только простые блоки, дальше всё сложнее; каждый 4-й блок —
##    передышка с бонусом. Скорость растёт с пройденным путём. Конец — потеря всех сердец.
##  * Задание дня: одна трасса на день (из даты), цель дня и награда за первое выполнение.

## Скорость бесконечного забега: старт, прирост на каждые 1000 px пути, потолок. [ДОГАДКА]
const ENDLESS_SPEED := 310.0
const ENDLESS_SPEED_GAIN := 3.5
const ENDLESS_SPEED_MAX := 440.0
## Блоки-передышки (с бонусом) и бонусы, которые в них выпадают.
const REST_BLOCKS := ["safe_zone", "coin_arc_bonus"]
const REST_BONUSES := ["shield", "magnet", "slowmo", "health", "double", "shield", "health"]
## Награда бесконечного забега: монета за каждые N метров и бонус за новый рекорд. [ДОГАДКА]
const METERS_PER_COIN := 20
const ENDLESS_RECORD_BONUS := 30
## Задание дня: скорость, награда за первое выполнение и прибавка за каждый день серии. [ДОГАДКА]
const DAILY_SPEED := 335.0
const DAILY_REWARD := 100
const DAILY_STREAK_STEP := 25
const DAILY_STREAK_MAX := 4
## Цели дня. value — порог. [ДОГАДКА]
const GOALS := {
	"coins": {"text": "Собери %d%% монет", "value": 85},
	"nohit": {"text": "Финишируй без единого удара", "value": 0},
	"combo": {"text": "Набери комбо %d", "value": 40},
	"near": {"text": "Сделай %d Near Miss", "value": 3},
	"chains": {"text": "Собери %d цепочки монет целиком", "value": 3},
}


## Пиксели пути → метры на экране.
static func meters(px: float) -> int:
	return int(maxf(0.0, px) / 100.0)


static func endless_speed(dist_px: float) -> float:
	return minf(ENDLESS_SPEED_MAX, ENDLESS_SPEED + dist_px / 1000.0 * ENDLESS_SPEED_GAIN)


## Блоки мира: [{"entry": {...}, "tier": 0..2, "rest": bool}], без повторов.
static func block_pool(style: String) -> Array:
	var seen := {}
	var out: Array = []
	var list: Array = GameManager.levels_of(style)
	for i in list.size():
		var tier := 0 if i < 2 else (1 if i < 4 else 2)
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + str(list[i]["file"])))
		if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("blocks")) != TYPE_ARRAY:
			continue
		for b in parsed["blocks"]:
			if typeof(b) != TYPE_DICTIONARY:
				continue
			var id := str(b.get("block", ""))
			if id == "start_runway" or id.is_empty():
				continue
			var e: Dictionary = (b as Dictionary).duplicate(true)
			e.erase("mirror")
			var key := JSON.stringify(e)
			if seen.has(key):
				out[seen[key]]["tier"] = mini(int(out[seen[key]]["tier"]), tier)
				continue
			seen[key] = out.size()
			out.append({"entry": e, "tier": tier, "rest": id in REST_BLOCKS})
	return out


## Генератор блоков бесконечного забега (своё зерно — свой порядок).
class EndlessGen extends RefCounted:
	var pool: Array = []
	var rng := RandomNumberGenerator.new()
	var n := 0
	var _last := ""
	var _last_event := -10

	func _init(style: String, seed_value: int) -> void:
		pool = RunModes.block_pool(style)
		rng.seed = seed_value

	## Самая сложная ступень, доступная на n-м блоке.
	func max_tier() -> int:
		return 0 if n < 4 else (1 if n < 10 else 2)

	func next() -> Dictionary:
		var rest := n % 4 == 3
		var top := max_tier()
		var cands: Array = []
		var weights: Array[float] = []
		for p in pool:
			var id := str(p["entry"]["block"])
			if bool(p["rest"]) != rest or int(p["tier"]) > top or id == _last:
				continue
			if p["entry"].has("events") and n - _last_event < 5:
				continue
			cands.append(p)
			# Чем дальше, тем чаще сложные блоки
			weights.append(1.0 + 2.0 * float(int(p["tier"]) == top) * float(top > 0))
		if cands.is_empty():
			for p in pool:
				if int(p["tier"]) <= top and str(p["entry"]["block"]) != _last:
					cands.append(p)
					weights.append(1.0)
		var pick: Dictionary = cands[rng.rand_weighted(PackedFloat32Array(weights))] if not cands.is_empty() else {"entry": {"block": "spikes_alternate"}}
		var e: Dictionary = (pick["entry"] as Dictionary).duplicate(true)
		e["mirror"] = rng.randf() < 0.5
		if rest:
			var params: Dictionary = e.get("params", {})
			params["bonus"] = RunModes.REST_BONUSES[rng.randi() % RunModes.REST_BONUSES.size()]
			e["params"] = params
		if e.has("events"):
			_last_event = n
		_last = str(e["block"])
		n += 1
		return e


## Уровень бесконечного забега: разгон и первые блоки (дальше Game достраивает по ходу).
static func endless_level(style: String, gen: EndlessGen, first_blocks: int = 5) -> Dictionary:
	var blocks: Array = [{"block": "start_runway"}]
	for i in first_blocks:
		blocks.append(gen.next())
	return {
		"version": 2, "level_id": "endless_" + style, "title": "Бесконечный забег", "style": style,
		"endless": true,
		"player": {"start": [360, 0], "forward": [0, -1], "speed": ENDLESS_SPEED, "starting_polarity": "N"},
		"blocks": blocks,
	}


# --- Задание дня ----------------------------------------------------------------------

## QA: подменить «сегодня» (`--daily-date=ГГГГ-ММ-ДД`).
static var qa_date := ""


## Сегодняшняя дата (местное время) "ГГГГ-ММ-ДД"; offset_days — сдвиг (вчера = -1).
static func date_key(offset_days: int = 0) -> String:
	if qa_date != "" and offset_days == 0:
		return qa_date
	var bias := int(Time.get_time_zone_from_system().get("bias", 0))
	var t := int(Time.get_unix_time_from_system()) + bias * 60 + offset_days * 86400
	return Time.get_date_string_from_unix_time(t)


static func _date_seed(date: String) -> int:
	return absi(hash("magnetix-daily-" + date))


## Открытые миры (задание дня берёт мир из них).
static func _open_worlds() -> Array[String]:
	var out: Array[String] = []
	for st in TrackStyles.all():
		if GameManager.is_world_unlocked(st.id) and GameManager.level_count(st.id) > 0:
			out.append(st.id)
	return out


## Задание дня открывается после первого пройденного уровня (любого мира: все они начинаются
## с обучения).
static func daily_unlocked() -> bool:
	for st in TrackStyles.all():
		var first := GameManager.level_info(st.id, 0)
		if not first.is_empty() and bool(SaveManager.level_record(first["id"]).get("completed", false)):
			return true
	return false


## Задание дня: {date, style, goal, value, done, best, streak}. Мир и цель выбираются один раз
## в день и запоминаются, даже если за день откроется новый мир.
static func daily_info() -> Dictionary:
	var today := date_key()
	var d: Dictionary = SaveManager.data.get("daily", {})
	if str(d.get("date", "")) == today and GameManager.levels.has(str(d.get("style", ""))):
		return d
	var rng := RandomNumberGenerator.new()
	rng.seed = _date_seed(today)
	var worlds := _open_worlds()
	var style: String = worlds[rng.randi() % worlds.size()] if not worlds.is_empty() else "classic"
	var goal_ids := GOALS.keys()
	var goal: String = goal_ids[rng.randi() % goal_ids.size()]
	var streak := int(d.get("streak", 0))
	# Серия не прервана, если вчера задание выполнено
	if str(d.get("last_done", "")) != date_key(-1) and str(d.get("last_done", "")) != today:
		streak = 0
	d = {"date": today, "style": style, "goal": goal, "value": int(GOALS[goal]["value"]),
			"done": false, "best": 0, "streak": streak, "last_done": str(d.get("last_done", ""))}
	SaveManager.data["daily"] = d
	SaveManager.save_game()
	return d


static func goal_text(info: Dictionary) -> String:
	var g: Dictionary = GOALS.get(str(info.get("goal", "")), GOALS["nohit"])
	var t := str(g["text"])
	return t % int(info.get("value", g["value"])) if "%d" in t else t


## Награда за выполнение сегодня (растёт с серией дней).
static func daily_reward(info: Dictionary) -> int:
	return DAILY_REWARD + DAILY_STREAK_STEP * mini(int(info.get("streak", 0)), DAILY_STREAK_MAX)


## Трасса дня: разгон, 9 блоков мира (сложность растёт к концу), финиш (~45 с).
static func daily_level(info: Dictionary) -> Dictionary:
	var style := str(info["style"])
	var pool := block_pool(style)
	var rng := RandomNumberGenerator.new()
	rng.seed = _date_seed(str(info["date"])) + 17
	var plan := [0, 1, 0, 1, 2, 1, 1, 2, 2]
	if str(info.get("goal", "")) == "chains":
		plan = [0, 0, 1, 1, 0, 1, 2, 1, 2]
	var blocks: Array = [{"block": "start_runway"}]
	var used := {}
	for i in plan.size():
		var want: int = plan[i]
		var cands: Array = []
		for p in pool:
			var id := str(p["entry"]["block"])
			if int(p["tier"]) == want and not used.has(id) and not p["entry"].has("events"):
				cands.append(p)
		if cands.is_empty():
			for p in pool:
				if int(p["tier"]) <= want and not used.has(str(p["entry"]["block"])):
					cands.append(p)
		if cands.is_empty():
			continue
		var e: Dictionary = (cands[rng.randi() % cands.size()]["entry"] as Dictionary).duplicate(true)
		e["mirror"] = rng.randf() < 0.5
		used[str(e["block"])] = true
		blocks.append(e)
	return {
		"version": 2, "level_id": "daily_" + str(info["date"]), "title": "Задание дня", "style": style,
		"player": {"start": [360, 0], "forward": [0, -1], "speed": DAILY_SPEED, "starting_polarity": "N"},
		"blocks": blocks,
	}


## Выполнена ли цель по итогам забега (res — Game._stats() + chains/coins_total).
static func goal_met(info: Dictionary, res: Dictionary) -> bool:
	var v := int(info.get("value", 0))
	match str(info.get("goal", "")):
		"coins":
			var total := maxi(1, int(res.get("coins_total", 1)))
			return float(res.get("coins_picked", 0)) / total * 100.0 >= v
		"nohit":
			return int(res.get("hp_lost", 1)) == 0
		"combo":
			return int(res.get("max_combo", 0)) >= v
		"near":
			return int(res.get("near_misses", 0)) >= v
		"chains":
			return int(res.get("chains", 0)) >= v
	return false


## Текущее значение цели (для полоски в HUD и итогов): [сколько, нужно].
static func goal_progress(info: Dictionary, res: Dictionary) -> Vector2i:
	var v := int(info.get("value", 0))
	match str(info.get("goal", "")):
		"coins":
			var total := maxi(1, int(res.get("coins_total", 1)))
			return Vector2i(roundi(float(res.get("coins_picked", 0)) / total * 100.0), v)
		"nohit":
			return Vector2i(int(res.get("hp_lost", 0)), 0)
		"combo":
			return Vector2i(int(res.get("max_combo", 0)), v)
		"near":
			return Vector2i(int(res.get("near_misses", 0)), v)
		"chains":
			return Vector2i(int(res.get("chains", 0)), v)
	return Vector2i.ZERO
