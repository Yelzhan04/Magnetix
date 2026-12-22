class_name LevelLoader
extends Node2D
## LevelManager: загружает уровень из JSON и собирает сцену из библиотеки объектов.
##  * version 1 — старый формат (surfaces / hazards / finish в абсолютных координатах);
##  * version 2 — уровень собирается из переиспользуемых блоков data/blocks/*.json:
##    блоки идут друг за другом, каждый можно отразить (mirror) и поменять цвета (swap).
## Координаты в блоках: [x, d], где d — расстояние вперёд от начала блока (px).
## Формат описан в data/levels/README.md.

const SURFACE_TYPES := ["blue", "red", "neutral"]
const HAZARD_TYPES := ["spikes"]
const OBJECT_TYPES := ["blue", "red", "neutral", "crumble", "spikes", "spike_wall", "laser", "electric",
	"crusher", "blades", "trap", "platform", "gate", "tunnel", "coin", "orb", "crystal", "coins", "powerup",
	# Механики миров (World Expansion)
	"panel", "mine", "turret", "gravity", "portal", "box", "tnt", "bounce", "pgate",
	"pendulum", "mgate", "gear", "timezone", "conveyor", "cargo", "crane", "dwall",
	# v8: магнитный остров посреди трассы и стена-перевёртыш отдельным объектом
	"island", "flip",
	# Второй набор механик: в каждой важен полюс шара
	"plaser", "drone", "echo", "heat", "letter", "bumper", "scales", "hand", "sorter", "ladle"]
const BLOCK_DIR := "res://data/blocks/"
const WALL_W := 40.0
const RUNWAY := 1600.0

const SURFACE_SCENE := preload("res://scenes/gameplay/MagneticSurface.tscn")
const SPIKES_SCENE := preload("res://scenes/obstacles/Spikes.tscn")
const FINISH_SCENE := preload("res://scenes/gameplay/Finish.tscn")
const OBSTACLE_SCRIPTS := {
	"laser": preload("res://scripts/obstacles/RotatingLaser.gd"),
	"electric": preload("res://scripts/obstacles/ElectricWall.gd"),
	"crusher": preload("res://scripts/obstacles/Crusher.gd"),
	"blades": preload("res://scripts/obstacles/Blades.gd"),
	"trap": preload("res://scripts/obstacles/MagneticTrap.gd"),
	"spike_wall": preload("res://scripts/obstacles/SpikeWall.gd"),
	"gate": preload("res://scripts/obstacles/EnergyGate.gd"),
	# Классика
	"panel": preload("res://scripts/obstacles/WallPanel.gd"),
	"mine": preload("res://scripts/obstacles/EnergyMine.gd"),
	"turret": preload("res://scripts/obstacles/MagneticTurret.gd"),
	# Sci-Fi
	"gravity": preload("res://scripts/obstacles/GravityZone.gd"),
	"portal": preload("res://scripts/obstacles/QuantumPortal.gd"),
	# Поп-арт
	"box": preload("res://scripts/obstacles/ExplosiveBox.gd"),
	"tnt": preload("res://scripts/obstacles/ExplosiveBox.gd"),
	"bounce": preload("res://scripts/obstacles/BouncePad.gd"),
	"pgate": preload("res://scripts/obstacles/PolarityGate.gd"),
	# Ар-деко
	"pendulum": preload("res://scripts/obstacles/Pendulum.gd"),
	"mgate": preload("res://scripts/obstacles/MechGate.gd"),
	"gear": preload("res://scripts/obstacles/Gear.gd"),
	"timezone": preload("res://scripts/obstacles/TimeZone.gd"),
	# Фабрика
	"conveyor": preload("res://scripts/obstacles/Conveyor.gd"),
	"cargo": preload("res://scripts/obstacles/FallingCargo.gd"),
	"crane": preload("res://scripts/obstacles/Crane.gd"),
	"dwall": preload("res://scripts/obstacles/DestructibleWall.gd"),
	# Второй набор механик
	"plaser": preload("res://scripts/obstacles/PolarLaser.gd"),
	"drone": preload("res://scripts/obstacles/HunterDrone.gd"),
	"echo": preload("res://scripts/obstacles/EchoMine.gd"),
	"heat": preload("res://scripts/obstacles/HeatWall.gd"),
	"letter": preload("res://scripts/obstacles/FallingLetter.gd"),
	"bumper": preload("res://scripts/obstacles/Bumper.gd"),
	"scales": preload("res://scripts/obstacles/Scales.gd"),
	"hand": preload("res://scripts/obstacles/ClockHand.gd"),
	"sorter": preload("res://scripts/obstacles/SorterBelt.gd"),
	"ladle": preload("res://scripts/obstacles/MetalLadle.gd"),
}

