class_name RunStage
extends Stage3D
## INFINITE RUN: картинка забега. Берёт у Stage3D качество графики, эффекты и прогрев шейдеров,
## а трассу, окружение и камеру показывает сама — по состоянию RunSim.
##
## Ничего не создаётся во время бега: куски дороги и декора, препятствия, монеты и бонусы лежат
## в запасе и переставляются вперёд, когда остались позади.

const CHUNK := 16.0
const BACK := 14.0
const FRONT := 104.0
const BALL_SCALE := RunSim.R / BallView3D.R
const COINS := 160
const GIANT := 24.0
const LOD := 52.0              # дальше стоят облегчённые кварталы
const KINDS := RunProps.KINDS
## Сколько узлов каждого вида стоит в запасе с самого начала: столько бывает видно сразу.
const STOCK := {"rail": 5, "arch": 7, "giant": 4, "block": 2, "press": 4, "riser": 2, "spinner": 2, "laser": 2,
		"item_orb": 3, "item_crate": 2, "board": 3, "set": 7, "sign": 2,
		"shield": 3, "mplate": 5, "pcrate": 2, "bolt": 4, "train": 4, "belt": 6,
		"mring": 3, "rotor": 3, "auto": 5, "cargo": 5}
const POLED := ["gate", "rail", "shield", "mplate", "pcrate", "mring"]     # модель зависит от полюса, а не от «var»
const BY_WORLD := {"bolt": [0], "train": [0, 4], "belt": [4], "auto": [0], "cargo": [4]}     # где эти модели вообще встречаются
const VARIANTS := {"block": 3, "wide": 3, "mover": 2, "giant": 2, "train": 2, "belt": 2}   # сколько у вида моделей в каждом мире
## Событие каждого мира: цвет света, во сколько раз ярче сияние, оттенок неба.
const EVENT_LIGHT := [
	{"c": "38e8ff", "glow": 1.75, "sky": Color(0.75, 0.7, 1.35)},   # Neon Rush
	{"c": "b26bff", "glow": 1.15, "sky": Color(1.25, 0.8, 1.3)},     # Quantum Shift
	{"c": "ffe14d", "glow": 1.2, "sky": Color(1.0, 0.72, 0.72)},    # Comic Explosion
	{"c": "ffc04a", "glow": 1.55, "sky": Color(1.5, 1.2, 0.8)},     # Golden Spiral
	{"c": "ff5a1e", "glow": 1.45, "sky": Color(1.7, 0.8, 0.6)},     # Factory Overload
	{"c": "8fd8ff", "glow": 1.5, "sky": Color(0.95, 0.75, 1.3)},    # Polar Rhythm
	{"c": "a9b8ff", "glow": 1.2, "sky": Color(0.55, 0.6, 0.95)},    # Magnetic Storm
	{"c": "ffb45a", "glow": 1.15, "sky": Color(1.1, 0.85, 0.8)},    # Oncoming Train
	{"c": "ff9ad8", "glow": 1.2, "sky": Color(1.3, 0.7, 1.0)},      # The Rift
	{"c": "ffd23d", "glow": 1.2, "sky": Color(1.1, 0.8, 0.6)},      # Comic Smash
	{"c": "ffdf8a", "glow": 1.5, "sky": Color(1.6, 1.35, 0.8)},     # Treasury
	{"c": "5a4a9a", "glow": 0.9, "sky": Color(0.28, 0.24, 0.42)},   # Eclipse
	{"c": "ffffff", "glow": 1.1, "sky": Color(1.0, 0.9, 1.05)},     # Letter Parade
	{"c": "ffcf6a", "glow": 1.3, "sky": Color(1.25, 1.05, 0.75)},   # Clockwork
	{"c": "ff9a3d", "glow": 1.25, "sky": Color(1.35, 0.85, 0.65)},  # Belt Failure
	{"c": "9fd0ff", "glow": 1.35, "sky": Color(0.9, 0.85, 1.25)},   # Magnetic Tunnel
	{"c": "ffc27a", "glow": 1.1, "sky": Color(1.05, 0.9, 0.85)},    # Rotating Passage
	{"c": "b9a4ff", "glow": 1.2, "sky": Color(1.1, 0.95, 1.3)},     # Gravity Corridor
	{"c": "5dffb0", "glow": 1.2, "sky": Color(0.8, 1.05, 1.0)},     # Energy Corridor
	{"c": "38e8ff", "glow": 1.6, "sky": Color(0.75, 0.7, 1.35)},    # Neon Highway
	{"c": "c48bff", "glow": 1.2, "sky": Color(1.25, 0.75, 1.25)},   # Quantum Bridge
	{"c": "ffc04a", "glow": 1.5, "sky": Color(1.5, 1.2, 0.8)},      # Golden Spiral
	{"c": "ff9a3d", "glow": 1.25, "sky": Color(1.35, 0.85, 0.65)},  # Industrial Conveyor
]
const TILT_RUN := deg_to_rad(5.0)   # предел наклона камеры
const PULSE_STEP := 500.0      # через сколько метров волна света по трассе
const HAZE := ["0a1a44", "2a1160", "ffd9a0", "20130c", "3a2620"]

var sim: RunSim
var themes: Array[Theme3D] = []
var orb: RunBall
var holder := Node3D.new()
var road_mat := ShaderMaterial.new()
var sky: RunSky
var shake := 0.0

var _envs: Array[Dictionary] = []
var _road: Array[MeshInstance3D] = []
var _decor: Array[MeshInstance3D] = []
var _decor_mats: Array[ShaderMaterial] = []
var _pool := {}                       # вид → свободные узлы
var _live: Array[Dictionary] = []     # препятствия, арки и предметы на сцене: {o, node, key, type}
var _coin_mm: Array[MultiMeshInstance3D] = []
var _coins: Array[Array] = []         # монеты по мирам; номер в списке — место в MultiMesh
var _factory := CollectibleManager.new()
var _cam_x := 0.0
var _cam_z := 0.0
var _t := 0.0
var _delta_t := 0.0
var _lines: CPUParticles3D
var _world_now := -1
var _light_base := Basis.IDENTITY
var _roll := 0.0
var _giant_s := 12.0
var _fall := 0.0                      # сколько шар уже падает с трассы, с
var energy := 0.0                     # 0..1 — насколько разгорелось редкое событие
var beams_on := true
var life := RunLife.new()
var debris: RunDebris
var _event_kind := 0                   # номер события: свет и небо
var _event_look := 0                   # мир события: рисунок дороги, камера, декорации
var _dark := 0.0                       # «Затмение»: насколько погас мир
var _pulse_s := -100.0
var _flip_s := -100.0          # волна цвета полюса по домам
var _kick := Vector3.ZERO              # толчок камеры: пружина в осях дороги
var _kick_v := Vector3.ZERO
var _lean := 0.0
var _near := 0.0
var _links: Array[Vector3] = []
var created := 0                      # сколько узлов создано за забег (для проверок)


func _ready() -> void:
	super()
	camera.far = 160.0
	camera.near = 0.2
	road_mat.shader = preload("res://shaders/run_road.gdshader")
	floor_mat = road_mat
	for i in KINDS.size():
		var th := Theme3D.new(TrackStyles.by_id(TrackStyles.IDS[i]))
		themes.append(th)
		_envs.append(_env_of(th, i))
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/run_decor.gdshader")
		m.set_shader_parameter("city_type", i)
		m.set_shader_parameter("haze", Color(Color(HAZE[i]), 0.85))
		_decor_mats.append(m)
	_road_colors()
	_apply_quality()
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = false     # дымку считают сами шейдеры трассы: она одинакова на всех ступенях
	views.add_child(holder)
	sky = RunSky.new()
	add_child(sky)
	_make_pane()
	add_child(life)
	life.setup(self)
	debris = RunDebris.new()
	add_child(debris)
	_apply_extras()


