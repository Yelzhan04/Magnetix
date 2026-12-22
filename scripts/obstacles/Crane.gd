class_name Crane
extends Obstacle
## Кран (Фабрика). Над трассой — балка, по ней ездит тележка с контейнером на тросах.
## Контейнер висит на высоте шара: стоит у одной полосы (dwell), переезжает к другой (move),
## стоит там и едет обратно. Касание — −1 HP. Проходить — у стены, где контейнера нет.
## Тень и полоса на полу показывают путь груза.
## JSON: {"type":"crane","pos":[360,d],"dwell":1.2,"move":0.9,"size":120,"phase":0}

const X_L := 112.0
const X_R := 608.0

var dwell := 1.2
var move_t := 0.9
var size := 120.0

var _trolley: Node3D
var _load: Node3D
var _lamp: StandardMaterial3D


func _init() -> void:
	reason = "crane"
	hint_kind = "crane"


func _configure(d: Dictionary) -> void:
	dwell = maxf(0.3, float(d.get("dwell", dwell)))
	move_t = maxf(0.3, float(d.get("move", move_t)))
	size = float(d.get("size", size))


func reach() -> float:
	return size * 0.5 + 40.0


## x груза в момент tt.
func load_x(tt: float) -> float:
	var period := 2.0 * (dwell + move_t)
	var k := fposmod(tt, period)
	if k < dwell:
		return X_L
	k -= dwell
	if k < move_t:
		return lerpf(X_L, X_R, smoothstep(0.0, 1.0, k / move_t))
	k -= move_t
	if k < dwell:
		return X_R
	k -= dwell
	return lerpf(X_R, X_L, smoothstep(0.0, 1.0, k / move_t))


func _rect(tt: float) -> Rect2:
	return Rect2(Vector2(load_x(tt), global_position.y) - Vector2(size, size * 0.8) * 0.5, Vector2(size, size * 0.8))


func clearance(p: Vector2, r: float) -> float:
	if stunned > 0.0:
		return INF
	return Obstacle.rect_dist(p, _rect(t)) - r


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt:
		return false
	return Obstacle.rect_dist(p, _rect(t + dt * speed_scale)) - r < 12.0


func hit_origin(_p: Vector2) -> Vector2:
	return Vector2(load_x(t), global_position.y)


func _build_view(root: Node3D) -> void:
	var th := theme
	var steel := th.mat_metal(Color(0.32, 0.34, 0.38), 0.45)
	var yellow := th.mat_metal(Color("f7c613"), 0.5)
	var top := 1.9
	# Портал: две опоры у стен и балка над трассой
	for x in [-3.35, 3.35]:
		th.mi(th.box_mesh(Vector3(0.22, 0.22, top - Theme3D.FLOOR_Z)), yellow, Vector3(x, 0, (top + Theme3D.FLOOR_Z) * 0.5), root)
	th.mi(th.box_mesh(Vector3(7.0, 0.26, 0.22)), yellow, Vector3(0, 0, top), root)
	# Полоса пути груза на полу
	var path := th.new_glow(Color("f7c613"), 1, 0.3)
	path.set_shader_parameter("freq", 8.0)
	path.set_shader_parameter("speed", 0.0)
	var pq := th.mi(th.quad_mesh(Vector2(6.2, 0.1)), path, Vector3(0, -size * 0.45 * Theme3D.U, Theme3D.FLOOR_Z + 0.012), root)
	pq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trolley = Node3D.new()
	root.add_child(_trolley)
	th.mi(th.box_mesh(Vector3(0.6, 0.4, 0.2)), steel, Vector3(0, 0, top - 0.18), _trolley)
	var S := size * Theme3D.U
	for k in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(0.025, 0.025, top - 0.4)), steel, Vector3(k * S * 0.3, 0, (top + 0.3) * 0.5), _trolley)
	_load = Node3D.new()
	_trolley.add_child(_load)
	var cargo := th.mi(th.box_mesh(Vector3(S, S * 0.8, 0.55)), th.mat_metal(Color("d9541e"), 0.55), Vector3(0, 0, 0.02), _load)
	Clarity.rim(cargo, th.kind)
	for k in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(S * 1.02, 0.04, 0.57)), steel, Vector3(0, k * S * 0.25, 0.02), _load)
	var stripe := th.new_glow(Color("f7c613"), 1, 0.8)
	stripe.set_shader_parameter("freq", 6.0)
	stripe.set_shader_parameter("speed", 0.0)
	th.mi(th.quad_mesh(Vector2(S * 0.95, S * 0.25)), stripe, Vector3(0, 0, 0.31), _load)
	_lamp = th.new_neon(Color("ff8a1d"), 1.0)
	th.mi(th.sphere_mesh(0.06, 8), _lamp, Vector3(0, 0, top + 0.16), _trolley)
	var sh := StandardMaterial3D.new()
	sh.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sh.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sh.albedo_color = Color(0, 0, 0, 0.35)
	var shq := th.mi(th.quad_mesh(Vector2(S * 1.05, S * 0.85)), sh, Vector3(0, 0, Theme3D.FLOOR_Z + 0.014), _trolley)
	shq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(_delta: float) -> void:
	var x := load_x(t)
	_trolley.position.x = (x - 360.0) * Theme3D.U
	var moving := not (is_equal_approx(x, X_L) or is_equal_approx(x, X_R))
	_load.rotation.y = sin(t * 7.0) * 0.06 if moving else 0.0
	_lamp.emission_energy_multiplier = (4.0 if fmod(t, 0.3) < 0.15 else 0.5) if moving else 1.0


## Звук (аудит звука: кран двигал груз беззвучно): короткий низкий гудок в начале каждого переезда,
## только рядом с шаром — слышно, что груз сейчас поедет через трассу.
var _snd_moving := false


func _tick(_dt: float) -> void:
	var period := 2.0 * (dwell + move_t)
	var k := fposmod(t, period)
	var moving := (k >= dwell and k < dwell + move_t) or k >= 2.0 * dwell + move_t
	if moving and not _snd_moving and is_near_player(800.0):
		AudioManager.play("mech_crane", -11.0)
	_snd_moving = moving
