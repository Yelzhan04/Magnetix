class_name Cosmetics
extends RefCounted
## Что куплено и что надето. Шары лежат в старых полях сохранения (skins_owned, skin),
## остальные категории — в data.cosmetics. Пустое «надето» = обычный вид (эффекты скина шара).


static func owns(id: String) -> bool:
	var it := Catalog.item(id)
	if it.get("cat", "") == "ball":
		return SaveManager.owns_skin(id)
	return id in (SaveManager.data.get("cosmetics", {}) as Dictionary).get("owned", [])


## id надетого предмета категории; "" — обычный вид.
static func equipped(cat: String) -> String:
	if cat == "ball":
		return SaveManager.current_skin()
	var id := str((SaveManager.data.get("cosmetics", {}) as Dictionary).get("equipped", {}).get(cat, ""))
	return id if id != "" and owns(id) and Catalog.item(id).get("cat", "") == cat else ""


## Надетый предмет категории (пустой словарь — обычный вид).
static func look(cat: String) -> Dictionary:
	var id := equipped(cat)
	return Catalog.item(id) if id != "" else {}


static func loadout() -> Dictionary:
	var out := {"trail": look("trail"), "hit": look("hit"), "switch": look("switch"), "win": look("win"), "frame": look("frame")}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--qa-wear="):   # QA-снимки: примерить комплект или предметы, ничего не покупая
			for id in a.trim_prefix("--qa-wear=").split(","):
				var ids: Array = Catalog.set_by_id(id).get("items", [id])
				for i in ids:
					var it := Catalog.item(str(i))
					if it.get("cat", "ball") != "ball":
						out[it["cat"]] = it
	return out
