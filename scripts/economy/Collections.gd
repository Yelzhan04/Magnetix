class_name Collections
extends RefCounted
## Коллекции пяти миров: все предметы мира, которые продаются за монеты (и комплект, и новинки).
## Половина коллекции — монеты, вся — эксклюзивный шар, который нельзя купить; за все пять
## коллекций — главный шар. Награды только внешние: на забег и рекорды они не влияют.
## Забранное хранится в data.collections.claimed: "neon:half", "neon:full", "master".


static func all() -> Array:
	Catalog.all()
	return Catalog.collections


static func by_id(id: String) -> Dictionary:
	for c in all():
		if c["id"] == id:
			return c
	return {}


## Что нужно собрать: от дешёвых к дорогим.
static func items(id: String) -> Array:
	var world := str(by_id(id).get("world", "-"))
	var out: Array = Catalog.all().filter(func(it: Dictionary) -> bool: return it.get("world", "") == world and Catalog.for_coins(it))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["price"]) < int(b["price"]) if a["price"] != b["price"] else str(a["id"]) < str(b["id"]))
	return out


static func progress(id: String) -> Dictionary:
	var list := items(id)
	var have := 0
	var left := 0
	for it in list:
		if Cosmetics.owns(str(it["id"])):
			have += 1
		else:
			left += int(it["price"])
	return {"have": have, "total": list.size(), "percent": floori(100.0 * have / maxi(1, list.size())), "price_left": left}


static func _claimed(key: String) -> bool:
	return key in (SaveManager.data["collections"] as Dictionary).get("claimed", [])


## none — рано, ready — можно забрать, claimed — уже получено.
static func state(id: String, part: String) -> String:
	if _claimed(id + ":" + part):
		return "claimed"
	var p := progress(id)
	var need := ceili(p["total"] * 0.5) if part == "half" else int(p["total"])
	return "ready" if p["total"] > 0 and p["have"] >= need else "none"


static func master_state() -> String:
	if _claimed("master"):
		return "claimed"
	return "ready" if all().all(func(c: Dictionary) -> bool: return state(c["id"], "full") != "none") else "none"


static func completed() -> int:
	return all().filter(func(c: Dictionary) -> bool: return state(c["id"], "full") != "none").size()


static func any_ready() -> bool:
	return master_state() == "ready" or all().any(func(c: Dictionary) -> bool: return state(c["id"], "half") == "ready" or state(c["id"], "full") == "ready")


## Забрать монеты за половину. 0 — нечего.
static func claim_half(id: String) -> int:
	if state(id, "half") != "ready":
		return 0
	var n := int(by_id(id).get("half", 0))
	SaveManager.data["collections"]["claimed"].append(id + ":half")
	SaveManager.earn(n, "collection")   # сохраняет и монеты, и отметку
	return n


## Забрать шар за полную коллекцию. "" — рано или уже получен.
static func claim_full(id: String) -> String:
	if state(id, "full") != "ready":
		return ""
	return _grant(id + ":full", str(by_id(id)["reward"]))


static func claim_master() -> String:
	if master_state() != "ready":
		return ""
	return _grant("master", Catalog.master)


static func _grant(key: String, item_id: String) -> String:
	SaveManager.data["collections"]["claimed"].append(key)
	Analytics.track("collection_complete", {"collection_id": key})
	if not SaveManager.grant_item(item_id):   # шар уже был — отметку всё равно сохраняем
		SaveManager.save_game()
	return item_id


## Название: «Коллекция мира».
static func title(id: String) -> String:
	return Loc.t("COL_" + id)
