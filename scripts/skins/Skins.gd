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


static func by_id(id: String) -> Dictionary:
	for s in all():
		if s["id"] == id:
			return s
	return all()[0]


static func _fallback() -> Dictionary:
	return {"id": "default", "name": "Стандарт", "price": 0, "pattern": 0, "core": "c8fbff", "glow": "19e6ff",
		"core_c": Color("c8fbff"), "glow_c": Color("19e6ff"), "particles": "spark", "switch_fx": "ring", "appear": "pop"}
