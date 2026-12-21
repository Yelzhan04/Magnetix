class_name MagneticTrap
extends Obstacle
## E) Магнитная ловушка: катушка с шипованным сердечником. Включаясь, принудительно тянет шар
## к себе независимо от полярности (обычно рядом — шипы). Перед включением мигает.
## Сильная родная стена может удержать шар — поэтому переключаться рядом с ловушкой опасно.
## JSON: {"type":"trap","pos":[x,d],"range":320,"strength":7000,"off":1.6,"warn":0.6,"on":2.2}

var pull_range := 320.0
var strength := 7000.0
var off_t := 1.6
var warn_t := 0.6
var on_t := 2.2
var core_r := 30.0

var _state := 0
var _coil_mat: StandardMaterial3D
var _rings: Array[MeshInstance3D] = []
var _ring_mats: Array[ShaderMaterial] = []
var _flow: CPUParticles3D


func _init() -> void:
	reason = "Магнитная ловушка"
	hint_kind = "trap"


func _configure(d: Dictionary) -> void:
	pull_range = float(d.get("range", pull_range))
	strength = float(d.get("strength", strength))
	off_t = float(d.get("off", off_t))
	warn_t = float(d.get("warn", warn_t))
	on_t = float(d.get("on", on_t))


func reach() -> float:
	return pull_range + 40.0


func is_pulling() -> bool:
	return _state == 2 and stunned <= 0.0


func _tick(_dt: float) -> void:
	var s := Obstacle.cycle_state(t, off_t, warn_t, on_t) if stunned <= 0.0 else 0
	if s != _state:
		_state = s
		if s == 2 and is_near_player(700.0):
			AudioManager.play("magnet", -5.0, 0.7)
	if s != 2:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	var to := global_position - pl.global_position
	var d := to.length()
	if d < pull_range and d > 1.0:
		var k := 1.0 - d / pull_range
		pl.add_force(to / d * strength * sqrt(k))


func clearance(p: Vector2, r: float) -> float:
	return p.distance_to(global_position) - r - core_r


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	# Сердечник опасен всегда; во время притяжения считаем опасной ближнюю зону
	var pulling := Obstacle.cycle_state(t + dt * speed_scale, off_t, warn_t, on_t) == 2 and stunned <= dt
	var margin := 90.0 if pulling else 12.0
	return p.distance_to(global_position) - r - core_r < margin


func on_pulse(_origin: Vector2) -> void:
	stunned = 3.0


func _build_view(root: Node3D) -> void:
	var th := theme
	var c := th.c_special
	_coil_mat = th.new_neon(c, 1.0)
	var metal := th.mat_metal(Color(0.3, 0.3, 0.36), 0.3)
	th.mi(th.cyl_mesh(0.34, 0.38, 0.2, 24), metal, Vector3(0, 0, Theme3D.FLOOR_Z + 0.1), root).rotation.x = PI * 0.5
	for k in 3:
		var ring := th.mi(th.torus_mesh(0.22, 0.3, 24), _coil_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.28 + k * 0.17), root)
		ring.rotation.x = PI * 0.5
	th.mi(th.cyl_mesh(0.18, 0.18, 0.6, 16), metal, Vector3(0, 0, Theme3D.FLOOR_Z + 0.5), root).rotation.x = PI * 0.5
	# Шипы сердечника
	var spike := th.cyl_mesh(0.0, 0.05, 0.16, 8)
	var sm := th.mat_neon(th.c_hazard, 1.5)
	for i in 8:
		var a := TAU * i / 8.0
		var s := th.mi(spike, sm, Vector3(cos(a) * 0.24, sin(a) * 0.24, Theme3D.FLOOR_Z + 0.78), root)
		s.rotation.z = a - PI * 0.5
	# Кольца поля, бегущие к центру
	var R := pull_range * Theme3D.U
	for i in 3:
		var m := th.new_glow(c, 3, 0.0)
		m.set_shader_parameter("freq", 0.0)
		var q := th.mi(th.quad_mesh(Vector2(R * 2.0, R * 2.0)), m, Vector3(0, 0, Theme3D.FLOOR_Z + 0.02 + i * 0.01), root)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rings.append(q)
		_ring_mats.append(m)
	_flow = CPUParticles3D.new()
	_flow.amount = 40
	_flow.lifetime = 0.8
	_flow.mesh = th.quad_mesh(Vector2(0.07, 0.07))
	_flow.material_override = th.mat_particle()
	_flow.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_flow.emission_sphere_radius = R
	_flow.radial_accel_min = -14.0
	_flow.radial_accel_max = -9.0
	_flow.gravity = Vector3.ZERO
	_flow.initial_velocity_max = 0.1
	_flow.color = c.lightened(0.3)
	_flow.emitting = false
	_flow.position.z = 0.05
	root.add_child(_flow)


func _update_view(_delta: float) -> void:
	var on := _state == 2
	var warn := _state == 1
	var blink := fmod(t, 0.18) < 0.09
	_coil_mat.emission_energy_multiplier = 3.5 + sin(t * 20.0) if on else (2.5 if warn and blink else 0.6)
	_flow.emitting = on
	for i in _rings.size():
		var ph := fposmod(t * 0.9 + i / 3.0, 1.0)
		var s := 1.0 - ph
		_rings[i].scale = Vector3(s, s, 1)
		_ring_mats[i].set_shader_parameter("strength", (ph * 1.5) if on else (0.35 if warn and blink else 0.0))
