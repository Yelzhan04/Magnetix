class_name WorldConfig
extends RefCounted
## Правила одного мира (трассы) из data/worlds/<id>.json.
## Внешний вид мира — в TrackStyle/Theme3D, геймплей — здесь и в препятствиях мира.
##   mechanics    — фирменные механики мира (типы объектов блоков; для отчёта и подсказок);
##   world_event  — мировое событие (EventManager);
##   combo_tiers  — пороги комбо [[счёт, множитель], ...] по убыванию;
##   comic_words  — комикс-слова (BOOM!, WOW!...) и панель CRASH! при уроне;
##   hud_plate    — затемнение под верхним HUD (контраст на светлых трассах), 0..1;
##   hints        — механики, которые мир объясняет при первой встрече (тексты — HINT_<вид>).

const DIR := "res://data/worlds/"
const DEFAULT_TIERS := [[25, 5], [12, 3], [5, 2]]

var id := "classic"
var theme_name := ""
var accent := Color.WHITE
var mechanics: Array[String] = []
var world_event := ""
## Какая механика впервые встречается на уровне N (значок в списке уровней); "" — никакая.
var level_new: Array[String] = []
var combo_tiers: Array = DEFAULT_TIERS
var comic_words := false
var hud_plate := 0.35
var hints: Array[String] = []

static var _cache := {}


static func load_world(world_id: String) -> WorldConfig:
	if _cache.has(world_id):
		return _cache[world_id]
	var c := WorldConfig.new()
	c.id = world_id
	var path := DIR + world_id + ".json"
	if FileAccess.file_exists(path):
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(path)) == OK and typeof(j.data) == TYPE_DICTIONARY:
			c._read(j.data)
		else:
			push_warning("[World] %s повреждён — правила по умолчанию" % path)
	else:
		push_warning("[World] нет %s — правила по умолчанию" % path)
	_cache[world_id] = c
	return c


func _read(d: Dictionary) -> void:
	theme_name = str(d.get("theme", ""))
	accent = Color(str(d.get("accent", "ffffff")))
	for m in d.get("mechanics", []):
		mechanics.append(str(m))
	for m in d.get("level_new", []):
		level_new.append(str(m))
	world_event = str(d.get("world_event", ""))
	var tiers: Variant = d.get("combo_tiers", DEFAULT_TIERS)
	if typeof(tiers) == TYPE_ARRAY and not (tiers as Array).is_empty():
		var out: Array = []
		for t in tiers:
			out.append([int(t[0]), int(t[1])])
		out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		combo_tiers = out
	comic_words = bool(d.get("comic_words", false))
	hud_plate = clampf(float(d.get("hud_plate", 0.35)), 0.0, 1.0)
	for h in d.get("hints", []):
		hints.append(str(h))


## Мир по стилю трассы (у каждого из 5 стилей свой мир).
static func for_style(style_id: String) -> WorldConfig:
	return load_world(style_id)
