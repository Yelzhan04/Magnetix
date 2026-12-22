class_name RotatingLaser
extends Obstacle
## A) Вращающийся лазер. Цикл: выключен → предупреждение (тонкий мигающий луч, писк) →
## включён (луч жжёт, вращение ускоряется). Излучатель крутится всегда, а в паузе остаются бледный след луча
## и круг его размаха на полу — видно, где и куда он пойдёт.
## JSON: {"type":"laser","pos":[x,d],"length":300,"arms":2,"speed":50,"accel":40,"max_speed":160,
##        "off":1.0,"warn":0.9,"on":2.6,"angle":0,"dir":1}

var length := 300.0
var arms := 2
var speed := 50.0          # град/с в начале фазы «включён»
var accel := 40.0          # град/с² — ускорение вращения
var max_speed := 160.0
var off_t := 1.0
var warn_t := 0.9
var on_t := 2.6
var dir := 1.0
var beam_half := 7.0

var angle := 0.0           # радианы
var _state := 0
var _beam_mats: Array[ShaderMaterial] = []
var _beam_core: Array[MeshInstance3D] = []
var _emitter_mat: StandardMaterial3D
var _pivot: Node3D
var _tip_sparks: Array[CPUParticles3D] = []


func _init() -> void:
	reason = "laser"
	hint_kind = "laser"


func _configure(d: Dictionary) -> void:
	length = float(d.get("length", length))
	arms = clampi(int(d.get("arms", arms)), 1, 4)
	speed = float(d.get("speed", speed))
	accel = float(d.get("accel", accel))
	max_speed = float(d.get("max_speed", max_speed))
	off_t = float(d.get("off", off_t))
	warn_t = float(d.get("warn", warn_t))
	on_t = float(d.get("on", on_t))
	dir = signf(float(d.get("dir", 1.0)))
	angle = deg_to_rad(float(d.get("angle", 0.0)))


func reach() -> float:
	return length + 40.0


## Угловая скорость (рад/с) в момент tt: в фазе «включён» растёт с ускорением.
func _omega(tt: float) -> float:
	var period := off_t + warn_t + on_t
	var k := fposmod(tt, period)
	var w := speed * 0.4
	if k >= off_t + warn_t:
		w = minf(max_speed, speed + accel * (k - off_t - warn_t))
	return deg_to_rad(w) * dir


func _tick(dt: float) -> void:
	if stunned > 0.0:
		_set_state(0)
		return
	angle += _omega(t) * dt
	_set_state(Obstacle.cycle_state(t, off_t, warn_t, on_t))


func _set_state(s: int) -> void:
	if s == _state:
		return
	_state = s
	if is_near_player(900.0):
		if s == 1:
			AudioManager.play("laser_warn", -8.0)
		elif s == 2:
			AudioManager.play("laser_on", -6.0)


func _segments(a: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var c := global_position
	for i in arms:
		var aa := a + TAU * i / arms
		out.append(PackedVector2Array([c, c + Vector2(cos(aa), sin(aa)) * length]))
	return out


func _dist_beam(p: Vector2, a: float) -> float:
	var best := INF
	for s in _segments(a):
		best = minf(best, Obstacle.seg_dist(p, s[0], s[1]))
	return best


func clearance(p: Vector2, r: float) -> float:
	if _state != 2 or stunned > 0.0:
		return INF
	return _dist_beam(p, angle) - r - beam_half


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt:
		return false
	var tt := t + dt * speed_scale
	if Obstacle.cycle_state(tt, off_t, warn_t, on_t) != 2:
		return false
	var a := angle + _omega(tt) * dt * speed_scale
	return _dist_beam(p, a) - r - beam_half < 14.0


func on_pulse(_origin: Vector2) -> void:
	stunned = 2.5


func _build_view(root: Node3D) -> void:
	var th := theme
	var hc := th.c_hazard if th.kind != "toon" else Clarity.hot("toon")
	var base := th.mi(th.cyl_mesh(0.22, 0.28, 0.3, 20), th.mat_metal(Color(0.62, 0.65, 0.74), 0.3), Vector3(0, 0, Theme3D.FLOOR_Z + 0.15), root)
	base.rotation.x = PI * 0.5
	Clarity.rim(base, th.kind)
	var sweep := th.mi(th.quad_mesh(Vector2.ONE * length * 2.08 * Theme3D.U), th.new_glow(hc, 6, 0.55), Vector3(0, 0, Theme3D.FLOOR_Z + 0.012), root)
	sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_pivot = Node3D.new()
	_pivot.position.z = 0.0
	root.add_child(_pivot)
	_emitter_mat = th.new_neon(hc, 2.0)
	th.mi(th.sphere_mesh(0.16, 16), _emitter_mat, Vector3.ZERO, _pivot)
	var L := length * Theme3D.U
	for i in arms:
		var arm := Node3D.new()
		arm.rotation.z = -TAU * i / arms
		_pivot.add_child(arm)
		var core := th.mi(th.box_mesh(Vector3(L, 0.05, 0.05)), th.mat_neon(hc.lightened(0.5), 4.0), Vector3(L * 0.5, 0, 0), arm)
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam_core.append(core)
		var gm := th.new_glow(hc, 5, 1.0)
		gm.set_shader_parameter("freq", 3.0)
		gm.set_shader_parameter("speed", 3.0)
		var glow := th.mi(th.quad_mesh(Vector2(L, 0.36)), gm, Vector3(L * 0.5, 0, 0.0), arm)
		glow.rotation.z = 0.0
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_beam_mats.append(gm)
		var sp := CPUParticles3D.new()
		sp.amount = 14
		sp.lifetime = 0.35
		sp.mesh = th.quad_mesh(Vector2(0.06, 0.06))
		sp.material_override = th.mat_particle()
		sp.spread = 180.0
		sp.initial_velocity_min = 0.5
		sp.initial_velocity_max = 1.5
		sp.gravity = Vector3.ZERO
		sp.color = hc.lightened(0.4)
		sp.position = Vector3(L, 0, 0)
		sp.emitting = false
		arm.add_child(sp)
		_tip_sparks.append(sp)
	# Свет на пол под лучом
	var light := OmniLight3D.new()
	light.light_color = hc
	light.omni_range = L * 1.2
	light.light_energy = 0.0
	light.position = Vector3(0, 0, 0.6)
	light.name = "Light"
	light.visible = Stage3D.current == null or Stage3D.current.real_lights
	root.add_child(light)


func _update_view(_delta: float) -> void:
	_pivot.rotation.z = -angle
	var blink := 0.5 + 0.5 * sin(t * 40.0)
	var s := _state if stunned <= 0.0 else 0
	for i in _beam_mats.size():
		var on := s == 2
		_beam_core[i].visible = on
		_beam_core[i].scale = Vector3(1, 1, 1)
		var k := 1.6 if on else (0.45 + 0.75 * blink if s == 1 else 0.32)
		_beam_mats[i].set_shader_parameter("strength", k)
		_tip_sparks[i].emitting = on
	_emitter_mat.emission_energy_multiplier = 3.5 if s == 2 else (1.0 + 2.0 * blink if s == 1 else 1.2)
	(view.get_node("Light") as OmniLight3D).light_energy = 1.6 if s == 2 else (0.5 * blink if s == 1 else 0.0)
