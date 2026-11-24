class_name GameCamera
extends Camera2D
## Камера следует за шаром по оси движения и смотрит вперёд.
## Двигается в шаге физики вместе с шаром; Godot интерполирует обоих — плавно на любом экране.

@export var target: Node2D
## На сколько пикселей камера смотрит вперёд шара (шар в нижней части экрана).
@export var lead: float = 300.0
@export var follow_speed: float = 9.0
## Фиксировать поперечную ось (центр коридора).
@export var lock_cross_axis: bool = true
@export var cross_axis_value: float = 360.0
## Лёгкий наклон камеры в сторону полёта шара, px.
@export var side_sway: float = 18.0

var _shake := 0.0
var _t := 0.0


# С включённой интерполяцией физики Godot сам ведёт Camera2D в физическом шаге
# и сглаживает её между кадрами, поэтому вся логика — в _physics_process.


func snap() -> void:
	if target:
		global_position = _desired()
		reset_smoothing()
		reset_physics_interpolation()


func shake(amount: float = 1.0) -> void:
	_shake = maxf(_shake, amount)


func _target_pos() -> Vector2:
	return target.global_position


func _desired() -> Vector2:
	var fwd: Vector2 = target.get("forward_dir") if target.get("forward_dir") != null else Vector2.UP
	var tp := _target_pos()
	var p := tp + fwd * lead
	if lock_cross_axis:
		if absf(fwd.x) < absf(fwd.y):
			p.x = cross_axis_value + clampf((tp.x - cross_axis_value) / 300.0, -1.0, 1.0) * side_sway
		else:
			p.y = cross_axis_value
	return p


func _physics_process(delta: float) -> void:
	_t += delta
	if target:
		global_position = global_position.lerp(_desired(), 1.0 - exp(-follow_speed * delta))
	if _shake > 0.0:
		# Гладкая тряска на синусах вместо случайных рывков
		var k := _shake * _shake * 22.0
		offset = Vector2(sin(_t * 47.0) + sin(_t * 31.0) * 0.5, cos(_t * 43.0) + sin(_t * 23.0) * 0.5) * k
		_shake = move_toward(_shake, 0.0, delta * 2.5)
	else:
		offset = Vector2.ZERO


func _ready() -> void:
	process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
