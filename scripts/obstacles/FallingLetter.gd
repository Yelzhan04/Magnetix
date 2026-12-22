class_name FallingLetter
extends BallMod
## Летящая буква (Chaos Arena). На половину трассы падает большая буква N или S: сначала WARN с
## растёт тень. Лежащая буква — препятствие. Но магнит работает и на неё: если у шара тот же
## полюс, буква за PUSH px отскакивает на другую половину. Чужая буква остаётся лежать.
## JSON: {"type":"letter","pos":[150,d],"pole":"blue","trigger":900,"warn":0.9}

const FALL := 0.25
const HOP := 0.35
const PUSH := 380.0
const SIZE := 150.0

var pole: int = Magnetism.Pole.BLUE
var trigger := 900.0
var warn_t := 0.9

var _start := -1.0
var _landed := false
var _hop_at := -1.0
var _broken := false
var _body: Node3D
var _shadow_mat: StandardMaterial3D
var _warn: MeshInstance3D
var _warn_mat: ShaderMaterial


func _init() -> void:
	reason = "letter"
	hint_kind = "letter"


func _configure(d: Dictionary) -> void:
	pole = Magnetism.pole_from_string(str(d.get("pole", "blue")))
	trigger = maxf(700.0, float(d.get("trigger", trigger)))
	warn_t = maxf(0.9, float(d.get("warn", warn_t)))


func reach() -> float:
	return SIZE * 0.5 + 60.0


func _land_at() -> float:
	return _start + warn_t + FALL


## Где буква в момент tt, если отскочила в момент hop (hop < 0 — ещё нет).
func _rect(tt: float, hop: float) -> Rect2:
	var x := global_position.x
	if hop >= 0.0:
		x = lerpf(x, 720.0 - x, clampf((tt - hop) / HOP, 0.0, 1.0))
	return Rect2(x - SIZE * 0.5, global_position.y - SIZE * 0.5, SIZE, SIZE)


## Буква в воздухе (отскок) не опасна.
func _solid(tt: float, hop: float) -> bool:
	return tt >= _land_at() and (hop < 0.0 or tt >= hop + HOP)


func _pushes(p: Vector2, p_pole: int) -> bool:
	var ahead := p.y - global_position.y
	return p_pole == pole and ahead > 0.0 and ahead < PUSH and (p.x < 360.0) == (global_position.x < 360.0)


func clearance(p: Vector2, r: float) -> float:
	if _broken or _start < 0.0 or not _solid(t, _hop_at):
		return INF
	return Obstacle.rect_dist(p, _rect(t, _hop_at)) - r


func danger_at(_p: Vector2, _dt: float, _r: float = 24.0) -> bool:
	return false


func sim_step(st: Dictionary, dt: float) -> void:
	if _broken or _start < 0.0:
		return
	var tt := t + dt * speed_scale
	var used: Dictionary = st["used"]
	var hop: float = used.get(self, _hop_at)
	var p: Vector2 = st["pos"]
	if hop < 0.0 and tt >= _land_at() and _pushes(p, int(st["pole"])):
		hop = tt
		used[self] = hop
	if _solid(tt + 0.05, hop) and Obstacle.rect_dist(p, _rect(tt, hop)) < 36.0:
		st["hit"] = true


func hit_origin(_p: Vector2) -> Vector2:
	return _rect(t, _hop_at).get_center()


func _tick(_dt: float) -> void:
	if _broken:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive:
		return
	var ahead := pl.global_position.y - global_position.y
	if _start < 0.0:
		if ahead < trigger and ahead > 0.0:
			_start = t
			AudioManager.play("warn_cargo", -8.0, 1.25)
		return
	if not _landed and t >= _land_at():
		_landed = true
		AudioManager.play("crusher", -7.0, 1.3)
		if view:
			Vfx.burst(view.global_position + Vector3(0, 0, Theme3D.FLOOR_Z + 0.05), Color(1, 0.95, 0.8), 14, 2.6, 0.4, 0.09)
	if _landed and _hop_at < 0.0 and _pushes(pl.global_position, pl.pole):
		_hop_at = t
		AudioManager.play("repel", -5.0, 1.1)
		WorldManager.report("bounce", pl.global_position)


func _on_hit_player(_pl: MagnetBall) -> void:
	_break()


func on_pulse(_origin: Vector2) -> void:
	if _start >= 0.0:
		_break()


func _break() -> void:
	if _broken:
		return
	_broken = true
	AudioManager.play("crumble", -5.0, 1.2)
	if view:
		Vfx.shards(_body.global_position, theme.pole_color(pole), 14, 3.0, 0.09, false)
		_body.visible = false
		_warn.visible = false
		_shadow_mat.albedo_color.a = 0.0


func _build_view(root: Node3D) -> void:
	var th := theme
	var S := SIZE * Theme3D.U
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.albedo_color = Color(0, 0, 0, 0)
	var sh := th.mi(th.quad_mesh(Vector2(S, S)), _shadow_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.014), root)
	sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_warn_mat = th.new_glow(Clarity.hot(th.kind), 7, 0.0)
	_warn = th.mi(th.quad_mesh(Vector2(S * 1.15, S * 1.15)), _warn_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.016), root)
	_warn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_body = Node3D.new()
	root.add_child(_body)
	# Плитка-кубик с буквой полюса, толстый тёмный контур снизу
	var c := th.pole_color(pole)
	th.mi(th.box_mesh(Vector3(S * 1.06, S * 1.06, 0.12)), th.mat_neon(Color(0.05, 0.03, 0.08), 0.0), Vector3(0, 0, 0.06), _body)
	th.mi(th.box_mesh(Vector3(S * 0.94, S * 0.94, 0.42)), th.mat_gloss(c, 0.5), Vector3(0, 0, 0.27), _body)
	th.sign(Magnetism.pole_letter(pole), 440, Color.WHITE, _body, Vector3(0, 0, 0.5), Color(0.05, 0.03, 0.08)).scale = Vector3(1.7, 1.7, 1.0)
	_body.visible = false


func _update_view(_delta: float) -> void:
	if _broken or _start < 0.0:
		return
	var k := t - _start
	_body.visible = k > warn_t - 0.35
	if k < warn_t + FALL:
		var a := clampf(k / warn_t, 0.0, 1.0)
		_shadow_mat.albedo_color.a = 0.15 + 0.4 * a
		_warn_mat.set_shader_parameter("strength", (0.8 + 0.7 * a) * (1.0 if fmod(k, 0.2) < 0.1 else 0.5))
		_warn.scale = Vector3.ONE * lerpf(1.7, 1.0, a)
		_body.position.z = lerpf(6.0, Theme3D.FLOOR_Z, clampf((k - warn_t + 0.35) / (0.35 + FALL), 0.0, 1.0))
		return
	_warn_mat.set_shader_parameter("strength", 0.0)
	_shadow_mat.albedo_color.a = 0.0
	var land := t - _land_at()
	var sq := 0.35 * exp(-7.0 * land) * cos(land * 22.0)   # пружинит после падения
	var z := 0.0
	var x := 0.0
	if _hop_at >= 0.0:
		var h := clampf((t - _hop_at) / HOP, 0.0, 1.0)
		x = (720.0 - 2.0 * global_position.x) * Theme3D.U * h
		z = sin(h * PI) * 1.3
		_body.rotation.y = h * TAU * signf(x)
	_body.scale = Vector3(1.0 + sq * 0.5, 1.0 + sq * 0.5, 1.0 - sq)
	_body.position = Vector3(x, 0, Theme3D.FLOOR_Z + z)
