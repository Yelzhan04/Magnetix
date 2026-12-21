class_name WorldDecor
extends RefCounted
## Окружение каждого мира за стенами трассы. Строится кусками по CHUNK м: в куске 2–3 MultiMesh
## (по одному вызову отрисовки на слой), далёкие куски отсекаются камерой. На «низком» качестве
## (веб) — только основной слой. Ничего не двигается на CPU.
##   Классика  — опоры ЛЭП, провода, щиты с лампами;
##   Sci-Fi    — парящие кристаллы и обломки;
##   Поп-арт   — цветные комикс-щиты с полосами;
##   Ар-деко   — золотые колонны со ступенчатыми капителями;
##   Фабрика   — стальные колонны с жёлтыми поясами, трубы, штабели контейнеров.

const CHUNK := 16.0


## idx0 — номер первого куска (бесконечный забег достраивает декор кусками дальше).
## Возвращает номер следующего куска. У каждого куска meta "y1" — где он кончается (для уборки).
static func build(th: Theme3D, parent: Node3D, y0: float, y1: float, idx0: int = 0) -> int:
	var hq := Stage3D.current == null or Stage3D.current.high_quality
	var y := y0
	var idx := idx0
	while y < y1:
		var root := Node3D.new()
		root.name = "Decor%d" % idx
		root.set_meta("kind", "Decor")
		root.set_meta("y1", minf(y + CHUNK, y1))
		parent.add_child(root)
		_chunk(th, root, y, minf(y + CHUNK, y1), hq, idx)
		y += CHUNK
		idx += 1
	return idx


static func _mm(mesh: Mesh, xforms: Array[Transform3D], mat: Material, root: Node3D, cols: Array[Color] = []) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i % cols.size()])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inst)


