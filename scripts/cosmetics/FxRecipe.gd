class_name FxRecipe
extends RefCounted
## Проигрыватель косметических эффектов. Эффект удара, переключения или победы записан в
## каталоге как список шагов "steps": [{"p": вид, "t": задержка, ...}]. Виды шагов:
##   shock  — кольцо (r, life, c, rev, w)            spray — разлёт фигур (s, n, v, life, size, g, spread, up)
##   burst  — мягкие искры (n, v, life, size, c, up)  figure — фигура лицом к камере (s, from, r, life, spin, n, ring, x, y)
##   halo   — кольцо из фигур (s, n, r, size, spin)   bolts — ломаные молнии (n, r, life, c)
##   rain   — фигуры сверху (s, n, w, life, size)     beam — столб света (r, h, life, c)
##   word   — короткое слово (text или key)            flash — вспышка света (e, r, life, c)
##   ghost  — шар на миг прозрачен (life)              dragon — пролёт дракона (life)
## Фигуры удара и переключения лежат на трассе под шаром: шар и препятствия рисуются поверх них.
## Слова и эффекты победы повёрнуты к камере.
## Цвет c: 1 или 2 — цвета предмета, 0 — цвет полюса, 3 — белый. Только картинка: ни правил, ни физики.

const KINDS := ["shock", "burst", "spray", "figure", "halo", "rain", "beam", "word", "bolts", "flash", "ghost", "dragon"]
## Пределы, чтобы эффект не закрывал препятствия: [радиус, длительность]. Победа — после финиша.
const LIMITS := {"hit": [1.5, 0.75], "switch": [1.6, 0.6], "win": [4.0, 2.6]}


static func play(it: Dictionary, at: Vector3, dir: Vector3, k: float, pole: Color, node: Node) -> void:
	if Vfx._theme() == null or not is_instance_valid(node) or not node.is_inside_tree():
		return
	for s: Dictionary in it.get("steps", []):
		var t := float(s.get("t", 0.0))
		if t <= 0.0:
			_step(s, it, at, dir, k, pole, node)
		else:
			var tw := node.create_tween()   # живёт не дольше узла
			tw.tween_interval(t)
			tw.tween_callback(_step.bind(s, it, at, dir, k, pole, node))


static func color(it: Dictionary, i: int, pole: Color) -> Color:
	match i:
		0: return pole
		2: return it["c2_c"]
		3: return Color.WHITE
	return it["c1_c"]


## В превью магазина камера ближе — фигуры меньше.
static func _zoom() -> float:
	return 0.5 if Stage3D.current == null and Vfx.preview_close else 1.0


static func _step(s: Dictionary, it: Dictionary, at: Vector3, dir: Vector3, k: float, pole: Color, node: Node) -> void:
	if Vfx._theme() == null:
		return
	var c := color(it, int(s.get("c", 1)), pole)
	var c2 := color(it, int(s.get("c2", 2)), pole)
	var life := float(s.get("life", 0.4))
	var r := float(s.get("r", 1.0))
	var n := int(s.get("n", 10))
	if it["cat"] == "hit":
		n = maxi(3, int(n * (0.55 + 0.45 * k)))
	var pos := at
	if s.has("x") or s.has("y"):   # победа: точки вокруг, в плоскости экрана
		var b := _facing(node)
		pos += (b.x * float(s.get("x", 0.0)) + b.y * float(s.get("y", 0.0))) * _zoom()
	match str(s["p"]):
		"shock":
			Vfx.shock(pos, c, r, life, float(s.get("w", 1.5)), bool(s.get("rev", false)))
		"burst":
			var up := bool(s.get("up", false))
			Vfx.burst(pos, c, n, float(s.get("v", 3.0)), life, float(s.get("size", 0.07)), 60.0 if up else float(s.get("spread", 180.0)),
					Vector3.BACK if up else dir, Vector3(0, 0, float(s.get("g", 0.0))))
		"spray":
			_spray(pos, str(s["s"]), c, c2, n, float(s.get("v", 3.0)), life, float(s.get("size", 0.08)), float(s.get("g", -5.0)),
					float(s.get("spread", 180.0)), Vector3.BACK if s.get("up", false) else dir)
		"rain":
			var p := _spray(pos + Vector3(0, 0, 1.7 * _zoom()), str(s["s"]), c, c2, n, 0.5, life, float(s.get("size", 0.1)), float(s.get("g", -1.6)), 180.0, Vector3.BACK)
			if p:
				p.explosiveness = 0.2
				p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
				var w := float(s.get("w", 1.8)) * _zoom()
				p.emission_box_extents = Vector3(w, w * 0.6, 0.5)
		"figure":
			_figure(pos, FxShapes.mesh(str(s["s"]), 1.0, c, c2, int(s.get("n", 1)), float(s.get("ring", 0.0))), s, node, str(it["cat"]))
		"halo":
			var size := float(s.get("size", 0.16)) / r
			_figure(pos, FxShapes.mesh(str(s["s"]), size, c, c2, n, 1.0 - size), s, node, str(it["cat"]))
		"word":
			_figure(pos, _word(Loc.t(str(s["key"])) if s.has("key") else str(s["text"]), c, c2), s, node, str(it["cat"]))
		"bolts":
			_figure(pos, _bolts(n, c), s, node, str(it["cat"]))
		"beam":
			_beam(pos, c, r, float(s.get("h", 3.0)), life)
		"flash":
			Vfx.flash(pos, c, float(s.get("e", 4.0)), r, life)
		"ghost":
			if node is BallView3D:
				(node as BallView3D).ghost(life)
		"dragon":
			_dragon(pos, it, life, node)


