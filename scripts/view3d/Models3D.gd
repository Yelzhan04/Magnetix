class_name Models3D
extends RefCounted
## v10: детальные 3D-модели предметов, собранные кодом (геометрия, а не картинки — чёткие при
## любом увеличении). Объёмные фигуры с фаской из 2D-контуров, тела вращения, огранка.
## Все сетки кэшируются по ключу: одна сетка на все копии предмета.
##
## Ось «лицом к камере» — +Z (как у значков бонусов). Монета — в плоскости XZ (ось Y),
## её ставит лицом к камере и вращает шейдер coin3d.

static var _cache := {}


## Треугольник с внешней нормалью n: порядок вершин подгоняется под лицевую сторону Godot
## (по часовой стрелке, если смотреть снаружи).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri(st, a, b, c, n)
	_tri(st, a, c, d, n)


## Площадь со знаком (> 0 — против часовой стрелки при оси Y вверх).
static func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func _ccw(p: PackedVector2Array) -> PackedVector2Array:
	if _area(p) < 0.0:
		var r := p.duplicate()
		r.reverse()
		return r
	return p


## Контур, сдвинутый внутрь на d (по биссектрисам углов, с ограничением на острых углах).
static func _inset(p: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		var a := p[(i - 1 + n) % n]
		var b := p[i]
		var c := p[(i + 1) % n]
		var e1 := (b - a).normalized()
		var e2 := (c - b).normalized()
		var n1 := Vector2(-e1.y, e1.x)   # внутрь для обхода против часовой
		var n2 := Vector2(-e2.y, e2.x)
		var m := (n1 + n2)
		if m.length() < 0.001:
			m = n1
		m = m.normalized()
		var k := maxf(0.35, m.dot(n1))
		out.append(b + m * (d / k))
	return out


## Объёмная фигура из 2D-контура: толщина depth по +Z, фаска bevel по переднему краю.
## Передняя грань на z = depth, задняя (если back) на z = 0.
static func extrude(key: String, outline: PackedVector2Array, depth: float, bevel: float, back: bool = true) -> ArrayMesh:
	var ck := "ex_" + key
	if _cache.has(ck):
		return _cache[ck]
	var p := _ccw(outline)
	var inner := _inset(p, bevel)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zf := depth
	var zb := depth - bevel
	# лицевая грань (если сдвинутый контур самопересёкся — берём честный сдвиг от Godot)
	var idx := Geometry2D.triangulate_polygon(inner)
	if idx.is_empty():
		for poly in Geometry2D.offset_polygon(p, -bevel, Geometry2D.JOIN_MITER):
			var pi := Geometry2D.triangulate_polygon(poly)
			for t in range(0, pi.size(), 3):
				_tri(st, _v3(poly[pi[t]], zf), _v3(poly[pi[t + 1]], zf), _v3(poly[pi[t + 2]], zf), Vector3.BACK)
	for t in range(0, idx.size(), 3):
		_tri(st, _v3(inner[idx[t]], zf), _v3(inner[idx[t + 1]], zf), _v3(inner[idx[t + 2]], zf), Vector3.BACK)
	var n := p.size()
	for i in n:
		var j := (i + 1) % n
		var e := (p[j] - p[i]).normalized()
		var out2 := Vector2(e.y, -e.x)   # наружу для обхода против часовой
		# фаска: плоская грань между внешним краем (zb) и внутренним (zf)
		var a := _v3(p[i], zb)
		var b := _v3(p[j], zb)
		var c := _v3(inner[j], zf)
		var d := _v3(inner[i], zf)
		var fn := (Vector3(out2.x, out2.y, 0.0) + Vector3.BACK).normalized()
		_quad(st, a, b, c, d, fn)
		# бок
		_quad(st, _v3(p[i], 0.0), _v3(p[j], 0.0), b, a, Vector3(out2.x, out2.y, 0.0))
	if back:
		var bi := Geometry2D.triangulate_polygon(p)
		for t in range(0, bi.size(), 3):
			_tri(st, _v3(p[bi[t]], 0.0), _v3(p[bi[t + 1]], 0.0), _v3(p[bi[t + 2]], 0.0), Vector3.FORWARD)
	var mesh := st.commit()
	_cache[ck] = mesh
	return mesh


static func _v3(v: Vector2, z: float) -> Vector3:
	return Vector3(v.x, v.y, z)


## Тело вращения вокруг оси Y по профилю (r, y). Грани профиля — с жёсткими рёбрами (чёткие
## фаски), по окружности — гладко.
static func _lathe(st: SurfaceTool, prof: PackedVector2Array, segs: int) -> void:
	for k in prof.size() - 1:
		var p0 := prof[k]
		var p1 := prof[k + 1]
		var d := (p1 - p0).normalized()
		var n2 := Vector2(-d.y, d.x)   # нормаль профиля (r, y), наружу при обходе сверху вниз
		for s in segs:
			var a0 := TAU * s / segs
			var a1 := TAU * (s + 1) / segs
			var c0 := Vector3(cos(a0), 0, sin(a0))
			var c1 := Vector3(cos(a1), 0, sin(a1))
			var v00 := c0 * p0.x + Vector3(0, p0.y, 0)
			var v01 := c1 * p0.x + Vector3(0, p0.y, 0)
			var v10 := c0 * p1.x + Vector3(0, p1.y, 0)
			var v11 := c1 * p1.x + Vector3(0, p1.y, 0)
			var cm := (c0 + c1).normalized()
			var nn := (cm * n2.x + Vector3(0, n2.y, 0)).normalized()
			if p0.x > 0.0001:
				_tri(st, v00, v01, v11, nn)
			if p1.x > 0.0001:
				_tri(st, v00, v11, v10, nn)


## Монета: ободок с фасками, утопленное поле, выпуклая звезда с обеих сторон. Радиус 0.18.
static func coin_mesh(kind := "toon") -> ArrayMesh:
	var key := "coin_" + kind
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# профиль сверху вниз: центр поля → ободок → ребро → низ
	var prof := PackedVector2Array([
		Vector2(0.0, 0.014), Vector2(0.122, 0.014), Vector2(0.134, 0.027), Vector2(0.166, 0.027),
		Vector2(0.18, 0.015), Vector2(0.18, -0.015), Vector2(0.166, -0.027), Vector2(0.134, -0.027),
		Vector2(0.122, -0.014), Vector2(0.0, -0.014)])
	var sides := int({"neon":8, "space":6, "toon":16, "deco":20, "plastic":12}[kind])
	_lathe(st, prof, sides)
	# звезда: выпуклая с фаской, на обеих сторонах
	var emblem := star_outline(5, 0.093, 0.043)
	match kind:
		"neon":
			emblem = PackedVector2Array([Vector2(0.038,0.1),Vector2(-0.07,0),Vector2(-0.015,0),Vector2(-0.04,-0.1),Vector2(0.07,0.018),Vector2(0.018,0.018)])
		"space":
			emblem = star_outline(4,0.106,0.045)
		"deco":
			emblem = star_outline(8,0.1,0.064)
		"plastic":
			emblem = star_outline(6,0.1,0.07)
	var star := extrude(key+"_stamp",emblem,0.016,0.006,false)
	var up := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.012, 0))     # +Z → +Y
	var down := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.012, 0))   # +Z → −Y
	st.append_from(star, 0, up)
	st.append_from(star, 0, down)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## Огранённый кристалл (как бриллиант): площадка сверху, коронка, рундист, павильон к острию.
