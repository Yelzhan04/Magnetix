@tool
class_name Finish
extends Area2D
## Финишная линия.

signal reached

@export var size: Vector2 = Vector2(640, 40):
	set(v):
		size = v
		_refresh()

var _shape: CollisionShape2D
var _fx: Node2D
var _time := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = Magnetism.LAYER_PLAYER
	_shape = CollisionShape2D.new()
	_shape.shape = RectangleShape2D.new()
	add_child(_shape, false, Node.INTERNAL_MODE_FRONT)
	if not Engine.is_editor_hint() and Stage3D.current:
		visible = false
		var v := Stage3D.current.theme.make_finish(size)
		v.position = Theme3D.to3d(global_position)
		Stage3D.current.add_view(v)
		_refresh()
		if not Engine.is_editor_hint():
			body_entered.connect(_on_body_entered)
		return
	_fx = Magnetism.make_fx_layer(self, _draw_fx, 1)
	_refresh()
	if not Engine.is_editor_hint():
		body_entered.connect(_on_body_entered)


func _refresh() -> void:
	if _shape:
		(_shape.shape as RectangleShape2D).size = size
	queue_redraw()


func _on_body_entered(body: Node) -> void:
	if body.has_method("reach_finish"):
		body.reach_finish()
		reached.emit()


func _process(delta: float) -> void:
	_time += delta
	if not visible:
		return
	if _fx and TrackStyles.current().additive_fx:
		_fx.queue_redraw()


func _draw() -> void:
	var st := TrackStyles.current()
	st.set_frame(self, Transform2D.IDENTITY)
	st.draw_finish(self, size, _time)


func _draw_fx() -> void:
	var st := TrackStyles.current()
	st.set_frame(_fx, Transform2D.IDENTITY)
	st.draw_finish_fx(_fx, size, _time)
