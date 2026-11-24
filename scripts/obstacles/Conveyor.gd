class_name Conveyor
extends BallMod
## Конвейер (Фабрика). Лента на участке стены: пока шар катится по ней (прилип к этой стене),
## скорость вперёд умножается на mult — быстрая лента (>1) проносит через ритм прессов раньше,
## обратная (<1) тормозит. Лента на стене одного цвета действует только на шар этого цвета —
## это и есть «магнитный конвейер»: сменил полярность — слетел с ленты.
## JSON: {"type":"conveyor","side":"L","pos":[0,d],"length":700,"mult":1.45}

const LANE := 62.0

var side := "L"
var length := 700.0
var mult := 1.45

var on_belt := false
var _belt_mat: ShaderMaterial
var _floor_mat: ShaderMaterial
var _rollers: Array[Node3D] = []


func _init() -> void:
	reason = "Конвейер"
	hint_kind = "conveyor"


func _configure(d: Dictionary) -> void:
	side = str(d.get("side", side))
	length = float(d.get("length", length))
	mult = clampf(float(d.get("mult", mult)), 0.5, 1.6)


func _ready() -> void:
	position.x = Obstacle.wall_x(side)
	super._ready()


func reach() -> float:
	return length * 0.5 + 40.0


func _on(p: Vector2) -> bool:
	return BallMod.in_wall_lane(p, side, LANE) and absf(p.y - global_position.y) < length * 0.5


func _tick(_dt: float) -> void:
	var pl := near.player(self)
	var now := pl != null and pl.alive and _on(pl.global_position)
	if now:
		pl.mod_fwd *= mult
	if now != on_belt:
		on_belt = now
		if now:
			AudioManager.play("speed" if mult > 1.0 else "slowmo", -10.0, 1.3)


func sim_step(st: Dictionary, _dt: float) -> void:
	if _on(st["pos"]):
		st["fwd_mult"] = float(st["fwd_mult"]) * mult


func on_pulse(_origin: Vector2) -> void:
	pass


func _build_view(root: Node3D) -> void:
	var th := theme
	var s := Obstacle.inward(side)
	var L := length * Theme3D.U
	var fast := mult >= 1.0
	var c := Color("f7c613") if fast else Color("ff5b3a")
	# Лента вдоль грани стены (бегущие полосы) и такая же дорожка на полу
	_belt_mat = th.new_glow(c, 1, 0.8)
	_belt_mat.set_shader_parameter("freq", length / 45.0)
	var belt := th.mi(th.quad_mesh(Vector2(Theme3D.WALL_H * 0.6, L)), _belt_mat, Vector3(s * 0.03, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.45), root)
	belt.rotation.y = PI * 0.5
	belt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_floor_mat = th.new_glow(c, 1, 0.45)
	_floor_mat.set_shader_parameter("freq", length / 60.0)
	var fl := th.mi(th.quad_mesh(Vector2(LANE * Theme3D.U, L)), _floor_mat, Vector3(s * LANE * Theme3D.U * 0.5, 0, Theme3D.FLOOR_Z + 0.013), root)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Валы на концах ленты
	for k in [-1.0, 1.0]:
		var r := th.mi(th.cyl_mesh(0.09, 0.09, Theme3D.WALL_H * 0.7, 12), th.mat_metal(Color(0.6, 0.62, 0.66), 0.3), Vector3(s * 0.08, k * L * 0.5, Theme3D.FLOOR_Z + Theme3D.WALL_H * 0.45), root)
		r.rotation.x = PI * 0.5
		_rollers.append(r)
	var n := maxi(1, int(length / 350.0))
	for i in n:
		var y := -L * 0.5 + (i + 0.5) * L / n
		var arrows := "^ ^ ^" if fast else "v v v"
		th.label(arrows, 64, c, root, Vector3(s * 0.75, y, Theme3D.FLOOR_Z + 0.02), Color(0, 0, 0, 0.6))


func _update_view(_delta: float) -> void:
	var sp := (mult - 1.0) * 6.0
	_belt_mat.set_shader_parameter("speed", -sp)
	_floor_mat.set_shader_parameter("speed", -sp)
	_floor_mat.set_shader_parameter("strength", 0.75 if on_belt else 0.4)
	for r in _rollers:
		r.rotation.y = t * sp
