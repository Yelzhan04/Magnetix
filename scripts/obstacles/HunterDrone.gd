class_name HunterDrone
extends BallMod
## Дрон-преследователь (Neon City). Летит впереди шара и целится AIM секунд: полоса прицела на полу
## сужается. Дрон держит в прицеле полюс, который видел в начале. Сменил полюс — цель потеряна,
## дрон ищет её заново. Не сменил — луч бьёт в полосу шара (минус 1 HP).
## JSON: {"type":"drone","pos":[360,d],"length":1500}   (pos — начало участка)

const AIM := 1.25
const FIRE := 0.2
const REST := 0.75
const AHEAD := 430.0
const HALF := 46.0

var length := 1500.0

## "off" — ждёт, "aim" — целится, "fire" — луч, "rest" — ищет цель
var _phase := "off"
var _pt := 0.0
var _lock := -1
var _x := 360.0
var _drone: Node3D
var _eye: StandardMaterial3D
var _aim_mat: ShaderMaterial
var _aim: MeshInstance3D
var _blades: Array[Node3D] = []


func _init() -> void:
	reason = "drone"
	hint_kind = "drone"


func _configure(d: Dictionary) -> void:
	length = maxf(900.0, float(d.get("length", length)))


func reach() -> float:
	return length + 80.0


func _inside(p: Vector2) -> bool:
	var ahead := global_position.y - p.y
	return ahead > 0.0 and ahead < length


func clearance(p: Vector2, r: float) -> float:
	if _phase != "fire" or stunned > 0.0 or ball_pole() != _lock:
		return INF
	return absf(p.x - _x) - r - HALF


func danger_at(_p: Vector2, _dt: float, _r: float = 24.0) -> bool:
	return false


func sim_step(st: Dictionary, dt: float) -> void:
	if _phase == "off" or _phase == "rest" or stunned > dt or int(st["pole"]) != _lock:
		return
	var k := _pt + dt * speed_scale
	var fire := AIM if _phase == "aim" else 0.0
	if k >= fire - 0.08 and k < fire + FIRE:
		st["hit"] = true


func hit_origin(p: Vector2) -> Vector2:
	return Vector2(_x, p.y)


func _set_phase(p: String) -> void:
	_phase = p
	_pt = 0.0


func _tick(dt: float) -> void:
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	var p := pl.global_position
	if stunned > 0.0:
		_set_phase("rest" if _phase != "off" else "off")
		return
	_pt += dt
	match _phase:
		"off":
			# Новый прицел берёт, только если успеет выстрелить до конца участка
			if _inside(p) and global_position.y - p.y < length - pl.forward_speed * (AIM + FIRE):
				_lock = pl.pole
				_set_phase("aim")
				AudioManager.play("laser_warn", -8.0, 1.2)
		"aim":
			_x = p.x
			if pl.pole != _lock:
				_set_phase("rest")
				AudioManager.play("repel", -9.0, 1.5)
			elif _pt >= AIM:
				_set_phase("fire")
				AudioManager.play("laser_on", -5.0, 1.2)
		"fire":
			if _pt >= FIRE:
				_set_phase("rest")
		"rest":
			if _pt >= REST:
				_set_phase("off")


func _build_view(root: Node3D) -> void:
	var th := theme
	var hc := Clarity.hot(th.kind)
	_drone = Node3D.new()
	_drone.scale = Vector3.ONE * 1.7
	root.add_child(_drone)
	var body := th.mi(th.sphere_mesh(0.24, 16), th.mat_metal(Color(0.2, 0.22, 0.28), 0.3), Vector3.ZERO, _drone)
	Clarity.rim(body, th.kind)
	_eye = th.new_neon(hc, 2.0)
	th.mi(th.sphere_mesh(0.11, 12), _eye, Vector3(0, -0.2, 0.05), _drone)
	for sx in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(0.42, 0.08, 0.05)), th.mat_metal(Color(0.5, 0.54, 0.62), 0.3), Vector3(sx * 0.36, 0, 0.04), _drone)
		var rotor := th.mi(th.box_mesh(Vector3(0.44, 0.05, 0.02)), th.mat_neon(Color(0.8, 0.86, 0.95), 0.3), Vector3(sx * 0.58, 0, 0.12), _drone)
		_blades.append(rotor)
	_aim_mat = th.new_glow(hc, 1, 0.0)
	_aim_mat.set_shader_parameter("freq", 7.0)
	_aim_mat.set_shader_parameter("speed", 2.0)
	_aim = th.mi(th.quad_mesh(Vector2(HALF * 2.0 * Theme3D.U, AHEAD * Theme3D.U)), _aim_mat, Vector3.ZERO, root)
	_aim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drone.visible = false
	_aim.visible = false


func _update_view(delta: float) -> void:
	var pl := near.player(self)
	var on := pl != null and _inside(pl.interpolated_position())
	_drone.visible = on
	_aim.visible = on and _phase in ["aim", "fire"]
	if not on:
		return
	var p := pl.interpolated_position()
	var px := (p.x - 360.0) * Theme3D.U
	var y := (global_position.y - p.y + AHEAD) * Theme3D.U
	var want := px if _phase != "rest" else px * 0.3 + sin(t * 9.0) * 0.5
	_drone.position = Vector3(lerpf(_drone.position.x, want, minf(1.0, delta * 9.0)), y, 0.75 + 0.06 * sin(t * 5.0))
	for b in _blades:
		b.rotation.z = t * 26.0
	_aim.position = Vector3((_x - 360.0) * Theme3D.U, y - AHEAD * 0.5 * Theme3D.U, Theme3D.FLOOR_Z + 0.018)
	var k := clampf(_pt / AIM, 0.0, 1.0)
	if _phase == "fire":
		_aim.scale.x = 1.0
		_aim_mat.set_shader_parameter("strength", 3.2)
	else:
		_aim.scale.x = lerpf(2.1, 0.9, k)
		_aim_mat.set_shader_parameter("strength", (0.9 + 1.1 * k) * (1.0 if k < 0.6 or fmod(_pt, 0.14) < 0.07 else 0.4))
	_eye.emission_energy_multiplier = 0.4 if _phase == "rest" else 1.5 + 2.0 * k
