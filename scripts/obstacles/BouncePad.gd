class_name BouncePad
extends BallMod
## Батут (Поп-арт). Пружинная панель на стене: шар, коснувшийся её, отлетает на другую сторону
## трассы, и его полярность меняется сама — шар прилипает к противоположной стене. «BOING!»
## Перебрасывает через опасность у своей стены — или прямо к опасности у другой (тогда — тап).
## JSON: {"type":"bounce","side":"L","pos":[0,d],"length":180,"power":1350}

const DEPTH := 52.0

var side := "L"
var length := 180.0
var power := 1350.0

var _cool := 0.0
var _squash := 0.0
var _pad: Node3D
var _pad_mat: StandardMaterial3D


func _init() -> void:
	reason = "bounce"
	hint_kind = "bounce"


func _configure(d: Dictionary) -> void:
	side = str(d.get("side", side))
	length = float(d.get("length", length))
	power = float(d.get("power", power))


func _ready() -> void:
	position.x = Obstacle.wall_x(side)
	super._ready()


func reach() -> float:
	return length * 0.5 + 40.0


func _touches(p: Vector2) -> bool:
	return BallMod.in_wall_lane(p, side, DEPTH + 30.0) and absf(p.y - global_position.y) < length * 0.5


func _tick(dt: float) -> void:
	_cool = maxf(0.0, _cool - dt)
	_squash = move_toward(_squash, 0.0, dt * 4.0)
	if _cool > 0.0:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive or not _touches(pl.global_position):
		return
	_cool = 0.6
	_squash = 1.0
	var dir := Obstacle.inward(side)
	pl.velocity.x = 0.0
	pl.kick(Vector2(dir * power, 0))
	pl.force_flip(false)
	AudioManager.play("land", -2.0, 1.6)
	AudioManager.play("whoosh", -6.0, 1.3)
	if view:
		Vfx.burst(Theme3D.to3d(pl.global_position), Color("ffe14d"), 14, 3.0, 0.35, 0.08)
	WorldManager.report("bounce", pl.global_position)


func sim_step(st: Dictionary, _dt: float) -> void:
	if st["used"].has(self) or _cool > 0.0:
		return
	if _touches(st["pos"]):
		st["used"][self] = true
		st["side"] = Obstacle.inward(side) * power
		st["pole"] = Magnetism.opposite(int(st["pole"]))


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var s := Obstacle.inward(side)
	var L := length * Theme3D.U
	var D := DEPTH * Theme3D.U
	_pad = Node3D.new()
	root.add_child(_pad)
	# Пружины и подушка
	for k in 3:
		var y := (k - 1) * L * 0.32
		var spring := th.mi(th.torus_mesh(0.05, 0.08, 10), th.mat_metal(Color(0.85, 0.86, 0.9), 0.2), Vector3(s * D * 0.35, y, Theme3D.FLOOR_Z + 0.35), _pad)
		spring.rotation.z = PI * 0.5
	_pad_mat = th.new_neon(Color("ff5fa2"), 0.6)
	th.mi(th.box_mesh(Vector3(D * 0.4, L, Theme3D.WALL_H * 0.75)), _pad_mat, Vector3(s * D * 0.75, 0, Theme3D.FLOOR_Z + 0.4), _pad)
	# Белая кромка: на чёрно-белом экране розовое не отличить от пола
	for z in [0.0, Theme3D.WALL_H * 0.78]:
		th.mi(th.box_mesh(Vector3(D * 0.5, L + 0.08, 0.07)), th.mat_neon(Color.WHITE, 0.3), Vector3(s * D * 0.75, 0, Theme3D.FLOOR_Z + 0.04 + z), _pad)
	var arrow := th.sign(">>" if s > 0 else "<<", 90, Color("ffe14d"), root, Vector3(s * (D + 0.45), 0, Theme3D.FLOOR_Z + 0.02), Color(0.1, 0.06, 0.16))
	arrow.rotation.z = 0.0
	var glow := th.mi(th.quad_mesh(Vector2(D * 1.6, L)), th.new_glow(Color("ff5fa2"), 1, 0.4), Vector3(s * D * 0.8, 0, Theme3D.FLOOR_Z + 0.012), root)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_view(_delta: float) -> void:
	var s := Obstacle.inward(side)
	# Сжатие пружины и отскок
	_pad.position.x = -s * 0.12 * _squash * (1.0 if _squash > 0.6 else -0.5)
	_pad_mat.emission_energy_multiplier = 0.6 + 4.0 * _squash + 0.3 * sin(t * 5.0)
