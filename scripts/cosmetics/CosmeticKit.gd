class_name CosmeticKit
extends RefCounted
## Сборщик моделей косметики: примитивы и фигуры складываются в один меш с цветами в вершинах,
## поэтому целая модель — это 1–3 вызова отрисовки.

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()

static var _prims := {}


static func _prim(key: String, make: Callable) -> Array:
	if not _prims.has(key):
		var m: PrimitiveMesh = make.call()
		_prims[key] = m.get_mesh_arrays()
	return _prims[key]


## glow — свечение 0..1 (у голограмм — плотность), pole — цвет полюса вместо c.
func _add(a: Array, xf: Transform3D, c: Color, glow: float, pole: bool) -> CosmeticKit:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var nb := xf.basis.inverse().transposed()
	var lc := c.srgb_to_linear()
	for i: int in a[Mesh.ARRAY_INDEX]:
		_v.append(xf * v[i])
		_n.append((nb * n[i]).normalized())
		_c.append(lc)
		_uv.append(Vector2(glow, 1.0 if pole else 0.0))
	return self


static func xf(at: Vector3, sz: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot) * Basis.from_scale(sz), at)


func ball(at: Vector3, sz: Vector3, c: Color, glow: float = 0.0, pole: bool = false, segs: int = 14) -> CosmeticKit:
	return _add(_prim("s%d" % segs, func() -> PrimitiveMesh:
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = segs
		m.rings = maxi(4, segs / 2)
		return m), xf(at, sz), c, glow, pole)


func box(at: Vector3, sz: Vector3, c: Color, glow: float = 0.0, pole: bool = false, rot: Vector3 = Vector3.ZERO) -> CosmeticKit:
	return _add(_prim("b", func() -> PrimitiveMesh: return BoxMesh.new()), xf(at, sz, rot), c, glow, pole)


## Цилиндр или конус вдоль оси Z: r1 — у +Z, r0 — у −Z.
func cone(at: Vector3, r0: float, r1: float, h: float, c: Color, glow: float = 0.0, pole: bool = false, rot: Vector3 = Vector3.ZERO, segs: int = 12) -> CosmeticKit:
	var k := maxf(r0, r1)
	return _add(_prim("c%.2f_%.2f_%d" % [r0 / k, r1 / k, segs], func() -> PrimitiveMesh:
		var m := CylinderMesh.new()
		m.top_radius = r1 / k
		m.bottom_radius = r0 / k
		m.height = 1.0
		m.radial_segments = segs
		m.rings = 1
		return m), Transform3D(Basis.from_euler(rot) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(k, h, k)), at), c, glow, pole)


## Кольцо в плоскости XY.
func ring(at: Vector3, r: float, w: float, c: Color, glow: float = 0.0, pole: bool = false, rot: Vector3 = Vector3.ZERO, segs: int = 32) -> CosmeticKit:
	return _add(_prim("t%.3f_%d" % [w / r, segs], func() -> PrimitiveMesh:
		var m := TorusMesh.new()
		m.inner_radius = 1.0 - w / r
		m.outer_radius = 1.0 + w / r
		m.rings = segs
		m.ring_segments = 6
		return m), Transform3D(Basis.from_euler(rot) * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(r, r, r)), at), c, glow, pole)


## Плоская фигура из FxShapes в плоскости XY, толщина depth (0 — лист).
func plate(shape: String, at: Vector3, size: float, c1: Color, c2: Color, glow: float = 0.0, rot: Vector3 = Vector3.ZERO, depth: float = 0.0, sx: float = 1.0) -> CosmeticKit:
	var tr := FxShapes.tris(shape)
	var pts: PackedVector2Array = tr[0]
	var x := xf(at, Vector3(size * sx, size, size), rot)
	for side in ([1.0, -1.0] if depth > 0.0 else [1.0]):
		for i in pts.size():
			var layer: int = tr[1][i]
			_v.append(x * Vector3(pts[i].x, pts[i].y, side * (depth + 0.012 * (layer if layer < 3 else 3))))
			_n.append((x.basis * Vector3(0, 0, side)).normalized())
			_c.append(FxShapes.tint(layer, c1, c2).srgb_to_linear())
			_uv.append(Vector2(glow, 0))
	return self


## Многоугольник по точкам (выпуклый), двусторонний — перепонки, лопасти.
func poly(pts: Array, c: Color, glow: float = 0.0, pole: bool = false) -> CosmeticKit:
	var nn: Vector3 = ((pts[1] as Vector3) - pts[0]).cross((pts[2] as Vector3) - pts[0]).normalized()
	for i in range(1, pts.size() - 1):
		for q in [pts[0], pts[i], pts[i + 1]]:
			_v.append(q)
			_n.append(nn)
			_c.append(c.srgb_to_linear())
			_uv.append(Vector2(glow, 1.0 if pole else 0.0))
	return self


func mesh() -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _n
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_TEX_UV] = _uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
