class_name RunSky
extends Node
## Небо INFINITE RUN: два слоя неба миров, верхний проявляется во время смены мира.
## Небо чуть шире экрана и плывёт в сторону, когда дорога поворачивает.

const SKY_SHADER := preload("res://shaders/background.gdshader")
const WIDE := 1.5

var _views: Array[SubViewport] = []
var _mats: Array[ShaderMaterial] = []
var _rects: Array[TextureRect] = []
var _worlds := [-1, -1]
var _scale := 0.5
var _scroll := 0.0


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -100
	add_child(layer)
	_scale = 0.75 if str(SaveManager.get_setting("quality", SaveManager.default_quality())) == "high" else 0.4
	for i in 2:
		var v := SubViewport.new()
		v.disable_3d = true
		add_child(v)
		var c := ColorRect.new()
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var m := ShaderMaterial.new()
		m.shader = SKY_SHADER
		c.material = m
		v.add_child(c)
		var t := TextureRect.new()
		t.texture = v.get_texture()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(t)
		_views.append(v)
		_mats.append(m)
		_rects.append(t)
	get_viewport().size_changed.connect(_resize)
	_resize()


func _resize() -> void:
	var px := Vector2(DisplayServer.window_get_size())
	if px.x < 2.0:
		px = get_viewport().get_visible_rect().size
	for v in _views:
		v.size = Vector2i(maxi(64, int(px.x * _scale)), maxi(64, int(px.y * _scale)))


func show_worlds(a: int, b: int, t: float, yaw: float, pitch: float, delta: float, tint := Color.WHITE, ahead := false) -> void:
	for i in 2:
		var w: int = [a, b][i]
		if _worlds[i] != w:
			_worlds[i] = w
			_paint(_mats[i], TrackStyles.by_id(TrackStyles.IDS[w]))
	var mixing := a != b and t > 0.001
	_views[1].render_target_update_mode = SubViewport.UPDATE_ALWAYS if mixing or ahead else SubViewport.UPDATE_DISABLED
	_views[0].render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_rects[1].visible = mixing
	_rects[0].modulate = tint
	_rects[1].modulate = Color(tint, smoothstep(0.1, 0.9, t))
	_scroll += delta * 60.0
	var vs := get_viewport().get_visible_rect().size
	var wide := vs.x * WIDE
	for i in 2:
		_mats[i].set_shader_parameter("scroll", -_scroll)
		_mats[i].set_shader_parameter("aspect", vs.x / vs.y)
		_rects[i].size = Vector2(wide, vs.y * 1.1)
		_rects[i].position = Vector2(-(wide - vs.x) * (0.5 + 0.5 * clampf(yaw / 1.8, -1.0, 1.0)), clampf(pitch * 260.0, -vs.y * 0.05, vs.y * 0.05) - vs.y * 0.05)


## Небо следующего мира для окна в портале: картинка и её место на экране (в долях).
func next_texture() -> Texture2D:
	return _views[1].get_texture()


func next_rect() -> Vector4:
	var vs := get_viewport().get_visible_rect().size
	var r := _rects[1]
	return Vector4(r.position.x / vs.x, r.position.y / vs.y, r.size.x / vs.x, r.size.y / vs.y)


## Те же краски, что у фона уровней (Background.apply_style).
func _paint(m: ShaderMaterial, st: TrackStyle) -> void:
	Background.configure_sky(m, st)
	if st.id == "brick":
		m.set_shader_parameter("mode", 0)
		m.set_shader_parameter("top_color", Color("201721"))
		m.set_shader_parameter("bottom_color", Color("321916"))
		m.set_shader_parameter("haze_a", Color("b54213"))
		m.set_shader_parameter("haze_b", Color("67260b"))
