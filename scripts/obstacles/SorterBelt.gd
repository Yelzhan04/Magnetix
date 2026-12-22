class_name SorterBelt
extends BallMod
## Сортировочная лента (Factory). Навстречу шару едут ящики с буквами N и S. Ящик своего полюса
## шар сдвигает магнитом за PUSH px: ящик улетает за борт. Чужой ящик ранит. У ряда из двух ящиков
## буквы всегда одинаковые, поэтому проход есть всегда.
## JSON: {"type":"sorter","pos":[360,d],"length":1300,"speed":150,
##        "crates":[[300,"B","blue"],[750,"L","red"]]}
## pos — ближний край ленты; crates: [расстояние от края, полоса L/R/B (оба), полюс].

const SIZE := Vector2(210.0, 120.0)
const PUSH := 330.0
const FLY := 0.3

var length := 1300.0
var speed := 150.0
var trigger := 760.0

var _start := -1.0
## {x, off, pole, push: время сдвига или -1, dead, node}
var _crates: Array[Dictionary] = []
var _belt_mat: ShaderMaterial
var _nodes: Array[Node3D] = []


func _init() -> void:
	reason = "sorter"
	hint_kind = "sorter"


func _configure(d: Dictionary) -> void:
	length = float(d.get("length", length))
	speed = float(d.get("speed", speed))
	trigger = float(d.get("trigger", trigger))
	_crates.clear()
	for c in d.get("crates", []):
		for lane in (["L", "R"] if str(c[1]) == "B" else [str(c[1])]):
			_crates.append({"x": 160.0 if lane == "L" else 560.0, "off": float(c[0]),
				"pole": Magnetism.pole_from_string(str(c[2])), "push": -1.0, "dead": false})


func reach() -> float:
	return length + 60.0


func _crate_y(c: Dictionary, tt: float) -> float:
	return global_position.y - float(c["off"]) + speed * maxf(0.0, tt - _start)


## Ящик доехал до конца ленты и провалился в люк.
func _gone(y: float) -> bool:
	return y > global_position.y


func _rect(c: Dictionary, y: float) -> Rect2:
	return Rect2(float(c["x"]) - SIZE.x * 0.5, y - SIZE.y * 0.5, SIZE.x, SIZE.y)


func clearance(p: Vector2, r: float) -> float:
	if _start < 0.0:
		return INF
	var best := INF
	for c in _crates:
		if c["dead"] or float(c["push"]) >= 0.0:
			continue
		var y := _crate_y(c, t)
		if not _gone(y):
			best = minf(best, Obstacle.rect_dist(p, _rect(c, y)) - r)
	return best


func danger_at(_p: Vector2, _dt: float, _r: float = 24.0) -> bool:
	return false


func sim_step(st: Dictionary, dt: float) -> void:
	if _start < 0.0:
		return
	var p: Vector2 = st["pos"]
	var used: Dictionary = st["used"]
	for i in _crates.size():
		var c := _crates[i]
		if c["dead"] or float(c["push"]) >= 0.0:
			continue
		var y := _crate_y(c, t + dt * speed_scale)
		var ahead := p.y - y
		if _gone(y) or ahead > PUSH or ahead < -SIZE.y:
			continue
		var key := [self, i]
		if used.has(key):
			continue
		if ahead > 0.0 and int(st["pole"]) == int(c["pole"]):
			used[key] = true
		elif Obstacle.rect_dist(p, _rect(c, y)) < 34.0:
			st["hit"] = true
			return


func hit_origin(p: Vector2) -> Vector2:
	return Vector2(160.0 if p.x < 360.0 else 560.0, p.y)


func _tick(_dt: float) -> void:
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	var p := pl.global_position
	if _start < 0.0:
		if p.y - global_position.y < trigger:
			_start = t
			AudioManager.play("mech_crane", -4.0, 1.2)
		return
	for c in _crates:
		if c["dead"] or float(c["push"]) >= 0.0:
			continue
		var y := _crate_y(c, t)
		var ahead := p.y - y
		if _gone(y):
			c["dead"] = true
		elif ahead > 0.0 and ahead < PUSH and pl.pole == int(c["pole"]):
			c["push"] = t
			AudioManager.play("repel", -6.0, 0.9)
			WorldManager.report("smash", Vector2(p.x, p.y))


