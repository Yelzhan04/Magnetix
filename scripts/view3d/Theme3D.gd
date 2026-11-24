class_name Theme3D
extends RefCounted


## 3D-оформление стиля трассы: материалы, окружение, свет и «конструктор» моделей.
## Геймплей живёт в 2D (физика, столкновения), а картинка строится здесь в 3D.
## Палитра по ТЗ одинакова для всех стилей: Cyan = N, Electric Red = S, фиолетовый —
## особая энергия, золото — монеты, зелёный — здоровье/бонусы. Стиль меняет материалы:
##   neon (Классика) — тёмный металл и неон;   space (Sci-Fi) — хром, кристаллы, стекло;
##   toon (Поп-арт) — мульт-заливка с чёрным контуром;  deco (Ар-деко) — чёрный лак и золото;
##   plastic (Конструктор) — глянцевые кубики с шипами.

const U := 0.01               # 1 px геймплея = 0.01 ед. 3D
const FLOOR_Z := -0.26        # пол чуть ниже шара (радиус шара 0.24)
const WALL_H := 0.78          # высота стен над полом

const FLOOR_SHADER := preload("res://shaders/floor3d.gdshader")
const CORE_SHADER := preload("res://shaders/energy_core.gdshader")
const FIELD_SHADER := preload("res://shaders/fresnel_field.gdshader")
const GLOW_SHADER := preload("res://shaders/glow_add.gdshader")
const COIN_SHADER := preload("res://shaders/coin3d.gdshader")

var style: TrackStyle
var kind := "neon"

var c_n := Color("19e6ff")
var c_s := Color("ff2448")
var c_neutral := Color("5d6577")
var c_hazard := Color("ff3355")
var c_special := Color("b45cff")
var c_gold := Color("ffc535")
var c_green := Color("3dff86")
var c_metal := Color(0.16, 0.18, 0.24)
var c_trim := Color(0.75, 0.8, 0.9)

## Для прозрачного SubViewport (превью скина): свечения пишут альфу по яркости.
var alpha_glow := false
var _mats := {}
var _meshes := {}


func _init(st: TrackStyle) -> void:
	style = st
	kind = {"classic": "neon", "scifi": "space", "popart": "toon", "artdeco": "deco", "brick": "plastic"}.get(st.id, "neon")
	c_n = st.color_blue
	c_s = st.color_red
	c_neutral = st.color_neutral
	match kind:
		"space":
			c_metal = Color(0.2, 0.15, 0.32)
			c_trim = Color(0.75, 0.6, 1.0)
			c_hazard = Color("ff8a3d")
		"toon":
			c_metal = Color("f4f0ff")
			c_trim = Color(0.06, 0.04, 0.1)
			c_hazard = Color("1b1030")
		"deco":
			c_metal = Color(0.035, 0.035, 0.04)
			c_trim = Color("e0b65a")
			c_hazard = Color("f2f3f8")
		"plastic":
			c_metal = Color("a3a9ae")
			c_trim = Color("f7c613")
			c_hazard = Color("f7c613")
		_:
			c_hazard = Color("ffb020")


func pole_color(p: int) -> Color:
	match p:
		Magnetism.Pole.BLUE:
			return c_n
		Magnetism.Pole.RED:
			return c_s
	return c_neutral


static func to3d(p: Vector2, z: float = 0.0) -> Vector3:
	return Vector3((p.x - 360.0) * U, -p.y * U, z)


# --- Окружение ----------------------------------------------------------------

