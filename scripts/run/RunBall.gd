class_name RunBall
extends BallView3D
## Магнитный шар INFINITE RUN: к виду из уровней добавлены два светящихся полюса, второе кольцо
## вокруг ядра, электрические дуги, двойной магнитный след, вмятины от ударов и свои эффекты
## бонусов. Скин игрока остаётся его скином: меняется только то, что вокруг ядра.

const SHIELD := Color("5ad7ff")
const PHASE := Color("c070ff")
const OVER := Color("29ffd1")
const ARCS := 3

var fire := 0.0                 # 0..1 — огонь ускорения
var double_on := false
var over_on := false
var links: Array[Vector3] = []  # куда бьют дуги магнита (места монет на сцене)
var near_danger := 0.0          # 0..1 — препятствие рядом: оболочка бледнеет и не прячет его
var rich := true                # полный набор дуг; на низком качестве — одна

var poles := MeshInstance3D.new()
var gyro := MeshInstance3D.new()
var shell := MeshInstance3D.new()
var flame := MeshInstance3D.new()
var arcs := MeshInstance3D.new()
var badge := MeshInstance3D.new()

var _poles_mat := ShaderMaterial.new()
var _shell_mat := ShaderMaterial.new()
var _flame_mat := ShaderMaterial.new()
var _arc_mesh := ImmediateMesh.new()
var _arc_mat := StandardMaterial3D.new()
var _arc_t := 0.0
var _arc_pts: Array[PackedVector3Array] = []
var _turn := 0.0
var _turn_to := 0.0
var _gain := 0.0
var _gain_c := Color.WHITE
var _dent := 0.0
var _dent_dir := Vector3.UP
var _shell_k := 0.0
var _side_k := 0.0


func setup(th: Theme3D, sk: Dictionary) -> void:
	super(th, sk)
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	poles.mesh = _poles_mesh()
	_poles_mat.shader = preload("res://shaders/run_poles.gdshader")
	_poles_mat.set_shader_parameter("north", th.c_n)
	_poles_mat.set_shader_parameter("south", th.c_s)
	poles.material_override = _poles_mat
	poles.cast_shadow = off
	body.add_child(poles)
	gyro.mesh = th.torus_mesh(R * 1.12, R * 1.18, 32)
	gyro.material_override = ring_mat
	gyro.cast_shadow = off
	body.add_child(gyro)
	shell.mesh = th.sphere_mesh(R * 1.75, 28)
	_shell_mat.shader = preload("res://shaders/run_shell.gdshader")
	shell.material_override = _shell_mat
	shell.cast_shadow = off
	shell.visible = false
	add_child(shell)
	flame.mesh = _flame_mesh()
	_flame_mat.shader = preload("res://shaders/run_flame.gdshader")
	flame.material_override = _flame_mat
	flame.cast_shadow = off
	flame.visible = false
	add_child(flame)
	_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_mat.vertex_color_use_as_albedo = true
	_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_arc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arc_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	arcs.mesh = _arc_mesh
	arcs.cast_shadow = off
	add_child(arcs)
	var tm := TextMesh.new()
	tm.text = "x2"
	tm.font = Theme3D._letter_font()
	tm.font_size = 40
	tm.pixel_size = 0.0062
	tm.depth = 0.05
	tm.curve_step = 1.0
	badge.mesh = tm
	badge.material_override = th.mat_neon(Color("ffe14d"), 1.0)
	badge.cast_shadow = off
	badge.visible = false
	add_child(badge)


