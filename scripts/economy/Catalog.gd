class_name Catalog
extends RefCounted
## Единый каталог косметики: шары (data/skins/skins.json) и остальные предметы и комплекты
## (data/shop/catalog.json). Только внешний вид: ни один предмет не меняет правила игры.
## source: пусто — покупается за монеты; "calendar"/"quests" — награда; "premium" — будущая
## покупка за деньги (пока магазин платформы не подключён, такие предметы не показываются).

const PATH := "res://data/shop/catalog.json"
## Категории в порядке вкладок. "ball" хранится в старых полях сохранения skins_owned/skin.
const CATS := ["ball", "trail", "hit", "switch", "win", "frame"]
const RARITIES := ["common", "rare", "epic", "legendary"]
const RARITY_COLOR := {"common": Color("9fb4cc"), "rare": Color("3fa9ff"), "epic": Color("b46bff"), "legendary": Color("ffb52e")}

static var _items: Array[Dictionary] = []
static var _by_id := {}
static var _sets: Array = []


static func _load() -> void:
	if not _items.is_empty():
		return
	for sk in Skins.all():
		var d: Dictionary = sk.duplicate()
		d["cat"] = "ball"
		_add(d)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[Catalog] не удалось прочитать %s" % PATH)
		return
	for it in parsed.get("items", []):
		var d: Dictionary = it
		d["c1_c"] = Color(str(d.get("c1", "ffffff")))
		d["c2_c"] = Color(str(d.get("c2", "ffffff")))
		_add(d)
	_sets = parsed.get("sets", [])


static func _add(d: Dictionary) -> void:
	d["price"] = int(d.get("price", 0))
	_items.append(d)
	_by_id[str(d["id"])] = d


static func all() -> Array[Dictionary]:
	_load()
	return _items


## Пустой словарь — такого предмета нет.
static func item(id: String) -> Dictionary:
	_load()
	return _by_id.get(id, {})


static func of_cat(cat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in all():
		if it["cat"] == cat:
			out.append(it)
	return out


static func sets() -> Array:
	_load()
	return _sets


static func set_by_id(id: String) -> Dictionary:
	for s in sets():
		if s["id"] == id:
			return s
	return {}


static func source(it: Dictionary) -> String:
	return str(it.get("source", ""))


## Можно купить за монеты.
static func for_coins(it: Dictionary) -> bool:
	return source(it) == ""


## Показывать ли в магазине. Премиум-предметы нельзя получить без подключённого магазина
## платформы, поэтому пустых «скоро» в игре нет.
static func visible(it: Dictionary, store_ready: bool) -> bool:
	return source(it) != "premium" or store_ready or Cosmetics.owns(str(it["id"]))


## Сколько стоит докупить комплект: только недостающие предметы, со скидкой, кратно 10.
static func set_price(set_id: String) -> int:
	var s := set_by_id(set_id)
	var sum := 0
	for id in s.get("items", []):
		if not Cosmetics.owns(str(id)):
			sum += int(item(str(id)).get("price", 0))
	return int(round(sum * (1.0 - float(s.get("discount", 0.0))) / 10.0)) * 10


static func set_owned_count(set_id: String) -> int:
	var n := 0
	for id in set_by_id(set_id).get("items", []):
		if Cosmetics.owns(str(id)):
			n += 1
	return n


static func title(it: Dictionary) -> String:
	if str(it.get("cat", "ball")) == "ball":
		return Skins.title(it)
	return Loc.t("ITEM_" + str(it["id"]))


static func set_title(set_id: String) -> String:
	return Loc.t("SET_" + set_id)
