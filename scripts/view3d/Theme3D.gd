class_name Theme3D
extends RefCounted


## 3D-оформление стиля трассы: материалы, окружение, свет и «конструктор» моделей.
## Геймплей живёт в 2D (физика, столкновения), а картинка строится здесь в 3D.
## Палитра по ТЗ одинакова для всех стилей: Cyan = N, Electric Red = S, фиолетовый —
## особая энергия, золото — монеты, зелёный — здоровье/бонусы. Стиль меняет материалы:
##   neon (Классика) — тёмный металл и неон;   space (Sci-Fi) — хром, кристаллы, стекло;
##   toon (Поп-арт) — мульт-заливка с чёрным контуром;  deco (Ар-деко) — чёрный лак и золото;
##   plastic (Конструктор) — индустриальная фабрика: крашеная сталь, заклёпки, жёлто-чёрные полосы.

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
var districts := {}
var scenery := ShaderMaterial.new()
var gates := ShaderMaterial.new()      # арки на трассе: тот же шейдер, но без приглушения


func _init(st: TrackStyle) -> void:
	style = st
	scenery.shader = preload("res://shaders/district.gdshader")
	scenery.set_shader_parameter("city_type", TrackStyles.IDS.find(st.id))
	gates.shader = scenery.shader
	gates.set_shader_parameter("city_type", TrackStyles.IDS.find(st.id))
	gates.set_shader_parameter("backdrop", false)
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
			c_trim = Color("ffc76b")
			c_hazard = Color("ff5a2a")
		"plastic":
			c_metal = Color("404656")
			c_trim = Color("f7c613")
			c_hazard = Color("ff6a1a")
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
	sm.sky_horizon_color = style.sky_bottom.lerp(style.ui_accent, 0.46)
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
			light.light_color = Color("b7dcff")
			light.light_energy = 0.9
		"space":
			env.ambient_light_color = Color(0.45, 0.32, 0.65)
			env.ambient_light_energy = 0.75
			env.glow_intensity = 1.25
			env.fog_light_color = Color(0.12, 0.04, 0.22)
			env.fog_density = 0.015
			light.light_color = Color("b6caff")
			light.light_energy = 0.85
		"toon":
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			env.ambient_light_color = Color(1, 0.95, 1.0)
			env.ambient_light_energy = 0.35
			env.glow_intensity = 0.45
			env.glow_hdr_threshold = 1.2
			env.fog_enabled = false
			env.adjustment_saturation = 1.05
			light.light_color = Color("fff5da")
			light.light_energy = 0.95
			light.shadow_opacity = 0.45
		"deco":
			env.ambient_light_color = Color("cf9556")
			env.ambient_light_energy = 0.55
			env.glow_intensity = 0.9
			env.fog_light_color = Color(0.03, 0.03, 0.05)
			env.fog_density = 0.02
			light.light_color = Color(1.0, 0.9, 0.72)
			light.light_energy = 1.0
		"plastic":
			# Цех: тёплый верхний свет, лёгкая дымка, лампы светятся
			env.ambient_light_color = Color("a9afc0")
			env.ambient_light_energy = 0.5
			env.glow_intensity = 0.6
			env.glow_hdr_threshold = 1.1
			env.fog_light_color = Color(0.16, 0.16, 0.18)
			env.fog_density = 0.018
			env.adjustment_saturation = 1.05
			light.light_color = Color(1.0, 0.92, 0.78)
			light.light_energy = 1.1
			light.shadow_opacity = 0.55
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
				m.roughness = 0.19
				m.clearcoat_enabled = true
				m.clearcoat = 1.0
			"plastic":
				# Крашеная сталь: цвет полюса чуть приглушён, лёгкий металлический блеск
				m.albedo_color = pole_color(pole).darkened(0.12) if pole != Magnetism.Pole.NEUTRAL else c_metal
				m.metallic = 0.45
				m.roughness = 0.5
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


## v10: тонкий тёмный контур для мелких объёмных значков (x2, значки поп-арта).
func mat_outline_thin() -> StandardMaterial3D:
	return _std("outline_thin", func(m: StandardMaterial3D) -> void:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.06, 0.04, 0.1)
		m.cull_mode = BaseMaterial3D.CULL_FRONT
		m.grow = true
		m.grow_amount = 0.009)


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