static func _facing(node: Node) -> Basis:
	var cam := node.get_viewport().get_camera_3d()
	return cam.global_basis.orthonormalized() if cam else Basis.IDENTITY


static func _spray(at: Vector3, shape: String, c1: Color, c2: Color, n: int, v: float, life: float, size: float, g: float, spread: float,
		dir: Vector3) -> CPUParticles3D:
	size *= 1.6
	v *= 1.25
	var p := Vfx.burst(at, Color.WHITE, n, v, life, size, spread, dir, Vector3(0, 0, g), false, FxShapes.mesh(shape, size, c1, c2))
	if p:
		p.material_override = FxShapes.mat()
		p.angular_velocity_min = -300.0
		p.angular_velocity_max = 300.0
		p.particle_flag_rotate_y = true
	return p


## Плоскость трассы для узла (в INFINITE RUN она поворачивает вместе с путём).
static func _ground(node: Node) -> Basis:
	return (node as Node3D).global_basis.orthonormalized() if node is RunBall else Basis.IDENTITY


## Фигура вырастает от from до r, вращается и гаснет. Переключение следует за шаром.
static func _figure(at: Vector3, mesh: Mesh, s: Dictionary, node: Node, cat: String) -> void:
	var pool := Vfx._pool()
	if pool == null:
		return
	var life := float(s.get("life", 0.4))
	var m := pool.take_figure(life + 0.05)
	var mat := m.material_override as StandardMaterial3D
	m.mesh = mesh
	mat.vertex_color_use_as_albedo = not mesh is TextMesh
	mat.albedo_color = Color.WHITE
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if s.get("add", false) and Vfx._theme().kind not in ["toon", "plastic"] else BaseMaterial3D.BLEND_MODE_MIX
	if mesh is TextMesh:
		mat.albedo_color = mesh.get_meta("color")
	var flat := cat in ["hit", "switch"] and not mesh is TextMesh
	mat.no_depth_test = not flat
	mat.render_priority = 2 if mesh is TextMesh else 0
	var base := mat.albedo_color
	var r1 := float(s.get("r", 1.0)) * _zoom()
	var r0 := float(s.get("from", 0.25)) * r1
	var spin := deg_to_rad(float(s.get("spin", 0.0)))
	var turn := deg_to_rad(float(s.get("turn", 0.0)))
	var hold := float(s.get("hold", 0.35))      # доля времени без угасания
	var top := float(s.get("a", 0.9))
	var follow: Node3D = node if node is BallView3D else null
	var off := at - follow.global_position if follow else Vector3.ZERO
	var rise := float(s.get("rise", 0.0)) * _zoom()
	var lift := 0.3 * _zoom()   # чуть ближе к камере, чтобы не резался шаром и полом
	var place := func(u: float) -> void:
		if not is_instance_valid(m) or not is_instance_valid(node) or not node.is_inside_tree():
			return
		var b := _ground(node) if flat else _facing(node)
		var grow := 1.0 - pow(1.0 - minf(1.0, u * 1.6), 3.0)
		var k := lerpf(r0, r1, grow)
		if s.get("pop", false):   # пружинка
			k *= 1.0 + 0.22 * sin(minf(1.0, u * 2.2) * PI)
		var o := (follow.global_position if follow and is_instance_valid(follow) else at - off) + off
		m.global_transform = Transform3D(b * Basis(Vector3.BACK, turn + spin * u) * Basis.from_scale(Vector3(k, k, k)), o + b.z * (-0.17 if flat else lift) + b.y * rise * u)
		mat.albedo_color = Color(base, top * clampf((1.0 - u) / maxf(0.05, 1.0 - hold), 0.0, 1.0))
	place.call(0.0)
	m.visible = true
	var tw := m.create_tween()
	tw.tween_method(place, 0.0, 1.0, life)
	m.set_meta("tw", tw)


