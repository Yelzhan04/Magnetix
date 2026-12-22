class_name Scales
extends BallMod
## Весы (Golden Empire). Две чаши перекрывают по половине трассы. Полюс шара тянет вниз чашу со
## своей буквой, вторая поднимается. На черте за LOCK px весы запираются — дальше полюс их не
## двигает: пройди черту, смени полюс и лети под поднятую чашу. Проход всегда один и виден заранее.
## JSON: {"type":"scales","pos":[360,d],"left":"blue"}   (left — буква левой чаши)

const LOCK := 440.0
const MOVE := 0.35
const THICK := 44.0

var left: int = Magnetism.Pole.BLUE

var _locked := -1          # полюс, с которым весы заперлись
var _low := 0.0            # -1 — внизу левая чаша, +1 — правая
var _pans: Array[Node3D] = []
var _lever: Node3D
var _line_mat: ShaderMaterial
var _edge: Array[StandardMaterial3D] = []


func _init() -> void:
	reason = "scales"
	hint_kind = "scales"


func _configure(d: Dictionary) -> void:
	left = Magnetism.pole_from_string(str(d.get("left", "blue")))


func reach() -> float:
	return LOCK + 40.0


## Чаша с этой буквой — слева?
func _is_left(p: int) -> bool:
	return p == left


func _rect(is_left: bool) -> Rect2:
	return Rect2(40.0 if is_left else 360.0, global_position.y - THICK * 0.5, 320.0, THICK)


func clearance(p: Vector2, r: float) -> float:
	if _locked < 0 or stunned > 0.0:
		return INF
	return Obstacle.rect_dist(p, _rect(_is_left(_locked))) - r


func danger_at(_p: Vector2, _dt: float, _r: float = 24.0) -> bool:
	return false


func sim_step(st: Dictionary, dt: float) -> void:
	if stunned > dt:
		return
	var used: Dictionary = st["used"]
	var lock: int = used.get(self, _locked)
	var p: Vector2 = st["pos"]
	if lock < 0 and p.y - global_position.y <= LOCK:
		lock = int(st["pole"])
		used[self] = lock
	if lock >= 0 and Obstacle.rect_dist(p, _rect(_is_left(lock))) < 34.0:
		st["hit"] = true


func hit_origin(p: Vector2) -> Vector2:
	return Vector2(200.0 if p.x < 360.0 else 520.0, global_position.y)


func _tick(_dt: float) -> void:
	if _locked >= 0:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive or pl.global_position.y - global_position.y > LOCK:
		return
	_locked = pl.pole
	AudioManager.play("crusher", -9.0, 1.5)
	AudioManager.play("mech_tick", -3.0, 0.7)
	if view:
		Vfx.shock(Theme3D.to3d(pl.global_position), theme.c_trim, 1.0, 0.3)


func _build_view(root: Node3D) -> void:
	var th := theme
	var gold := th.mat_metal(th.c_trim, 0.22)
	var black := th.mat_metal(Color(0.05, 0.05, 0.06), 0.3)
	var top := Theme3D.FLOOR_Z + 2.35
	# Стойки у стен и коромысло над трассой
	for sx in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(0.18, 0.24, 2.4)), gold, Vector3(sx * 3.3, 0, Theme3D.FLOOR_Z + 1.2), root)
	th.mi(th.box_mesh(Vector3(6.8, 0.12, 0.1)), gold, Vector3(0, 0, top + 0.12), root)
	_lever = Node3D.new()
	_lever.position = Vector3(0, -0.12, top)
	root.add_child(_lever)
	th.mi(th.box_mesh(Vector3(3.6, 0.1, 0.12)), gold, Vector3.ZERO, _lever)
	th.mi(th.cyl_mesh(0.2, 0.2, 0.16, 20), th.mat_neon(th.c_trim, 1.2), Vector3.ZERO, _lever)
	for i in 2:
		var is_left := i == 0
		var pan := Node3D.new()
		pan.position.x = -1.6 if is_left else 1.6
		root.add_child(pan)
		var p := left if is_left else Magnetism.opposite(left)
		th.mi(th.box_mesh(Vector3(3.0, THICK * Theme3D.U, 0.62)), black, Vector3(0, 0, 0.31), pan)
		th.mi(th.box_mesh(Vector3(2.7, THICK * Theme3D.U + 0.04, 0.34)), th.mat_gloss(th.pole_color(p), 0.45), Vector3(0, 0, 0.33), pan)
		var e := th.new_neon(Clarity.hot("deco"), 0.5)
		_edge.append(e)
		th.mi(th.box_mesh(Vector3(3.06, THICK * Theme3D.U + 0.08, 0.07)), e, Vector3(0, 0, 0.03), pan)
		for sy in [-1.0, 1.0]:
			th.mi(th.box_mesh(Vector3(3.06, 0.06, 0.07)), e, Vector3(0, sy * THICK * Theme3D.U * 0.5, 0.61), pan)
		for sx in [-1.0, 1.0]:
			th.mi(th.box_mesh(Vector3(0.05, 0.05, 1.7)), gold, Vector3(sx * 1.2, 0, 1.45), pan)
		var s := th.sign(Magnetism.pole_letter(p), 150, Color.WHITE, pan, Vector3(0, -0.02, 0.64), Color(0.05, 0.04, 0.1))
		s.position.z = 0.66
		_pans.append(pan)
	# Черта, на которой весы запираются
	_line_mat = th.new_glow(Color("fff2cf"), 1, 0.9)
	_line_mat.set_shader_parameter("freq", 1.0)
	_line_mat.set_shader_parameter("speed", 0.0)
	var y := -LOCK * Theme3D.U
	var ln := th.mi(th.quad_mesh(Vector2(6.3, 0.16)), _line_mat, Vector3(0, y, Theme3D.FLOOR_Z + 0.014), root)
	ln.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		th.mi(th.box_mesh(Vector3(0.16, 0.16, 0.5)), gold, Vector3(sx * 3.1, y, Theme3D.FLOOR_Z + 0.25), root)


func _update_view(delta: float) -> void:
	var p := _locked if _locked >= 0 else ball_pole()
	var want := 0.0
	if p >= 0 and stunned <= 0.0:
		want = -1.0 if _is_left(p) else 1.0
	_low = move_toward(_low, want, delta * 2.0 / MOVE)
	_lever.rotation.y = _low * 0.16
	for i in 2:
		var down := clampf(0.5 + (-_low if i == 0 else _low) * 0.5, 0.0, 1.0)
		_pans[i].position.z = lerpf(Theme3D.FLOOR_Z + 1.25, Theme3D.FLOOR_Z, down)
		_edge[i].emission_energy_multiplier = 2.6 if down > 0.9 and _locked >= 0 else 0.5
	_line_mat.set_shader_parameter("strength", 0.25 if _locked >= 0 else 1.0 + 0.4 * sin(t * 6.0))
