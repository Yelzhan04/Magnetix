class_name VfxPool
extends Node3D
## Пул одноразовых 3D-эффектов (MAGNETIXX 2.0).
## Раньше каждая монета создавала новый CPUParticles3D со своими Curve и Gradient, таймер
## и потом удаляла узел — десятки выделений памяти в секунду на цепочке монет (в браузере
## это заметно). Теперь узлы переиспользуются, а общие ресурсы созданы один раз.
## Лимит одновременно живых эффектов зависит от ступени качества: при переполнении
## вытесняется самый старый (новый эффект — тот, на который игрок смотрит).

const CAP_BY_FX := [[0.9, 28], [0.6, 18], [0.0, 12]]   # [доля частиц ступени ≥, лимит]

static var _curve: Curve
static var _ramp: Gradient
static var _mats := {}

var _free := {}            # ключ → Array[CPUParticles3D]
var _free_shock: Array[MeshInstance3D] = []
var _active: Array[Dictionary] = []   # {node, until, key}
var _t := 0.0
## Для QA: сколько узлов создано и сколько раз взято из пула.
var created := 0
var reused := 0


static func fade_curve() -> Curve:
	if _curve == null:
		_curve = Curve.new()
		_curve.add_point(Vector2(0, 1))
		_curve.add_point(Vector2(1, 0))
	return _curve


static func fade_ramp() -> Gradient:
	if _ramp == null:
		_ramp = Gradient.new()
		_ramp.set_color(0, Color(1, 1, 1, 1))
		_ramp.set_color(1, Color(1, 1, 1, 0))
	return _ramp


static func shard_mat(c: Color) -> StandardMaterial3D:
	var key := "s" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.vertex_color_use_as_albedo = true
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.2
		m.metallic = 0.5
		m.roughness = 0.3
		_mats[key] = m
	return _mats[key]


static func confetti_mat(c: Color) -> StandardMaterial3D:
	var key := "c" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.8
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


func _cap() -> int:
	var fx := Stage3D.current.fx_mult if Stage3D.current else 1.0
	for row in CAP_BY_FX:
		if fx >= float(row[0]):
			return int(row[1])
	return 12


func take_particles(key: String, life: float) -> CPUParticles3D:
	_evict_if_full()
	var list: Array = _free.get(key, [])
	var p: CPUParticles3D
	if list.is_empty():
		p = CPUParticles3D.new()
		add_child(p)
		created += 1
	else:
		p = list.pop_back()
		reused += 1
	_active.append({"node": p, "until": _t + life, "key": key})
	return p


func take_shock(life: float) -> MeshInstance3D:
	_evict_if_full()
	var m: MeshInstance3D
	if _free_shock.is_empty():
		m = MeshInstance3D.new()
		add_child(m)
		created += 1
	else:
		m = _free_shock.pop_back()
		reused += 1
	_active.append({"node": m, "until": _t + life, "key": "@shock"})
	return m


## Плоская фигура косметического эффекта (FxRecipe): свой материал у каждого узла пула.
func take_figure(life: float) -> MeshInstance3D:
	_evict_if_full()
	var m: MeshInstance3D
	var list: Array = _free.get("@figure", [])
	if list.is_empty():
		m = MeshInstance3D.new()
		m.material_override = FxShapes.new_mat()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		created += 1
	else:
		m = list.pop_back()
		reused += 1
	_active.append({"node": m, "until": _t + life, "key": "@figure"})
	return m


func active_count() -> int:
	return _active.size()


func _evict_if_full() -> void:
	while _active.size() >= _cap():
		_release(_active.pop_front())


func _release(e: Dictionary) -> void:
	var n: Node3D = e["node"]
	if not is_instance_valid(n):
		return
	n.visible = false
	if n is CPUParticles3D:
		(n as CPUParticles3D).emitting = false
		var list: Array = _free.get(e["key"], [])
		list.append(n)
		_free[e["key"]] = list
	else:
		# Ударная волна: остановить её анимацию, если ещё идёт
		var tw: Variant = n.get_meta("tw", null)
		if tw is Tween and (tw as Tween).is_valid():
			(tw as Tween).kill()
		if e["key"] == "@figure":
			var figs: Array = _free.get("@figure", [])
			figs.append(n)
			_free["@figure"] = figs
		else:
			_free_shock.append(n as MeshInstance3D)


func _process(delta: float) -> void:
	_t += delta
	if _active.is_empty():
		return
	var i := 0
	while i < _active.size():
		if float(_active[i]["until"]) <= _t:
			_release(_active[i])
			_active.remove_at(i)
		else:
			i += 1
