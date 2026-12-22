class_name Skins
extends RefCounted
## Каталог скинов шара (data/skins/skins.json). Скины влияют только на внешний вид.

const PATH := "res://data/skins/skins.json"

static var _list: Array[Dictionary] = []


static func all() -> Array[Dictionary]:
	if _list.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(parsed) != TYPE_DICTIONARY or typeof(parsed.get("skins")) != TYPE_ARRAY:
			push_error("[Skins] не удалось прочитать %s" % PATH)
			_list = [_fallback()]
			return _list
		for s in parsed["skins"]:
			var d: Dictionary = s
			d["core_c"] = Color(str(d.get("core", "ffffff")))
			d["glow_c"] = Color(str(d.get("glow", "19e6ff")))
			_list.append(d)
	return _list


## v8: цель для монет — самый дешёвый скин, которого ещё нет: {"skin", "need"} (need = сколько
## не хватает, 0 — уже хватает). Пусто — куплены все.
static func next_goal() -> Dictionary:
	var best: Dictionary = {}
	for s in all():
		if SaveManager.owns_skin(str(s["id"])) or str(s.get("source", "")) != "":
			continue
		if best.is_empty() or int(s.get("price", 0)) < int(best.get("price", 0)):
			best = s
	if best.is_empty():
		return {}
	return {"skin": best, "need": maxi(0, int(best.get("price", 0)) - SaveManager.coins())}


## Есть ли скин, на который уже хватает монет.
static func can_buy_any() -> bool:
	var g := next_goal()
	return not g.is_empty() and int(g["need"]) == 0


## Название скина на языке игры (SKIN_<id>).
static func title(sk: Dictionary) -> String:
	return Loc.t("SKIN_" + str(sk.get("id", "default")))


static func by_id(id: String) -> Dictionary:
	for s in all():
		if s["id"] == id:
			return s
	return all()[0]


static func _fallback() -> Dictionary:
	return {"id": "default", "price": 0, "pattern": 0, "core": "c8fbff", "glow": "19e6ff",
		"core_c": Color("c8fbff"), "glow_c": Color("19e6ff"), "particles": "spark", "switch_fx": "ring", "appear": "pop"}
