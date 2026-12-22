class_name MovingPlatform
extends Node2D
## F) Движущаяся платформа — магнитная поверхность (синяя/красная/нейтральная),
## плавно ездит по горизонтали или вертикали (синусоида). На ней можно «ехать».
## Замедление времени действует и на платформы.
## JSON: {"type":"platform","pos":[x,d],"size":[40,360],"pole":"blue","axis":"x","amp":160,"period":3.2}

const SURFACE_SCENE := preload("res://scenes/gameplay/MagneticSurface.tscn")

var surface: MagneticSurface
var axis := "x"
var amp := 160.0
var period := 3.2
var t := 0.0
var _rail: MeshInstance3D
var _snd_side := 0


func configure(d: Dictionary) -> void:
	surface = SURFACE_SCENE.instantiate()
	surface.pole = Magnetism.pole_from_string(str(d.get("pole", "blue"))) as Magnetism.Pole
	surface.size = Obstacle.vec(d.get("size"), Vector2(40, 360))
	surface.strength = float(d.get("strength", 1.0))
	surface.moving = true
	axis = str(d.get("axis", "x"))
	amp = float(d.get("amp", amp))
	period = maxf(0.5, float(d.get("period", period)))
	t = float(d.get("phase", 0.0)) * period


func _exit_tree() -> void:
	if _rail and is_instance_valid(_rail):
		_rail.queue_free()


func _ready() -> void:
	surface.hint_kind = "platform"   # обучение при первой встрече (MechanicIntro)
	add_child(surface)
	_apply()
	if Stage3D.current:
		var th := Stage3D.current.theme
		# Направляющая на полу: видно, куда ездит платформа
		var len := amp * 2.0 * Theme3D.U
		var sz := Vector2(len + surface.size.x * Theme3D.U, 0.06) if axis == "x" else Vector2(0.06, len + surface.size.y * Theme3D.U)
		_rail = th.mi(th.quad_mesh(sz), th.new_glow(th.pole_color(surface.pole), 0, 0.35), Theme3D.to3d(global_position, Theme3D.FLOOR_Z + 0.012), null)
		_rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Stage3D.current.add_view(_rail)
		_rail.global_position = Theme3D.to3d(global_position, Theme3D.FLOOR_Z + 0.012)


func offset_at(tt: float) -> Vector2:
	var s := sin(TAU * tt / period) * amp
	return Vector2(s, 0) if axis == "x" else Vector2(0, s)


func _apply() -> void:
	surface.position = offset_at(t)


func _physics_process(delta: float) -> void:
	t += delta * Obstacle.speed_scale
	_apply()
	var side := 1 if cos(TAU * t / period) >= 0.0 else -1
	if side == _snd_side:
		return
	var pl := get_tree().get_first_node_in_group(&"player") as Node2D if _snd_side != 0 else null   # разворот платформы рядом с шаром
	if pl and absf(pl.global_position.y - global_position.y) < 700.0:
		AudioManager.play("mech_slide", -13.0)
	_snd_side = side
