@tool
class_name Spikes
extends Hazard
## Полоса шипов. Начало координат — середина основания, острия смотрят в локальный -Y.
## Поворот 90° — острия вправо (на левую стену), -90° — влево (на правую стену).

@export var size: Vector2 = Vector2(200, 34):
	set(v):
		size = v
		_refresh()

@export var spike_width: float = 28.0:
	set(v):
		spike_width = maxf(8.0, v)
		_refresh()

## Хитбокс чуть меньше картинки, чтобы смерть ощущалась честной. [ДОГАДКА]
@export_range(0.3, 1.0) var hitbox_height: float = 0.7

var _shape: CollisionShape2D
var _fx: Node2D
var _time := 0.0
var view: Node3D


func _init() -> void:
	reason = "Шипы"


func _ready() -> void:
	super()
	_shape = CollisionShape2D.new()
	_shape.shape = RectangleShape2D.new()
	add_child(_shape, false, Node.INTERNAL_MODE_FRONT)
	if not Engine.is_editor_hint() and Stage3D.current:
		visible = false
		view = Stage3D.current.theme.make_spikes(size, spike_width)
		view.set_meta("kind", "Spikes")
		view.position = Theme3D.to3d(global_position)
		view.rotation.z = -global_rotation
		Stage3D.current.add_view(view)
		_refresh()
		return
	_fx = Magnetism.make_fx_layer(self, _draw_fx, -1)
	_refresh()


## Расстояние от шара до зубьев (прямоугольник хитбокса в локальных координатах).
func clearance(p: Vector2, r: float) -> float:
	var lp := to_local(p)
	var h := size.y * hitbox_height
	var rect := Rect2(-size.x * 0.5 + 4.0, -h, size.x - 8.0, h)
	var dx := maxf(maxf(rect.position.x - lp.x, 0.0), lp.x - rect.end.x)
	var dy := maxf(maxf(rect.position.y - lp.y, 0.0), lp.y - rect.end.y)
	return Vector2(dx, dy).length() - r


func _refresh() -> void:
	if _shape:
		var h := size.y * hitbox_height
		(_shape.shape as RectangleShape2D).size = Vector2(maxf(size.x - 8.0, 4.0), h)
		_shape.position = Vector2(0, -h * 0.5)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if view:
		return
	# Основа статична; анимируется только свечение (и только в неоновых стилях)
	if _fx and TrackStyles.current().additive_fx and _fx.is_visible_in_tree():
		_fx.queue_redraw()


func _draw() -> void:
	var st := TrackStyles.current()
	st.set_frame(self, Transform2D.IDENTITY)
	st.draw_spikes(self, size, spike_width, _time)


func _draw_fx() -> void:
	var st := TrackStyles.current()
	st.set_frame(_fx, Transform2D.IDENTITY)
	st.draw_spikes_fx(_fx, size, spike_width, _time)