static var _words := {}


static func _word(text: String, c: Color, _c2: Color) -> TextMesh:
	var key := text + Loc.lang() + c.to_html()
	if not _words.has(key):
		var t := TextMesh.new()
		t.text = text
		t.font = Loc.sign_font(text)
		t.font_size = 64
		t.pixel_size = 0.5 / 64.0
		t.depth = 0.0
		var w := t.get_aabb().size.x
		if w > 2.0:   # длинное слово другого языка — та же ширина
			t.pixel_size *= 2.0 / w
		t.set_meta("color", c)
		_words[key] = t
	return _words[key]


## Ломаные молнии из центра: одна из трёх заготовок, чтобы вспышки не повторялись.
static var _bolt_n := 0


static func _bolts(n: int, c: Color) -> ArrayMesh:
	_bolt_n = (_bolt_n + 1) % 3
	var key := "bolts_%d_%d_%s" % [n, _bolt_n, c.to_html()]
	if FxShapes._meshes.has(key):
		return FxShapes._meshes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + _bolt_n
	var v := PackedVector3Array()
	var col := PackedColorArray()
	for i in n:
		var d := Vector2.from_angle(TAU * (i + rng.randf_range(-0.3, 0.3)) / n)
		var p := d * 0.18
		for j in 5:
			var q := d * (0.18 + 0.82 * (j + 1) / 5.0) + d.orthogonal() * rng.randf_range(-0.16, 0.16)
			var w := (q - p).orthogonal().normalized() * 0.045 * (1.0 - j / 5.5)
			for x in [p - w, p + w, q + w * 0.8, p - w, q + w * 0.8, q - w * 0.8]:
				v.append(Vector3(x.x, x.y, 0))
				col.append(Color.WHITE.lerp(c, 0.35 + 0.13 * j))
			p = q
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = col
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	FxShapes._meshes[key] = m
	return m


static func _beam(at: Vector3, c: Color, r: float, h: float, life: float) -> void:
	var th := Vfx._theme()
	var root := Vfx._root()
	if root == null:
		return
	var z := _zoom()
	var tube := CylinderMesh.new()   # у th.cyl_mesh со скосами нет UV, луч был бы невидим
	tube.top_radius = r * 0.7
	tube.bottom_radius = r
	tube.height = h
	tube.radial_segments = 16
	tube.cap_top = false
	tube.cap_bottom = false
	var b := th.mi(tube, th.new_glow(c, 0, 0.8), Vector3.ZERO, root)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.global_position = at + Vector3(0, 0, h * 0.5 * z)
	b.rotation.x = PI * 0.5
	b.scale = Vector3(0.1, z, 0.1)
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector3(z, z, z), life * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(b, "scale", Vector3(0.02, z, 0.02), life * 0.7).set_ease(Tween.EASE_IN)
	tw.tween_callback(b.queue_free)


## Дракон облетает шар по спирали вверх и исчезает.
static func _dragon(at: Vector3, it: Dictionary, life: float, node: Node) -> void:
	var root := Vfx._root()
	if root == null:
		return
	var rig := CosmeticRig.make({"id": "fx_dragon", "model": "mini_dragon", "cat": "pet", "c1_c": it["c1_c"], "c2_c": it["c2_c"]})
	rig.free_fly = true
	root.add_child(rig)
	var z := _zoom()
	var fly := func(u: float) -> void:
		if not is_instance_valid(node) or not is_instance_valid(rig):
			return
		var a := u * TAU * 1.6 - 1.2
		var k := sin(clampf(u * 1.05, 0.0, 1.0) * PI)
		rig.global_position = at + Vector3(cos(a) * 1.5, sin(a) * 0.8, 0.3 + 1.5 * u) * z
		rig.rotation = Vector3(0.35, 0, a)
		rig.scale = Vector3.ONE * (0.3 + 3.0 * pow(k, 0.5)) * z
		rig.tick(rig.get_process_delta_time(), Color.WHITE, Vector3.ZERO)
	fly.call(0.0)
	var tw := rig.create_tween()
	tw.tween_method(fly, 0.0, 1.0, life)
	tw.tween_callback(rig.queue_free)