## v10: глянцевый материал объёмных значков бонусов — блики на фасках видны, лёгкое свечение
## остаётся. В поп-арте — мультяшная заливка (без контура: на мелких значках он рябит),
## в Sci-Fi ярче — значок сидит внутри светящегося пузыря, на заводе — пластик.
func mat_gloss(c: Color, glow: float = 0.55, outlined: bool = false) -> StandardMaterial3D:
	var g: float = glow * float({"space": 1.8, "toon": 0.6, "plastic": 0.7}.get(kind, 1.0))
	return _std("gloss_%s_%.2f_%s" % [c.to_html(), g, outlined], func(m: StandardMaterial3D) -> void:
		if outlined:
			m.next_pass = mat_outline_thin()
		m.albedo_color = c
		m.metallic = 0.0 if kind == "plastic" or kind == "toon" else 0.2
		m.roughness = 0.2
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = g
		if kind == "toon":
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_TOON)


func mat_metal(c: Color = Color(0.55, 0.58, 0.66), rough: float = 0.25) -> StandardMaterial3D:
	var key := "metal_%s_%.2f" % [c.to_html(), rough]
	var _m265: StandardMaterial3D = _mats.get(key)
	if _m265 == null:
		_m265 = StandardMaterial3D.new()
		var m := _m265
		m.albedo_color = c
		m.metallic = 0.62 if kind == "plastic" else 0.86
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
		m.set_shader_parameter("emission_energy", 0.8)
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

## v10: коробки со скошенными рёбрами (Models3D.bevel_box) — стены, платформы, ящики и детали
## ловят блики по рёбрам. Совсем тонкие полоски (фаска меньше 4 мм) остаются обычными.
func box_mesh(size: Vector3) -> Mesh:
	var key := "box_%s" % size
	if not _meshes.has(key):
		var b := clampf(minf(size.x, minf(size.y, size.z)) * 0.20, 0.0, 0.052)
		if b >= 0.004:
			_meshes[key] = Models3D.bevel_box(size, b)
		else:
			var m := BoxMesh.new()
			m.size = size
			_meshes[key] = m
	return _meshes[key]


## v10: цилиндры со скошенными краями торцов (не конусы и не совсем тонкие).
func cyl_mesh(top: float, bottom: float, height: float, segments: int = 16) -> Mesh:
	var key := "cyl_%.3f_%.3f_%.3f_%d" % [top, bottom, height, segments]
	var b := clampf(minf(height, minf(top, bottom)) * 0.18, 0.0, 0.03)
	if not _meshes.has(key) and b >= 0.004:
		_meshes[key] = Models3D.bevel_cyl(top, bottom, height, segments, b)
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


## Шестерёнка одним мешем: диск + зубцы, ось — Z (золотые механизмы ар-деко).
func gear_mesh(r: float, teeth: int, thick: float) -> ArrayMesh:
	var key := "gear_%.3f_%d_%.3f" % [r, teeth, thick]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = thick
	disc.radial_segments = teeth * 2
	disc.rings = 1
	st.append_from(disc, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO))
	var tooth := BoxMesh.new()
	tooth.size = Vector3(r * 0.32, r * 0.3, thick)
	for i in teeth:
		var b := Basis(Vector3.BACK, TAU * i / teeth)
		st.append_from(tooth, 0, Transform3D(b, b * Vector3(0, r * 1.1, 0)))
	var m := st.commit()
	_meshes[key] = m
	return m


## Плоская звезда-«бабах» из комикса, лицом к камере (+Z). Лучи чуть разной длины.
func star_mesh(points: int, r_out: float, r_in: float) -> ArrayMesh:
	var key := "star_%d_%.3f_%.3f" % [points, r_out, r_in]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	var n := points * 2
	var pts: Array[Vector3] = []
	for i in n:
		var a := TAU * i / n + PI * 0.5
		var r := r_in if i % 2 == 1 else r_out * (0.82 + 0.09 * float((i * 7) % 3))
		pts.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
	for i in n:
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(pts[i])
		st.add_vertex(pts[(i + 1) % n])
	var m := st.commit()
	_meshes[key] = m
	return m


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