func setup_environment(env: Environment, light: DirectionalLight3D, high_quality: bool) -> void:
	env.background_mode = Environment.BG_CANVAS
	env.background_canvas_max_layer = -1
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = style.sky_top.lerp(c_n, 0.35)
	sm.sky_horizon_color = style.sky_bottom.lerp(c_s, 0.25)
	sm.ground_bottom_color = style.sky_bottom
	sm.ground_horizon_color = style.sky_bottom.lerp(c_special, 0.3)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = 0.85
	env.glow_bloom = 0.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.05
	light.shadow_enabled = high_quality
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = 26.0
	light.shadow_blur = 1.5
	light.shadow_opacity = 0.75
	# Свет «из-за спины» камеры: блик на глянцевом полу уходит вперёд, за кадр
	light.basis = Basis.looking_at(Vector3(0.38, 0.5, -0.78).normalized(), Vector3.UP)
	match kind:
		"neon":
			env.ambient_light_color = Color(0.32, 0.38, 0.55)
			env.ambient_light_energy = 0.7
			env.glow_intensity = 1.1
			env.fog_light_color = style.sky_bottom.lerp(Color(0.05, 0.1, 0.25), 0.5)
			env.fog_density = 0.018
			light.light_color = Color(0.85, 0.9, 1.0)
			light.light_energy = 0.9
		"space":
			env.ambient_light_color = Color(0.45, 0.32, 0.65)
			env.ambient_light_energy = 0.75
			env.glow_intensity = 1.25
			env.fog_light_color = Color(0.12, 0.04, 0.22)
			env.fog_density = 0.015
			light.light_color = Color(0.85, 0.8, 1.0)
			light.light_energy = 0.85
		"toon":
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			env.ambient_light_color = Color(1, 0.95, 1.0)
			env.ambient_light_energy = 0.35
			env.glow_intensity = 0.45
			env.glow_hdr_threshold = 1.2
			env.fog_enabled = false
			env.adjustment_saturation = 1.2
			light.light_color = Color(1, 0.98, 0.92)
			light.light_energy = 1.1
			light.shadow_opacity = 0.45
		"deco":
			env.ambient_light_color = Color(0.5, 0.42, 0.3)
			env.ambient_light_energy = 0.55
			env.glow_intensity = 0.9
			env.fog_light_color = Color(0.03, 0.03, 0.05)
			env.fog_density = 0.02
			light.light_color = Color(1.0, 0.9, 0.72)
			light.light_energy = 1.0
		"plastic":
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			env.ambient_light_color = Color(0.75, 0.85, 1.0)
			env.ambient_light_energy = 0.45
			env.glow_intensity = 0.35
			env.glow_hdr_threshold = 1.3
			env.fog_light_color = style.sky_top
			env.fog_density = 0.008
			env.adjustment_saturation = 1.15
			light.light_color = Color(1.0, 0.97, 0.9)
			light.light_energy = 1.15
			light.shadow_opacity = 0.6
	if not high_quality:
		env.glow_intensity *= 0.7


# --- Материалы -----------------------------------------------------------------

func _std(key: String, setup: Callable) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	setup.call(m)
	_mats[key] = m
	return m


## Корпус стен и металлических деталей.
func mat_body(pole: int = Magnetism.Pole.NEUTRAL) -> StandardMaterial3D:
	var colored := kind in ["toon", "plastic"]
	var key := "body_%d" % (pole if colored else -1)
	var _m175: StandardMaterial3D = _mats.get(key)
	if _m175 == null:
		_m175 = StandardMaterial3D.new()
		var m := _m175
		match kind:
			"neon":
				m.albedo_color = c_metal
				m.metallic = 0.92
				m.roughness = 0.3
			"space":
				m.albedo_color = c_metal
				m.metallic = 1.0
				m.roughness = 0.16
			"toon":
				m.albedo_color = pole_color(pole) if pole != Magnetism.Pole.NEUTRAL else c_metal
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				m.specular_mode = BaseMaterial3D.SPECULAR_TOON
				m.roughness = 0.6
				m.next_pass = mat_outline()
			"deco":
				m.albedo_color = c_metal
				m.metallic = 0.3
				m.roughness = 0.07
				m.clearcoat_enabled = true
				m.clearcoat = 1.0
			"plastic":
				m.albedo_color = pole_color(pole) if pole != Magnetism.Pole.NEUTRAL else c_neutral
				m.metallic = 0.0
				m.roughness = 0.3
				m.metallic_specular = 0.6
		_mats[key] = _m175
	return _m175