## Ось — Z (площадка смотрит вверх, к камере). Грани плоские — блики «играют» при вращении.
static func gem_mesh(r: float, crown: float, pavilion: float, n: int = 8) -> ArrayMesh:
	var key := "gem_%.3f_%.3f_%.3f_%d" % [r, crown, pavilion, n]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var girdle: Array[Vector3] = []
	var table: Array[Vector3] = []
	var gh := r * 0.08   # высота рундиста
	for i in n:
		var a := TAU * i / n
		girdle.append(Vector3(cos(a) * r, sin(a) * r, 0.0))
		var at := a + PI / n
		table.append(Vector3(cos(at) * r * 0.55, sin(at) * r * 0.55, crown))
	var top := Vector3(0, 0, crown)
	var culet := Vector3(0, 0, -pavilion)
	for i in n:
		var j := (i + 1) % n
		var g0 := girdle[i] + Vector3(0, 0, gh)
		var g1 := girdle[j] + Vector3(0, 0, gh)
		# площадка
		_tri(st, top, table[i], table[j], Vector3.BACK)
		# коронка: треугольник к рундисту и «звёздные» грани
		_flat(st, g0, g1, table[i])
		_flat(st, table[i], g1, table[j])
		# рундист
		_flat_quad(st, girdle[i], girdle[j], g1, g0)
		# павильон: две грани на сектор, чтобы игра света была богаче
		var mid := (girdle[i] + girdle[j]) * 0.5 * 0.92 + Vector3(0, 0, -pavilion * 0.35)
		_flat(st, girdle[i], girdle[j], mid)
		_flat(st, girdle[i], mid, culet)
		_flat(st, mid, girdle[j], culet)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## Плоская грань с нормалью наружу от оси Z.