static func _colored(rough: float, metal: float = 0.0, emit: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission_energy_multiplier = emit
	return m


static func _chunk(th: Theme3D, root: Node3D, a: float, b: float, hq: bool, idx: int) -> void:
	var Z := Theme3D.FLOOR_Z
	var up := Basis(Vector3.RIGHT, PI * 0.5)        # ось цилиндра Y → Z (вертикально)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (idx + 1)
	match th.kind:
		"neon":
			var towers: Array[Transform3D] = []
			var cables: Array[Transform3D] = []
			var panels: Array[Transform3D] = []
			var y := a + 2.0
			while y < b:
				for sx in [-1.0, 1.0]:
					var h := rng.randf_range(1.3, 2.7)
					towers.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1, 1, h / 2.4)), Vector3(sx * 4.6, y, Z + h * 0.5)))
					if hq:
						for k in 3:
							panels.append(Transform3D(Basis.IDENTITY, Vector3(sx * 4.6, y, Z + h - 0.18 * (k + 1))))
					# Лампы — на вершинах опор, а не на стенах: на стене жёлтое читалось как опасность
					panels.append(Transform3D(Basis.IDENTITY, Vector3(sx * 4.6, y, Z + h)))
				y += 4.0
			for sx in [-1.0, 1.0]:
				for k in 2:
					cables.append(Transform3D(Basis.IDENTITY, Vector3(sx * (4.45 + k * 0.3), (a + b) * 0.5, Z + 2.35 - k * 0.12)))
			_mm(th.box_mesh(Vector3(0.56, 0.72, 2.4)), towers, th.mat_metal(Color(0.2, 0.22, 0.28), 0.35), root)
			_mm(th.box_mesh(Vector3(0.59, 0.75, 0.055)), panels, _colored(0.24, 0.25, 0.9), root, [Color("28bcff"), Color("ab53ff"), Color("ff428e")])
			if hq:
				_mm(th.box_mesh(Vector3(0.02, b - a, 0.02)), cables, th.mat_neon(Color("2ea8ff"), 1.6), root)
		"space":
			var gems: Array[Transform3D] = []
			var rocks: Array[Transform3D] = []
			var n := int((b - a) / 1.4)
			for i in n:
				var sx := -1.0 if i % 2 == 0 else 1.0
				var basis := Basis.from_euler(Vector3(rng.randf() * 3.0, rng.randf() * 3.0, rng.randf() * 3.0)).scaled(Vector3.ONE * rng.randf_range(0.6, 1.8))
				var p := Vector3(sx * rng.randf_range(4.3, 7.0), a + i * 1.4 + rng.randf(), Z + rng.randf_range(0.4, 2.6))
				if i % 3 == 0:
					rocks.append(Transform3D(basis, p))
				else:
					gems.append(Transform3D(basis, p))
			_mm(th.crystal_mesh(0.14, 0.4), gems, th.mat_neon(th.c_special.lerp(th.c_n, 0.4), 1.2), root)
			if hq:
				_mm(th.torus_mesh(0.24, 0.28, 16), rocks, th.mat_neon(Color("ae68ff"), 0.85), root)
		"toon":
			var boards: Array[Transform3D] = []
			var bars: Array[Transform3D] = []
			var y2 := a + 1.5
			while y2 < b:
				for sx in [-1.0, 1.0]:
					var h := rng.randf_range(0.9, 1.8)
					boards.append(Transform3D(Basis(Vector3.UP, sx * 0.32).scaled(Vector3(1, 1, h)), Vector3(sx * rng.randf_range(4.4, 5.4), y2 + rng.randf(), Z + h * 0.6)))
					bars.append(Transform3D(Basis.IDENTITY, Vector3(sx * 4.05, y2 + 1.5, Z + 0.06)))
				y2 += 3.2
			var cols: Array[Color] = [Color("ff5fa2"), Color("2ec4ff"), Color("ffe14d"), Color("ffffff"), Color("ff2e4d")]
			var m := _colored(0.7)
			m.next_pass = th.mat_outline()
			_mm(th.box_mesh(Vector3(0.9, 0.25, 1.2)), boards, m, root, cols)
			if hq:
				_mm(th.box_mesh(Vector3(0.6, 1.25, 0.04)), bars, th.mat_neon(Color("ff5fa2"), 0.25), root)
		"deco":
			var cols2: Array[Transform3D] = []
			var caps: Array[Transform3D] = []
			var y3 := a + 1.0
			while y3 < b:
				for sx in [-1.0, 1.0]:
					cols2.append(Transform3D(up, Vector3(sx * 4.3, y3, Z + 1.1)))
					caps.append(Transform3D(Basis.IDENTITY, Vector3(sx * 4.3, y3, Z + 2.25)))
					caps.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.7, 0.7, 1.0)), Vector3(sx * 4.3, y3, Z + 2.4)))
				y3 += 3.0
			_mm(th.cyl_mesh(0.16, 0.2, 2.2, 10), cols2, th.mat_metal(Color("16453f"), 0.24), root)
			_mm(th.gear_mesh(0.37, 10, 0.12), caps, th.mat_trim(), root)
		"plastic":
			var pillars: Array[Transform3D] = []
			var bands: Array[Transform3D] = []
			var pipes: Array[Transform3D] = []
			var crates: Array[Transform3D] = []
			var y4 := a + 2.0
			while y4 < b:
				for sx in [-1.0, 1.0]:
					pillars.append(Transform3D(Basis.IDENTITY, Vector3(sx * 4.5, y4, Z + 1.6)))
					for z in [0.5, 2.65, 3.05]:
						bands.append(Transform3D(Basis.IDENTITY, Vector3(sx * 4.5, y4, Z + z)))
					if rng.randf() < 0.6:
						var s := rng.randf_range(0.5, 0.8)
						crates.append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), Vector3(sx * rng.randf_range(5.2, 6.2), y4 + 1.6, Z + s * 0.4)))
				y4 += 4.0
			for sx in [-1.0, 1.0]:
				pipes.append(Transform3D(Basis.IDENTITY, Vector3(sx * 4.05, (a + b) * 0.5, Z + 1.35)))
				pipes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.7, 1, 0.7)), Vector3(sx * 4.2, (a + b) * 0.5, Z + 1.6)))
			_mm(th.box_mesh(Vector3(0.3, 0.3, 3.2)), pillars, th.mat_metal(Color(0.36, 0.38, 0.42), 0.45), root)
			_mm(th.box_mesh(Vector3(0.38, 0.38, 0.16)), bands, th.mat_neon(Color("ff841c"), 0.6), root)
			_mm(th.cyl_mesh(0.08, 0.08, b - a, 10), pipes, th.mat_metal(Color(0.55, 0.3, 0.2), 0.4), root)
			if hq:
				var cc: Array[Color] = [Color("2f6fb0"), Color("c9772b"), Color("3f8a4a"), Color("b5482f")]
				_mm(th.box_mesh(Vector3(1.0, 1.0, 0.8)), crates, _colored(0.6, 0.3), root, cc)
