class_name Background
extends Node2D
## Фон: шейдерное небо на нижнем слое (вид зависит от стиля трассы)
## + мировое оформление стиля (сетка, пыль, звёзды, линии скорости) с параллаксом.

const SKY_SHADER := preload("res://shaders/background.gdshader")

var _sky_mat: ShaderMaterial
var _t := 0.0


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -100
	add_child(layer)
	var sky := ColorRect.new()
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = SKY_SHADER
	sky.material = _sky_mat
	layer.add_child(sky)
	apply_style(TrackStyles.current())


static func configure_sky(mat: ShaderMaterial, st: TrackStyle) -> void:
	mat.set_shader_parameter("mode", st.sky_mode)
	mat.set_shader_parameter("top_color", st.sky_top)
	mat.set_shader_parameter("bottom_color", st.sky_bottom)
	mat.set_shader_parameter("haze_a", st.haze_a)
	mat.set_shader_parameter("haze_b", st.haze_b)
	mat.set_shader_parameter("haze_strength", st.haze_strength)
	mat.set_shader_parameter("vignette", st.vignette)
	mat.set_shader_parameter("stars", st.stars)
	mat.set_shader_parameter("planet", st.planet)


func apply_style(st: TrackStyle) -> void:
	configure_sky(_sky_mat, st)
	RenderingServer.set_default_clear_color(st.sky_bottom)


func _process(delta: float) -> void:
	_t += delta
	var cam := get_viewport().get_camera_2d()
	if cam:
		_sky_mat.set_shader_parameter("scroll", cam.get_screen_center_position().y)
	var vs := get_viewport_rect().size
	_sky_mat.set_shader_parameter("aspect", vs.x / vs.y)
	# В режиме 2.5D мировой декор (сетка, пыль) заменяет 3D-пол — 2D-слой не рисуем
	if Stage3D.current == null:
		queue_redraw()


func _draw() -> void:
	if Stage3D.current:
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var center := cam.get_screen_center_position()
	var half := get_viewport_rect().size * 0.5 / cam.zoom + Vector2(80, 80)
	var st := TrackStyles.current()
	st.set_frame(self, Transform2D.IDENTITY)
	st.draw_world_bg(self, center, half, _t)
