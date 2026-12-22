class_name PolarityGate
extends BallMod
## Ворота полярности (Поп-арт, Color Switch Gate). Цветная завеса во всю ширину трассы:
## пропускает шар только своего цвета (N — синий, S — красный). Свой цвет — «PERFECT!», очки и
## +1 к комбо. Чужой — минус 1 HP, завеса лопается. С "cycle" ворота сами меняют цвет каждые
## cycle секунд; за 0.8 с до смены мигают цветом следующего. Это не «ловушка по таймингу»:
## цвет шара выбирает игрок — нужно оказаться у стены нужного цвета до ворот.
## JSON: {"type":"pgate","pos":[360,d],"pole":"blue","cycle":0}

const THICK := 18.0
const WARN := 0.8

var pole: int = Magnetism.Pole.BLUE
var cycle := 0.0
var done := false

var _curtain_mat: ShaderMaterial
var _post_mats: Array[StandardMaterial3D] = []
var _label: Label3D
var _root: Node3D


func _init() -> void:
	reason = "wrong_gate"
	hint_kind = "pgate"


func _configure(d: Dictionary) -> void:
	pole = Magnetism.pole_from_string(str(d.get("pole", "blue")))
	cycle = float(d.get("cycle", 0.0))


func reach() -> float:
	return THICK + 40.0


func pole_at(tt: float) -> int:
	if cycle <= 0.0:
		return pole
	return pole if int(floorf(tt / cycle)) % 2 == 0 else Magnetism.opposite(pole)


func _crossing(p: Vector2, r: float) -> bool:
	return absf(p.y - global_position.y) < THICK + r * 0.5


func _tick(_dt: float) -> void:
	if done:
		return
	var pl := near.player(self)
	if pl == null or not pl.alive or not _crossing(pl.global_position, pl.radius):
		return
	done = true
	var at := pl.global_position
	# 2.0: если ворота сменили цвет буквально перед шаром (< 0.12 с), прежний цвет тоже
	# проходит — игрок не успел бы среагировать, это была бы несправедливая потеря HP.
	if pl.pole == pole_at(t) or pl.pole == pole_at(maxf(0.0, t - 0.12 * speed_scale)):
		AudioManager.play("gate_open", -4.0, 1.3)
		if view:
			Vfx.shock(Theme3D.to3d(at), Color.WHITE, 1.2, 0.3)
			Vfx.burst(Theme3D.to3d(at), _color(pole_at(t)), 18, 3.0, 0.4, 0.08)
		WorldManager.report("gate_pass", at)
	else:
		pl.take_hit(reason, false, Vector2(at.x, global_position.y + 40.0))
		AudioManager.play("shield_break", -4.0)
		if view:
			Vfx.shards(Theme3D.to3d(at), _color(pole_at(t)), 16, 3.5, 0.07, false)
	if _root:
		_root.visible = false


func sim_step(st: Dictionary, dt: float) -> void:
	if done:
		return
	if _crossing(st["pos"], 24.0) and int(st["pole"]) != pole_at(t + dt * speed_scale):
		st["hit"] = true


func on_pulse(_origin: Vector2) -> void:
	pass


func _color(p: int) -> Color:
	return theme.pole_color(p) if theme else Magnetism.pole_color(p)


func _build_view(root: Node3D) -> void:
	var th := theme
	_root = Node3D.new()
	root.add_child(_root)
	var W := 640.0 * Theme3D.U
	var c := _color(pole)
	_curtain_mat = th.new_glow(c, 1, 0.55)
	_curtain_mat.set_shader_parameter("freq", 6.0)
	_curtain_mat.set_shader_parameter("speed", 1.2)
	# Завеса стоит поперёк трассы
	var cur := th.mi(th.quad_mesh(Vector2(W, Theme3D.WALL_H + 0.2)), _curtain_mat, Vector3(0, 0, Theme3D.FLOOR_Z + (Theme3D.WALL_H + 0.2) * 0.5), _root)
	cur.rotation.x = PI * 0.5
	cur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fl := th.mi(th.quad_mesh(Vector2(W, THICK * 2.0 * Theme3D.U)), _curtain_mat, Vector3(0, 0, Theme3D.FLOOR_Z + 0.012), _root)
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 0.0, 1.0]:
		var m := th.new_neon(c, 1.6)
		_post_mats.append(m)
		th.mi(th.box_mesh(Vector3(0.12, 0.12, Theme3D.WALL_H + 0.3)), m, Vector3(sx * W * 0.5, 0, Theme3D.FLOOR_Z + (Theme3D.WALL_H + 0.3) * 0.5), _root)
	# Тёмная рама отделяет завесу от пёстрого пола
	var ink := th.mat_neon(Color(0.06, 0.04, 0.1), 0.0)
	th.mi(th.box_mesh(Vector3(W + 0.2, 0.2, 0.14)), ink, Vector3(0, 0, Theme3D.FLOOR_Z + Theme3D.WALL_H + 0.36), _root)
	th.mi(th.box_mesh(Vector3(W, 0.09, 0.03)), ink, Vector3(0, -THICK * Theme3D.U - 0.05, Theme3D.FLOOR_Z + 0.02), _root)
	_label = th.label(Magnetism.pole_letter(pole), 140, Color.WHITE, _root, Vector3(0, -0.45, Theme3D.FLOOR_Z + 0.02), Color(0.1, 0.06, 0.16))
	_label.rotation.z = 0.0


func _update_view(_delta: float) -> void:
	if done:
		return
	var p := pole_at(t)
	var show := p
	if cycle > 0.0 and fposmod(t, cycle) > cycle - WARN and fmod(t, 0.2) < 0.1:
		show = Magnetism.opposite(p)
	var c := _color(show)
	_curtain_mat.set_shader_parameter("color", c)
	for m in _post_mats:
		m.albedo_color = c
		m.emission = c
	_label.text = Magnetism.pole_letter(show)
