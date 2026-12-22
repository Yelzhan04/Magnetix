class_name EconomySim
extends Node
## Симуляция экономики: живой игрок заменён числами, а монеты, задания, подарки, покупки и
## коллекции считает настоящий код игры. `-- --economy-sim=<игрок>[:<цель>] --qa-save`,
## игрок: newbie | min10 | min30 | hour, цель: wish (копит на понравившееся) | world (собирает мир).
## Печатает SIM-строки. Отдельный файл сохранения, прогресс игрока не трогается.
##
## Допущения (проверить на живых игроках): уровень с меню 70 с, монет подобрано по доле pick из
## 115 в среднем уровне, на трассе INFINITE RUN 0,29 монеты за метр (замер бота), игрок берёт ту же долю pick, 17 м/с.

const KINDS := {
	"newbie": {"min": 10, "win": 0.55, "stars": 1.6, "pick": 0.55, "inf": 280.0, "near": 1.5, "combo": 16, "skip": 0.35, "perfect": 0.12},
	"min10": {"min": 10, "win": 0.75, "stars": 2.2, "pick": 0.68, "inf": 550.0, "near": 3.0, "combo": 28, "skip": 0.12, "perfect": 0.3},
	"min30": {"min": 30, "win": 0.8, "stars": 2.4, "pick": 0.72, "inf": 850.0, "near": 3.5, "combo": 36, "skip": 0.1, "perfect": 0.36},
	"hour": {"min": 60, "win": 0.86, "stars": 2.6, "pick": 0.78, "inf": 1300.0, "near": 4.5, "combo": 50, "skip": 0.07, "perfect": 0.45},
}
const LEVEL_SEC := 70.0
const LEVEL_COINS := 115
const RUN_COINS := 0.29
const RUN_SPEED := 17.0
const MAX_DAYS := 900
const T0 := 1798000000.0

var rng := RandomNumberGenerator.new()
var k: Dictionary
var goal := "wish"
var target := ""
var n := 0
var first := {}
var by_source := {}
var day := 0


func _ready() -> void:
	var spec := "min10"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--economy-sim="):
			spec = a.trim_prefix("--economy-sim=")
	k = KINDS[spec.get_slice(":", 0)]
	if ":" in spec:
		goal = spec.get_slice(":", 1)
	SaveManager.use_files("qa_sim_" + spec.replace(":", "_"))
	SaveManager.data = SaveManager.defaults()
	rng.seed = 20261222
	var total := Collections.all().size()
	while day < MAX_DAYS:
		TimeGuard.qa_now = T0 + day * 86400.0
		if day == 0 or rng.randf() >= k["skip"]:
			_play_day()
		day += 1
		if day in [1, 7, 30, 90, 180, 365]:
			_report(spec, "день %d" % day)
		if Collections.completed() == total and _missing().is_empty():
			break
	_report(spec, "конец, день %d" % day)
	print("SIM %s вехи (день): %s" % [spec, first])
	TimeGuard.qa_now = 0.0
	get_tree().quit()


func _mark(what: String) -> void:
	if not first.has(what):
		first[what] = day + 1


func _add(source: String, before: int) -> void:
	by_source[source] = int(by_source.get(source, 0)) + SaveManager.coins() - before


func _token() -> String:
	n += 1
	return "sim-%d" % n


func _stats(win: bool) -> Dictionary:
	var perfect: bool = win and rng.randf() < k["perfect"]
	return {"coins": int(LEVEL_COINS * k["pick"] * rng.randf_range(0.8, 1.2)), "score": rng.randi_range(2000, 9000), "stars": 3 if perfect else clampi(roundi(k["stars"] + rng.randf_range(-0.9, 0.9)), 1, 3),
			"time": 45.0, "perfect": perfect, "near_misses": int(k["near"] * rng.randf_range(0.3, 1.7)), "precise": int(k["near"]), "max_combo": int(k["combo"] * rng.randf_range(0.6, 1.8)), "crystals": 1}