func _on_hit_player(pl: MagnetBall) -> void:
	for c in _crates:
		if not c["dead"] and float(c["push"]) < 0.0 and Obstacle.rect_dist(pl.global_position, _rect(c, _crate_y(c, t))) < pl.radius + 4.0:
			c["dead"] = true
			if c.has("node"):
				Vfx.shards((c["node"] as Node3D).global_position, Color("c9772b"), 12, 3.0, 0.09, false)
	AudioManager.play("crumble", -5.0, 0.9)


## Импульс сбрасывает с ленты все ящики, которые уже едут.
func on_pulse(_origin: Vector2) -> void:
	if _start < 0.0:
		return
	for c in _crates:
		if not c["dead"] and float(c["push"]) < 0.0:
			c["push"] = t


func _build_view(root: Node3D) -> void:
	var th := theme
	var L := length * Theme3D.U
	var steel := th.mat_metal(Color(0.3, 0.33, 0.4), 0.5)
	_belt_mat = th.new_glow(Color(0.75, 0.8, 0.9), 1, 0.12)
	_belt_mat.set_shader_parameter("freq", L * 1.4)
	_belt_mat.set_shader_parameter("speed", 0.0)
	var belt := th.mi(th.quad_mesh(Vector2(5.9, L)), _belt_mat, Vector3(0, L * 0.5, Theme3D.FLOOR_Z + 0.012), root)
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for y in [0.0, L]:
		th.mi(th.box_mesh(Vector3(6.3, 0.22, 0.05)), steel, Vector3(0, y, Theme3D.FLOOR_Z + 0.03), root)
	# Люк на ближнем краю: сюда уходят ящики
	th.mi(th.box_mesh(Vector3(6.0, 0.1, 0.06)), th.mat_neon(Clarity.hot("plastic"), 0.8), Vector3(0, -0.16, Theme3D.FLOOR_Z + 0.03), root)
	for c in _crates:
		var n := Node3D.new()
		n.position = Vector3((float(c["x"]) - 360.0) * Theme3D.U, float(c["off"]) * Theme3D.U, Theme3D.FLOOR_Z)
		root.add_child(n)
		var S := SIZE * Theme3D.U
		th.mi(th.box_mesh(Vector3(S.x, S.y, 0.72)), th.mat_metal(Color("c9772b"), 0.55), Vector3(0, 0, 0.37), n)
		th.mi(th.box_mesh(Vector3(S.x * 0.86, S.y + 0.03, 0.5)), th.mat_gloss(th.pole_color(int(c["pole"])), 0.45), Vector3(0, 0, 0.37), n)
		th.mi(th.box_mesh(Vector3(S.x * 0.86, S.y * 0.8, 0.03)), th.mat_gloss(th.pole_color(int(c["pole"])), 0.45), Vector3(0, 0, 0.745), n)
		th.sign(Magnetism.pole_letter(int(c["pole"])), 330, Color.WHITE, n, Vector3(0, 0, 0.78), Color(0.05, 0.04, 0.1)).scale = Vector3(1.6, 1.6, 1.0)
		c["node"] = n
		_nodes.append(n)


func _update_view(_delta: float) -> void:
	_belt_mat.set_shader_parameter("speed", -speed * Theme3D.U * 1.4 if _start >= 0.0 else 0.0)
	for c in _crates:
		var n: Node3D = c["node"]
		var push: float = c["push"]
		if push < 0.0:
			n.visible = not c["dead"]
			if _start >= 0.0:
				n.position.y = -(_crate_y(c, t) - global_position.y) * Theme3D.U
			continue
		var k := (t - push) / FLY
		n.visible = k < 1.0
		var out := signf(float(c["x"]) - 360.0)
		n.position.x = (float(c["x"]) - 360.0) * Theme3D.U + out * 3.4 * k
		n.position.z = Theme3D.FLOOR_Z + sin(minf(k, 1.0) * PI * 0.5) * 1.1
		n.rotation.y = out * k * 1.6
