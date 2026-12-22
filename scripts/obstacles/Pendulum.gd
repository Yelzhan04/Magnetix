class_name Pendulum
extends Obstacle
## Золотой маятник (Ар-деко). Ось — впереди по центру трассы, плоская золотая стрелка лежит
## на полу (над ней шар пролетает), опасен только тяжёлый груз на конце. Груз качается от стены
## до стены и дольше всего «висит» у полос — проходить нужно, когда он на другой стороне.
## JSON: {"type":"pendulum","pos":[360,d],"length":420,"amp":50,"period":2.6,"bob":44,"phase":0}
## pos — точка, где груз проходит низ качания (по центру трассы).

var length := 420.0
var amp := deg_to_rad(50.0)
var period := 2.6
var bob := 44.0

var _arm: Node3D
var _bob_mat: StandardMaterial3D
var _last_side := 0


func _init() -> void:
	reason = "pendulum"
	hint_kind = "pendulum"


func _configure(d: Dictionary) -> void:
	length = float(d.get("length", length))
	amp = deg_to_rad(float(d.get("amp", 50.0)))
	period = maxf(0.6, float(d.get("period", period)))
	bob = float(d.get("bob", bob))


func reach() -> float:
	return length * (1.0 - cos(amp)) + bob + 60.0


func angle_at(tt: float) -> float:
	return amp * sin(TAU * tt / period)


func bob_pos(tt: float) -> Vector2:
	var a := angle_at(tt)
	var pivot := global_position + Vector2(0, -length)
	return pivot + Vector2(sin(a), cos(a)) * length


func _tick(_dt: float) -> void:
	var a := angle_at(t)
	var sd := 1 if a > amp * 0.9 else (-1 if a < -amp * 0.9 else 0)
	if sd != 0 and sd != _last_side:
		_last_side = sd
		if is_near_player(800.0):
			AudioManager.play("mech_tick", -8.0, 0.8)


func clearance(p: Vector2, r: float) -> float:
	if stunned > 0.0:
		return INF
	return p.distance_to(bob_pos(t)) - r - bob


func danger_at(p: Vector2, dt: float, r: float = 24.0) -> bool:
	if stunned > dt:
		return false
	return p.distance_to(bob_pos(t + dt * speed_scale)) - r - bob < 12.0


func hit_origin(_p: Vector2) -> Vector2:
	return bob_pos(t)


func _build_view(root: Node3D) -> void:
	var th := theme
	var L := length * Theme3D.U
	var gold := th.mat_metal(th.c_trim, 0.2)
	var pivot := Node3D.new()
	pivot.position = Vector3(0, L, 0)
	root.add_child(pivot)
	# Розетка оси на полу
	var ros := th.mi(th.cyl_mesh(0.32, 0.32, 0.05, 24), gold, Vector3(0, 0, Theme3D.FLOOR_Z + 0.03), pivot)
	ros.rotation.x = PI * 0.5
	var ring := th.mi(th.torus_mesh(0.36, 0.42, 24), th.mat_neon(th.c_trim, 1.0), Vector3(0, 0, Theme3D.FLOOR_Z + 0.03), pivot)
	ring.rotation.x = PI * 0.5
	_arm = Node3D.new()
	pivot.add_child(_arm)
	# Плоская стрелка: на полу, не опасна
	th.mi(th.box_mesh(Vector3(0.07, L, 0.03)), gold, Vector3(0, -L * 0.5, Theme3D.FLOOR_Z + 0.04), _arm)
	th.mi(th.box_mesh(Vector3(0.18, 0.18, 0.03)), gold, Vector3(0, -L * 0.55, Theme3D.FLOOR_Z + 0.045), _arm).rotation.z = PI * 0.25
	# Груз: золотой диск с рубиновым центром — на высоте шара
	var B := bob * Theme3D.U
	_bob_mat = th.new_neon(Clarity.hot("deco"), 1.0)   # не красный: красным светится стена S
	var disc := th.mi(th.cyl_mesh(B, B, 0.34, 28), gold, Vector3(0, -L, 0.0), _arm)
	disc.rotation.x = PI * 0.5
	var dial := th.mi(th.torus_mesh(B*0.74,B*0.9,24),th.mat_neon(Clarity.hot("deco"), 0.9),Vector3(0,-L,0.181),_arm)
	dial.rotation.x = PI*0.5
	for j in 8:
		var a := TAU*j/8
		th.mi(th.box_mesh(Vector3(B*0.21,0.029,0.038)),gold,Vector3(B*cos(a)*0.8,-L+B*sin(a)*0.8,0.193),_arm).rotation.z = a
	var gem := th.mi(th.cyl_mesh(B * 0.45, B * 0.45, 0.36, 8), _bob_mat, Vector3(0, -L, 0.0), _arm)
	gem.rotation.x = PI * 0.5
	for i in 8:
		var a := TAU * i / 8.0
		var sp := th.mi(th.cyl_mesh(0.0, 0.06, 0.16, 6), th.mat_neon(Clarity.hot("deco"), 0.9), Vector3(cos(a) * (B + 0.06), -L + sin(a) * (B + 0.06), 0.0), _arm)
		sp.rotation.z = a - PI * 0.5
	# Дуга качания на полу — видно, где ходит груз
	var arc := th.mi(th.quad_mesh(Vector2(L * 2.0 * sin(amp) + B * 2.0, 0.08)), th.new_glow(th.c_trim, 0, 0.25), Vector3(0, L * (1.0 - cos(amp)) * 0.5, Theme3D.FLOOR_Z + 0.011), root)
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(_delta: float) -> void:
	_arm.rotation.z = angle_at(t)
	_bob_mat.emission_energy_multiplier = 1.2 + 1.5 * absf(sin(TAU * t / period))
