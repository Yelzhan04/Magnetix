class_name ShopFilter
extends Control
## Окно фильтров магазина: редкость и мир (можно несколько), наличие, порядок. Категорию
## выбирает вкладка. Фильтр — словарь {rarity: [], world: [], own, sort}; пустой список — любые.

signal applied(f: Dictionary)

const OWN := ["any", "missing", "owned", "afford"]
const SORTS := ["cheap", "pricey", "rare", "new"]

var _f: Dictionary
var _paint: Array[Callable] = []


static func empty() -> Dictionary:
	return {"rarity": [], "world": [], "own": "any", "sort": "cheap"}


## Сколько условий включено (порядок не считается).
static func count(f: Dictionary) -> int:
	return (f["rarity"] as Array).size() + (f["world"] as Array).size() + (0 if f["own"] == "any" else 1)


static func apply(list: Array, f: Dictionary) -> Array:
	var out := list.filter(func(it: Dictionary) -> bool:
		if not f["rarity"].is_empty() and not it["rarity"] in f["rarity"]:
			return false
		if not f["world"].is_empty() and not it.get("world", "any") in f["world"]:
			return false
		var owned := Cosmetics.owns(str(it["id"]))
		match str(f["own"]):
			"missing": return not owned
			"owned": return owned
			"afford": return not owned and Catalog.for_coins(it) and int(it["price"]) <= SaveManager.coins()
		return true)
	var key := func(it: Dictionary) -> float:
		var price := float(it["price"])
		match str(f["sort"]):
			"pricey": return -price
			"rare": return -Catalog.RARITIES.find(it["rarity"]) * 1e6 + price
			"new": return (0.0 if Catalog.is_new(it) else 1e6) + price
		return price
	# Равные по цене остаются в порядке каталога
	var order := range(out.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var ka: float = key.call(out[a])
		var kb: float = key.call(out[b])
		return ka < kb if ka != kb else a < b)
	return order.map(func(i: int) -> Dictionary: return out[i])


func _init(f: Dictionary = {}) -> void:
	_f = f.duplicate(true) if not f.is_empty() else empty()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var v := UIKit.center_panel(self, 640)
	UIKit.ribbon_window(v, Loc.t("FILTER_TITLE"), _close)
	_chips(v, Loc.t("FILTER_RARITY"), Catalog.RARITIES, "RARITY_", "rarity", true, 3)
	_chips(v, Loc.t("FILTER_WORLD"), Catalog.WORLDS, "WORLD_", "world", true, 2)
	_chips(v, Loc.t("FILTER_OWN"), OWN, "OWN_", "own", false, 2)
	_chips(v, Loc.t("FILTER_SORT"), SORTS, "SORT_", "sort", false, 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var reset := UIKit.button(Loc.t("FILTER_RESET"), 25)
	reset.pressed.connect(func() -> void:
		_f = empty()
		_repaint())
	var ok := UIKit.button(Loc.t("FILTER_APPLY"), 27, true)
	ok.pressed.connect(func() -> void:
		applied.emit(_f)
		_close())
	for b: Button in [reset, ok]:
		b.custom_minimum_size = Vector2(0, 80)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_repaint()


func _chips(v: VBoxContainer, title: String, values: Array, prefix: String, key: String, many: bool, cols: int) -> void:
	v.add_child(UIKit.label(title, 22, 900, UIKit.st().ui_title))
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	v.add_child(g)
	for val: String in values:
		var b := UIKit.pill(Loc.t(prefix + val), 20, UIKit.PILL_OFF)
		b.custom_minimum_size = Vector2(0, 56)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			AudioManager.play("ui_tap", -4.0)
			if not many:
				_f[key] = val
			elif val in _f[key]:
				_f[key].erase(val)
			else:
				_f[key].append(val)
			_repaint())
		var on_col: Color = Catalog.RARITY_COLOR[val].darkened(0.2) if key == "rarity" else Color("7a4df0")
		_paint.append(func() -> void:
			UIKit.paint_pill(b, on_col if (val in _f[key] if many else _f[key] == val) else UIKit.PILL_OFF))
		g.add_child(b)


func _repaint() -> void:
	for p in _paint:
		p.call()


func _close() -> void:
	queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_close()
