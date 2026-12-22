class_name LaserSweep
extends Obstacle
## Лазерный луч события «Лазерный штурм»: поперёк части трассы. Сначала тонкая линия-
## предупреждение, затем на полсекунды — жгучий луч. Свободная сторона — путь спасения.

var x0 := 40.0
var x1 := 420.0
var warn_t := 0.85
var on_t := 0.5
var _sounded := false
var _beam_mat: ShaderMaterial
var _core: MeshInstance3D


func _init() -> void:
	reason = "laser_rush"


func setup(from_x: float, to_x: float) -> void:
	x0 = minf(from_x, to_x)
	x1 = maxf(from_x, to_x)


func reach() -> float:
	return 40.0


func _tick(_dt: float) -> void:
	if not _sounded and t >= warn_t:
		_sounded = true
		if is_near_player(900.0):
			AudioManager.play("laser_on", -5.0, 1.2)
	if t > warn_t + on_t + 0.1:
		queue_free()


func _on(tt: float) -> bool:
	return tt >= warn_t and tt < warn_t + on_t


func clearance(p: Vector2, r: float) -> float:
	if not _on(t):
		return INF
	return Obstacle.seg_dist(p, Vector2(x0, global_position.y), Vector2(x1, global_position.y)) - r - 8.0


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	var tt := t + dt * speed_scale
	if tt > warn_t + on_t or tt < warn_t - 0.1:
		return false
	return Obstacle.seg_dist(p, Vector2(x0, global_position.y), Vector2(x1, global_position.y)) - r - 8.0 < 14.0


func on_pulse(_origin: Vector2) -> void:
	stunned = 1.0
	t = warn_t + on_t


func _build_view(root: Node3D) -> void:
	var th := theme
	var L := (x1 - x0) * Theme3D.U
	var cx := ((x0 + x1) * 0.5 - global_position.x) * Theme3D.U
	_beam_mat = th.new_glow(Clarity.hot(th.kind), 5, 0.3)
	_beam_mat.set_shader_parameter("freq", 2.0)
	var g := th.mi(th.quad_mesh(Vector2(L, 0.4)), _beam_mat, Vector3(cx, 0, 0.0), root)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_core = th.mi(th.box_mesh(Vector3(L, 0.08, 0.08)), th.mat_neon(Clarity.hot(th.kind).lightened(0.6), 5.0), Vector3(cx, 0, 0.0), root)
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Излучатели на концах луча
	th.mi(th.box_mesh(Vector3(0.2, 0.3, 0.5)), th.mat_neon(Clarity.hot(th.kind), 1.4), Vector3((x0 - global_position.x) * Theme3D.U, 0, Theme3D.FLOOR_Z + 0.25), root)
	th.mi(th.box_mesh(Vector3(0.2, 0.3, 0.5)), th.mat_neon(Clarity.hot(th.kind), 1.4), Vector3((x1 - global_position.x) * Theme3D.U, 0, Theme3D.FLOOR_Z + 0.25), root)


func _update_view(_delta: float) -> void:
	var on := _on(t)
	_core.visible = on
	if on:
		_beam_mat.set_shader_parameter("strength", 1.6)
	else:
		var blink := 1.0 if fmod(t, 0.16) < 0.09 else 0.6
		_beam_mat.set_shader_parameter("strength", (0.5 + 0.5 * clampf(t / warn_t, 0.0, 1.0)) * blink)