## Склейка статичных деталей: прямые дети root (MeshInstance3D) с одинаковым материалом
## превращаются в один меш → один вызов отрисовки вместо десятка. Пропускает узлы из keep,
## узлы с собственным именем и с метой "keep" (их двигает/прячет код).
static func merge(root: Node3D, keep: Dictionary = {}) -> int:
	var groups := {}
	for c in root.get_children():
		if not (c is MeshInstance3D) or keep.has(c) or c.has_meta("keep"):
			continue
		var m := c as MeshInstance3D
		var nm := String(m.name)
		if not (nm.begins_with("@") or nm.begins_with("MeshInstance3D")):
			continue
		if m.mesh == null or not m.visible or m.material_override == null or m.get_child_count() > 0:
			continue
		var fmt := 0 if m.mesh is PrimitiveMesh else ((m.mesh as ArrayMesh).surface_get_format(0) & (Mesh.ARRAY_FORMAT_CUSTOM_BASE - 1) if m.mesh is ArrayMesh else -1)
		if fmt < 0:
			continue
		var key := "%d_%d_%d" % [m.material_override.get_instance_id(), m.cast_shadow, fmt]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(m)
	var saved := 0
	for key in groups:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for m in list:
			for si in (m as MeshInstance3D).mesh.get_surface_count():
				st.append_from(m.mesh, si, m.transform)
		var out := MeshInstance3D.new()
		out.mesh = st.commit()
		out.material_override = list[0].material_override
		out.cast_shadow = list[0].cast_shadow
		root.add_child(out)
		for m in list:
			root.remove_child(m)
			m.free()
		saved += list.size() - 1
	return saved


## Буквы N/S одним мешем (вместо Label3D на каждую букву — по 1–2 вызова отрисовки).
func letters_mesh(text: String, size_px: int, spots: Array[Vector3], rot_z: float) -> ArrayMesh:
	var tm := TextMesh.new()
	tm.text = text
	tm.font = _letter_font(text)
	tm.font_size = size_px
	tm.pixel_size = 0.004
	tm.depth = 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in spots:
		st.append_from(tm, 0, Transform3D(Basis(Vector3.BACK, rot_z), p))
	return st.commit()


static func _letter_font(text: String = "N") -> Font:
	return Loc.sign_font(text)


func mat_letters(c: Color) -> StandardMaterial3D:
	return _std("letters_%s" % c.to_html(), func(m: StandardMaterial3D) -> void:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.cull_mode = BaseMaterial3D.CULL_DISABLED)


## Неподвижная надпись одним мешем (вместо Label3D): 1 вызов отрисовки вместо 2,
## цвет и обводка — в цветах вершин, поэтому соседние надписи склеиваются в один меш.
func sign(text: String, size_px: int, col: Color, parent: Node3D, pos: Vector3, outline: Color = Color(0, 0, 0, 0)) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = sign_mesh(text, size_px, col, outline)
	m.material_override = mat_sign()
	m.position = pos
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


