class_name PolarLaser
extends BallMod
## Полярный лазер (Neon City, Quantum World). Луч во всю ширину трассы по кругу меняет цвет N и S.
## Луч своего цвета безопасен, чужой — минус 1 HP. За WARN с до смены луч мигает следующим цветом,
## по нему бегут буквы полюса. С "sweep" луч ещё и ходит вдоль трассы: путь виден на полу.
## JSON: {"type":"plaser","pos":[360,d],"pole":"blue","cycle":2.0,"sweep":0,"sweep_period":3.4}

const HALF := 12.0
const WARN := 0.8
const GRACE := 0.12
const STEP := 1.28       # шаг бегущих букв, ед. 3D

var pole: int = Magnetism.Pole.BLUE
var cycle := 2.0
var sweep := 0.0
var sweep_period := 3.4

var _passed := false
var _shown := -1
var _beam: Node3D
var _core_mat: StandardMaterial3D
var _glow_mat: ShaderMaterial
var _runs: Array[Node3D] = []
var _heads: Array[Node3D] = []


func _init() -> void:
	reason = "plaser"
	hint_kind = "plaser"


func _configure(d: Dictionary) -> void:
	pole = Magnetism.pole_from_string(str(d.get("pole", "blue")))
	cycle = maxf(1.4, float(d.get("cycle", cycle)))
	sweep = float(d.get("sweep", sweep))
	sweep_period = maxf(2.0, float(d.get("sweep_period", sweep_period)))


func reach() -> float:
	return absf(sweep) + 60.0


func pole_at(tt: float) -> int:
	return pole if int(floorf(maxf(0.0, tt) / cycle)) % 2 == 0 else Magnetism.opposite(pole)


func beam_y(tt: float) -> float:
	return global_position.y + sweep * sin(TAU * tt / sweep_period)


func clearance(p: Vector2, r: float) -> float:
	if stunned > 0.0:
		return INF
	var b := ball_pole()
	if b == pole_at(t) or b == pole_at(t - GRACE * speed_scale):
		return INF
	return absf(p.y - beam_y(t)) - r - HALF


func danger_at(_p: Vector2, _dt: float, _r: float = 24.0) -> bool:
	return false   # зависит от полюса — считает sim_step


func sim_step(st: Dictionary, dt: float) -> void:
	if stunned > dt:
		return
	var tt := t + dt * speed_scale
	if absf((st["pos"] as Vector2).y - beam_y(tt)) < HALF + 30.0 and int(st["pole"]) != pole_at(tt):
		st["hit"] = true


func hit_origin(p: Vector2) -> Vector2:
	return Vector2(p.x, beam_y(t))


func _tick(_dt: float) -> void:
	var now := pole_at(t)
	if now != _shown:
		if _shown >= 0 and is_near_player(900.0):
			AudioManager.play("laser_on", -11.0, 1.2 if now == Magnetism.Pole.BLUE else 1.0)
		_shown = now
	var pl := near.player(self)
	if _passed or pl == null or not pl.alive:
		return
	if pl.global_position.y < beam_y(t) - HALF - pl.radius:
		_passed = true
		if not pl.health.is_invulnerable():
			WorldManager.report("gate_pass", pl.global_position)


func _build_view(root: Node3D) -> void:
	var th := theme
	var W := 640.0 * Theme3D.U
	var metal := th.mat_metal(Color(0.62, 0.65, 0.74), 0.3)
	_beam = Node3D.new()
	root.add_child(_beam)
	_core_mat = th.new_neon(th.pole_color(pole), 3.0)
	var core := th.mi(th.box_mesh(Vector3(W, 0.06, 0.06)), _core_mat, Vector3.ZERO, _beam)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_mat = th.new_glow(th.pole_color(pole), 5, 1.2)
	_glow_mat.set_shader_parameter("freq", 5.0)
	_glow_mat.set_shader_parameter("speed", 1.6)
	var glow := th.mi(th.quad_mesh(Vector2(W, 0.5)), _glow_mat, Vector3(0, 0, 0.01), _beam)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Излучатели у стен едут вместе с лучом
	for sx in [-1.0, 1.0]:
		var h := Node3D.new()
		h.position.x = sx * (W * 0.5 - 0.1)
		root.add_child(h)
		th.mi(th.box_mesh(Vector3(0.34, 0.44, 0.5)), metal, Vector3(0, 0, Theme3D.FLOOR_Z + 0.25), h)
		th.mi(th.cyl_mesh(0.1, 0.13, 0.2, 12), _core_mat, Vector3(-sx * 0.2, 0, 0), h).rotation.z = PI * 0.5
		_heads.append(h)
	# Бегущие буквы: два набора, виден набор текущего цвета
	for p in [Magnetism.Pole.BLUE, Magnetism.Pole.RED]:
		var run := Node3D.new()
		root.add_child(run)
		for i in 5:
			th.sign(Magnetism.pole_letter(p), 92, Color.WHITE, run, Vector3((i - 2) * STEP, -0.02, 0.09), Color(0.05, 0.04, 0.1))
		_runs.append(run)
	if sweep > 0.0:
		# Полоса на полу: где ходит луч
		var q := th.mi(th.quad_mesh(Vector2(W * 0.96, (sweep * 2.0 + 30.0) * Theme3D.U)), th.new_glow(th.c_special, 0, 0.1), Vector3(0, 0, Theme3D.FLOOR_Z + 0.011), root)
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(_delta: float) -> void:
	var y := -(beam_y(t) - global_position.y) * Theme3D.U
	var now := pole_at(t)
	var left := cycle - fposmod(maxf(0.0, t), cycle)
	var show := now
	if left < WARN and fmod(t, 0.2) < 0.1:
		show = Magnetism.opposite(now)
	var c := theme.pole_color(show)
	_beam.position.y = y
	_core_mat.albedo_color = c
	_core_mat.emission = c
	_glow_mat.set_shader_parameter("color", c)
	_glow_mat.set_shader_parameter("strength", 0.35 if stunned > 0.0 else 1.3)
	var x := fposmod(t * 0.55, STEP) - STEP * 0.5
	for i in 2:
		_heads[i].position.y = y
		_runs[i].position = Vector3(x, y, 0)
	_runs[0].visible = show == Magnetism.Pole.BLUE
	_runs[1].visible = show != Magnetism.Pole.BLUE
