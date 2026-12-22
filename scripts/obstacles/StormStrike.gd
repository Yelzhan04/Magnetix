class_name StormStrike
extends Obstacle
## Удар молнии события «Энергошторм»: круг-предупреждение на полу, затем разряд с неба.

var radius := 70.0
var warn_t := 0.9
var strike_t := 0.3
var _done := false
var _ring_mat: ShaderMaterial
var _bolt: MeshInstance3D


func _init() -> void:
	reason = "lightning"


func reach() -> float:
	return radius + 20.0


func _striking(tt: float) -> bool:
	return tt >= warn_t and tt < warn_t + strike_t


func _tick(_dt: float) -> void:
	if not _done and t >= warn_t:
		_done = true
		if view:
			var at := view.global_position
			Vfx.flash(at + Vector3(0, 0, 1.0), Color(0.8, 0.7, 1.0), 9.0, 5.0, 0.35)
			Vfx.burst(at, Color(0.85, 0.75, 1.0), 26, 4.0, 0.4, 0.08)
			Vfx.shock(at, theme.c_special.lightened(0.3), radius * Theme3D.U * 1.8, 0.4)
		if is_near_player(900.0):
			AudioManager.play("zap", -2.0, 0.8)
	if t > warn_t + strike_t + 0.2:
		queue_free()


func clearance(p: Vector2, r: float) -> float:
	if not _striking(t):
		return INF
	return p.distance_to(global_position) - r - radius


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	var tt := t + dt * speed_scale
	return tt < warn_t + strike_t and tt > warn_t - 0.15 and p.distance_to(global_position) - r - radius < 12.0


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var R := radius * Theme3D.U
	_ring_mat = th.new_glow(Clarity.hot(th.kind), 3, 1.2)
	_ring_mat.set_shader_parameter("freq", 2.0)
	_ring_mat.set_shader_parameter("speed", 3.0)
	var q := th.mi(th.quad_mesh(Vector2(R * 2.2, R * 2.2)), _ring_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.02), root)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt = th.mi(th.box_mesh(Vector3(0.12, 0.12, 8.0)), th.mat_neon(Color(0.85, 0.8, 1.0), 6.0), Vector3(0, 0, 4.0), root)
	_bolt.visible = false
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(_delta: float) -> void:
	var k := clampf(t / warn_t, 0.0, 1.0)
	_ring_mat.set_shader_parameter("strength", (0.6 + 1.2 * k) * (1.0 if fmod(t, 0.2) < 0.13 else 0.5))
	_bolt.visible = _striking(t)
	if _bolt.visible:
		_bolt.position.x = randf_range(-0.05, 0.05)
		_bolt.scale = Vector3(randf_range(0.6, 1.6), 1, 1)