## Чёрный контур «как в комиксе» (инвертированная оболочка).
func mat_outline() -> StandardMaterial3D:
	var _m209: StandardMaterial3D = _mats.get("outline")
	if _m209 == null:
		_m209 = StandardMaterial3D.new()
		var m := _m209
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.06, 0.04, 0.1)
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.grow = true
		m.grow_amount = 0.025
		_mats["outline"] = _m209
	return _m209


## Отделка: хром / золото / чёрные полосы.
func mat_trim() -> StandardMaterial3D:
	var _m222: StandardMaterial3D = _mats.get("trim")
	if _m222 == null:
		_m222 = StandardMaterial3D.new()
		var m := _m222
		m.albedo_color = c_trim
		match kind:
			"deco":
				m.metallic = 1.0
				m.roughness = 0.18
				m.emission_enabled = true
				m.emission = c_trim
				m.emission_energy_multiplier = 0.25
			"toon":
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			"plastic":
				m.roughness = 0.3
			_:
				m.metallic = 1.0
				m.roughness = 0.2
		_mats["trim"] = _m222
	return _m222


## Светящийся материал (неон). Уникальный — его яркость меняется у каждой стены отдельно.
func new_neon(c: Color, energy: float = 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	if kind == "toon":
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## Общий светящийся материал цвета c (кэш).
func mat_neon(c: Color, energy: float = 2.5) -> StandardMaterial3D:
	var key := "neon_%s_%.2f" % [c.to_html(), energy]
	if not _mats.has(key):
		_mats[key] = new_neon(c, energy)
	return _mats[key]


func mat_metal(c: Color = Color(0.55, 0.58, 0.66), rough: float = 0.25) -> StandardMaterial3D:
	var key := "metal_%s_%.2f" % [c.to_html(), rough]
	var _m265: StandardMaterial3D = _mats.get(key)
	if _m265 == null:
		_m265 = StandardMaterial3D.new()
		var m := _m265
		m.albedo_color = c
		m.metallic = 0.0 if kind == "plastic" else 0.95
		m.roughness = rough
		if kind == "toon":
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_TOON
			m.next_pass = mat_outline()
		_mats[key] = _m265
	return _m265


## Прозрачный аддитивный материал (лучи, поля, зоны).
func new_glow(c: Color, mode: int = 0, strength: float = 1.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GLOW_SHADER
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("strength", strength)
	if alpha_glow:
		m.set_shader_parameter("write_alpha", true)
	return m


func new_field(c: Color, power: float = 2.0, strength: float = 1.0, bands: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FIELD_SHADER
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("strength", strength)
	m.set_shader_parameter("bands", bands)
	return m


func mat_coin() -> ShaderMaterial:
	if not _mats.has("coin"):
		var m := ShaderMaterial.new()
		m.shader = COIN_SHADER
		m.set_shader_parameter("albedo", c_gold)
		m.set_shader_parameter("emission_color", c_gold.darkened(0.1))
		m.set_shader_parameter("emission_energy", 0.55)
		_mats["coin"] = m
	return _mats["coin"]


## Мягкая точка для частиц (аддитивная, окрашивается цветом частицы).
func mat_particle(soft: bool = true) -> StandardMaterial3D:
	var _m311: StandardMaterial3D = _mats.get("particle_%s" % soft)
	if _m311 == null:
		_m311 = StandardMaterial3D.new()
		var m := _m311
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.disable_receive_shadows = true
		if soft:
			m.albedo_texture = Theme3D.soft_dot()
		if kind in ["toon", "plastic"]:
			# В «дневных» стилях аддитив почти не виден — обычное смешивание
			m.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		_mats["particle_%s" % soft] = _m311
	return _m311


static var _soft_dot: GradientTexture2D


static func soft_dot() -> Texture2D:
	if _soft_dot == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.15), Color(1, 1, 1, 0)])
		_soft_dot = GradientTexture2D.new()
		_soft_dot.gradient = g
		_soft_dot.fill = GradientTexture2D.FILL_RADIAL
		_soft_dot.fill_from = Vector2(0.5, 0.5)
		_soft_dot.fill_to = Vector2(1.0, 0.5)
		_soft_dot.width = 64
		_soft_dot.height = 64
	return _soft_dot