var data: Dictionary = {}
var finish: Finish
var collectibles: CollectibleManager
var events: Array = []
var length := 0.0
## Сколько объектов каждого типа построено (для тестов и отчёта).
var census := {}
var _block_cache := {}


func load_level(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_error("[Level] файл не найден: %s" % path)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("[Level] %s: не JSON-объект" % path)
		return false
	return load_data(parsed, path)


## Собрать уровень из готового словаря (бесконечный забег и задание дня собирают его в коде).
## "endless": true — без финиша: трасса достраивается блоками по ходу (append_blocks).
func load_data(parsed: Dictionary, where: String = "уровень") -> bool:
	for c in get_children():
		c.queue_free()
	census.clear()
	events = []
	finish = null
	var errors := validate(parsed)
	if not errors.is_empty():
		for e in errors:
			push_error("[Level] %s: %s" % [where, e])
		return false
	data = parsed
	if int(data["version"]) == 1:
		_build_v1()
	else:
		if not _build_v2():
			return false
	if collectibles:
		collectibles.finalize()
	return true


static func validate(d: Dictionary) -> PackedStringArray:
	var e := PackedStringArray()
	var ver := int(d.get("version", 0))
	if ver not in [1, 2]:
		e.append("version должна быть 1 или 2")
		return e
	var need := ["level_id", "player", "surfaces", "hazards", "finish"] if ver == 1 else ["level_id", "player", "blocks"]
	for k in need:
		if not d.has(k):
			e.append("нет поля '%s'" % k)
	if not e.is_empty():
		return e
	var p: Variant = d["player"]
	if typeof(p) != TYPE_DICTIONARY or not is_vec(p.get("start")):
		e.append("player.start должен быть [x, y]")
	elif p.has("forward") and not is_vec(p["forward"]):
		e.append("player.forward должен быть [x, y]")
	elif str(p.get("starting_polarity", "N")) not in ["N", "S"]:
		e.append("player.starting_polarity: N или S")
	if ver == 1:
		_validate_objects(d["surfaces"], "surfaces", SURFACE_TYPES, e)
		_validate_objects(d["hazards"], "hazards", HAZARD_TYPES, e)
		var f: Variant = d["finish"]
		if typeof(f) != TYPE_DICTIONARY or not is_vec(f.get("pos")) or not is_vec(f.get("size")):
			e.append("finish: нужны pos и size")
	else:
		if typeof(d["blocks"]) != TYPE_ARRAY or d["blocks"].is_empty():
			e.append("blocks должен быть непустым массивом")
		else:
			for i in d["blocks"].size():
				var b: Variant = d["blocks"][i]
				if typeof(b) != TYPE_DICTIONARY or str(b.get("block", "")).is_empty():
					e.append("blocks[%d]: нужен 'block' (имя файла в data/blocks)" % i)
				elif not FileAccess.file_exists(BLOCK_DIR + str(b["block"]) + ".json"):
					e.append("blocks[%d]: нет блока '%s'" % [i, b["block"]])
	return e


static func _validate_objects(list: Variant, field: String, types: Array, e: PackedStringArray) -> void:
	if typeof(list) != TYPE_ARRAY:
		e.append("%s должен быть массивом" % field)
		return
	for i in list.size():
		var o: Variant = list[i]
		if typeof(o) != TYPE_DICTIONARY:
			e.append("%s[%d]: не объект" % [field, i])
			continue
		if str(o.get("type", "")) not in types:
			e.append("%s[%d]: неизвестный type '%s'" % [field, i, o.get("type", "")])
		if not is_vec(o.get("pos")):
			e.append("%s[%d]: pos должен быть [x, y]" % [field, i])
		if not is_vec(o.get("size")) or vec(o["size"]).x <= 0 or vec(o["size"]).y <= 0:
			e.append("%s[%d]: size должен быть [w, h] > 0" % [field, i])


static func is_vec(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and v.size() == 2 \
			and typeof(v[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(v[1]) in [TYPE_INT, TYPE_FLOAT]


static func vec(v: Variant) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))


# --- Формат 1 ----------------------------------------------------------------------

func _build_v1() -> void:
	for s in data["surfaces"]:
		_add_surface(str(s["type"]), vec(s["pos"]), vec(s["size"]), float(s.get("rotation", 0.0)), float(s.get("strength", 1.0)))
	for h in data["hazards"]:
		_add_spikes(vec(h["pos"]), vec(h["size"]), float(h.get("rotation", 0.0)))
	finish = FINISH_SCENE.instantiate()
	finish.size = vec(data["finish"]["size"])
	finish.position = vec(data["finish"]["pos"])
	add_child(finish)
	length = absf(finish.position.y - vec(data["player"]["start"]).y)


# --- Формат 2: блоки ------------------------------------------------------------------

func _load_block(id: String) -> Dictionary:
	if _block_cache.has(id):
		return _block_cache[id]
	var path := BLOCK_DIR + id + ".json"
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("length"):
		push_error("[Level] блок %s повреждён или без length" % path)
		return {}
	_block_cache[id] = parsed
	return parsed


func _build_v2() -> bool:
	var start := vec(data["player"]["start"])
	_d_end = 0.0
	for bi in data["blocks"].size():
		if not _build_block(data["blocks"][bi], start, events):
			return false
	length = _d_end
	for ev in data.get("events", []):
		events.append(ev)
	if bool(data.get("endless", false)):
		return true
	# Финишная прямая со стенами, чтобы шар не улетал после финиша
	var fy := start.y - _d_end - 200.0
	_add_surface("blue", Vector2(20, fy - RUNWAY * 0.5 + 200.0), Vector2(WALL_W, RUNWAY), 0.0, 1.0)
	_add_surface("red", Vector2(700, fy - RUNWAY * 0.5 + 200.0), Vector2(WALL_W, RUNWAY), 0.0, 1.0)
	finish = FINISH_SCENE.instantiate()
	finish.size = Vector2(640, 40)
	finish.position = Vector2(360, fy)
	add_child(finish)
	length = start.y - fy
	return true


## Где кончается построенная трасса (расстояние от старта, px).
var _d_end := 0.0


## Построить один блок в конце трассы. События блока (со сдвигом на его начало) — в out_events.
## Узлы блока помечаются "blk_end" — расстоянием до его конца (для уборки пройденного).
func _build_block(entry: Dictionary, start: Vector2, out_events: Array) -> bool:
	var block := _load_block(str(entry["block"]))
	if block.is_empty():
		return false
	var d0 := _d_end
	var first := get_child_count()
	var ctx := {
		"y0": start.y - d0,
		"mirror": bool(entry.get("mirror", false)),
		"swap": bool(entry.get("swap", false)),
		"params": (block.get("params", {}) as Dictionary).merged(entry.get("params", {}), true),
	}
	for w in block.get("walls", []):
		_build_wall(w, ctx)
	for o in block.get("objects", []):
		_build_object(o, ctx)
	var blen := float(entry.get("length", block["length"]))
	if entry.has("events"):
		for ev in entry["events"]:
			var e2: Dictionary = (ev as Dictionary).duplicate()
			e2["from"] = d0 + float(ev.get("from", 0.0))
			e2["to"] = d0 + float(ev.get("to", blen))
			out_events.append(e2)
	_d_end = d0 + blen
	for i in range(first, get_child_count()):
		get_child(i).set_meta("blk_end", _d_end)
	return true


## Заранее прочитать блоки (бесконечный забег: без разбора JSON во время забега).
func preload_blocks(ids: Array) -> void:
	for id in ids:
		_load_block(str(id))


## Бесконечный забег: достроить блоки в конце трассы. Возвращает их события.
func append_blocks(entries: Array) -> Array:
	var out: Array = []
	var start := vec(data["player"]["start"])
	for e in entries:
		if typeof(e) == TYPE_DICTIONARY and FileAccess.file_exists(BLOCK_DIR + str(e.get("block", "")) + ".json"):
			_build_block(e, start, out)
	length = _d_end
	return out


## Убрать блоки, которые кончились раньше d_limit (расстояние от старта).
func prune_behind(d_limit: float) -> int:
	var n := 0
	for c in get_children():
		if c.has_meta("blk_end") and float(c.get_meta("blk_end")) < d_limit and not c.is_queued_for_deletion():
			c.queue_free()
			n += 1
	return n


## Подставить параметр блока: строка "$имя" → значение из params.
func _p(v: Variant, ctx: Dictionary) -> Variant:
	if typeof(v) == TYPE_STRING and (v as String).begins_with("$"):
		return ctx["params"].get((v as String).substr(1), 0)
	return v


func _pos(v: Variant, ctx: Dictionary) -> Vector2:
	var p := vec(v)
	var x := 720.0 - p.x if ctx["mirror"] else p.x
	return Vector2(x, ctx["y0"] - p.y)


func _pole_name(t: String, ctx: Dictionary) -> String:
	if ctx["swap"]:
		if t == "blue":
			return "red"
		if t == "red":
			return "blue"
	return t


## Стенa вдоль трассы: {"side":"L","type":"blue","from":0,"to":800}
func _build_wall(w: Dictionary, ctx: Dictionary) -> void:
	var side := str(w.get("side", "L"))
	if ctx["mirror"]:
		side = "R" if side == "L" else "L"
	var from := float(_p(w.get("from", 0.0), ctx))
	var to := float(_p(w.get("to", 0.0), ctx))
	var x := 20.0 if side == "L" else 700.0
	var t := _pole_name(str(_p(w.get("type", "neutral"), ctx)), ctx)
	var size := Vector2(WALL_W, to - from)
	var pos := Vector2(x, ctx["y0"] - (from + to) * 0.5)
	var flip := float(_p(w.get("flip", 0.0), ctx))
	if flip > 0.0:
		_add_surface(t, pos, size, 0.0, float(w.get("strength", 1.0)), {"flip_period": flip,
				"flip_offset": float(_p(w.get("flip_phase", 0.0), ctx)), "hint_kind": "flip"})
		_count("flip")
	elif bool(w.get("crumble", false)):
		var s := _add_surface(t, pos, size, 0.0, 1.0)
		s.crumble_after = float(w.get("delay", 0.7))
		s.respawn_after = float(w.get("respawn", 0.0))
		_count("crumble")
	else:
		_add_surface(t, pos, size, 0.0, float(w.get("strength", 1.0)))


func _build_object(o: Dictionary, ctx: Dictionary) -> void:
	var raw := {}
	for k in o:
		raw[k] = _p(o[k], ctx)
	var type := str(raw.get("type", ""))
	if type not in OBJECT_TYPES:
		push_warning("[Level] неизвестный объект '%s' — пропущен" % type)
		return
	var pos := _pos(raw.get("pos", [360, 0]), ctx)
	var mir: bool = ctx["mirror"]
	var rot := float(raw.get("rotation", 0.0)) * (-1.0 if mir else 1.0)
	match type:
		"blue", "red", "neutral":
			_add_surface(_pole_name(type, ctx), pos, vec(raw.get("size", [40, 400])), rot, float(raw.get("strength", 1.0)))
		"crumble":
			var s := _add_surface(_pole_name(str(raw.get("pole", "blue")), ctx), pos, vec(raw.get("size", [40, 300])), rot, 1.0)
			s.crumble_after = float(raw.get("delay", 0.7))
			s.respawn_after = float(raw.get("respawn", 0.0))
			_count("crumble")
		"spikes":
			var sp := _add_spikes(pos, vec(raw.get("size", [200, 34])), rot, float(raw.get("slide", 0.0)),
					float(raw.get("period", 2.6)), float(raw.get("phase", 0.0)))
			if sp.slide_amp > 0.0:
				_count("slide_spikes")
		"island":
			# Магнитный остров: короткая стена посреди трассы. Шар, сменивший цвет на цвет
			# острова, перелетает на него с боковой стены (это ближайшая тянущая поверхность).
			_add_surface(_pole_name(str(raw.get("pole", "red")), ctx), pos,
					Vector2(float(raw.get("width", 44)), float(raw.get("length", 480))), 0.0, float(raw.get("strength", 1.0)),
					{"flip_period": float(raw.get("flip", 0.0)), "flip_offset": float(raw.get("flip_phase", 0.0)), "hint_kind": "island"})
			_count(type)
		"flip":
			_add_surface(_pole_name(str(raw.get("pole", "blue")), ctx), pos,
					vec(raw.get("size", [40, 500])), rot, float(raw.get("strength", 1.0)),
					{"flip_period": float(raw.get("period", 3.0)), "flip_offset": float(raw.get("phase", 0.0)), "hint_kind": "flip"})
			_count(type)
		"platform":
			var mp := MovingPlatform.new()
			var cfg := raw.duplicate()
			cfg["pole"] = _pole_name(str(raw.get("pole", "blue")), ctx)
			if mir and str(raw.get("axis", "x")) == "x":
				cfg["phase"] = float(raw.get("phase", 0.0)) + 0.5
			mp.configure(cfg)
			mp.position = pos
			add_child(mp)
			_count(type)
		"tunnel":
			var tn := GravityTunnel.new()
			tn.configure(raw)
			tn.position = pos
			add_child(tn)
			_count(type)
		"coin", "orb", "crystal":
			if collectibles:
				collectibles.add_item(type, pos)
		"coins":
			_add_coin_shape(raw, ctx)
		"powerup":
			if collectibles:
				collectibles.add_item("powerup", pos, str(raw.get("kind", "shield")))
				_count("powerup")
		_:
			var ob: Obstacle = OBSTACLE_SCRIPTS[type].new()
			var cfg2 := raw.duplicate()
			match type:
				"tnt":
					cfg2["tnt"] = true
				"pgate", "plaser", "letter":
					cfg2["pole"] = _pole_name(str(raw.get("pole", "blue")), ctx)
				"scales", "bumper":
					cfg2["left"] = _pole_name(str(raw.get("left", "blue")), ctx)
				"sorter":
					var crates: Array = []
					for c in raw.get("crates", []):
						crates.append([c[0], c[1], _pole_name(str(c[2]), ctx)])
					cfg2["crates"] = crates
				"portal":
					var ex := _pos(raw.get("to", [720.0 - float(raw.get("pos", [64, 0])[0]), float(raw.get("pos", [64, 0])[1]) + 600.0]), ctx)
					cfg2["exit_world"] = [ex.x, ex.y]
			if mir:
				_mirror_cfg(type, cfg2)
			ob.configure(cfg2)
			ob.position = pos
			add_child(ob)
			_count(type)


func _mirror_cfg(type: String, cfg: Dictionary) -> void:
	match type:
		"laser":
			cfg["angle"] = 180.0 - float(cfg.get("angle", 0.0))
			cfg["dir"] = -float(cfg.get("dir", 1.0))
		"electric":
			cfg["angle"] = -float(cfg.get("angle", 0.0))
		"blades":
			cfg["dir"] = -float(cfg.get("dir", 1.0))
		"crusher":
			var s := str(cfg.get("sides", "both"))
			cfg["sides"] = "right" if s == "left" else ("left" if s == "right" else s)
		"spike_wall":
			var f := str(cfg.get("facing", "right"))
			cfg["facing"] = "left" if f == "right" else ("right" if f == "left" else f)
		"gravity":
			var flip := func(m: String) -> String: return "right" if m == "left" else ("left" if m == "right" else m)
			if cfg.has("modes"):
				var out: Array = []
				for m in cfg["modes"]:
					out.append(flip.call(str(m)))
				cfg["modes"] = out
			else:
				cfg["mode"] = flip.call(str(cfg.get("mode", "left")))
		"mgate", "pendulum":
			# Зеркально: первой закрывается/качается другая сторона
			cfg["phase"] = float(cfg.get("phase", 0.0)) + float(cfg.get("period", 2.6)) * 0.5
		"crane":
			cfg["phase"] = float(cfg.get("phase", 0.0)) + float(cfg.get("dwell", 1.2)) + float(cfg.get("move", 0.9))
		"scales", "bumper":
			cfg["left"] = BallMod.flip_name(str(cfg.get("left", "blue")))
		"hand":
			cfg["at"] = posmod(4 - int(cfg.get("at", 0)), 8)
			cfg["dir"] = -float(cfg.get("dir", 1.0))
		"sorter":
			for c in cfg["crates"]:
				c[1] = "R" if str(c[1]) == "L" else ("L" if str(c[1]) == "R" else c[1])
	# Всё, что крепится к стене, переезжает на другую стену
	if cfg.has("side"):
		cfg["side"] = "R" if str(cfg["side"]) == "L" else "L"


## Группы монет: line (from→to), arc (center, radius, from_deg→to_deg), zigzag (между полосами).
func _add_coin_shape(o: Dictionary, ctx: Dictionary) -> void:
	if collectibles == null:
		return
	var n := maxi(1, int(o.get("count", 6)))
	var shape := str(o.get("shape", "line"))
	# Фигура из 4+ монет — «цепочка»: собрал все без пропуска — бонус (CollectibleManager)
	var chain := collectibles.new_chain(n) if n >= 4 else -1
	for i in n:
		var k := float(i) / maxf(1.0, n - 1)
		var p := Vector2.ZERO
		match shape:
			"arc":
				var c := vec(o.get("center", [360, 0]))
				var r := float(o.get("radius", 150.0))
				var a := deg_to_rad(lerpf(float(o.get("from_deg", 0.0)), float(o.get("to_deg", 180.0)), k))
				p = c + Vector2(cos(a), sin(a)) * r
			"zigzag":
				var f := vec(o.get("from", [80, 0]))
				var t := vec(o.get("to", [640, 600]))
				var waves := float(o.get("waves", 1.0))
				p = Vector2(lerpf(f.x, t.x, 0.5 - 0.5 * cos(k * PI * 2.0 * waves)), lerpf(f.y, t.y, k))
			_:
				p = vec(o.get("from", [360, 0])).lerp(vec(o.get("to", [360, 400])), k)
		collectibles.add_item("coin", _pos([p.x, p.y], ctx), "", chain)
	census["coin"] = int(census.get("coin", 0)) + n


## props — свойства, которые нужны до _ready (flip_period, hint_kind…): от них зависит 3D-вид.
func _add_surface(t: String, pos: Vector2, size: Vector2, rot_deg: float, strength: float, props: Dictionary = {}) -> MagneticSurface:
	var n: MagneticSurface = SURFACE_SCENE.instantiate()
	n.pole = Magnetism.pole_from_string(t) as Magnetism.Pole
	n.size = size
	n.strength = strength
	n.position = pos
	n.rotation_degrees = rot_deg
	for k in props:
		n.set(k, props[k])
	add_child(n)
	_count("surface_" + t)
	return n


func _add_spikes(pos: Vector2, size: Vector2, rot_deg: float, slide: float = 0.0, period: float = 2.6, phase: float = 0.0) -> Spikes:
	var n: Spikes = SPIKES_SCENE.instantiate()
	n.size = size
	n.position = pos
	n.rotation_degrees = rot_deg
	n.slide_amp = slide
	n.slide_period = maxf(0.6, period)
	n.slide_phase = phase
	add_child(n)
	_count("spikes")
	return n


func _count(k: String) -> void:
	census[k] = int(census.get(k, 0)) + 1


## Параметры шара из данных уровня.
func player_config() -> Dictionary:
	var p: Dictionary = data["player"]
	return {
		"start": vec(p["start"]),
		"forward": vec(p["forward"]).normalized() if p.has("forward") else Vector2.UP,
		"speed": float(p.get("speed", 320.0)),
		"pole": Magnetism.Pole.BLUE if str(p.get("starting_polarity", "N")) == "N" else Magnetism.Pole.RED,
	}