func _exit_tree() -> void:
	super()
	_factory.free()


func _apply_quality() -> void:
	super()
	light.directional_shadow_max_distance = 30.0
	_apply_extras()
	for i in _decor.size():
		_decor[i].set_meta("idx", -1)   # перестроить декор под новую ступень


## Прожекторы и число обломков — по ступени качества.
func _apply_extras() -> void:
	beams_on = env.glow_enabled
	road_mat.set_shader_parameter("gloss", 1.0 if beams_on else 0.0)
	if debris:
		debris.limit = RunDebris.MAX if high_quality else (64 if beams_on else 40)


# --- Подготовка ----------------------------------------------------------------------------------

func _road_colors() -> void:
	road_mat.set_shader_parameter("base_c", PackedColorArray([Color(0.03, 0.045, 0.1), Color(0.05, 0.02, 0.11),
			Color("2a3f9e"), Color(0.03, 0.027, 0.03), Color("4a4d55")]))
	road_mat.set_shader_parameter("line_c", PackedColorArray([Color(0.2, 0.55, 1.0), Color(0.55, 0.35, 1.0),
			Color("c23f86"), Color("ffc76b"), Color("f7c613")]))
	road_mat.set_shader_parameter("accent_c", PackedColorArray([Color(1.0, 0.2, 0.5), Color("35e4ff"),
			Color("5c2a94"), Color("2fbf8f"), Color("ff7a1a")]))
	road_mat.set_shader_parameter("pole_n", themes[0].c_n)
	road_mat.set_shader_parameter("pole_s", themes[0].c_s)


## Свет и цвет мира — те же, что в его уровнях.
func _env_of(th: Theme3D, i: int) -> Dictionary:
	var e := Environment.new()
	var l := DirectionalLight3D.new()
	th.setup_environment(e, l, true)
	var d := {"amb": e.ambient_light_color, "amb_e": e.ambient_light_energy, "glow": e.glow_intensity,
			"thr": e.glow_hdr_threshold, "sat": e.adjustment_saturation, "sky": e.sky,
			"light": l.light_color, "light_e": l.light_energy, "haze": Color(HAZE[i])}
	l.free()
	return d


func setup(s: RunSim, skin: Dictionary) -> void:
	sim = s
	_giant_s = maxf(12.0, floorf(s.s / GIANT) * GIANT)
	theme = themes[_world_at_ball()]
	for i in int((FRONT + BACK) / CHUNK) + 2:
		_road.append(_chunk(_road_mesh(), road_mat, "Road"))
		_decor.append(_chunk(null, null, "Decor"))
	_make_coins()
	orb = RunBall.new()
	ball = orb
	holder.add_child(ball)
	ball.scale = Vector3.ONE * BALL_SCALE
	ball.setup(theme, skin)
	ball.set_pole(_pole(), true)
	ball.light.visible = real_lights
	_speed_lines()
	_light_base = light.basis
	life.reset()
	update(0.0)


## Новый забег на той же сцене: всё, что стояло на трассе, уходит в запас.
func reset(s: RunSim) -> void:
	sim = s
	for e in _live:
		_give(e["key"], e["node"])
	_live.clear()
	for w in _coins.size():
		_coins[w].clear()
		_coin_mm[w].multimesh.visible_instance_count = 0
	for m in _road + _decor:
		m.set_meta("idx", -1)
		m.visible = false
	_giant_s = 12.0
	life.reset()
	debris.clear()
	energy = 0.0
	_door = {}
	_world_now = -1
	_cam_x = 0.0
	_cam_z = 0.0
	_fall = 0.0
	shake = 0.0
	_fov_speed = 0.0
	theme = themes[_world_at_ball()]
	orb.restart()
	_kick = Vector3.ZERO
	_kick_v = Vector3.ZERO
	_lean = 0.0
	_near = 0.0
	_pulse_s = -100.0
	_flip_s = -100.0
	record_s = 0.0
	ball.set_pole(_pole(), true)
	update(0.0)


## Модели, которые нужны только в одном мире за раз: для мира, где шар, и для следующего на трассе.
const LATE: Array[String] = ["shield", "mplate", "pcrate", "bolt", "train", "belt",
	"mring", "rotor", "auto", "cargo"]
var _late_world := -1                 # для какого мира уже собран запас LATE
var _late_jobs: Array[Dictionary] = []


## Заранее собрать всё, что встретится в забеге: модели пяти миров и по одному узлу на вид.
## LATE собирается только для стартового мира (заодно прогреваются материалы), остальное — по пути.
func prepare(part: int) -> void:
	var th := themes[part]
	var kind: String = KINDS[part]
	for v in 3:
		_district(part, v)
		_district(part, v, true)
	for ob in ["block", "wide", "mover", "spinner", "press", "riser", "laser", "ferry", "pad", "gate", "rail", "arch", "portal", "giant"]:
		for v in 3:
			var key := _key({"kind": ob, "world": part, "var": v, "pole": v % 2})
			while _stock(key) < int(STOCK.get(ob, 1)):
				_give(key, _build(key, kind, ob, _variant({"kind": ob, "var": v, "pole": v % 2})))
	if part == _world_at_ball():
		_late_world = part
		_late_jobs = _late_list(part)
		while not _late_jobs.is_empty():
			_late_step()
	for lf in ["board", "sign", "bridge", "set"]:
		var lk := "%s_%d" % [lf, part]
		while _stock(lk) < int(STOCK.get(lf, 1)):
			_give(lk, life.make(lf, part))
	RunProps.mesh(kind, "shard")
	for it in ["orb", "shield", "magnet", "speed", "phase", "double", "gift", "crate"]:
		var key2 := "item_%s_%d" % [it, part]
		while _stock(key2) < int(STOCK.get("item_" + it, 1)):
			_give(key2, _item_node(it, th))