## Два полюсных наконечника на оси X: стальная обойма и светящаяся шапка.
static func _poles_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# профиль вдоль оси: [от центра, радиус, материал]
	var prof := [[0.84, 0.0, 0.5], [0.84, 0.52, 0.5], [1.0, 0.5, 0.5], [1.04, 0.42, 0.0], [1.2, 0.36, 0.0], [1.3, 0.2, 0.0], [1.33, 0.0, 0.0]]
	var n := 14
	for sgn in [-1.0, 1.0]:
		for i in prof.size() - 1:
			var a: Array = prof[i]
			var b: Array = prof[i + 1]
			var tint: float = 0.5 if float(b[2]) == 0.5 else (0.0 if sgn < 0.0 else 1.0)
			for j in n:
				var u0 := TAU * j / n
				var u1 := TAU * (j + 1) / n
				var q := [_ringp(a, u0, sgn), _ringp(a, u1, sgn), _ringp(b, u1, sgn), _ringp(b, u0, sgn)]
				var nn: Vector3 = ((q[2] as Vector3) - q[0]).cross((q[3] as Vector3) - q[1]).normalized()
				if nn.dot((q[0] as Vector3) + q[2] - Vector3(sgn * R * 1.6, 0, 0)) < 0.0:
					nn = -nn
				var order := [0, 1, 2, 0, 2, 3] if sgn < 0.0 else [0, 2, 1, 0, 3, 2]
				for k in order:
					st.set_normal(nn)
					st.set_uv(Vector2(tint, 0))
					st.add_vertex(q[k])
	return st.commit()


static func _ringp(p: Array, u: float, sgn: float) -> Vector3:
	return Vector3(sgn * float(p[0]), cos(u) * float(p[1]), sin(u) * float(p[1])) * R


static func _flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var prof := [[0.7, 1.25], [-0.5, 1.62], [-2.4, 1.4], [-5.2, 0.85], [-8.4, 0.15]]
	for i in prof.size() - 1:
		for j in n:
			var q := []
			for c in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var u: float = TAU * float(c[1]) / n
				var p: Array = prof[c[0]]
				q.append([Vector3(cos(u) * p[1], p[0], sin(u) * p[1]) * R, Vector2(float(c[1]) / n, float(c[0]) / (prof.size() - 1))])
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
	return st.commit()


func restart() -> void:
	_alive = true
	ring.visible = true
	poles.visible = true
	sparks.emitting = true
	_trail_pts.clear()
	_trail_ts.clear()
	_dent = 0.0
	_gain = 0.0
	fire = 0.0
	_gold = 0.0
	speed_k = 0.0
	links.clear()
	shell.visible = false
	flame.visible = false
	badge.visible = false


# --- Кадр -------------------------------------------------------------------------------------------

func sync(pos2: Vector2, side_vel: Vector2, delta: float) -> void:
	super(pos2, side_vel, delta)
	shield.visible = false          # щит здесь рисует shell
	body.visible = _alive           # неуязвимость видна по оболочке, шар не пропадает
	_gain = move_toward(_gain, 0.0, delta * 4.0)
	_dent = move_toward(_dent, 0.0, delta * 2.6)
	# полюса: включённый смотрит вперёд; смена полюса — резкий оборот с отскоком
	_turn = lerpf(_turn, _turn_to, 1.0 - exp(-delta * 13.0))
	var south := 1.0 if pole == Magnetism.Pole.RED else 0.0
	_side_k = move_toward(_side_k, south, delta * 9.0)
	poles.rotation = Vector3(0.0, 0.12 * sin(_t * 2.0), _turn + 0.32 + 0.08 * sin(_t * 3.1) - clampf(_side.x / 900.0, -0.5, 0.5))
	poles.scale = Vector3.ONE * (1.0 + 0.22 * sin(_pulse * PI))
	_poles_mat.set_shader_parameter("side", _side_k)
	_poles_mat.set_shader_parameter("flash", _pulse)
	_poles_mat.set_shader_parameter("clock", _t)
	gyro.rotation = Vector3(_t * 2.6, 0.5 * sin(_t * 1.3), -_ring_spin * 0.7)
	if _gain > 0.0:
		body.scale *= 1.0 + 0.16 * sin(_gain * PI)
		ring_mat.albedo_color = ring_mat.albedo_color.lerp(_gain_c, _gain)
		core_mat.set_shader_parameter("flash", maxf(_flash, _gain * 0.5))
	_shells(delta)
	flame.visible = _alive and fire > 0.02
	if flame.visible:
		_flame_mat.set_shader_parameter("clock", _t)
		_flame_mat.set_shader_parameter("power", fire * (0.9 + 0.1 * sin(_t * 23.0)))
		_flame_mat.set_shader_parameter("cool", Color("ff3d0d") if not over_on else Color("00b890"))
		_flame_mat.set_shader_parameter("hot", Color("ffdc66") if not over_on else Color("c8fff0"))
	badge.visible = _alive and double_on
	if badge.visible:   # знак x2 облетает шар
		var a := _t * 2.6
		badge.position = Vector3(cos(a) * R * 2.2, sin(a) * R * 1.3, R * (1.2 + 0.2 * sin(_t * 4.0)))
		badge.rotation = Vector3(PI * 0.42, 0.0, 0.45 * sin(_t * 3.0))
		badge.scale = Vector3.ONE * (1.0 + 0.08 * sin(_t * 9.0))
	_draw_arcs(delta)