func _play_day() -> void:
	var left := float(k["min"]) * 60.0
	var c := SaveManager.coins()
	DailyRewards.claim()
	_add("подарок дня", c)
	if RunModes.daily_unlocked():
		RunModes.daily_info()
		c = SaveManager.coins()
		var ok: bool = rng.randf() < k["win"]
		if ok:
			SaveManager.commit_daily(_token(), _stats(true), rng.randf() < 0.75)
		_add("задание дня (трасса)", c)
		left -= LEVEL_SEC
	while left > 0.0:
		c = SaveManager.coins()
		if rng.randf() < 0.5:
			var res := _stats(rng.randf() < k["win"])
			SaveManager.record_attempt(false, res)
			if rng.randf() < k["win"]:
				SaveManager.commit_run(_token(), _next_level(), res)
			_add("уровни", c)
			left -= LEVEL_SEC
		else:
			var m := int(k["inf"] * rng.randf_range(0.35, 1.9))
			SaveManager.commit_infinite(_token(), {"meters": m, "coins": int(m * RUN_COINS * k["pick"]), "score": m * 3, "max_speed": 30.0, "gates": m / 160, "near_misses": m / 300})
			_add("Infinite Run", c)
			left -= m / RUN_SPEED + 15.0
	c = SaveManager.coins()
	for period in ["daily", "weekly"]:
		for i in 3:
			Quests.claim(period, i)
	Quests.open_chest()
	_add("задания", c)
	_shop()


## Первый непройденный уровень; когда всё пройдено — случайный (ради звёзд).
func _next_level() -> String:
	var weak: Array[String] = []
	for w in GameManager.levels:
		for info in GameManager.levels_of(w):
			var rec := SaveManager.level_record(info["id"])
			if not rec.get("completed", false):
				return info["id"]
			if int(rec.get("stars", 0)) < 3:
				weak.append(info["id"])
	return weak[rng.randi() % weak.size()] if not weak.is_empty() else "classic_%02d" % rng.randi_range(1, 12)


func _missing() -> Array:
	return Catalog.all().filter(func(it: Dictionary) -> bool: return Catalog.for_coins(it) and int(it["price"]) > 0 and not Cosmetics.owns(str(it["id"])))


func _shop() -> void:
	for guard in 60:
		if target == "" or Cosmetics.owns(target):
			var m := _missing()
			if m.is_empty():
				return
			if goal == "world":
				for c in Collections.all():
					var list := Collections.items(c["id"]).filter(func(it: Dictionary) -> bool: return it in m)
					if not list.is_empty():
						m = list
						break
				target = str(m[0]["id"]) if m.size() < 40 else str(m[rng.randi() % m.size()]["id"])
			else:   # обычный игрок хочет то, до чего недалеко: не дороже шести дней дохода
				var earned := int(SaveManager.data["stats"]["coins_earned"])
				var near := m.filter(func(it: Dictionary) -> bool: return int(it["price"]) <= maxf(400.0, 6.0 * earned / (day + 1)))
				if near.is_empty():
					near = m
				target = str(near[rng.randi() % near.size()]["id"])
		var it := Catalog.item(target)
		if SaveManager.coins() < int(it["price"]):
			break
		SaveManager.buy_item(target)
		_mark("первая покупка")
		_mark("первый " + str(it["rarity"]))
	var c := SaveManager.coins()
	for col in Collections.all():
		Collections.claim_half(col["id"])
		if Collections.claim_full(col["id"]) != "":
			_mark("коллекций собрано %d" % Collections.completed())
	if Collections.claim_master() != "":
		_mark("главный шар")
	_add("коллекции", c)
	if _missing().is_empty():
		_mark("всё за монеты")


func _report(spec: String, when: String) -> void:
	var earned := int(SaveManager.data["stats"]["coins_earned"])
	print("SIM %s %s: заработано %d (%d в день), потрачено %d, в кошельке %d, предметов %d из %d, коллекций %d, уровень профиля %d, %s" % [spec, when, earned,
			earned / maxi(1, day), earned - SaveManager.coins(), SaveManager.coins(), PlayerProfile.items_owned(), PlayerProfile.items_total(), Collections.completed(),
			PlayerProfile.level()["level"], by_source])