static func _flat(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var nn := (b - a).cross(c - a).normalized()
	var ctr := (a + b + c) / 3.0
	if nn.dot(ctr - Vector3(0, 0, ctr.z * 0.3)) < 0.0:
		nn = -nn
	_tri(st, a, b, c, nn)


static func _flat_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_flat(st, a, b, c)
	_flat(st, a, c, d)


# ---------------------------------------------------------------- контуры (против часовой, Y вверх)

static func star_outline(points: int, r_out: float, r_in: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in points * 2:
		var a := PI * 0.5 + TAU * i / (points * 2)
		var r := r_out if i % 2 == 0 else r_in
		p.append(Vector2(cos(a), sin(a)) * r)
	return p


## Крест «плюс» (аптечка).
static func cross_outline(s: float, w: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(w, s), Vector2(-w, s), Vector2(-w, w), Vector2(-s, w), Vector2(-s, -w), Vector2(-w, -w),
		Vector2(-w, -s), Vector2(w, -s), Vector2(w, -w), Vector2(s, -w), Vector2(s, w), Vector2(w, w)])


## Щит: прямой верх, прямые бока до середины, дальше плавно к острию внизу. s — полуширина.
static func shield_outline(s: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var top := s * 1.0
	var bot := -s * 1.25
	var n := 12
	# левый бок сверху вниз
	for k in n + 1:
		var t := float(k) / n
		var y := lerpf(top, bot, t)
		var x := s if t < 0.35 else s * cos((t - 0.35) / 0.65 * PI * 0.5)
		p.append(Vector2(-x, y))
	# правый бок снизу вверх (без нижней точки — она уже есть)
	for k in range(n - 1, -1, -1):
		var t := float(k) / n
		var y := lerpf(top, bot, t)
		var x := s if t < 0.35 else s * cos((t - 0.35) / 0.65 * PI * 0.5)
		p.append(Vector2(x, y))
	# верхний край: лёгкий выгиб вниз к середине
	p.append(Vector2(s * 0.5, top - s * 0.06))
	p.append(Vector2(0, top - s * 0.1))
	p.append(Vector2(-s * 0.5, top - s * 0.06))
	return _ccw(p)


## Подкова магнита: дуга снизу, две ножки вверх (без кончиков — их делают отдельно).
static func horseshoe_outline(r_out: float, r_in: float, leg: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var seg := 14
	# внешняя дуга: от правой ножки через низ к левой
	p.append(Vector2(r_out, leg))
	for k in seg + 1:
		var a := TAU - PI * float(k) / seg   # 0 → −π (по нижней половине)
		p.append(Vector2(cos(a), sin(a)) * r_out)
	p.append(Vector2(-r_out, leg))
	p.append(Vector2(-r_in, leg))
	for k in seg + 1:
		var a := PI + PI * float(k) / seg
		p.append(Vector2(cos(a), sin(a)) * r_in)
	p.append(Vector2(r_in, leg))
	return _ccw(p)


## Шеврон «вверх» (ускорение).
static func chevron_outline(w: float, h: float, t: float) -> PackedVector2Array:
	return _ccw(PackedVector2Array([
		Vector2(0, h), Vector2(w, h - w * 0.9), Vector2(w, h - w * 0.9 - t), Vector2(0, h - t),
		Vector2(-w, h - w * 0.9 - t), Vector2(-w, h - w * 0.9)]))


## Скруглённый прямоугольник.
static func rounded_rect(w: float, h: float, r: float, seg: int = 4) -> PackedVector2Array:
	var p := PackedVector2Array()
	var cs := [Vector2(w - r, h - r), Vector2(-w + r, h - r), Vector2(-w + r, -h + r), Vector2(w - r, -h + r)]
	for q in 4:
		for k in seg + 1:
			var a := PI * 0.5 * q + PI * 0.5 * float(k) / seg
			p.append(cs[q] + Vector2(cos(a), sin(a)) * r)
	return p


## Кольцо (циферблат) — контур без дырки не сделать, поэтому кольцо из сегментов-дуг.
static func ring_mesh(key: String, r_out: float, r_in: float, depth: float, bevel: float, segs: int = 24) -> ArrayMesh:
	var ck := "ring_" + key
	if _cache.has(ck):
		return _cache[ck]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# профиль поперечного сечения (r, z) с фасками сверху, обходим как тело вращения вокруг Z
	var prof := PackedVector2Array([
		Vector2(r_in, 0.0), Vector2(r_in, depth - bevel), Vector2(r_in + bevel, depth),
		Vector2(r_out - bevel, depth), Vector2(r_out, depth - bevel), Vector2(r_out, 0.0)])
	for k in prof.size() - 1:
		var p0 := prof[k]
		var p1 := prof[k + 1]
		var d := (p1 - p0).normalized()
		var n2 := Vector2(-d.y, d.x)
		for s in segs:
			var a0 := TAU * s / segs
			var a1 := TAU * (s + 1) / segs
			var c0 := Vector3(cos(a0), sin(a0), 0)
			var c1 := Vector3(cos(a1), sin(a1), 0)
			var cm := (c0 + c1).normalized()
			var nn := (cm * n2.x + Vector3(0, 0, n2.y)).normalized()
			_quad(st, c0 * p0.x + Vector3(0, 0, p0.y), c1 * p0.x + Vector3(0, 0, p0.y),
					c1 * p1.x + Vector3(0, 0, p1.y), c0 * p1.x + Vector3(0, 0, p1.y), nn)
	var mesh := st.commit()
	_cache[ck] = mesh
	return mesh


# ---------------------------------------------------------------- коробки и цилиндры с фаской

## Треугольник с нормалью в каждой вершине (гладкое тело вращения); порядок — по нормали грани.
static func _tri_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, fn: Vector3) -> void:
	if (b - a).cross(c - a).dot(fn) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	st.set_normal(na)
	st.add_vertex(a)
	st.set_normal(nb)
	st.add_vertex(b)
	st.set_normal(nc)
	st.add_vertex(c)


## Коробка со скошенными рёбрами (как у моделей из редактора): рёбра ловят блики,
## поэтому стены и детали выглядят объёмными, а не плоскими гранями. size — как у BoxMesh.
static func bevel_box(size: Vector3, b: float) -> ArrayMesh:
	var key := "bbox_%s_%.4f" % [size, b]
	if _cache.has(key):
		return _cache[key]
	var h := size * 0.5
	b = minf(b, minf(h.x, minf(h.y, h.z)) * 0.45)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ax := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	# грани
	for a in 3:
		var u: int = (a + 1) % 3
		var v: int = (a + 2) % 3
		for s in [-1.0, 1.0]:
			var n: Vector3 = ax[a] * s
			var p := []
			for cu in [-1.0, 1.0]:
				for cv in [-1.0, 1.0]:
					var q := Vector3.ZERO
					q[a] = s * h[a]
					q[u] = cu * (h[u] - b)
					q[v] = cv * (h[v] - b)
					p.append(q)
			_quad(st, p[0], p[1], p[3], p[2], n)
	# рёбра
	for a in 3:
		var c: int = (a + 1) % 3
		var d: int = (a + 2) % 3
		for sa in [-1.0, 1.0]:
			for sc in [-1.0, 1.0]:
				var n: Vector3 = (ax[a] * sa + ax[c] * sc).normalized()
				var pts := []
				for sd in [-1.0, 1.0]:
					var q1 := Vector3.ZERO   # на грани a
					q1[a] = sa * h[a]
					q1[c] = sc * (h[c] - b)
					q1[d] = sd * (h[d] - b)
					var q2 := Vector3.ZERO   # на грани c
					q2[a] = sa * (h[a] - b)
					q2[c] = sc * h[c]
					q2[d] = sd * (h[d] - b)
					pts.append(q1)
					pts.append(q2)
				_quad(st, pts[0], pts[1], pts[3], pts[2], n)
	# углы
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var px := Vector3(sx * h.x, sy * (h.y - b), sz * (h.z - b))
				var py := Vector3(sx * (h.x - b), sy * h.y, sz * (h.z - b))
				var pz := Vector3(sx * (h.x - b), sy * (h.y - b), sz * h.z)
				_tri(st, px, py, pz, Vector3(sx, sy, sz).normalized())
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## Цилиндр/усечённый конус по оси Y (как CylinderMesh) со скошенными краями торцов.
static func bevel_cyl(top: float, bottom: float, height: float, segs: int, b: float) -> ArrayMesh:
	var key := "bcyl_%.4f_%.4f_%.4f_%d_%.4f" % [top, bottom, height, segs, b]
	if _cache.has(key):
		return _cache[key]
	var hh := height * 0.5
	b = minf(b, minf(hh * 0.45, minf(top, bottom) * 0.45))
	# профиль (r, y) сверху вниз: торец → фаска → бок → фаска → торец
	var prof := PackedVector2Array([Vector2(0, hh), Vector2(top - b, hh), Vector2(top, hh - b),
			Vector2(bottom, -hh + b), Vector2(bottom - b, -hh), Vector2(0, -hh)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in prof.size() - 1:
		var p0 := prof[k]
		var p1 := prof[k + 1]
		var d := (p1 - p0).normalized()
		var n2 := Vector2(-d.y, d.x)
		var smooth := k == 2   # бок гладкий, торцы и фаски — с чёткими рёбрами
		for s in segs:
			var a0 := TAU * s / segs
			var a1 := TAU * (s + 1) / segs
			var c0 := Vector3(cos(a0), 0, sin(a0))
			var c1 := Vector3(cos(a1), 0, sin(a1))
			var cm := (c0 + c1).normalized()
			var n0 := (c0 * n2.x + Vector3(0, n2.y, 0)).normalized()
			var n1 := (c1 * n2.x + Vector3(0, n2.y, 0)).normalized()
			var nm := (cm * n2.x + Vector3(0, n2.y, 0)).normalized()
			if not smooth and absf(n2.y) > 0.99:
				n0 = nm
				n1 = nm
			var v00 := c0 * p0.x + Vector3(0, p0.y, 0)
			var v01 := c1 * p0.x + Vector3(0, p0.y, 0)
			var v10 := c0 * p1.x + Vector3(0, p1.y, 0)
			var v11 := c1 * p1.x + Vector3(0, p1.y, 0)
			if p0.x > 0.0001:
				_tri_n(st, v00, v01, v11, n0, n1, n1, nm)
			if p1.x > 0.0001:
				_tri_n(st, v00, v11, v10, n0, n1, n0, nm)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh
