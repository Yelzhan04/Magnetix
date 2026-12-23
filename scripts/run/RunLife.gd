class_name RunLife
extends Node3D
## INFINITE RUN: жизнь вокруг дороги — летающий транспорт, прожекторы, рекламные экраны с названием
## игры, разводные мосты и декорации редких событий. Только картинка: ни на что не влияет.
## Всё берётся из запаса RunStage и переставляется вперёд, как остальная трасса.

const CARS := 12
const BEAMS := 8
const BOARD_STEP := 42.0
const BRIDGE_STEP := 176.0
const GATE_STEP := 420.0
const SET_STEP := 18.0
## У каких событий вдоль дороги стоят декорации: у бури, поезда и других они закрыли бы опасность.
const SETS := [0, 1, 2, 3, 4, RunDirector.Ev.RHYTHM, RunDirector.Ev.TREASURE, RunDirector.Ev.CLOCK,
	RunDirector.Ev.HIGHWAY, RunDirector.Ev.ARC]
const FAR := 102.0
const BEHIND := 14.0

## Экраны: буквы, фон, второй цвет — в красках мира.
const SCREENS := [["33ddff", "050b22", "ff3d92"], ["e3f6ff", "140a34", "ff62ee"], ["fff066", "ff3d5a", "35b6ff"],
		["ffd27a", "120c08", "ff8a4a"], ["ffb520", "14161c", "ff5a2a"]]
const BEAM_C := ["2f7dff", "a35cff", "fff0a0", "ffb347", "ff8a2a"]

var stage: RunStage
var screens: Array[ShaderMaterial] = []

var _car_mm: Array[MultiMeshInstance3D] = []
var _cars: Array[Dictionary] = []
var _beams: MultiMeshInstance3D
var _live: Array[Dictionary] = []
var _next_board := 60.0
var _next_bridge := 130.0
var _next_gate := 34.0
var _next_set := 0.0
var _rng := RandomNumberGenerator.new()


func setup(st: RunStage) -> void:
	stage = st
	var signs := preload("res://art/run/run_signs.png")
	for i in RunStage.KINDS.size():
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/run_screen.gdshader")
		m.set_shader_parameter("signs", signs)
		m.set_shader_parameter("ink", Color(SCREENS[i][0]))
		m.set_shader_parameter("back", Color(SCREENS[i][1]))
		m.set_shader_parameter("hot", Color(SCREENS[i][2]))
		m.set_shader_parameter("style", i)
		screens.append(m)
		var c := _multi(RunProps.mesh(RunStage.KINDS[i], "car"), CARS, false)
		c.material_override = RunProps.material()
		_car_mm.append(c)
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	_beams = _multi(q, BEAMS, true)
	var bm := ShaderMaterial.new()
	bm.shader = preload("res://shaders/run_beam.gdshader")
	_beams.material_override = bm


func _multi(mesh: Mesh, count: int, colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	add_child(m)
	return m


func reset() -> void:
	for e in _live:
		stage._give(e["key"], e["node"])
	_live.clear()
	var s := stage.sim.s
	_rng.seed = 7
	_next_board = s + 26.0
	_next_bridge = s + 118.0
	_next_gate = s + 44.0
	_next_set = 0.0
	_cars.clear()
	for i in CARS:
		var c := {"s": s + _rng.randf_range(10.0, FAR)}
		_new_car(c, i)
		_cars.append(c)


func _new_car(c: Dictionary, i: int) -> void:
	c["side"] = -1.0 if i % 2 else 1.0
	c["v"] = _rng.randf_range(9.0, 20.0) * (-1.0 if i % 3 else 1.0)   # встречные и попутные
	c["x"] = _rng.randf_range(3.6, 9.5)
	c["z"] = _rng.randf_range(4.6, 10.5)
	c["ph"] = _rng.randf() * TAU


## Узел щита: рамка с мачтой и живой экран.
func board_node(world: int, over: bool) -> Node3D:
	var root := Node3D.new()
	var kind: String = RunStage.KINDS[world]
	RunProps._part(root, kind, "board_gate" if over else "board_mast").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var q := MeshInstance3D.new()
	q.name = "Screen"
	q.mesh = _screen_mesh(over)
	q.material_override = screens[world]
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(q)
	return root


static var _quads := {}


static func _screen_mesh(over: bool) -> ArrayMesh:
	if not _quads.has(over):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var h := Vector2(2.75, 0.8)
		for p in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1)]:
			st.set_uv(Vector2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5))
			st.set_uv2(Vector2(0.0 if over else 0.5, 0))
			st.set_normal(Vector3(0, -1, 0))
			st.add_vertex(Vector3(p.x * h.x, -0.12, p.y * h.y))
		_quads[over] = st.commit()
	return _quads[over]


func update(delta: float) -> void:
	var sim := stage.sim
	for m in screens:
		m.set_shader_parameter("clock", stage._t)
		m.set_shader_parameter("energy", stage.energy)
	_spawn(minf(sim.s + FAR, sim.path.length() - 1.0))
	var i := _live.size() - 1
	while i >= 0:
		var e := _live[i]
		if float(e["s"]) - sim.s < -BEHIND:
			stage._give(e["key"], e["node"])
			_live[i] = _live[-1]
			_live.pop_back()
		else:
			_pose(e)
		i -= 1
	_place_cars(delta)
	_place_beams()


func _spawn(edge: float) -> void:
	var sim := stage.sim
	while _next_board < edge:
		var side := -1.0 if int(_next_board / BOARD_STEP) % 2 == 0 else 1.0
		_add("board", _next_board, side)
		_next_board += BOARD_STEP
	while _next_gate < edge:
		_add("sign", _next_gate, 0.0)
		_next_gate += GATE_STEP
	while _next_bridge < edge:
		_add("bridge", _next_bridge, 0.0)
		_next_bridge += BRIDGE_STEP
	for ev in sim.director.events:
		if not int(ev["kind"]) in SETS:
			continue
		var a := float(ev["a"]) + 12.0
		_next_set = maxf(_next_set, a)
		while _next_set < minf(edge, float(ev["b"]) - 4.0):
			_add("set", _next_set, 0.0, int(ev["world"]))
			_next_set += SET_STEP


func _add(type: String, s: float, side: float, world: int = -1) -> void:
	if type != "set" and (stage.bare_at(s, 26.0) or stage.event_at(s)):
		return
	var w := stage.sim.path.world(s)
	if world < 0:
		world = w[1] if float(w[2]) > 0.5 else w[0]
	var key := "%s_%d" % [type, world]
	var node := stage._take(key, make.bind(type, world))
	_live.append({"key": key, "node": node, "s": s, "side": side, "type": type, "an": node.get_meta("anims", [])})


func make(type: String, world: int) -> Node3D:
	if type in ["board", "sign"]:
		return board_node(world, type == "sign")
	return RunProps.make(RunStage.KINDS[world], type, 0)


func _pose(e: Dictionary) -> void:
	var path := stage.sim.path
	var s: float = e["s"]
	var ds := s - stage.sim.s
	var f := path.frame(s, 0.0 if e["type"] != "set" else 1.0)
	var wide := path.half_width(s) + path.gap_at(s)
	var node: Node3D = e["node"]
	f.origin.z += RunStage.rise(ds)
	match e["type"]:
		"board":
			var yaw := atan2(f.basis.y.x, f.basis.y.y)
			f.basis = RunPath.axes(yaw + 0.22 * float(e["side"]), 0.0, 0.0)
			f.origin += f.basis.x * float(e["side"]) * (wide + 3.6) + Vector3(0, 0, 6.2)
			f.basis = f.basis.scaled_local(Vector3.ONE * 1.25)
		"sign":
			f.basis = RunPath.axes(atan2(f.basis.y.x, f.basis.y.y), 0.0, 0.0)
			f.origin.z += 7.4
			f.basis = f.basis.scaled_local(Vector3(maxf(1.0, (wide + 0.9) / 4.6), 1, 1))
		"bridge":
			f.basis = RunPath.axes(atan2(f.basis.y.x, f.basis.y.y), 0.0, 0.0)
			f.origin.z += 9.6
		"set":
			var k := maxf(1.0, (wide + 1.6) / 6.0) * smoothstep(FAR, FAR - 22.0, ds)
			f.basis = f.basis.scaled_local(Vector3.ONE * maxf(0.05, k))
	var up := stage.grown(s)
	node.visible = up > 0.0
	if up < 1.0:
		f.basis = f.basis.scaled_local(Vector3.ONE * maxf(0.01, up))
	node.transform = f
	stage.animate(e["an"], s, ds)