## Что собрать для мира: по записи на каждый недостающий узел.
func _late_list(world: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for ob in LATE:
		if BY_WORLD.has(ob) and not world in BY_WORLD[ob]:
			continue
		var seen := {}
		for v in 3:
			var o := {"kind": ob, "world": world, "var": v, "pole": v if ob == "shield" else v % 2}
			var key := _key(o)
			if seen.has(key):
				continue
			seen[key] = true
			for i in int(STOCK.get(ob, 1)) - _stock(key):
				out.append({"key": key, "ob": ob, "v": _variant(o), "world": world})
	return out


func _late_step() -> void:
	var j: Dictionary = _late_jobs.pop_back()
	_give(j["key"], _build(j["key"], KINDS[j["world"]], j["ob"], j["v"]))


## Генератор уже строит следующий мир — собираем его запас по одному узлу за кадр. Когда шар въехал
## в новый мир, запас прежних миров больше не нужен и освобождается.
func _late_stock() -> void:
	if _late_world < 0:   # ещё идёт загрузка
		return
	var next := sim.director.world
	if next != _late_world:
		_late_world = next
		_late_jobs = _late_list(next)
		_late_jobs.reverse()
	if not _late_jobs.is_empty():
		_late_step()


func _late_drop(here: int) -> void:
	for w in KINDS.size():
		if w == here or w == _late_world:
			continue
		for ob in LATE:
			for v in 3:
				var key := "%s_%d_%d" % [ob, w, v]
				for n: Node3D in _pool.get(key, []):
					n.queue_free()
				_pool.erase(key)


func _stock(key: String) -> int:
	return (_pool.get(key, []) as Array).size()


## Квартал мира. far — облегчённый вид для дальних кусков: мелкие детали там всё равно тонут в дымке.
func _district(world: int, variant: int, far: bool = false) -> Mesh:
	var th := themes[world]
	var full := high_quality and not far
	var key := variant + (0 if full else 3)   # темы режима свои, с уровнями не общие
	if not th.districts.has(key):
		th.districts[key] = RunDistrict.build(th.kind, variant, full)
	return th.districts[key]


func _chunk(mesh: Mesh, mat: Material, nm: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = nm
	m.mesh = mesh
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.set_meta("idx", -1)
	m.visible = false
	add_child(m)
	created += 1
	return m


## Кусок полотна: две половины по 16 м с бортами. Прямой, гнёт его шейдер.
static var _road_cache: ArrayMesh


static func _road_mesh() -> ArrayMesh:
	if _road_cache:
		return _road_cache
	# профиль половины: [доля ширины, вынос, высота, внутренний край?, часть 0 верх/1 борт/2 низ]
	var strips := [
		[[0.0, 0.0, 0.0, 0.0], [0.5, 0.0, 0.0, 0.0], 0, Vector2(0, 1)],
		[[0.5, 0.0, 0.0, 0.0], [1.0, 0.0, 0.0, 0.0], 0, Vector2(0, 1)],
		[[1.0, 0.0, 0.0, 0.0], [1.0, 0.0, 0.2, 0.0], 1, Vector2(-1, 0)],
		[[1.0, 0.0, 0.2, 0.0], [1.0, 0.2, 0.2, 0.0], 1, Vector2(0, 1)],
		[[1.0, 0.2, 0.2, 0.0], [1.0, 0.2, -0.1, 0.0], 1, Vector2(1, 0)],
		[[1.0, 0.2, -0.1, 0.0], [0.86, 0.0, -0.7, 0.0], 2, Vector2(0.8, -0.6)],
		[[0.86, 0.0, -0.7, 0.0], [0.0, 0.0, -0.7, 0.0], 2, Vector2(0, -1)],
		[[0.0, -0.16, 0.18, 1.0], [0.0, 0.0, 0.18, 1.0], 1, Vector2(0, 1)],
		[[0.0, 0.0, 0.18, 1.0], [0.0, 0.0, 0.0, 1.0], 1, Vector2(1, 0)],
		[[0.0, -0.16, -0.7, 1.0], [0.0, -0.16, 0.18, 1.0], 2, Vector2(-1, 0)],
	]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var rows := int(CHUNK / RunPath.STEP)
	for side in [-1.0, 1.0]:
		for st in strips:
			var base := v.size()
			var nn: Vector2 = st[3]
			for r in rows + 1:
				for e in 2:
					var q: Array = st[e]
					v.append(Vector3(side * float(q[0]), r * RunPath.STEP, 0))
					uv.append(Vector2(q[1], q[2]))
					uv2.append(Vector2(q[3], side))
					n.append(Vector3(nn.x * side, 0, nn.y))
					col.append(Color(float(st[2]) / 4.0, 0, 0))
			for r in rows:
				var a := base + r * 2
				if side > 0.0:
					idx.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
				else:
					idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	_road_cache = ArrayMesh.new()
	_road_cache.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _road_cache


func _make_coins() -> void:
	for i in KINDS.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Models3D.coin_mesh(KINDS[i])
		mm.instance_count = COINS
		mm.visible_instance_count = 0
		var m := MultiMeshInstance3D.new()
		m.multimesh = mm
		m.material_override = themes[i].mat_coin()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
		add_child(m)
		_coin_mm.append(m)
		_coins.append([])


func _speed_lines() -> void:
	_lines = CPUParticles3D.new()
	_lines.amount = 26
	_lines.lifetime = 0.55
	_lines.local_coords = true
	_lines.mesh = theme.box_mesh(Vector3(0.018, 0.018, 1.7))
	_lines.material_override = theme.mat_particle(false)
	_lines.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_lines.emission_ring_axis = Vector3(0, 0, 1)
	_lines.emission_ring_radius = 7.0
	_lines.emission_ring_inner_radius = 3.6
	_lines.emission_ring_height = 1.0
	_lines.direction = Vector3(0, 0, 1)
	_lines.spread = 0.0
	_lines.gravity = Vector3.ZERO
	_lines.initial_velocity_min = 44.0
	_lines.initial_velocity_max = 60.0
	_lines.color = Color(1, 1, 1, 0.0)
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines.position = Vector3(0, 0, -30)
	camera.add_child(_lines)


# --- Запас узлов --------------------------------------------------------------------------------------

func _key(o: Dictionary) -> String:
	var kind: String = o["kind"]
	return "%s_%d_%d" % [kind, o["world"], _variant(o)]


## Какая из моделей вида: у полярных — по полюсу (глухой щит — 2), у остальных — по «var».
func _variant(o: Dictionary) -> int:
	var kind: String = o["kind"]
	if kind in POLED:
		return posmod(int(o["pole"]), 3)
	return int(o.get("var", 0)) % int(VARIANTS.get(kind, 1))


func _build(_key_name: String, kind: String, ob: String, v: int) -> Node3D:
	var th := themes[KINDS.find(kind)]
	if ob == "gate":
		return _gate_node(th, kind, v)
	var root := RunProps.make(kind, ob, v)
	if ob == "giant":
		RunProps._part(root, kind, "giant%d" % v).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif ob in ["arch", "portal"]:
		RunProps._part(root, kind, ob)
		if ob == "portal":
			var f := th.mi(th.quad_mesh(Vector2(9.4, 9.4)), th.new_glow(Color(RunProps.HAZARD[kind][1]), 3, 0.5), Vector3(0, 0, 1.6), root)
			f.rotation.x = PI * 0.5
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif ob == "rail":
		RunProps._part(root, kind, "rail%d" % v)
	return root


func _gate_node(th: Theme3D, kind: String, pole_i: int) -> Node3D:
	var root := Node3D.new()
	var frame := RunProps._part(root, kind, "gate%d" % pole_i, "Frame")
	frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var c := themes[0].c_n if pole_i == 0 else themes[0].c_s
	var veil := StandardMaterial3D.new()
	veil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	veil.cull_mode = BaseMaterial3D.CULL_DISABLED
	veil.albedo_color = Color(c, 0.24)
	var q := th.mi(th.quad_mesh(Vector2(6.4, 3.3)), veil, Vector3(0, 0, 1.7), root)
	q.name = "Veil"
	q.rotation.x = PI * 0.5
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := th.mi(th.quad_mesh(Vector2(6.4, 3.3)), th.new_glow(c, 1, 0.45), Vector3(0, -0.05, 1.7), root)
	glow.name = "Glow"
	glow.rotation.x = PI * 0.5
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tm := TextMesh.new()
	tm.text = "N" if pole_i == 0 else "S"
	tm.font = Theme3D._letter_font()
	tm.font_size = 96
	tm.pixel_size = 0.018
	tm.depth = 0.12
	tm.curve_step = 1.0
	var l := th.mi(tm, th.mat_neon(Color.WHITE.lerp(c, 0.12), 1.0), Vector3(0, -0.2, 1.75), root)
	l.name = "Letter"
	l.rotation.x = PI * 0.5
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


func _item_node(kind: String, th: Theme3D) -> Node3D:
	if kind == "crate":
		return RunProps.make(th.kind, "crate", 0)
	if kind == "gift":
		var g := Node3D.new()
		var b := RunProps._part(g, th.kind, "gift", "Icon")
		b.rotation.x = -PI * 0.5   # предметы стоят «лицом к камере»
		return g
	var was := theme
	theme = th
	var v: Node3D = _factory._make_view("orb" if kind == "orb" else "powerup", kind, Vector2(360, 0))
	theme = was
	v.get_parent().remove_child(v)
	return v


func _take(key: String, make: Callable) -> Node3D:
	var free: Array = _pool.get(key, [])
	var n: Node3D
	if free.is_empty():
		n = make.call()
		created += 1
		views.add_child(n)
	else:
		n = free.pop_back()
	n.visible = true
	return n


func _give(key: String, n: Node3D) -> void:
	if n.get_parent() == null:
		views.add_child(n)
		created += 1
	n.visible = false
	if not _pool.has(key):
		_pool[key] = []
	_pool[key].append(n)


## Запас для прогрева шейдеров виден целиком: Stage3D.warmup обходит views.
func node_total() -> int:
	return views.get_child_count() + get_child_count()


# --- Кадр ------------------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	pass   # кадр ведёт RunGame: сначала правила, потом картинка


func _pole() -> int:
	return Magnetism.Pole.BLUE if sim.pole == 0 else Magnetism.Pole.RED


func _world_at_ball() -> int:
	var w := sim.path.world(sim.s)
	return int(w[1]) if float(w[2]) > 0.5 else int(w[0])


static func rise(ds: float) -> float:
	var q := clampf((ds - 72.0) / 32.0, 0.0, 1.0)
	return -q * q * 15.0


func update(delta: float) -> void:
	_t += delta
	_delta_t = delta
	var at := sim.path.frame(sim.s).origin
	if at.length_squared() > RunPath.REBASE * RunPath.REBASE:
		_rebase(at)
	sim.path.upload()
	road_mat.set_shader_parameter("path_tex", sim.path.tex)
	road_mat.set_shader_parameter("ball_s", sim.s)
	RunProps.material().set_shader_parameter("clock", _t)
	_track_door(delta)
	_place_chunks()
	_late_stock()
	_spawn()
	_move(delta)
	var ev := sim.event_now()
	if not ev.is_empty():
		_event_kind = int(ev["kind"])
		_event_look = int(ev.get("world", 0))
	energy = move_toward(energy, 0.0 if ev.is_empty() else 1.0, delta * 1.1)
	life.update(delta)
	debris.update(delta)
	_place_record()
	_place_ball(delta)
	_place_camera(delta)
	_light_world(delta)
	if _adaptive:
		_watch_perf()


# --- Переход в следующий мир ---------------------------------------------------------------

const DOOR_SEE := 72.0         # с какого расстояния в портале видно небо следующего мира
const FRONT_V := 50.0          # насколько волна света обгоняет шар, м/с

var _door := {}                # портал: s, wa, wb; passed — шар уже прошёл
var _front := 0.0              # докуда новый мир уже появился
var _pane: MeshInstance3D      # окно в портале


## Ближайший портал впереди. За ним мир появляется следом за волной света, которая уходит вперёд,
## когда шар проходит портал. На правила забега это не влияет: препятствия и монеты видны всегда.
func _track_door(delta: float) -> void:
	if not _door.is_empty() and _door["passed"]:
		_front += delta * (sim.speed + FRONT_V)
		if _front > sim.s + FRONT + 24.0:
			_door = {}
	if _door.is_empty():
		for m in sim.director.mixes:
			var at := (float(m["a"]) + float(m["b"])) * 0.5
			if at > sim.s:
				_door = {"s": at, "wa": int(m["wa"]), "wb": int(m["wb"]), "passed": false}
				_front = at
				break
	elif not _door["passed"] and sim.s >= float(_door["s"]):
		_door["passed"] = true
		pulse()
		zoom_punch(5.0)
	var on := not _door.is_empty()
	road_mat.set_shader_parameter("door_s", _door["s"] if on else 1e9)
	road_mat.set_shader_parameter("front_s", _front if on else 1e9)
	road_mat.set_shader_parameter("door_a", _door["wa"] if on else 0)
	for i in _decor_mats.size():
		_decor_mats[i].set_shader_parameter("front_s", _front if on and i == int(_door["wb"]) else 1e9)
	_place_pane()


## Насколько декор в точке s уже появился: 0 — ещё нет, 1 — стоит.
func grown(s: float) -> float:
	if _door.is_empty() or s <= float(_door["s"]):
		return 1.0
	return smoothstep(0.0, 18.0, _front - s)


## Какие миры смешаны у шара и в какой доле: свет и небо меняются на первых метрах за порталом.
func _blend() -> Array:
	if _door.is_empty():
		var w := _world_at_ball()
		return [w, w, 0.0]
	return [_door["wa"], _door["wb"], clampf((sim.s - float(_door["s"])) / maxf(9.0, sim.speed * 0.5), 0.0, 1.0)]


func _make_pane() -> void:
	_pane = MeshInstance3D.new()
	_pane.name = "Pane"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		for a in [Vector2.ZERO, Vector2.from_angle(TAU * i / 24.0), Vector2.from_angle(TAU * (i + 1) / 24.0)]:
			st.add_vertex(Vector3(a.x, a.y, 0.0))
	_pane.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/run_door.gdshader")
	m.set_shader_parameter("sky", sky.next_texture())
	_pane.material_override = m
	_pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pane.visible = false
	views.add_child(_pane)   # здесь его увидит прогрев шейдеров


func _place_pane() -> void:
	var ds := float(_door["s"]) - sim.s if not _door.is_empty() else -1.0
	var on := ds > 0.0 and ds < DOOR_SEE
	_pane.visible = on
	if not on:
		return
	var f := sim.path.place(float(_door["s"]), 0.0)
	f.origin += f.basis.z * 1.6 + Vector3(0, 0, rise(ds))
	var wide := (sim.path.half_width(float(_door["s"])) + 0.5) / 3.6
	_pane.transform = Transform3D(Basis(f.basis.x * 4.5 * wide, f.basis.z * 4.5, f.basis.y), f.origin)
	var mat := _pane.material_override as ShaderMaterial
	mat.set_shader_parameter("open", smoothstep(46.0, 18.0, ds))
	mat.set_shader_parameter("clock", _t)
	mat.set_shader_parameter("style", _door["wb"])
	mat.set_shader_parameter("edge_c", Color(RunLife.BEAM_C[_door["wb"]]))
	mat.set_shader_parameter("sky_rect", sky.next_rect())


func _rebase(by: Vector3) -> void:
	sim.path.shift(by)
	debris.shift(by)
	for c in fx.get_children():
		if c is Node3D:
			(c as Node3D).position -= by
	for i in ball._trail_pts.size():
		ball._trail_pts[i] -= by
	for m in _road + _decor:
		m.set_meta("idx", -1)
	for w in _coins.size():
		for i in _coins[w].size():
			_put_coin(w, i, 1.0)


func _place_chunks() -> void:
	var first := maxi(0, int(floorf((sim.s - BACK) / CHUNK)))
	var n := _road.size()
	for i in n:
		var idx := first + posmod(i - first, n)
		var s0 := idx * CHUNK
		var road := _road[i]
		var dec := _decor[i]
		var on := s0 + CHUNK <= sim.path.length() and s0 < sim.s + FRONT
		if not on:
			road.visible = false
			dec.visible = false
			continue
		if int(road.get_meta("idx")) != idx or not road.visible:
			road.set_meta("idx", idx)
			road.position = Vector3(0, s0, 0)
			road.visible = true
			var box := sim.path.bounds(s0, s0 + CHUNK, 8.5, 5.0)
			box.position.z -= 15.0
			box.size.z += 15.0
			road.custom_aabb = AABB(box.position - road.position, box.size)
		if bare_at(s0 + CHUNK * 0.5, CHUNK * 1.6):
			dec.visible = false
			dec.set_meta("idx", -1)
		elif int(dec.get_meta("idx")) != idx or not dec.visible or (dec.has_meta("far") and s0 - sim.s < LOD):
			dec.set_meta("idx", idx)
			var far := s0 - sim.s >= LOD
			if far:
				dec.set_meta("far", true)
			else:
				dec.remove_meta("far")
			var w := sim.path.world(s0 + CHUNK * 0.5)
			var world: int = w[1] if float(w[2]) > 0.5 else w[0]
			dec.mesh = _district(world, idx % 3, far)
			dec.material_override = _decor_mats[world]
			dec.position = Vector3(0, s0, 0)
			dec.scale = Vector3(1.0, 1.0, 1.55)
			dec.visible = true
			var b2 := sim.path.bounds(s0, s0 + CHUNK, 18.0, 12.0)
			b2.position.z -= 18.0
			b2.size.z += 18.0
			dec.custom_aabb = AABB((b2.position - dec.position) / dec.scale, b2.size / dec.scale)


func _spawn() -> void:
	var edge := minf(sim.s + FRONT, sim.path.length())
	for list in [sim.director.obstacles, sim.director.arches]:
		for o in list:
			if float(o["s"]) > edge:
				if sim.movers:   # груз едет навстречу и стоит в списке не по порядку
					continue
				break
			if o.has("seen"):
				continue
			o["seen"] = true
			if o.has("big"):
				o["kind"] = "portal" if o["big"] else "arch"
				if int(o.get("event", -1)) >= 0 and not o["big"]:
					continue   # у события свои декорации (RunLife), обычные арки их бы закрывали
			var kind: String = o["kind"]
			var key := _key(o)
			var make := _build.bind(key, KINDS[o["world"]], kind, _variant(o))
			if kind == "mplate":   # мост — плитами по 3 м: лежит по повороту и подъёму
				var full := float(o["half"]) * 2.0
				var tiles := maxi(2, int(full / (7.0 if o.has("own") else 3.0)))
				for j in tiles:
					_live.append({"o": o, "node": _take(key, make), "key": key, "type": "mplate",
							"at": float(o["s"]) - float(o["half"]) + (j + 0.5) * full / tiles, "len": full / tiles, "up": 0.0, "i": j})
				continue
			if kind == "rail":   # длинная полоса — кусками, чтобы лежала по повороту
				var ln := float(o["half"]) * 2.0
				var parts := maxi(1, int(ln / 2.0))
				for j in parts:
					_live.append({"o": o, "node": _take(key, make), "key": key, "type": "rail",
							"at": float(o["s"]) - float(o["half"]) + (j + 0.5) * ln / parts, "len": ln / parts})
				continue
			var node := _take(key, make)
			_live.append({"o": o, "node": node, "key": key, "type": kind, "an": node.get_meta("anims", [])})
	while _giant_s < edge:   # дальний план: сооружения через каждые 24 м
		var gw := sim.path.world(_giant_s)
		var g := {"kind": "giant", "s": _giant_s, "x": 0.0, "world": gw[1] if float(gw[2]) > 0.5 else gw[0], "var": int(_giant_s / GIANT) % 2}
		var gk := _key(g)
		if bare_at(_giant_s, 40.0):   # у спирали над дорогой проходит её же следующий виток
			_giant_s += GIANT
			continue
		_live.append({"o": g, "node": _take(gk, _build.bind(gk, KINDS[g["world"]], "giant", g["var"])), "key": gk, "type": "giant"})
		_giant_s += GIANT
	for it in sim.director.items:
		if float(it["s"]) > minf(edge, sim.s + 74.0):
			break
		if it.has("seen") or it.has("dead"):
			continue
		it["seen"] = true
		var w := sim.path.world(float(it["s"]))
		var world: int = w[1] if float(w[2]) > 0.5 else w[0]
		if it["kind"] == "coin":
			if _coins[world].size() < COINS:
				_coins[world].append({"it": it, "born": _t})
				_coin_mm[world].multimesh.visible_instance_count = _coins[world].size()
				_put_coin(world, _coins[world].size() - 1, 0.01)
		else:
			var key := "item_%s_%d" % [it["kind"], world]
			_live.append({"o": it, "node": _take(key, _item_node.bind(it["kind"], themes[world])), "key": key, "type": "crate" if it["kind"] == "crate" else "item", "born": _t})


func _put_coin(world: int, slot: int, k: float) -> void:
	var it: Dictionary = _coins[world][slot]["it"]
	var f := sim.path.place(float(it["s"]), sim.item_x(it), 0.78 + float(it["z"]))
	if it.has("pull"):
		var u: float = clampf(float(it["pull"]), 0.0, 1.0)
		f.origin = f.origin.lerp(holder.global_position, u * u)
		k *= 1.0 - 0.45 * u
	var b := Basis(f.basis.x, f.basis.z, -f.basis.y) * (1.95 * k)
	_coin_mm[world].multimesh.set_instance_transform(slot, Transform3D(b, f.origin))


func _move(_delta: float) -> void:
	for w in _coins.size():
		var list := _coins[w]
		var j := list.size() - 1
		while j >= 0:
			var it: Dictionary = list[j]["it"]
			var age := _t - float(list[j]["born"])
			if it.has("dead") or it.has("gone"):   # на освободившееся место встаёт последняя монета
				list[j] = list[-1]
				list.pop_back()
				_coin_mm[w].multimesh.visible_instance_count = list.size()
				if j < list.size():
					_put_coin(w, j, 1.0)
			elif age < 0.45 or it.has("pull") or not (it["on"] as Dictionary).is_empty():
				_put_coin(w, j, ease(clampf(age / 0.4, 0.01, 1.0), 0.4))
			j -= 1
	var i := _live.size() - 1
	while i >= 0:
		var e := _live[i]
		var o: Dictionary = e["o"]
		var node: Node3D = e["node"]
		if o.has("gone") or (o.has("dead") and not e["type"] in ["gate", "shield", "mring", "rotor"]):
			_give(e["key"], node)
			_live[i] = _live[-1]
			_live.pop_back()
		else:
			_pose(e, o, node)
		i -= 1


func _pose(e: Dictionary, o: Dictionary, node: Node3D) -> void:
	var s: float = e.get("at", o["s"])
	var ds := s - sim.s
	var type: String = e["type"]
	if type == "giant":
		if ds < -BACK - 8.0:
			o["gone"] = true
		var g := sim.path.frame(s, 0.0)
		node.transform = Transform3D(RunPath.axes(atan2(g.basis.y.x, g.basis.y.y), 0.0, 0.0), g.origin + Vector3(0, 0, rise(ds) * 1.6))
		var up := grown(s)
		node.visible = up > 0.0
		if up < 1.0:
			node.scale = Vector3(1, 1, maxf(0.01, up))
		return
	var x := float(o["x"])
	if type in ["mover", "ferry"]:
		x = sim.ob_x(o)
	elif type in ["item", "crate"]:
		x = sim.item_x(o)
	var f := sim.path.place(s, x)
	f.origin.z += rise(ds)
	var an: Array = e.get("an", [])
	if not an.is_empty():
		if type == "mover":   # рама стоит на месте, ходит только молот
			f = sim.path.place(s, float(o["x"]))
			f.origin.z += rise(ds)
			var frame := node.get_node("Frame") as Node3D
			frame.position.x = -float(o["x"])
			frame.scale.x = sim.path.half_width(s) + sim.path.gap_at(s) + 0.45
		animate(an, s, ds, x - float(o["x"]))
	match type:
		"crate":
			var kc := ease(clampf((_t - float(e["born"])) / 0.4, 0.01, 1.0), 0.4)
			f.basis = f.basis.scaled_local(Vector3(kc, kc, kc))
		"item":
			var k := ease(clampf((_t - float(e["born"])) / 0.4, 0.01, 1.0), 0.4)
			f.origin += f.basis.z * (0.95 + float(o["z"]) + 0.1 * sin(_t * 3.0 + s))
			f.basis = Basis(f.basis.x, f.basis.z, -f.basis.y) * (1.9 * k)
			node.transform = f
			var spin := node.get_node_or_null("Spin") as Node3D
			if spin:
				if spin.get_meta("anim") == "pulse":
					spin.scale = Vector3.ONE * (1.0 + 0.08 * sin(_t * float(spin.get_meta("speed"))))
				else:
					spin.rotation.z = _t * float(spin.get_meta("speed"))
			var icon := node.get_node_or_null("Icon") as Node3D
			if icon and o["kind"] != "gift":
				icon.rotation.y = 0.5 * sin(_t * 2.4 + s)
			elif icon:
				icon.rotation = Vector3(-PI * 0.5, 0, 0)
				icon.rotate_object_local(Vector3(0, 0, 1), _t * 2.0)
			var ring := node.get_node_or_null("Ring") as Node3D
			if ring:
				ring.rotation = Vector3(_t * 2.1, _t * 1.4, 0)
			return
		"arch":
			var tall := grown(s)
			node.visible = tall > 0.0
			f.basis = f.basis.scaled_local(Vector3((float(o["w"]) + 0.45) / 3.3, 1, maxf(0.01, tall)))
		"portal":
			var k2 := (float(o["w"]) + 0.5) / 3.6
			f.basis = f.basis.scaled_local(Vector3(k2, 1, 1 if k2 > 0.9 else 0.85))
		"gate":
			f.basis = f.basis.scaled_local(Vector3((float(o["w"]) + 0.2) / 3.3, 1, 1))
			var open: bool = o.has("dead")
			node.get_node("Veil").visible = not open
			node.get_node("Glow").visible = not open
			node.get_node("Letter").visible = not open
		"rail":
			f.basis = f.basis.scaled_local(Vector3(1, float(e["len"]), 1))
		"ferry":
			f.basis = f.basis.scaled_local(Vector3(1, float(o["half"]) * 2.0, 1))
		"mplate":     # своя плита поднята и держит, чужая опущена и погасла
			var held := int(o["pole"]) == sim.pole
			e["up"] = lerpf(float(e["up"]), 1.0 if held else 0.0, minf(1.0, _delta_t * 14.0))
			var up: float = e["up"]
			f.origin -= f.basis.z * lerpf(0.75, 0.0, up)
			f.basis = f.basis.scaled_local(Vector3(float(o["w"]) / 3.0 * lerpf(0.8, 1.0, up), float(e["len"]) * lerpf(0.72, 1.0, up), 1))
			var lt := node.get_node("Letter") as Node3D
			lt.visible = int(e["i"]) % 2 == 0
			lt.scale = Vector3(3.0 / float(o["w"]), 1.0 / float(e["len"]), 1.0) * 1.4
		"shield":
			if int(o["pole"]) >= 0:   # щит твоего полюса пропускает: завеса редеет
				(node.get_node("Veil") as Node3D).visible = int(o["pole"]) != sim.pole or fmod(_t, 0.5) < 0.25
			if _event_kind == RunDirector.Ev.PARADE and energy > 0.0:   # на параде буквы выпрыгивают
				var hop := smoothstep(75.0, 61.0, ds)
				f.origin += f.basis.z * (sin(hop * PI) * 1.6 - (1.0 - hop) * 2.6)
		"mring":      # горит кольцо твоего полюса; чужое тусклое, но не бьёт
			f.basis = f.basis.scaled_local(Vector3((float(o["w"]) + 0.9) / 4.0, 1, 1))
			(node.get_node("Lit") as Node3D).visible = int(o["pole"]) == sim.pole
		"rotor":      # колесо доворачивается и замирает за треть секунды до шара
			var v0 := float(o["v"])
			var turn := float(o["dir"]) * maxf(0.0, ds - v0 * 0.35) / (v0 * 0.85) * PI * 0.25
			(node.get_node("Wheel") as Node3D).rotation.y = (1.0 - float(o["free"])) * PI * 0.25 + turn
		"pcrate":
			f.basis = f.basis.scaled_local(Vector3.ONE * (1.0 + 0.02 * sin(_t * 9.0)))
		"bolt":
			var hot := ds < maxf(4.0, sim.speed * 0.42) and ds > -3.0
			(node.get_node("Strike") as Node3D).visible = hot and fmod(_t, 0.16) < 0.11
		"train":
			var len := float(o["half"]) * 2.0
			f.basis = f.basis.scaled_local(Vector3(1, len / 9.0, 1))
			var car := node.get_node("Car") as Node3D
			var run := fposmod(_t * 1.7, 1.0)
			car.position.y = (0.5 - run) * 9.0 * (0.0 if int(o["var"]) == 1 else 1.0)
		"press":
			(node.get_node("Head") as Node3D).position.z = 1.9 * sim.press_up(o)
		"riser":
			(node.get_node("Rise") as Node3D).position.z = -2.4 * (1.0 - sim.riser_up(o))
			(node.get_node("Rise") as Node3D).visible = sim.riser_up(o) > 0.02
		"spinner":
			(node.get_node("Spin") as Node3D).rotation.y = _t * (7.0 if int(o["var"]) == 0 else -7.0)
	if ds < -0.6 and type in ["gate", "press", "mover", "shield", "rotor"]:   # пройденное складывается, чтобы не загородить камеру
		f.basis = f.basis.scaled_local(Vector3(1, 1, maxf(0.05, 1.0 - smoothstep(0.6, 3.4, -ds))))
	node.transform = f


## Подвижные детали моделей (см. RunProps._moving). off — где сейчас молот маятника.
func animate(list: Array, s: float, ds: float, off: float = 0.0) -> void:
	for a in list:
		var m: Node3D = a[0]
		var v: float = a[2]
		var at: Vector3 = a[4]
		var t := _t * v + s * 0.7
		match a[1]:
			"rx":
				m.rotation.x = t
			"ry":
				m.rotation.y = t
			"rz":
				m.rotation.z = t
			"bob":
				m.position.z = at.z + float(a[3]) * sin(t)
			"pend":
				m.rotation.y = -asin(clampf(off / RunProps.SWING_L, -0.9, 0.9))
			"pulse":
				m.scale = Vector3.ONE * (1.0 + float(a[3]) * sin(t))
			"tumble":
				m.rotation = Vector3(t * 0.6, t, t * 0.35)
				m.position.z = at.z + float(a[3]) * sin(_t * 1.3 + s)
			"pop":   # выпрыгнуть, подрожать, схлопнуться
				var u := fposmod(_t * v + s * 0.13 + float(a[3]), 1.0)
				var k := smoothstep(0.0, 0.1, u) * (1.0 + 0.3 * sin(u * 34.0) * exp(-u * 9.0)) * smoothstep(0.9, 0.78, u)
				m.scale = Vector3.ONE * maxf(0.001, k)
				m.rotation.y = 0.25 * sin(s) + u * 0.5
			"stamp":   # медленно вверх, резко вниз
				var u2 := fposmod(_t * v + s * 0.11 + float(a[3]), 1.0)
				m.position.z = at.z + 2.6 * smoothstep(0.1, 0.7, u2) * (1.0 - smoothstep(0.88, 0.95, u2))
			"open":   # мост раздвигается, когда подъезжаешь
				m.position.x = v * 5.2 * smoothstep(52.0, 20.0, ds)
			"run":   # состав успевает пройти до разводки
				var q := clampf((100.0 - ds) / 46.0, 0.0, 1.0)
				m.position.x = lerpf(-28.0, 28.0, q)
				m.visible = q > 0.0 and q < 1.0


## Свободны ли бока дороги (спираль проходит сама над собой, и там ничего не ставится).
func bare_at(s: float, pad: float = 0.0) -> bool:
	for b in sim.director.bare_sides:
		if s > float(b["a"]) - pad and s < float(b["b"]) + pad:
			return true
	return false


func event_at(s: float) -> bool:
	for e in sim.director.events:
		if s > float(e["a"]) - 6.0 and s < float(e["b"]) + 6.0:
			return true
	return false


## Толкнуть камеру (в осях дороги: вбок, вперёд, вверх). Возвращается сама.
func kick(v: Vector3) -> void:
	_kick_v = (_kick_v + v).limit_length(9.0)


## Разбить предмет в обломки цвета мира. force — разлёт, count — сколько.
func shatter(at_s: float, x: float, z: float, box: Vector3, colors: Array, count: int, force: float, size: float) -> void:
	var f := sim.path.place(at_s, x, z)
	debris.burst(KINDS[_world_at_ball()], f, box, sim.speed * 0.75, colors, count, force, size)


## Волна света по дороге и домам: отметка каждых 500 м и вход в новый мир.
func pulse() -> void:
	_pulse_s = sim.s - 4.0


## Отметка рекорда: золотая клетчатая линия поперёк дороги и две стойки с флажками за её краями.
## Лежит вровень с дорогой и ничего не закрывает. record_s — место на трассе, 0 — рекорда нет.
var record_s := 0.0
var _record: MultiMeshInstance3D
const RECORD_TILES := 16


func set_record(meters: int) -> void:
	record_s = meters + RunSim.START if meters > 0 else 0.0


func _place_record() -> void:
	var ds := record_s - sim.s
	var on := record_s > 0.0 and ds > -8.0 and ds < 90.0 and record_s < sim.path.length() - 2.0
	if _record:
		_record.visible = on
	if not on:
		return
	if _record == null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = BoxMesh.new()
		mm.instance_count = RECORD_TILES + 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		_record = MultiMeshInstance3D.new()
		_record.multimesh = mm
		_record.material_override = mat
		_record.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_record.custom_aabb = AABB(Vector3(-9, -9, -9), Vector3(18, 18, 18))
		add_child(_record)
	var p := sim.path
	var base := p.frame(record_s).origin + Vector3(0, 0, rise(ds))
	_record.position = base
	var mm := _record.multimesh
	var hw := p.half_width(record_s)
	var w := hw * 4.0 / RECORD_TILES
	for i in RECORD_TILES:
		var x := -hw + w * (i / 2 + 0.5)
		var lane := clampi(int((x + hw - RunPath.EDGE) / RunPath.LANE), 0, 7)
		var tr := p.place(record_s + 0.45 * (i % 2), x, 0.03)
		var gone := absf(x) < hw - RunPath.EDGE and p.is_hole(record_s, lane)
		tr.basis = tr.basis * Basis.from_scale(Vector3(0.001 if gone else w, 0.45, 0.02))
		tr.origin += Vector3(0, 0, rise(ds)) - base
		mm.set_instance_transform(i, tr)
		mm.set_instance_color(i, Color("ffd34d") if (i / 2 + i % 2) % 2 == 0 else Color("3a2a08"))
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var flag := i >= 2
		var tr := p.place(record_s, side * (hw + (0.55 if flag else 0.2)), 2.05 if flag else 1.2)
		tr.basis = tr.basis * Basis.from_scale(Vector3(0.7, 0.05, 0.5) if flag else Vector3(0.09, 0.09, 2.4))
		tr.origin += Vector3(0, 0, rise(ds)) - base
		mm.set_instance_transform(RECORD_TILES + i, tr)
		mm.set_instance_color(RECORD_TILES + i, Color("ffd34d") if flag else Color("fff3c4"))


# --- Шар, камера, свет ----------------------------------------------------------------------------------------

func _place_ball(delta: float) -> void:
	if sim.death == "fall":
		_fall += delta
	holder.transform = sim.path.place(sim.s + minf(_fall, 0.8) * 6.0, sim.x, RunSim.R + sim.z)
	holder.position -= holder.basis.z * _fall * _fall * 16.0
	ball.magnet_on = sim.fx["magnet"] > 0.0
	ball.speed_boost = sim.smashing()
	ball.speed_k = clampf(inverse_lerp(18.0, 34.0, sim.speed), 0.0, 1.0) if sim.alive else 0.0
	ball.phase_on = sim.fx["phase"] > 0.0
	ball.invulnerable = sim.safe > 0.0 and not sim.smashing()
	ball.combo_level = mini(3, sim.stage)
	_links.clear()
	if ball.magnet_on or sim.fx["over"] > 0.0:   # дуги бьют в монеты, которые уже летят к шару
		for w in _coins.size():
			for c in _coins[w]:
				if (c["it"] as Dictionary).has("pull") and _links.size() < 5:
					var it: Dictionary = c["it"]
					var u := clampf(float(it["pull"]), 0.0, 1.0)
					var p := sim.path.place(float(it["s"]), sim.item_x(it), 0.78 + float(it["z"])).origin
					_links.append(ball.to_local(p.lerp(holder.global_position, u * u)))
	ball.set_shield(sim.shield)
	orb.near_danger = move_toward(orb.near_danger, 1.0 if _danger_ahead() else 0.0, delta * 5.0)
	orb.double_on = sim.fx["double"] > 0.0
	orb.over_on = sim.fx["over"] > 0.0
	orb.rich = beams_on
	orb.fire = move_toward(orb.fire, 1.0 if sim.smashing() else 0.0, delta * 3.0)
	orb.links = _links
	ball.sync(Vector2(360, 0), Vector2(sim.side_v * 70.0, 0), delta)
	ball.magnet_ring.rotation = Vector3(0.3, 0.0, 0.0)   # лицом к камере, а не к небу
	ball.core.rotate_x(-sim.speed * delta / RunSim.R * 0.35)
	road_mat.set_shader_parameter("ball_pos", holder.position)
	road_mat.set_shader_parameter("ball_glow", Color(ball.light.light_color, 0.0 if real_lights else ball.light.light_energy * 0.22))
	road_mat.set_shader_parameter("blob", clampf(0.75 - sim.z * 0.3, 0.0, 0.75) if not shadows_on else 0.0)
	road_mat.set_shader_parameter("speed_k", clampf(sim.speed / 40.0, 0.0, 1.0))


## Есть ли препятствие в ближайших метрах на пути шара (для прозрачности щита).
func _danger_ahead() -> bool:
	for o in sim.director.obstacles:
		var ds := float(o["s"]) - sim.s
		if ds > 16.0:
			if sim.movers:
				continue
			return false
		if ds > 0.0 and not o.has("dead") and str(o["kind"]) not in RunSim.HARMLESS and absf(float(o.get("x", 0.0)) - sim.x) < 1.6:
			return true
	return false


func _place_camera(delta: float) -> void:
	var k := 1.0 - exp(-delta * 9.0) if delta > 0.0 else 1.0
	_cam_x = lerpf(_cam_x, sim.x, k)
	_cam_z = lerpf(_cam_z, sim.z + sim.path.surface(sim.s, sim.x), 1.0 - exp(-delta * 6.0) if delta > 0.0 else 1.0)
	var p := sim.path
	var fast := clampf((sim.speed - RunDirector.V0) / 30.0, 0.0, 1.0)
	# на скорости камера ближе и ниже, в событиях-тоннелях ещё ближе: стены проносятся рядом
	var tunnel := energy if _event_kind in [0, 3, 4, RunDirector.Ev.RHYTHM, RunDirector.Ev.RINGS, RunDirector.Ev.HIGHWAY, RunDirector.Ev.ARC] else energy * 0.4
	_near = 0.0 if reduce_motion else lerpf(_near, 0.75 * fast + (0.7 if sim.smashing() else 0.0) + 0.35 * tunnel, 1.0 - exp(-delta * 2.6))
	var back := p.frame(maxf(p.tail(), sim.s - 6.2 + _near), 0.45)
	var ahead := p.frame(sim.s + 9.5, 0.45)
	var near_f := p.frame(sim.s, 0.45)
	var eye := back.origin + back.basis.x * _cam_x * 0.72 + near_f.basis.z * (3.85 + _cam_z * 0.8)
	var look := ahead.origin + ahead.basis.x * _cam_x * 0.62 + ahead.basis.z * (_cam_z * 0.5 - 1.2)
	if reduce_motion:   # «Меньше движения»: камера просто едет за шаром
		shake = 0.0
		_kick_v = Vector3.ZERO
		_kick = Vector3.ZERO
		_fov_kick = 0.0
	shake = move_toward(shake, 0.0, delta * 2.2)
	if shake > 0.0:
		var a := shake * shake * 0.35
		eye += near_f.basis.x * a * sin(_t * 71.0) + near_f.basis.z * a * sin(_t * 57.0 + 1.0)
	# пружина толчков: приземление, удар, разгон
	var dt := minf(delta, 0.033)
	_kick_v += (-_kick * 150.0 - _kick_v * 13.0) * dt
	_kick += _kick_v * dt
	eye += near_f.basis * _kick
	look += near_f.basis * _kick * 0.35
	# наклон в повороте — по кривизне дороги впереди
	var a0 := p.ang[p._i(sim.s - 3.0) % RunPath.N].x
	var a1 := p.ang[p._i(sim.s + 11.0) % RunPath.N].x
	_lean = lerpf(_lean, clampf(wrapf(a1 - a0, -PI, PI) * 0.16, -0.09, 0.09), 1.0 - exp(-delta * 3.5))
	_roll = lerpf(_roll, clampf(sim.side_v * 0.004, -0.05, 0.05), 1.0 - exp(-delta * 8.0))
	var tilt := 0.0 if reduce_motion else clampf(_roll + _lean + 0.02 * tunnel * sin(_t * 1.1), -TILT_RUN, TILT_RUN)
	camera.transform = Transform3D(Basis.IDENTITY, eye).looking_at(look, near_f.basis.z.rotated(near_f.basis.y, tilt))
	_fov_kick = move_toward(_fov_kick, 0.0, delta * 14.0)
	_fov_speed = 0.0 if reduce_motion else lerpf(_fov_speed, 8.0 * fast + (7.0 if sim.smashing() else 0.0) + 4.0 * tunnel, 1.0 - exp(-delta * 3.0))
	camera.fov = base_fov + 3.0 - _fov_kick + _fov_speed
	var fade := clampf((sim.speed - 22.0) / 16.0, 0.0, 1.0) if sim.alive else 0.0
	_lines.color = Color(1, 1, 1, 0.34 * fade)
	_lines.visible = fade > 0.02


func _light_world(delta: float) -> void:
	var w := _blend()
	var a := _envs[w[0]]
	var b := _envs[w[1]]
	var t := smoothstep(0.0, 1.0, float(w[2]))
	env.ambient_light_color = (a["amb"] as Color).lerp(b["amb"], t)
	env.ambient_light_energy = lerpf(a["amb_e"], b["amb_e"], t)
	env.glow_intensity = lerpf(a["glow"], b["glow"], t) * (1.0 if high_quality else 0.7)
	env.glow_hdr_threshold = lerpf(a["thr"], b["thr"], t)
	env.adjustment_saturation = lerpf(a["sat"], b["sat"], t)
	light.light_color = (a["light"] as Color).lerp(b["light"], t)
	light.light_energy = lerpf(a["light_e"], b["light_e"], t)
	var haze: Color = (a["haze"] as Color).lerp(b["haze"], t)
	# редкое событие зажигает весь мир своим светом; у завода он ещё и мерцает
	var ev: Dictionary = EVENT_LIGHT[_event_kind]
	var evc := Color(ev["c"])
	var ek := energy * (0.85 + 0.15 * sin(_t * (13.0 if _event_kind == 4 else 4.0)))
	env.ambient_light_color = env.ambient_light_color.lerp(evc, 0.35 * ek)
	env.glow_intensity *= lerpf(1.0, float(ev["glow"]), ek)
	haze = haze.lerp(Color(evc.r, evc.g, evc.b) * (0.35 if _event_look != 2 else 0.9), 0.55 * ek)
	# «Затмение»: гаснут небо, дома и дальний план; опасности и монеты остаются яркими
	_dark = move_toward(_dark, 1.0 if _event_kind == RunDirector.Ev.ECLIPSE and energy > 0.02 and not sim.event_now().is_empty() else 0.0, delta * 0.9)
	env.ambient_light_energy *= lerpf(1.0, 0.35, _dark)
	light.light_energy *= lerpf(1.0, 0.4, _dark)
	haze = haze.lerp(Color(0.02, 0.015, 0.05), _dark * 0.9)
	var beam: Color = Color(RunLife.BEAM_C[w[0]]).lerp(Color(RunLife.BEAM_C[w[1]]), t).lerp(evc, 0.6 * ek)
	_pulse_s += delta * (sim.speed + 70.0)
	if not _door.is_empty() and _door["passed"]:   # волна света идёт вместе с появлением мира
		_pulse_s = _front
	if sim.pole != _flip_pole:
		_flip_s = sim.s if _flip_pole >= 0 and not Stage3D.reduce_motion else -100.0
		_flip_pole = sim.pole
	_flip_s += delta * (sim.speed + 34.0)
	if _flip_s - sim.s > 70.0:
		_flip_s = -100.0
	for q: ShaderMaterial in [road_mat, RunProps.material()]:
		q.set_shader_parameter("sheen", beam)
		q.set_shader_parameter("energy", ek)
	RunProps.material().set_shader_parameter("run", fmod(sim.s, 1000.0 * TAU))
	road_mat.set_shader_parameter("event_kind", _event_look)
	road_mat.set_shader_parameter("event_c", evc)
	road_mat.set_shader_parameter("pulse_s", _pulse_s)
	road_mat.set_shader_parameter("pulse_c", beam.lerp(Color.WHITE, 0.25))
	RunProps.glass().set_shader_parameter("clock", _t)
	RunProps.material().set_shader_parameter("haze", Color(haze, 0.7))
	var e := sim.path.ang[sim.path._i(sim.s) % RunPath.N]
	light.basis = Basis(Vector3(0, 0, 1), -e.x) * _light_base
	for m in _decor_mats:
		m.set_shader_parameter("path_tex", sim.path.tex)
		m.set_shader_parameter("ball_s", sim.s)
		m.set_shader_parameter("clock", _t)
		m.set_shader_parameter("charge", ball.light.light_color)
		m.set_shader_parameter("haze", Color(haze, 0.85))
		m.set_shader_parameter("energy", ek)
		m.set_shader_parameter("glow_tint", Color.WHITE.lerp(evc, ek) * lerpf(1.0, 0.18, _dark))
		m.set_shader_parameter("warp", ek if _event_kind in [1, RunDirector.Ev.RIFT, RunDirector.Ev.BRIDGE] else 0.0)
		m.set_shader_parameter("pulse_s", _pulse_s)
		m.set_shader_parameter("flip_s", _flip_s)
	sky.show_worlds(w[0], w[1], t, wrapf(e.x, -PI, PI), e.y, delta, Color.WHITE.lerp(ev["sky"], ek),
			_pane.visible)
	var now := _world_at_ball()
	if now != _world_now:
		_late_drop(now)
		_world_now = now
		env.sky = _envs[now]["sky"]
		theme = themes[now]


## Авто-качество меряет кадры только во время бега.
func _watch_perf() -> void:
	if sim == null or not sim.alive or sim.time < 1.0 or get_tree().paused:
		_perf_last_us = 0
		return
	_measure_frame()