func _shells(delta: float) -> void:
	var kind := -1
	var c := SHIELD
	if over_on:
		kind = 2
		c = OVER
	elif phase_on:
		kind = 1
		c = PHASE
	elif _shield_on:
		kind = 0
	elif invulnerable:
		kind = 1
		c = Color("fff2b0")
	elif _dent > 0.0:
		kind = 0
		c = _col
	_shell_k = move_toward(_shell_k, 1.0 if kind >= 0 and _alive else 0.0, delta * 6.0)
	shell.visible = _shell_k > 0.01
	if not shell.visible:
		return
	if kind >= 0:
		_shell_mat.set_shader_parameter("kind", kind)
		_shell_mat.set_shader_parameter("col", c)
	shell.scale = Vector3.ONE * (0.72 + 0.28 * ease(_shell_k, 0.4))
	_shell_mat.set_shader_parameter("power", _shell_k * lerpf(1.0, 0.5, near_danger))
	_shell_mat.set_shader_parameter("clock", _t)
	_shell_mat.set_shader_parameter("hit", _dent)
	_shell_mat.set_shader_parameter("hit_dir", _dent_dir)


## Дуги: по шару между полюсами, а с магнитом — ещё и к монетам. Ломаная меняется 20 раз в секунду.
func _draw_arcs(delta: float) -> void:
	_arc_mesh.clear_surfaces()
	if not _alive:
		return
	_arc_t -= delta
	if _arc_t <= 0.0:
		_arc_t = 0.05
		_arc_pts.clear()
		var hot := _pulse > 0.05 or speed_boost or over_on
		var n := (ARCS if hot else 2) if rich else 1
		for i in n:
			if not hot and randf() < 0.35:
				continue
			_arc_pts.append(_surface_arc(1.36 if hot else 1.2))
		for i in mini(links.size(), 5 if rich else 2):
			_arc_pts.append(_bolt(Vector3(0, 0, 0), links[i], 0.16))
	if _arc_pts.is_empty():
		return
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _arc_mat)
	var eye := Vector3(0, -0.85, 0.52)
	for i in _arc_pts.size():
		var p := _arc_pts[i]
		var far := p[-1].length() > R * 3.0
		var c := Color("ffe27a") if far else _col.lerp(Color.WHITE, 0.55)
		var w := R * (0.10 if far else 0.055)
		for j in p.size() - 1:
			var side := (p[j + 1] - p[j]).cross(eye).normalized() * w * (1.0 - 0.6 * absf(2.0 * j / p.size() - 1.0))
			var a := Color(c, 0.9)
			for v in [p[j] - side, p[j] + side, p[j + 1] + side, p[j] - side, p[j + 1] + side, p[j + 1] - side]:
				_arc_mesh.surface_set_color(a)
				_arc_mesh.surface_add_vertex(v)
	_arc_mesh.surface_end()


func _surface_arc(k: float) -> PackedVector3Array:
	var a := Vector3(-1, 0, 0).rotated(Vector3(0, 0, 1), poles.rotation.z)
	var axis := a.cross(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(0.2, 1))).normalized()
	var from := randf_range(0.2, 1.2)
	var to := from + randf_range(0.9, 1.9)
	var out := PackedVector3Array()
	for i in 8:
		out.append(a.rotated(axis, lerpf(from, to, i / 7.0)) * R * (k + randf_range(-0.12, 0.12)))
	return out