## Летающий транспорт: ряды навстречу и по пути, над домами. Над развилкой и у спирали его нет.
func _place_cars(delta: float) -> void:
	var sim := stage.sim
	var n := [0, 0, 0, 0, 0]
	var path := sim.path
	for i in _cars.size():
		var c := _cars[i]
		c["s"] = float(c["s"]) + float(c["v"]) * delta * (1.0 + stage.energy)
		var ds := float(c["s"]) - sim.s
		if ds < -10.0 or ds > FAR + 30.0:
			c["s"] = sim.s + FAR - 2.0 - _rng.randf() * 8.0 if ds < 0.0 else sim.s + 20.0 + _rng.randf() * 60.0
			_new_car(c, i)
			ds = float(c["s"]) - sim.s
			c["age"] = 0.0
		c["age"] = float(c.get("age", 1.0)) + delta
		if ds > FAR or float(c["s"]) > path.length() - 1.0 or stage.bare_at(float(c["s"]), 20.0):
			continue
		var f := path.frame(float(c["s"]), 0.0)
		var side: float = c["side"]
		var yaw := atan2(f.basis.y.x, f.basis.y.y)
		var back: bool = float(c["v"]) > 0.0
		var sway := sin(stage._t * 1.7 + float(c["ph"]))
		var b := RunPath.axes(yaw + (PI if back else 0.0), 0.0, 0.12 * sway)
		var at := f.origin + f.basis.x * side * (path.half_width(float(c["s"])) + path.gap_at(float(c["s"])) + float(c["x"]) + 0.3 * sway)
		at.z += float(c["z"]) + 0.25 * sin(stage._t * 2.3 + float(c["ph"])) + RunStage.rise(ds) * 0.3
		var w := path.world(float(c["s"]))
		var world: int = w[1] if float(w[2]) > 0.5 else w[0]
		var k := smoothstep(FAR, FAR - 24.0, ds) * minf(1.0, float(c["age"]) * 1.6) * 0.92 * stage.grown(float(c["s"]))
		_car_mm[world].multimesh.set_instance_transform(n[world], Transform3D(b.scaled(Vector3.ONE * maxf(0.02, k)), at))
		n[world] += 1
	for w in n.size():
		_car_mm[w].multimesh.visible_instance_count = n[w]
		_car_mm[w].visible = n[w] > 0


## Лучи прожекторов качаются над кварталами. На низком качестве их нет.
func _place_beams() -> void:
	var on := stage.beams_on
	_beams.visible = on
	if not on:
		return
	var sim := stage.sim
	var mm := _beams.multimesh
	var n := 0
	var first := int(sim.s / 26.0) + 1
	for i in BEAMS:
		var s := (first + i / 2) * 26.0
		var ds := s - sim.s
		if ds > FAR or s > sim.path.length() - 1.0 or stage.bare_at(s, 20.0):
			continue
		var side := -1.0 if i % 2 else 1.0
		var f := sim.path.frame(s, 0.0)
		var a := side * (0.18 + 0.3 * sin(stage._t * 0.55 + s * 0.37 + side))
		var up := Vector3(0, 0, cos(a)) + f.basis.x * sin(a)
		var right := f.basis.x * cos(a) - Vector3(0, 0, sin(a))
		var at := f.origin + f.basis.x * side * (sim.path.half_width(s) + sim.path.gap_at(s) + 7.0) + Vector3(0, 0, RunStage.rise(ds) - 1.0)
		var tall := 30.0
		mm.set_instance_transform(n, Transform3D(Basis(right * 3.4, up * tall, f.basis.y), at + up * tall * 0.5))
		var w := sim.path.world(s)
		var c := Color(BEAM_C[w[1] if float(w[2]) > 0.5 else w[0]])
		mm.set_instance_color(n, c * (0.30 + 0.35 * stage.energy) * stage.grown(s))
		n += 1
	mm.visible_instance_count = n


func shift(_by: Vector3) -> void:
	pass   # всё стоит по пути s и само встаёт на место в этом же кадре