# --- Меши-примитивы (кэш) ------------------------------------------------------

func box_mesh(size: Vector3) -> BoxMesh:
	var key := "box_%s" % size
	if not _meshes.has(key):
		var m := BoxMesh.new()
		m.size = size
		_meshes[key] = m
	return _meshes[key]


func cyl_mesh(top: float, bottom: float, height: float, segments: int = 16) -> CylinderMesh:
	var key := "cyl_%.3f_%.3f_%.3f_%d" % [top, bottom, height, segments]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = height
		m.radial_segments = segments
		m.rings = 1
		_meshes[key] = m
	return _meshes[key]


func sphere_mesh(r: float, segs: int = 24) -> SphereMesh:
	var key := "sph_%.3f_%d" % [r, segs]
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = segs
		m.rings = maxi(6, segs / 2)
		_meshes[key] = m
	return _meshes[key]


func torus_mesh(inner: float, outer: float, segs: int = 32) -> TorusMesh:
	var key := "tor_%.3f_%.3f_%d" % [inner, outer, segs]
	if not _meshes.has(key):
		var m := TorusMesh.new()
		m.inner_radius = inner
		m.outer_radius = outer
		m.rings = segs
		m.ring_segments = 8
		_meshes[key] = m
	return _meshes[key]


func quad_mesh(size: Vector2) -> QuadMesh:
	var key := "quad_%s" % size
	if not _meshes.has(key):
		var m := QuadMesh.new()
		m.size = size
		_meshes[key] = m
	return _meshes[key]


## Октаэдр — «кристалл».
func crystal_mesh(r: float, h: float) -> ArrayMesh:
	var key := "crys_%.3f_%.3f" % [r, h]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector3] = []
	for i in 6:
		var a := TAU * i / 6.0
		ring.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	var top := Vector3(0, 0, h)
	var bot := Vector3(0, 0, -h)
	for i in 6:
		var a := ring[i]
		var b := ring[(i + 1) % 6]
		for tri in [[top, b, a], [bot, a, b]]:
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for v in tri:
				st.set_normal(n)
				st.add_vertex(v)
	var mesh := st.commit()
	_meshes[key] = mesh
	return mesh


