class_name MagneticTurret
extends BallMod
## Магнитная турель (Классика). Стоит на стене и по циклу бьёт магнитным лучом поперёк трассы.
## Не ранит: шар, пересёкший луч во время импульса, меняет полярность — его тянет к другой стене.
## Перед импульсом луч тонко мерцает (предупреждение). Пройти можно в паузе или переключиться
## обратно сразу после импульса. Турель ставят перед опасностью на «чужой» стене.
## JSON: {"type":"turret","side":"L","pos":[0,d],"off":1.4,"warn":0.7,"on":0.9,"phase":0}

const BAND := 26.0

var side := "L"
var off_t := 1.4
var warn_t := 0.7
var on_t := 0.9

var _state := 0
var _flipped_cycle := -1
var _beam_mat: ShaderMaterial
var _head_mat: StandardMaterial3D
var _head: Node3D


func _init() -> void:
	reason = "turret"
	hint_kind = "turret"


func _configure(d: Dictionary) -> void:
	side = str(d.get("side", side))
	off_t = float(d.get("off", off_t))
	warn_t = float(d.get("warn", warn_t))
	on_t = float(d.get("on", on_t))


func _ready() -> void:
	position.x = Obstacle.wall_x(side)
	super._ready()


func reach() -> float:
	return BAND + 40.0


func _cycle(tt: float) -> int:
	return int(floorf(tt / (off_t + warn_t + on_t)))


func _crossing(p: Vector2, r: float) -> bool:
	return absf(p.y - global_position.y) < BAND + r * 0.5


func _tick(_dt: float) -> void:
	var s := Obstacle.cycle_state(t, off_t, warn_t, on_t) if stunned <= 0.0 else 0
	if s != _state:
		_state = s
		if s == 2 and is_near_player(900.0):
			AudioManager.play("pulse", -8.0, 1.3)
	if _state != 2:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	var c := _cycle(t)
	if c != _flipped_cycle and _crossing(pl.global_position, pl.radius):
		_flipped_cycle = c
		pl.force_flip()
		if view:
			Vfx.shock(Theme3D.to3d(pl.global_position), Color("d9b3ff"), 0.9, 0.3)


func sim_step(st: Dictionary, dt: float) -> void:
	if stunned > dt or st["used"].has(self):
		return
	if Obstacle.cycle_state(t + dt * speed_scale, off_t, warn_t, on_t) != 2:
		return
	if _cycle(t + dt * speed_scale) == _flipped_cycle:
		return
	if _crossing(st["pos"], 24.0):
		st["used"][self] = true
		st["pole"] = Magnetism.opposite(int(st["pole"]))


func _build_view(root: Node3D) -> void:
	var th := theme
	var s := Obstacle.inward(side)
	var c := Color("d9b3ff")
	# Основание и поворотная голова с «тарелкой»-излучателем
	var base := th.mi(th.cyl_mesh(0.2, 0.26, 0.5, 14), th.mat_metal(Color(0.25, 0.27, 0.33), 0.3), Vector3(s * 0.05, 0, Theme3D.FLOOR_Z + 0.25), root)
	base.rotation.x = PI * 0.5
	_head = Node3D.new()
	_head.position = Vector3(s * 0.12, 0, Theme3D.FLOOR_Z + 0.62)
	_head.scale = Vector3.ONE * 1.35     # крупнее только картинка, луч тот же
	root.add_child(_head)
	_head_mat = th.new_neon(c, 1.0)
	var dish := th.mi(th.cyl_mesh(0.22, 0.1, 0.12, 16), th.mat_metal(Color(0.7, 0.72, 0.8), 0.2), Vector3(s * 0.1, 0, 0), _head)
	dish.rotation.z = -PI * 0.5 * s
	th.mi(th.sphere_mesh(0.09, 12), _head_mat, Vector3(s * 0.18, 0, 0), _head)
	for k in 2:
		var coil := th.mi(th.torus_mesh(0.1, 0.13, 14), _head_mat, Vector3(s * (-0.02 + k * 0.08), 0, 0), _head)
		coil.rotation.z = PI * 0.5
	# Луч поперёк всей трассы (вдоль X)
	_beam_mat = th.new_glow(c, 5, 0.0)
	_beam_mat.set_shader_parameter("freq", 4.0)
	_beam_mat.set_shader_parameter("speed", 3.0 * s)
	var W := 640.0 * Theme3D.U
	var beam := th.mi(th.quad_mesh(Vector2(W, BAND * 2.0 * Theme3D.U)), _beam_mat, Vector3(s * W * 0.5, 0, 0.0), root)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam2 := th.mi(th.quad_mesh(Vector2(W, BAND * 2.0 * Theme3D.U)), _beam_mat, Vector3(s * W * 0.5, 0, Theme3D.FLOOR_Z + 0.02), root)
	beam2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := th.sign("N/S", 64, c.lightened(0.3), root, Vector3(s * 0.75, -0.55, Theme3D.FLOOR_Z + 0.02), Color(0, 0, 0, 0.6))
	l.rotation.z = 0.0


func _update_view(_delta: float) -> void:
	var blink := fmod(t, 0.16) < 0.08
	var strength := 1.6 if _state == 2 else (0.6 if _state == 1 and blink else 0.2)   # в паузе — бледный прицел
	_beam_mat.set_shader_parameter("strength", strength)
	_head_mat.emission_energy_multiplier = 4.0 if _state == 2 else (2.5 if _state == 1 and blink else 0.6)
	_head.rotation.x = sin(t * 3.0) * 0.08
