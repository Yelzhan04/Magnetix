class_name Quests
extends RefCounted
## Ежедневные и еженедельные задания: три на день и три на неделю, по одному из групп
## «уровни», «забеги», «мастерство». Прогресс копится из итогов забегов всех режимов.
## data.quests: {day, week, daily: [{id, progress, claimed, bonus}], weekly: [...],
## rerolls (замен сегодня), chests (сколько недель закрыто целиком), chest_week}.

const PATH := "res://data/quests/quests.json"
const GROUPS := ["levels", "run", "skill"]
## Замена задания дня за монеты: первая и вторая за день.
const REROLL_PRICES := [40, 80]
## Сундук за все три недельных задания: по порядку предметы, дальше монеты.
const CHEST_ITEMS := ["ex_nova", "win_fireworks"]
const CHEST_COINS := 200

static var _data := {}


static func _pool(period: String) -> Array:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			_data = parsed
	return _data.get(period, [])


static func info(id: String) -> Dictionary:
	for period in ["daily", "weekly"]:
		for q in _pool(period):
			if q["id"] == id:
				return q
	return {}


static func text(id: String) -> String:
	var q := info(id)
	return Loc.t("QUEST_" + str(q.get("metric", "levels")), {"n": int(q.get("goal", 0))})


static func _allowed(q: Dictionary) -> bool:
	return str(q.get("need", "")) != "first_level" or RunModes.daily_unlocked()


static func _pick(period: String, group: String, seed_value: int, skip: Array) -> String:
	var c: Array = _pool(period).filter(func(q: Dictionary) -> bool: return q["group"] == group and _allowed(q) and not q["id"] in skip)
	if c.is_empty():
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return str(c[rng.randi() % c.size()]["id"])


static func _fresh(period: String, key: int) -> Array:
	var out: Array = []
	for i in GROUPS.size():
		var id := _pick(period, GROUPS[i], hash("%s-%d-%s" % [period, key, GROUPS[i]]), [])
		if id != "":
			out.append({"id": id, "progress": 0, "claimed": false, "bonus": false})
	return out


## Обновить набор, если наступил новый день или неделя. Выполненное, но не забранное, не
## пропадает — монеты начисляются сами.
static func state() -> Dictionary:
	var day := TimeGuard.today()
	var week := TimeGuard.week_of(day)
	var q: Dictionary = SaveManager.data["quests"]
	var changed := false
	if int(q.get("day", -1)) < day:
		_collect(q, "daily")
		q["day"] = day
		q["rerolls"] = 0
		q["daily"] = _fresh("daily", day)
		changed = true
	if int(q.get("week", -1)) < week:
		_collect(q, "weekly")
		q["week"] = week
		q["weekly"] = _fresh("weekly", week)
		changed = true
	if changed:
		SaveManager.save_game()
	return q


static func _collect(q: Dictionary, period: String) -> void:
	for e in q.get(period, []):
		if done(e) and not bool(e.get("claimed", false)):
			e["claimed"] = true
			SaveManager.data["coins"] = SaveManager.coins() + reward(str(e["id"]))


static func reward(id: String) -> int:
	return int(info(id).get("reward", 0))


static func done(e: Dictionary) -> bool:
	var q := info(str(e.get("id", "")))
	return not q.is_empty() and int(e.get("progress", 0)) >= int(q["goal"])


## Есть что забрать.
static func claimable() -> bool:
	var q := state()
	for period in ["daily", "weekly"]:
		for e in q[period]:
			if done(e) and not bool(e["claimed"]):
				return true
	return false


## Учесть итоги забега: {"levels": 1, "coins": 40, ...}. Возвращает id только что выполненных.
static func apply(metrics: Dictionary) -> Array:
	var q := state()
	var fresh: Array = []
	for period in ["daily", "weekly"]:
		for e in q[period]:
			var qi := info(str(e["id"]))
			if qi.is_empty() or done(e):
				continue
			var v := int(metrics.get(str(qi["metric"]), 0))
			if v <= 0:
				continue
			var cur := int(e["progress"])
			e["progress"] = mini(int(qi["goal"]), maxi(cur, v) if str(qi.get("kind", "")) == "max" else cur + v)
			if done(e):
				fresh.append(str(e["id"]))
	return fresh


## Забрать награду задания: сколько монет начислено (0 — нечего).
static func claim(period: String, index: int) -> int:
	var list: Array = state()[period]
	if index < 0 or index >= list.size():
		return 0
	var e: Dictionary = list[index]
	if not done(e) or bool(e["claimed"]):
		return 0
	e["claimed"] = true
	var coins := reward(str(e["id"]))
	SaveManager.earn(coins, "quest_" + period)
	return coins


static func reroll_price() -> int:
	var n := int(state().get("rerolls", 0))
	return REROLL_PRICES[n] if n < REROLL_PRICES.size() else 0


## Заменить невыполненное задание дня за монеты (не больше двух раз в день).
static func reroll(index: int) -> bool:
	var q := state()
	var list: Array = q["daily"]
	var price := reroll_price()
	if price == 0 or index < 0 or index >= list.size() or done(list[index]) or SaveManager.coins() < price:
		return false
	var old: Dictionary = list[index]
	var group := str(info(str(old["id"])).get("group", ""))
	var id := _pick("daily", group, hash("reroll-%d-%d-%d" % [int(q["day"]), index, int(q.get("rerolls", 0))]), [old["id"]])
	if id == "":
		return false
	list[index] = {"id": id, "progress": 0, "claimed": false, "bonus": false}
	q["rerolls"] = int(q.get("rerolls", 0)) + 1
	SaveManager.spend(price, "quest_reroll")
	return true


static func chest_ready() -> bool:
	var q := state()
	var list: Array = q["weekly"]
	return int(q.get("chest_week", -1)) != int(q["week"]) and not list.is_empty() \
			and list.all(func(e: Dictionary) -> bool: return bool(e["claimed"]))


## Сундук недели: {item, coins}.
static func open_chest() -> Dictionary:
	if not chest_ready():
		return {}
	var q: Dictionary = SaveManager.data["quests"]
	var out := {"item": "", "coins": 0}
	for id in CHEST_ITEMS:
		if not Cosmetics.owns(id):
			out["item"] = id
			break
	if out["item"] == "":
		out["coins"] = CHEST_COINS
	q["chest_week"] = q["week"]
	q["chests"] = int(q.get("chests", 0)) + 1
	if out["item"] != "":
		SaveManager.grant_item(str(out["item"]))
	SaveManager.earn(int(out["coins"]), "quest_chest")
	return out