func mi(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	if parent:
		parent.add_child(m)
	return m


func label(text: String, size_px: int, col: Color, parent: Node3D, pos: Vector3, outline: Color = Color(0, 0, 0, 0)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = style.font(900)
	l.font_size = size_px
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = 10 if outline.a > 0.0 else 0
	l.outline_modulate = outline
	l.position = pos
	l.double_sided = false
	l.shaded = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(l)
	return l


# --- Модели трассы -------------------------------------------------------------

## Пол под всей трассой (по Y от y0 до y1 в 3D).
func make_floor(y0: float, y1: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = Vector2(9.0, y1 - y0)
	m.mesh = pm
	m.position = Vector3(0, (y0 + y1) * 0.5, FLOOR_Z)
	var mat := ShaderMaterial.new()
	mat.shader = FLOOR_SHADER
	m.material_override = mat
	var modes := {"neon": 0, "space": 1, "toon": 2, "deco": 3, "plastic": 4}
	mat.set_shader_parameter("mode", modes[kind])
	match kind:
		"neon":
			mat.set_shader_parameter("base_color", Color(0.03, 0.04, 0.08))
			mat.set_shader_parameter("line_color", Color(0.15, 0.45, 1.0))
			mat.set_shader_parameter("line_energy", 1.2)
		"space":
			mat.set_shader_parameter("base_color", Color(0.05, 0.02, 0.1))
			mat.set_shader_parameter("line_color", Color(0.45, 0.3, 1.0))
			mat.set_shader_parameter("accent_color", c_n)
			mat.set_shader_parameter("line_energy", 1.4)
		"toon":
			mat.set_shader_parameter("base_color", Color("f5c53a"))
			mat.set_shader_parameter("line_color", Color("ff5fa2"))
			mat.set_shader_parameter("accent_color", Color(0.06, 0.04, 0.1))
		"deco":
			mat.set_shader_parameter("base_color", Color(0.02, 0.02, 0.025))
			mat.set_shader_parameter("line_color", c_trim)
			mat.set_shader_parameter("line_energy", 0.8)
		"plastic":
			mat.set_shader_parameter("base_color", Color("3f9b4a"))
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Пупырки опорной пластины «Конструктора» (MultiMesh — один вызов отрисовки).
func make_baseplate_studs(y0: float, y1: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cyl_mesh(0.08, 0.08, 0.06, 12)
	var step := 0.64
	var xs: Array[float] = []
	var x := -4.16
	while x <= 4.2:
		xs.append(x)
		x += step
	var rows := int((y1 - y0) / step) + 1
	mm.instance_count = xs.size() * rows
	var i := 0
	var rot := Basis(Vector3.RIGHT, PI * 0.5)
	for r in rows:
		for xx in xs:
			mm.set_instance_transform(i, Transform3D(rot, Vector3(xx, y0 + r * step, FLOOR_Z + 0.03)))
			i += 1
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	var _m518: StandardMaterial3D = _mats.get("baseplate_stud")
	if _m518 == null:
		_m518 = StandardMaterial3D.new()
		var m := _m518
		m.albedo_color = Color("47a852")
		m.roughness = 0.4
		_mats["baseplate_stud"] = _m518
	inst.material_override = _m518
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return inst


## Магнитная поверхность (стена/платформа). Возвращает вид с управляемым свечением.
func make_surface(size2: Vector2, pole: int) -> SurfaceView3D:
	var v := SurfaceView3D.new()
	# Локальный кадр: длинная ось — Y, толщина — X, высота — Z
	var vertical := size2.y >= size2.x
	var L := (size2.y if vertical else size2.x) * U
	var W := (size2.x if vertical else size2.y) * U
	if not vertical:
		v.inner.rotation.z = PI * 0.5
	var H := WALL_H
	var zc := FLOOR_Z + H * 0.5
	var root := v.inner
	var magnetic := pole != Magnetism.Pole.NEUTRAL
	var pc := pole_color(pole)
	match kind:
		"plastic":
			_plastic_bricks(root, W, L, H, pole)
			v.accent = new_neon(pc, 0.0)
			v.accent.emission_energy_multiplier = 0.0
			v.accent_base = 0.0
			v.accent_gain = 0.6
			# Светящаяся «шина» по верху, видна, когда стена тянет шар
			if magnetic:
				mi(box_mesh(Vector3(W * 0.5, L - 0.1, 0.02)), v.accent, Vector3(0, 0, FLOOR_Z + H + 0.07), root)
		"toon":
			mi(box_mesh(Vector3(W, L, H)), mat_body(pole), Vector3(0, 0, zc), root)
			v.accent = new_neon(Color.WHITE if magnetic else c_metal, 0.0)
			v.accent_base = 0.0
			v.accent_gain = 0.0
			v.accent_white = true
			# Белый «блик» по верху — мульт-подсветка
			mi(box_mesh(Vector3(W * 0.35, L - 0.12, 0.02)), v.accent, Vector3(-W * 0.18, 0, FLOOR_Z + H + 0.005), root)
		_:
			mi(box_mesh(Vector3(W, L, H)), mat_body(pole), Vector3(0, 0, zc), root)
			if magnetic:
				v.accent = new_neon(pc, 0.9)
				v.accent_base = 0.9
				v.accent_gain = 2.4
				# Неоновые полосы на обеих длинных гранях + полоса по верху
				for sx in [-1.0, 1.0]:
					mi(box_mesh(Vector3(0.03, L - 0.08, 0.14)), v.accent, Vector3(sx * (W * 0.5 + 0.012), 0, FLOOR_Z + H * 0.55), root)
				mi(box_mesh(Vector3(W * 0.3, L - 0.06, 0.02)), v.accent, Vector3(0, 0, FLOOR_Z + H + 0.008), root)
			# Торцы-заглушки
			for sy in [-1.0, 1.0]:
				mi(box_mesh(Vector3(W + 0.04, 0.06, H + 0.04)), mat_trim(), Vector3(0, sy * (L * 0.5 - 0.03), zc), root)
			if kind == "deco":
				for sx in [-1.0, 1.0]:
					mi(box_mesh(Vector3(0.025, L, 0.03)), mat_trim(), Vector3(sx * W * 0.5, 0, FLOOR_Z + H), root)
			if kind == "space" and magnetic:
				# Кристаллы-руны на гребне стены
				var n := maxi(1, int(L / 1.2))
				for i in n:
					var y := -L * 0.5 + (i + 0.5) * L / n
					var c := mi(crystal_mesh(0.07, 0.16), v.accent, Vector3(0, y, FLOOR_Z + H + 0.12), root)
					c.rotation = Vector3(0.3, 0.0, i * 0.9)
	if magnetic:
		var letter := Magnetism.pole_letter(pole)
		var n2 := maxi(1, int(L / 3.0))
		for i in n2:
			var y := -L * 0.5 + (i + 0.5) * L / n2
			var lc := Color.WHITE if kind in ["toon", "plastic"] else pc.lightened(0.5)
			var l := label(letter, 56, lc, root, Vector3(0, y, FLOOR_Z + H + 0.03), Color(0.06, 0.04, 0.1) if kind == "toon" else Color(0, 0, 0, 0))
			l.rotation.z = -root.rotation.z
	v.pole = pole
	v.refresh(0.0, 0.0, 0.0)
	return v


func _plastic_bricks(root: Node3D, W: float, L: float, H: float, pole: int) -> void:
	var brick := 0.64
	var n := maxi(1, int(roundf(L / brick)))
	var bl := L / n
	var mat := mat_body(pole)
	var stud_mm := MultiMesh.new()
	stud_mm.transform_format = MultiMesh.TRANSFORM_3D
	stud_mm.mesh = cyl_mesh(0.085, 0.085, 0.08, 14)
	stud_mm.instance_count = n * 2
	var rot := Basis(Vector3.RIGHT, PI * 0.5)
	for i in n:
		var y := -L * 0.5 + (i + 0.5) * bl
		mi(box_mesh(Vector3(W, bl - 0.025, H)), mat, Vector3(0, y, FLOOR_Z + H * 0.5), root)
		for k in 2:
			stud_mm.set_instance_transform(i * 2 + k, Transform3D(rot, Vector3(0, y + (k - 0.5) * bl * 0.5, FLOOR_Z + H + 0.04)))
	var studs := MultiMeshInstance3D.new()
	studs.multimesh = stud_mm
	studs.material_override = mat
	root.add_child(studs)


## Полоса шипов (2D: начало — середина основания, острия в локальный -Y).
func make_spikes(size2: Vector2, spike_w: float) -> Node3D:
	var root := Node3D.new()
	var n := maxi(1, roundi(size2.x / spike_w))
	var w := size2.x / n * U
	var h := size2.y * U
	var cone := cyl_mesh(0.0, w * 0.42, h, 10)
	var mat := _spike_mat()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	var rows := 2
	mm.instance_count = n * rows
	for r in rows:
		for i in n:
			var x := -size2.x * 0.5 * U + (i + 0.5) * w
			var z := FLOOR_Z + 0.16 + r * 0.32
			# CylinderMesh смотрит вдоль +Y — это и есть «острия в -Y» 2D после переворота оси
			mm.set_instance_transform(r * n + i, Transform3D(Basis.IDENTITY, Vector3(x, h * 0.5, z)))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	root.add_child(inst)
	# Основание
	mi(box_mesh(Vector3(size2.x * U, 0.08, 0.66)), mat_metal(Color(0.2, 0.2, 0.24), 0.4), Vector3(0, 0.04, FLOOR_Z + 0.33), root)
	# Опасное свечение по кромке
	if kind in ["neon", "space", "deco"]:
		var g := mi(quad_mesh(Vector2(size2.x * U, h * 1.4)), new_glow(c_hazard, 1, 0.55), Vector3(0, h * 0.7, FLOOR_Z + 0.02), root)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


func _spike_mat() -> StandardMaterial3D:
	var _m652: StandardMaterial3D = _mats.get("spike")
	if _m652 == null:
		_m652 = StandardMaterial3D.new()
		var m := _m652
		m.albedo_color = c_hazard
		match kind:
			"neon", "space":
				m.metallic = 0.6
				m.roughness = 0.25
				m.emission_enabled = true
				m.emission = c_hazard
				m.emission_energy_multiplier = 1.4
			"toon":
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				m.next_pass = mat_outline()
			"deco":
				m.metallic = 1.0
				m.roughness = 0.12
			"plastic":
				m.roughness = 0.3
		_mats["spike"] = _m652
	return _m652


## Финишные ворота: шахматная полоса + арка с надписью.
func make_finish(size2: Vector2) -> Node3D:
	var root := Node3D.new()
	var W := size2.x * U
	var cells := 16
	var cw := W / cells
	var _m680: StandardMaterial3D = _mats.get("chk_w")
	if _m680 == null:
		_m680 = StandardMaterial3D.new()
		var m := _m680
		m.albedo_color = Color(0.95, 0.95, 1.0)
		m.emission_enabled = true
		m.emission = Color.WHITE
		m.emission_energy_multiplier = 0.4 if kind in ["neon", "space", "deco"] else 0.0
		_mats["chk_w"] = _m680
	var white := _m680
	var _m690: StandardMaterial3D = _mats.get("chk_b")
	if _m690 == null:
		_m690 = StandardMaterial3D.new()
		var m := _m690
		m.albedo_color = Color(0.05, 0.05, 0.07)
		_mats["chk_b"] = _m690
	var black := _m690
	for r in 2:
		for i in cells:
			var m := white if (i + r) % 2 == 0 else black
			mi(box_mesh(Vector3(cw, cw, 0.03)), m, Vector3(-W * 0.5 + (i + 0.5) * cw, (r - 0.5) * cw, FLOOR_Z + 0.015), root)
	# Арка
	var arch_mat := new_neon(c_gold, 2.2) if kind in ["neon", "space", "deco"] else mat_metal(c_gold, 0.3)
	for sx in [-1.0, 1.0]:
		mi(box_mesh(Vector3(0.16, 0.16, 2.2)), arch_mat, Vector3(sx * (W * 0.5 - 0.1), 0, FLOOR_Z + 1.1), root)
	mi(box_mesh(Vector3(W, 0.16, 0.16)), arch_mat, Vector3(0, 0, FLOOR_Z + 2.2), root)
	var t := label("ФИНИШ", 120, c_gold.lightened(0.3), root, Vector3(0, 0, FLOOR_Z + 2.55), Color(0, 0, 0, 0.6))
	t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var glow := mi(quad_mesh(Vector2(W, 1.8)), new_glow(c_gold, 1, 0.35), Vector3(0, 0, FLOOR_Z + 1.0), root)
	glow.rotation.x = PI * 0.5
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