const SIGN_MAX_W := 5.4   # между стенами трассы (6.4) с запасом
static var _sign_cache := {}
func sign_mesh(text: String, size_px: int, col: Color, outline: Color) -> ArrayMesh:
	var key := "%s|%d|%s|%s" % [text, size_px, col.to_html(), outline.to_html()]
	if _sign_cache.has(key):
		return _sign_cache[key]
	var tm := TextMesh.new()
	tm.text = text
	tm.font = _letter_font(text)
	tm.font_size = Loc.fit(tm.font, text, size_px, SIGN_MAX_W / 0.004, 24)   # длинный перевод не шире трассы
	tm.pixel_size = 0.004
	tm.depth = 0.0
	var arr := tm.get_mesh_arrays()
	var src: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var sidx: PackedInt32Array = PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		sidx = arr[Mesh.ARRAY_INDEX]
	if sidx.is_empty():
		for i in src.size():
			sidx.append(i)
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var offs: Array[Vector3] = []
	if outline.a > 0.0:
		var d := 0.004 * size_px * 0.09
		for k in 8:
			var a := TAU * k / 8.0
			offs.append(Vector3(cos(a) * d, sin(a) * d, -0.003))
	offs.append(Vector3.ZERO)
	var oc := Color(outline.r, outline.g, outline.b, 1.0)
	for o in offs:
		var base := v.size()
		var cc := col if o == Vector3.ZERO else oc
		for p in src:
			v.append(p + o)
			c.append(cc)
			n.append(Vector3.BACK)
		for i in sidx:
			idx.append(base + i)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	out[Mesh.ARRAY_COLOR] = c
	out[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	_sign_cache[key] = am
	return am


func mat_sign() -> StandardMaterial3D:
	return _std("sign", func(m: StandardMaterial3D) -> void:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED)


func label(text: String, size_px: int, col: Color, parent: Node3D, pos: Vector3, outline: Color = Color(0, 0, 0, 0)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = style.font(900)
	l.font_size = Loc.fit(l.font, text, size_px, SIGN_MAX_W / 0.004, 24)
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
	mat.render_priority = -2   # пол рисуется первым из прозрачных: подложки зон (-1) ложатся на него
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
			mat.set_shader_parameter("base_color", Color("b8893f"))
			mat.set_shader_parameter("line_color", Color("ff5fa2"))
			mat.set_shader_parameter("accent_color", Color(0.06, 0.04, 0.1))
		"deco":
			mat.set_shader_parameter("base_color", Color(0.02, 0.02, 0.025))
			mat.set_shader_parameter("line_color", c_trim)
			mat.set_shader_parameter("line_energy", 0.8)
		"plastic":
			mat.set_shader_parameter("base_color", Color("3d4046"))
			mat.set_shader_parameter("line_color", Color("f7c613"))
			mat.set_shader_parameter("line_energy", 0.25)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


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
			_factory_wall(root, W, L, H, pole)
			v.accent = new_neon(pc, 0.4)
			v.accent_base = 0.4
			v.accent_gain = 1.6
			# Сигнальная лампа-полоса по верху: горит, когда стена тянет шар
			if magnetic:
				mi(box_mesh(Vector3(W * 0.35, L - 0.1, 0.03)), v.accent, Vector3(0, 0, FLOOR_Z + H + 0.03), root)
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
				v.accent_base = 0.72
				v.accent_gain = 1.3
				# Неоновые полосы на обеих длинных гранях + полоса по верху
				for sx in [-1.0, 1.0]:
					mi(box_mesh(Vector3(0.03, L - 0.08, 0.14)), v.accent, Vector3(sx * (W * 0.5 + 0.012), 0, FLOOR_Z + H * 0.55), root)
				mi(box_mesh(Vector3(W * 0.23, L - 0.06, 0.02)), v.accent, Vector3(0, 0, FLOOR_Z + H + 0.008), root)
			# Торцы-заглушки
			for sy in [-1.0, 1.0]:
				mi(box_mesh(Vector3(W + 0.04, 0.06, H + 0.04)), mat_trim(), Vector3(0, sy * (L * 0.5 - 0.03), zc), root)
			if kind == "neon" and magnetic:
				for sy in [-1.0,1.0]:
					mi(box_mesh(Vector3(W*0.86,0.09,0.036)),v.accent,Vector3(0,sy*maxf(0,L*0.5-0.16),FLOOR_Z+H+0.012),root)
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
		var spots: Array[Vector3] = []
		for i in n2:
			spots.append(Vector3(0, -L * 0.5 + (i + 0.5) * L / n2, FLOOR_Z + H + 0.035))
		var lc := style.ink if kind == "toon" else (Color.WHITE if kind == "plastic" else pc.lightened(0.5))
		var lm := mi(letters_mesh(letter, 56, spots, -root.rotation.z), mat_letters(lc), Vector3.ZERO, root)
		lm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Статичные детали стены — одним мешем на материал
	merge(root)
	v.pole = pole
	v.refresh(0.0, 0.0, 0.0)
	return v


## Стена фабрики: стальной короб + серая рифлёная кромка + заклёпки (MultiMesh).
## 4 вызова отрисовки на стену любой длины (раньше — по мешу на каждый кирпич).
func _factory_wall(root: Node3D, W: float, L: float, H: float, pole: int) -> void:
	mi(box_mesh(Vector3(W, L, H)), mat_body(pole), Vector3(0, 0, FLOOR_Z + H * 0.5), root)
	var stripe: ShaderMaterial = _mats.get("factory_stripe")
	if stripe == null:
		stripe = new_glow(Color("9aa3b5"), 1, 0.22)
		stripe.set_shader_parameter("freq", 1.0)
		stripe.set_shader_parameter("speed", 0.0)
		_mats["factory_stripe"] = stripe
	# Наклонные полосы по низу стены с обеих сторон
	for sx in [-1.0, 1.0]:
		var q := mi(quad_mesh(Vector2(0.16, L - 0.04)), stripe, Vector3(sx * (W * 0.5 + 0.004), 0, FLOOR_Z + 0.1), root)
		q.rotation.y = PI * 0.5
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var n := maxi(2, int(L / 0.4))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sphere_mesh(0.025, 6)
	mm.instance_count = n * 2
	for i in n:
		var y := -L * 0.5 + (i + 0.5) * L / n
		for k in 2:
			mm.set_instance_transform(i * 2 + k, Transform3D(Basis.IDENTITY, Vector3((k - 0.5) * W * 0.7, y, FLOOR_Z + H + 0.005)))
	var riv := MultiMeshInstance3D.new()
	riv.multimesh = mm
	riv.material_override = mat_metal(Color(0.75, 0.77, 0.8), 0.3)
	riv.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(riv)


## Полоса шипов (2D: начало — середина основания, острия в локальный -Y).
func make_spikes(size2: Vector2, spike_w: float) -> Node3D:
	var root := Node3D.new()
	var n := maxi(1, roundi(size2.x / spike_w))
	var w := size2.x / n * U
	var h := size2.y * U
	var sides := int({"neon":4,"space":5,"toon":3,"deco":8,"plastic":6}[kind])
	var cone := cyl_mesh(w*0.12 if kind=="plastic" else 0.0, w*0.46, h, sides)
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
	mi(box_mesh(Vector3(size2.x * U, 0.08, 0.66)), mat_metal(Color(0.2, 0.2, 0.24), 0.4) if kind == "toon" else mat_neon(c_hazard.darkened(0.25), 0.7), Vector3(0, 0.04, FLOOR_Z + 0.33), root)
	# Опасное свечение по кромке
	if kind != "toon":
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
				m.emission_energy_multiplier = 0.82
			"toon":
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				m.next_pass = mat_outline()
			"deco":
				m.metallic = 0.6      # раскалённые: серебро на золоте терялось
				m.roughness = 0.25
				m.emission_enabled = true
				m.emission = c_hazard
				m.emission_energy_multiplier = 0.9
			"plastic":
				m.roughness = 0.3
				m.emission_enabled = true
				m.emission = c_hazard
				m.emission_energy_multiplier = 0.35
		_mats["spike"] = _m652
	return _m652


## Финишные ворота: шахматная полоса + арка с надписью.
func arch(root: Node3D, width: float, h: float) -> void:
	var key := "arch_%.3f_%.3f" % [width,h]
	if not _meshes.has(key):
		_meshes[key] = preload("res://scripts/view3d/DistrictMesh.gd").new().arch(kind,width,h)
	var arch_view := mi(_meshes[key],gates,Vector3(0,0,FLOOR_Z),root)
	arch_view.rotation.x = PI*0.5
	arch_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arch_view.set_meta("keep",true)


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
	arch(root,W,2.05)
	var t := label(Loc.t("SIGN_FINISH"), 120, c_gold.lightened(0.3), root, Vector3(0, 0, FLOOR_Z + 3.04), Color(0, 0, 0, 0.6))
	t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	var glow := mi(quad_mesh(Vector2(W, 1.8)), new_glow(c_gold, 1, 0.35), Vector3(0, 0, FLOOR_Z + 1.0), root)
	glow.rotation.x = PI * 0.5
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
