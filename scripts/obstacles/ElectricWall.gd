class_name ElectricWall
extends Obstacle
## B) Электрическая стена: разряд между двумя пилонами периодически включается.
## Перед включением дуга мигает и трещит. Касание включённой дуги — минус 1 HP.
## JSON: {"type":"electric","pos":[x,d],"width":640,"angle":0,"off":1.3,"warn":0.6,"on":1.4}

var width := 640.0
var ang := 0.0
var off_t := 1.3
var warn_t := 0.6
var on_t := 1.4
var half_thick := 10.0

var _state := 0
var _arc_mesh := ImmediateMesh.new()
var _arc_mat: StandardMaterial3D
var _glow_mat: ShaderMaterial
var _cap_mats: Array[StandardMaterial3D] = []
var _arc_timer := 0.0


func _init() -> void:
	reason = "electric"
	hint_kind = "electric"


func _configure(d: Dictionary) -> void:
	width = float(d.get("width", width))
	ang = deg_to_rad(float(d.get("angle", 0.0)))
	off_t = float(d.get("off", off_t))
	warn_t = float(d.get("warn", warn_t))
	on_t = float(d.get("on", on_t))


func reach() -> float:
	return absf(sin(ang)) * width * 0.5 + 40.0


func _ends() -> PackedVector2Array:
	var h := Vector2(cos(ang), sin(ang)) * width * 0.5
	return PackedVector2Array([global_position - h, global_position + h])


func _tick(_dt: float) -> void:
	var s := Obstacle.cycle_state(t, off_t, warn_t, on_t) if stunned <= 0.0 else 0
	if s != _state:
		_state = s
		if is_near_player(800.0):
			if s == 1:
				AudioManager.play("warn_electric", -9.0)
			elif s == 2:
				AudioManager.play("zap", -6.0)


func clearance(p: Vector2, r: float) -> float:
	if _state != 2:
		return INF
	var e := _ends()
	return Obstacle.seg_dist(p, e[0], e[1]) - r - half_thick


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt:
		return false
	if Obstacle.cycle_state(t + dt * speed_scale, off_t, warn_t, on_t) != 2:
		return false
	var e := _ends()
	return Obstacle.seg_dist(p, e[0], e[1]) - r - half_thick < 16.0


func _build_view(root: Node3D) -> void:
	var th := theme
	var c := Clarity.hot("neon")   # как у электропанелей: ток оранжевый, голубым светится только стена N
	var W := width * Theme3D.U
	var holder := Node3D.new()
	holder.rotation.z = -ang
	holder.name = "Holder"
	root.add_child(holder)
	for sx in [-1.0, 1.0]:
		var base := th.mi(th.cyl_mesh(0.12, 0.16, 0.9, 14), th.mat_metal(Color(0.28, 0.3, 0.36), 0.3), Vector3(sx * W * 0.5, 0, Theme3D.FLOOR_Z + 0.45), holder)
		base.rotation.x = PI * 0.5
		var cm := th.new_neon(c, 1.0)
		_cap_mats.append(cm)
		th.mi(th.sphere_mesh(0.14, 14), cm, Vector3(sx * W * 0.5, 0, Theme3D.FLOOR_Z + 0.95), holder)
		for k in 3:
			var ring := th.mi(th.torus_mesh(0.13, 0.17, 18), cm, Vector3(sx * W * 0.5, 0, Theme3D.FLOOR_Z + 0.25 + k * 0.22), holder)
			ring.rotation.x = PI * 0.5
	_arc_mat = StandardMaterial3D.new()
	_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_mat.albedo_color = c.lightened(0.6)
	_arc_mat.vertex_color_use_as_albedo = true
	_arc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var arc := MeshInstance3D.new()
	arc.mesh = _arc_mesh
	arc.material_override = _arc_mat
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(arc)
	_glow_mat = th.new_glow(c, 4, 0.0)
	var g := th.mi(th.quad_mesh(Vector2(W, 0.5)), _glow_mat, Vector3(0, 0, 0.05), holder)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_mat.set_shader_parameter("edge", 0.0)
	# Линия-предупреждение на полу
	var warn := th.mi(th.quad_mesh(Vector2(W, 0.12)), th.new_glow(c, 0, 0.55), Vector3(0, 0, Theme3D.FLOOR_Z + 0.01), holder)
	warn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(delta: float) -> void:
	var blink := fmod(t, 0.16) < 0.08
	var active := _state == 2
	var warn := _state == 1
	for m in _cap_mats:
		m.emission_energy_multiplier = 3.5 if active else (2.5 if warn and blink else 1.3)
	_glow_mat.set_shader_parameter("strength", 1.3 if active else (0.25 if warn and blink else 0.0))
	_arc_timer -= delta
	if _arc_timer > 0.0:
		return
	_arc_timer = 0.05
	_arc_mesh.clear_surfaces()
	if not active and not (warn and blink):
		return
	var W := width * Theme3D.U
	var strands := 3 if active else 1
	for s in strands:
		var seg := 22
		_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _arc_mat)
		var amp := 0.12 if active else 0.05
		for i in seg + 1:
			var k := float(i) / seg
			var x := -W * 0.5 + W * k
			var env := sin(k * PI)
			var y := randf_range(-amp, amp) * env
			var z := 0.1 + s * 0.12 + randf_range(-amp, amp) * env
			var col := Color(1, 1, 1, 1)
			_arc_mesh.surface_set_color(col)
			_arc_mesh.surface_add_vertex(Vector3(x, y - 0.03, z))
			_arc_mesh.surface_set_color(col)
			_arc_mesh.surface_add_vertex(Vector3(x, y + 0.03, z))
		_arc_mesh.surface_end()
