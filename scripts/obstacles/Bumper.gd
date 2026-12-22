class_name Bumper
extends BallMod
## Бампер (Chaos Arena). Пинбольная кнопка посреди трассы: шар, который задел её на перелёте,
## получает толчок к стене своего полюса, очки и +1 к комбо. Не ранит. Каждый бампер — один раз.
## JSON: {"type":"bumper","pos":[360,d],"left":"blue","radius":62,"power":900}

var radius := 62.0
var power := 900.0
## Полюс левой стены: туда бампер толкает шар этого полюса.
var left: int = Magnetism.Pole.BLUE

var _used := false
var _hit_t := -10.0
var _cap: Node3D
var _mat: StandardMaterial3D


func _init() -> void:
	reason = "bumper"
	hint_kind = "bumper"


func _configure(d: Dictionary) -> void:
	radius = float(d.get("radius", radius))
	power = float(d.get("power", power))
	left = Magnetism.pole_from_string(str(d.get("left", "blue")))


func reach() -> float:
	return radius + 40.0


func _dir(p: int) -> float:
	return -1.0 if p == left else 1.0


func _tick(_dt: float) -> void:
	if _used:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive or pl.global_position.distance_to(global_position) > radius + pl.radius:
		return
	_used = true
	_hit_t = t
	pl.kick(Vector2(_dir(pl.pole) * power, 0))
	AudioManager.play("land", -2.0, 1.9)
	if view:
		Vfx.shock(view.global_position, Color.WHITE, 1.3, 0.25)
	WorldManager.report("bounce", pl.global_position)


func sim_step(st: Dictionary, _dt: float) -> void:
	var used: Dictionary = st["used"]
	if _used or used.has(self) or (st["pos"] as Vector2).distance_to(global_position) > radius + 24.0:
		return
	used[self] = true
	st["side"] = float(st["side"]) + _dir(int(st["pole"])) * power


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var R := radius * Theme3D.U
	var ink := th.mat_neon(Color(0.05, 0.03, 0.08), 0.0)
	th.mi(th.cyl_mesh(R * 1.12, R * 1.12, 0.1, 28), ink, Vector3(0, 0, Theme3D.FLOOR_Z + 0.05), root).rotation.x = PI * 0.5
	_cap = Node3D.new()
	_cap.position.z = Theme3D.FLOOR_Z + 0.1
	root.add_child(_cap)
	th.mi(th.cyl_mesh(R * 0.72, R * 0.86, 0.24, 28), th.mat_gloss(Color(1, 1, 1), 0.3), Vector3(0, 0, 0.12), _cap).rotation.x = PI * 0.5
	_mat = th.new_neon(Color("ff6fd0"), 1.0)     # розовый с белым: безопасное в этом мире
	th.mi(th.cyl_mesh(R * 0.58, R * 0.98, 0.12, 28), _mat, Vector3(0, 0, 0.27), _cap).rotation.x = PI * 0.5
	var star := th.mi(th.star_mesh(5, R * 0.42, R * 0.18), ink, Vector3(0, 0, 0.345), _cap)
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(_delta: float) -> void:
	var k := t - _hit_t
	var sq := 0.5 * exp(-8.0 * k) * cos(k * 26.0) if k < 1.2 else 0.0
	_cap.scale = Vector3(1.0 + sq * 0.35, 1.0 + sq * 0.35, 1.0 - sq)
	_mat.emission_energy_multiplier = 0.1 if _used and k > 0.4 else (2.5 if k < 0.4 else 0.35 + 0.2 * sin(t * 5.0))
