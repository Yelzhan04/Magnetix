class_name PlayerProfile
extends RefCounted
## Профиль игрока: всё считается из сохранения, отдельно хранить нечего. Опыт — сумма за
## сделанное, поэтому у старых сохранений он сразу правильный и не начисляется дважды.
## Уровень профиля — только число: наград и преимуществ он не даёт.

const XP := {"level": 100, "star": 40, "win": 10, "perfect": 25, "achievement": 100, "item": 20, "collection": 300}
const METERS_PER_XP := 10


static func xp() -> int:
	var d := SaveManager.data
	var sum := 0
	for id in d["levels"]:
		var rec: Dictionary = d["levels"][id]
		sum += XP["level"] if rec.get("completed", false) else 0
		sum += XP["star"] * int(rec.get("stars", 0))
	sum += XP["win"] * int(d["stats"].get("wins", 0)) + XP["perfect"] * int(d["stats"].get("perfect_runs", 0))
	sum += int(d["infinite"].get("total_m", 0)) / METERS_PER_XP
	for w in d["endless"]:
		sum += int(d["endless"][w].get("best_m", 0)) / METERS_PER_XP
	sum += XP["achievement"] * (d["achievements"] as Dictionary).size()
	sum += XP["item"] * items_owned() + XP["collection"] * Collections.completed()
	return sum


## Опыт, с которого начинается уровень: 0, 200, 600, 1200, 2000…
static func xp_for(level: int) -> int:
	return 100 * level * (level - 1)


## {level, xp, from, to}: уровень и границы его полосы.
static func level() -> Dictionary:
	var x := xp()
	var n := 1
	while xp_for(n + 1) <= x:
		n += 1
	return {"level": n, "xp": x, "from": xp_for(n), "to": xp_for(n + 1)}


## Предметы, которые вообще можно получить в этой сборке (без товаров неподключённого магазина).
static func items_total() -> int:
	return Catalog.all().filter(func(it: Dictionary) -> bool: return Catalog.visible(it, Store.supported())).size()


static func items_owned() -> int:
	return Catalog.all().filter(func(it: Dictionary) -> bool: return Cosmetics.owns(str(it["id"]))).size()


## Мир: {done, total, stars, stars_max}.
static func world(id: String) -> Dictionary:
	var out := {"done": 0, "total": 0, "stars": 0, "stars_max": 0}
	for info in GameManager.levels_of(id):
		var rec := SaveManager.level_record(str(info["id"]))
		out["total"] += 1
		out["stars_max"] += 3
		out["done"] += 1 if rec.get("completed", false) else 0
		out["stars"] += int(rec.get("stars", 0))
	return out
