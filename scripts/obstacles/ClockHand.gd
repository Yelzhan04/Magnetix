class_name ClockHand
extends Obstacle
## Большая стрелка (Golden Empire). Стрелка часов обходит циферблат на полу скачками: стоит
## step - JUMP с, потом прыгает на следующее деление. Опасен раскалённый конец и вся стрелка.
## Следующее деление светится заранее. Полосу у стены стрелка закрывает только на 3 и на 9 часах.
## JSON: {"type":"hand","pos":[360,d],"length":290,"step":0.85,"dir":1,"at":0}   (at — деление 0..7)

const N := 8
const JUMP := 0.16
const HALF := 13.0

var length := 290.0
var step := 0.85
var dir := 1.0
var at := 0

var _hand: Node3D
var _next: MeshInstance3D
var _next_mat: ShaderMaterial
var _last := -1


func _init() -> void:
	reason = "hand"
	hint_kind = "hand"


func _configure(d: Dictionary) -> void:
	length = float(d.get("length", length))
	step = maxf(0.7, float(d.get("step", step)))
	dir = signf(float(d.get("dir", 1.0)))
	at = int(d.get("at", 0))


func reach() -> float:
	return length + 40.0


## Угол стрелки (рад, 0 — вправо, растёт по часовой стрелке экрана).
func angle_at(tt: float) -> float:
	var k := maxf(0.0, tt) / step
	var i := floorf(k)
	var e := clampf((k - i) * step / JUMP, 0.0, 1.0)   # прыжок в начале такта
	return (float(at) + dir * (i - 1.0 + smoothstep(0.0, 1.0, e))) * TAU / N


func _tip(a: float) -> Vector2:
	return global_position + Vector2(cos(a), sin(a)) * length


func _dist(p: Vector2, tt: float) -> float:
	return Obstacle.seg_dist(p, global_position, _tip(angle_at(tt)))


func clearance(p: Vector2, r: float) -> float:
	return INF if stunned > 0.0 else _dist(p, t) - r - HALF


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	return stunned <= dt and _dist(p, t + dt * speed_scale) - r - HALF < 12.0


func hit_origin(p: Vector2) -> Vector2:
	return Vector2(360.0, p.y)


func _tick(_dt: float) -> void:
	var i := int(maxf(0.0, t) / step)
	if i != _last:
		_last = i
		if is_near_player(800.0):
			AudioManager.play("mech_tick", -5.0, 0.8 if i % 2 == 0 else 0.95)


func _build_view(root: Node3D) -> void:
	var th := theme
	var L := length * Theme3D.U
	var gold := th.mat_metal(th.c_trim, 0.22)
	# Циферблат на полу: тёмный диск (отделяет от узора пола), кольцо и восемь делений
	th.mi(th.cyl_mesh(L, L, 0.01, 40), th.mat_metal(Color(0.03, 0.03, 0.04), 0.6), Vector3(0, 0, Theme3D.FLOOR_Z + 0.006), root).rotation.x = PI * 0.5
	var ring := th.mi(th.torus_mesh(L * 0.98, L * 1.02, 48), gold, Vector3(0, 0, Theme3D.FLOOR_Z + 0.015), root)
	ring.rotation.x = PI * 0.5
	for i in N:
		var a := TAU * i / N
		th.mi(th.box_mesh(Vector3(0.34 if i % 2 == 0 else 0.2, 0.07, 0.03)), gold, Vector3(cos(a), sin(a), 0) * L * 0.86 + Vector3(0, 0, Theme3D.FLOOR_Z + 0.02), root).rotation.z = a
	_next_mat = th.new_glow(Clarity.hot("deco"), 5, 0.6)
	_next = th.mi(th.quad_mesh(Vector2(L, 0.34)), _next_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.022), root)
	_next.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hand = Node3D.new()
	root.add_child(_hand)
	th.mi(th.box_mesh(Vector3(L * 0.62, 0.16, 0.16)), gold, Vector3(L * 0.31, 0, 0), _hand)
	var tip := th.mi(th.box_mesh(Vector3(L * 0.4, 0.24, 0.2)), th.mat_neon(Clarity.hot("deco"), 1.5), Vector3(L * 0.8, 0, 0), _hand)
	Clarity.rim(tip, th.kind)
	th.mi(th.box_mesh(Vector3(0.6, 0.12, 0.12)), gold, Vector3(-0.3, 0, 0), _hand)
	th.mi(th.cyl_mesh(0.26, 0.3, 0.4, 24), gold, Vector3(0, 0, 0), _hand).rotation.x = PI * 0.5


func _update_view(_delta: float) -> void:
	_hand.rotation.z = -angle_at(t)
	var i := floorf(maxf(0.0, t) / step)
	var na := (float(at) + dir * i + dir) * TAU / N
	var L := length * Theme3D.U
	_next.rotation.z = -na
	_next.position = Vector3(cos(-na), sin(-na), 0) * L * 0.5 + Vector3(0, 0, Theme3D.FLOOR_Z + 0.022)
	var left := step - fmod(maxf(0.0, t), step)
	_next_mat.set_shader_parameter("strength", 0.5 + (0.9 if left < 0.4 and fmod(t, 0.12) < 0.06 else 0.0))
