class_name HeatWall
extends BallMod
## Перегрев стены (Factory, Neon City). Пока шар катится по участку, стена греется: плита краснеет
## от шара вперёд. После LIMIT с из неё выходят шипы. Улетел на другую сторону — стена остывает.
## JSON: {"type":"heat","side":"L","pos":[0,d],"length":1100,"limit":1.7}   (pos — середина участка)

const DEPTH := 56.0
const SPIKE_T := 0.55

var side := "L"
var length := 1100.0
var limit := 1.7

var _heat := 0.0            # с на стене
var _burst := -1.0          # момент выхода шипов
var _face_mat: StandardMaterial3D
var _floor_mat: ShaderMaterial
var _spikes: Node3D
var _warned := false


func _init() -> void:
	reason = "heat"
	hint_kind = "heat"


func _configure(d: Dictionary) -> void:
	side = str(d.get("side", side))
	length = float(d.get("length", length))
	limit = maxf(1.4, float(d.get("limit", limit)))


func _ready() -> void:
	position.x = Obstacle.wall_x(side)
	super._ready()


func reach() -> float:
	return length * 0.5 + 40.0


func _on(p: Vector2) -> bool:
	return BallMod.in_wall_lane(p, side, DEPTH + 10.0) and absf(p.y - global_position.y) < length * 0.5


func _out(tt: float, burst: float) -> bool:
	return burst >= 0.0 and tt >= burst and tt < burst + SPIKE_T


func clearance(p: Vector2, r: float) -> float:
	if not _out(t, _burst) or stunned > 0.0:
		return INF
	var x0 := 40.0 if side == "L" else 680.0 - DEPTH
	return Obstacle.rect_dist(p, Rect2(x0, global_position.y - length * 0.5, DEPTH, length)) - r


func danger_at(p: Vector2, dt: float, _r: float = 24.0) -> bool:
	return _out(t + dt * speed_scale, _burst) and _on(p)


func sim_step(st: Dictionary, dt: float) -> void:
	if stunned > dt or _burst >= 0.0:
		return
	var used: Dictionary = st["used"]
	var s: Vector2 = used.get(self, Vector2(_heat, 0.0))   # (нагрев, прошлое dt)
	var d := (dt - s.y) * speed_scale
	s = Vector2(maxf(0.0, s.x + (d if _on(st["pos"]) else -d * 1.5)), dt)
	used[self] = s
	if s.x >= limit - 0.1:
		st["hit"] = true


func hit_origin(p: Vector2) -> Vector2:
	return Vector2(position.x, p.y)


func _tick(dt: float) -> void:
	if _burst >= 0.0 and t > _burst + SPIKE_T:
		_burst = -1.0
		_heat = 0.0
		_warned = false
	var pl := near.player(self)
	if pl == null or not pl.alive or stunned > 0.0:
		return
	_heat = maxf(0.0, _heat + (dt if _on(pl.global_position) else -dt * 1.5))
	if _heat > limit * 0.5 and not _warned:
		_warned = true
		AudioManager.play("warn_electric", -7.0, 0.8)
	elif _heat <= 0.05:
		_warned = false
	if _heat >= limit and _burst < 0.0:
		_burst = t
		AudioManager.play("crusher", -5.0, 1.2)


func on_pulse(_origin: Vector2) -> void:
	stunned = 2.5
	_heat = 0.0


func _build_view(root: Node3D) -> void:
	var th := theme
	var inn := Obstacle.inward(side)
	var L := length * Theme3D.U
	_face_mat = th.new_neon(Color(0.35, 0.3, 0.3), 0.0)
	th.mi(th.box_mesh(Vector3(0.05, L, 0.5)), _face_mat, Vector3(inn * 0.03, 0, Theme3D.FLOOR_Z + 0.36), root)
	var steel := th.mat_metal(Color(0.32, 0.33, 0.38), 0.45)
	for k in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(0.12, 0.14, 0.7)), steel, Vector3(inn * 0.06, k * L * 0.5, Theme3D.FLOOR_Z + 0.36), root)
	_floor_mat = th.new_glow(Clarity.hot(th.kind), 0, 0.0)
	var D := DEPTH * Theme3D.U
	var fl := th.mi(th.quad_mesh(Vector2(D, L)), _floor_mat, Vector3(inn * D * 0.5, 0, Theme3D.FLOOR_Z + 0.013), root)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Граница участка видна и на холодной стене: линия по полу и косые засечки
	var mark := th.mat_neon(Clarity.hot(th.kind).darkened(0.15), 0.7)
	var edge := th.mi(th.box_mesh(Vector3(0.05, L, 0.02)), mark, Vector3(inn * D, 0, Theme3D.FLOOR_Z + 0.02), root)
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in maxi(3, int(length / 130.0)):
		var tick := th.mi(th.box_mesh(Vector3(D * 0.8, 0.09, 0.02)), mark, Vector3(inn * D * 0.5, (i + 0.5) / maxi(3, int(length / 130.0)) * L - L * 0.5, Theme3D.FLOOR_Z + 0.02), root)
		tick.rotation.z = inn * 0.6
		tick.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spikes = Node3D.new()
	root.add_child(_spikes)
	var hot := th.mat_neon(Clarity.hot(th.kind), 1.6)
	var n := maxi(4, int(length / 70.0))
	for i in n:
		var sp := th.mi(th.cyl_mesh(0.0, 0.1, D, 6), hot, Vector3(inn * D * 0.5, (float(i) + 0.5) / n * L - L * 0.5, 0.0), _spikes)
		sp.rotation.z = -inn * PI * 0.5
	_spikes.position.x = -inn * D
	_spikes.visible = false


func _update_view(_delta: float) -> void:
	var k := clampf(_heat / limit, 0.0, 1.0)
	var hot := Clarity.hot(theme.kind)
	var blink := 1.0 if k < 0.6 or fmod(t, 0.16) < 0.08 else 0.35
	_face_mat.albedo_color = Color(0.35, 0.3, 0.3).lerp(hot, k)
	_face_mat.emission = hot
	_face_mat.emission_energy_multiplier = 2.4 * k * blink
	_floor_mat.set_shader_parameter("strength", 0.3 + 0.6 * k * blink)
	var out := _out(t, _burst)
	_spikes.visible = out
	if out:
		var e := clampf((t - _burst) / 0.08, 0.0, 1.0) * clampf((_burst + SPIKE_T - t) / 0.12, 0.0, 1.0)
		_spikes.position.x = -Obstacle.inward(side) * DEPTH * Theme3D.U * (1.0 - e)