func _bolt(a: Vector3, b: Vector3, mess: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 8:
		var u := i / 7.0
		var j := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * mess * sin(u * PI)
		out.append(a.lerp(b, u) + j)
	return out


## След — две нити, N и S, которые вьются вокруг общей ленты. На ускорении лента огненная.
func _trail_up() -> Vector3:
	return global_basis.z.normalized()


func _update_trail(_delta: float) -> void:
	if not (loadout.get("trail", {}) as Dictionary).is_empty():   # купленный след — вместо двойного
		super(_delta)
		return
	trail_mesh.clear_surfaces()
	if not _alive:
		_trail_pts.clear()
		_trail_ts.clear()
		return
	var dur := trail_duration * (1.5 if fire > 0.3 else 1.0) * _trail_len()
	_trail_pts.append(global_position)
	_trail_ts.append(_t)
	while _trail_ts.size() > 2 and _t - _trail_ts[0] > dur:
		_trail_pts.remove_at(0)
		_trail_ts.remove_at(0)
	var n := _trail_pts.size()
	if n < 3:
		return
	var up := global_basis.z.normalized()
	var soft := 0.42 if theme.kind not in ["toon", "plastic"] else 0.36
	var main := _col.lerp(Color("ff8a1f") if not over_on else OVER, fire)
	if _gold > 0.0:
		main = main.lerp(theme.c_gold, 0.85 * minf(1.0, _gold * 3.0))
	trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, trail_mat)
	var prev := []
	for i in n:
		var p := _trail_pts[i]
		var d := _trail_pts[mini(i + 1, n - 1)] - _trail_pts[maxi(i - 1, 0)]
		var side := d.cross(up).normalized() if d.length_squared() > 1e-6 else Vector3.RIGHT
		var k := float(i) / float(n - 1)
		var ph := _trail_ts[i] * 15.0
		var amp := R * 1.25 * (1.0 - 0.35 * k)
		var row := []
		var w := R * 1.15 * (0.12 + 0.88 * k)
		row.append([p - up * R * 0.6, side * w, Color(main.lightened(0.1), soft * k * k)])
		for s in 2:
			var o := sin(ph + PI * s)
			var c := (theme.c_n if s == 0 else theme.c_s).lerp(main, fire * 0.6)
			var on := 1.0 if (s == 1) == (pole == Magnetism.Pole.RED) else 0.55
			row.append([p + side * o * amp + up * cos(ph + PI * s) * R * 0.5, side * R * (0.10 + 0.14 * k), Color(c.lightened(0.25), 0.95 * k * on)])
		if i > 0:
			for q in row.size():
				var a: Array = prev[q]
				var b: Array = row[q]
				for v in [[a, -1.0], [a, 1.0], [b, 1.0], [a, -1.0], [b, 1.0], [b, -1.0]]:
					trail_mesh.surface_set_color(v[0][2])
					trail_mesh.surface_add_vertex(v[0][0] + v[0][1] * v[1])
		prev = row
	trail_mesh.surface_end()


# --- События ------------------------------------------------------------------------------------------

func on_switch(p: int) -> void:
	super(p)
	_turn_to += PI
	_flash = 0.8
	_arc_t = 0.0


## Подобрали монету, сферу или бонус: шар вздрагивает и вспыхивает цветом находки.
func gain(c: Color, k: float = 1.0) -> void:
	_gain = maxf(_gain, k)
	_gain_c = c


## Удар: ядро сплющивается, оболочка проминается с той стороны, куда ударило.
func impact(dir: Vector3, k: float) -> void:
	_squash = 0.55 * k
	_squash_dir = dir
	_dent = k
	_dent_dir = dir.normalized()


func _axis_scale(dir: Vector3, along: float, across: float) -> Basis:
	if absf(dir.z) > 0.9 * dir.length():   # удар сверху вниз: у базового шара такой оси нет
		return Basis.from_scale(Vector3(across, across, along))
	return super(dir, along, across)


func set_shield(on: bool) -> void:
	super(on)
	shield.visible = false


func revive() -> void:
	poles.visible = true
	shell.visible = true
	flame.visible = true
	badge.visible = true
	super()


func explode() -> void:
	super()
	poles.visible = false
	shell.visible = false
	flame.visible = false
	badge.visible = false
	_arc_mesh.clear_surfaces()
