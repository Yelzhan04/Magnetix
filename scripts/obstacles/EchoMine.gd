class_name EchoMine
extends BallMod
## Эхо-мина (Neon City). Стоит в центре, вокруг неё круг радиуса radius. Мина спит, пока шар
## катится мимо спокойно. Сменил полюс внутри круга — мина слышит это и через FUSE с взрывается.
## Поэтому полюс меняют до круга или после него.
## JSON: {"type":"echo","pos":[360,d],"radius":350}

const FUSE := 0.4
const BLAST := 0.28

var radius := 350.0

var _boom_at := INF
var _exploded := false
var _was_pole := -1
var _ring_mat: ShaderMaterial
var _fill_mat: ShaderMaterial
var _core: StandardMaterial3D
var _body: Node3D


func _init() -> void:
	reason = "echo"
	hint_kind = "echo"


func _configure(d: Dictionary) -> void:
	radius = clampf(float(d.get("radius", radius)), 310.0, 420.0)


func reach() -> float:
	return radius + 40.0


func _hits(p: Vector2, tt: float, boom: float, r: float) -> bool:
	return tt >= boom and tt < boom + BLAST and p.distance_to(global_position) < radius + r


func clearance(p: Vector2, r: float) -> float:
	if t < _boom_at or t >= _boom_at + BLAST:
		return INF
	return p.distance_to(global_position) - r - radius


func danger_at(_p: Vector2, _dt: float, _r: float = 24.0) -> bool:
	return false


func sim_step(st: Dictionary, dt: float) -> void:
	if _boom_at != INF and t > _boom_at + BLAST:
		return
	var p: Vector2 = st["pos"]
	var used: Dictionary = st["used"]
	var tt := t + dt * speed_scale
	var last: int = used.get("echo_pole", ball_pole())
	var boom: float = used.get(self, _boom_at)
	if boom == INF and int(st["pole"]) != last and p.distance_to(global_position) < radius + 14.0:
		boom = tt + FUSE
		used[self] = boom
	if _hits(p, tt, boom, 34.0) or _hits(p, tt + 0.05, boom, 34.0):
		st["hit"] = true


func _tick(_dt: float) -> void:
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	if _was_pole >= 0 and pl.pole != _was_pole and _boom_at == INF and stunned <= 0.0 \
			and pl.global_position.distance_to(global_position) < radius:
		_boom_at = t + FUSE
		AudioManager.play("warn_mine", -3.0, 1.2)
	_was_pole = pl.pole
	if not _exploded and t >= _boom_at:
		_exploded = true
		AudioManager.play("explosion", -6.0, 1.1)
		if view:
			Vfx.shock(view.global_position, Clarity.hot(theme.kind), radius * Theme3D.U, 0.35)
			Vfx.burst(view.global_position, Clarity.hot(theme.kind), 24, 5.0, 0.4, 0.09)
			_body.visible = false


func on_pulse(_origin: Vector2) -> void:
	if not _exploded:
		_exploded = true
		_boom_at = t - BLAST - 1.0
		if view:
			_body.visible = false


func _build_view(root: Node3D) -> void:
	var th := theme
	var hc := Clarity.hot(th.kind)
	var D := radius * 2.0 * Theme3D.U
	_fill_mat = th.new_glow(hc, 2, 0.12)
	var f := th.mi(th.quad_mesh(Vector2(D, D)), _fill_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.011), root)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_mat = th.new_glow(hc, 6, 1.1)
	var q := th.mi(th.quad_mesh(Vector2(D, D)), _ring_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.013), root)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body = Node3D.new()
	root.add_child(_body)
	var base := th.mi(th.cyl_mesh(0.26, 0.34, 0.14, 20), th.mat_metal(Color(0.2, 0.22, 0.26), 0.35), Vector3(0, 0, Theme3D.FLOOR_Z + 0.07), _body)
	base.rotation.x = PI * 0.5
	Clarity.rim(base, th.kind)
	_core = th.new_neon(hc, 1.0)
	th.mi(th.sphere_mesh(0.15, 14), _core, Vector3(0, 0, Theme3D.FLOOR_Z + 0.2), _body)
	# Три «уха»-антенны: мина слушает
	for i in 3:
		var a := TAU * i / 3.0 + PI * 0.5
		th.mi(th.cyl_mesh(0.02, 0.03, 0.42, 6), th.mat_metal(Color(0.8, 0.82, 0.88), 0.2), Vector3(cos(a) * 0.24, sin(a) * 0.24, Theme3D.FLOOR_Z + 0.3), _body).rotation.x = PI * 0.5
		th.mi(th.sphere_mesh(0.05, 8), _core, Vector3(cos(a) * 0.24, sin(a) * 0.24, Theme3D.FLOOR_Z + 0.52), _body)


func _update_view(_delta: float) -> void:
	if _exploded:
		_ring_mat.set_shader_parameter("strength", 0.0)
		_fill_mat.set_shader_parameter("strength", clampf(1.0 - (t - _boom_at) / BLAST, 0.0, 1.0) * 1.6)
		return
	if _boom_at != INF:
		var on := fmod(t, 0.1) < 0.05
		_core.emission_energy_multiplier = 5.0 if on else 1.0
		_ring_mat.set_shader_parameter("strength", 2.2 if on else 1.0)
		_fill_mat.set_shader_parameter("strength", 0.6)
		return
	_core.emission_energy_multiplier = 1.0 + 0.6 * sin(t * 3.0)
	_ring_mat.set_shader_parameter("strength", 1.0 + 0.25 * sin(t * 3.0))
