class_name BallLooks
extends RefCounted
## Облики новых шаров: шейдер (look) и форма (shape). Форма — только картинка: физический
## радиус шара у всех одинаковый, а меш не выходит за него больше чем на несколько процентов.

const TEXT := preload("res://shaders/core_looks.gdshaderinc")

static var _shaders := {}
static var _meshes := {}


static func shader(look: String) -> Shader:
	if not _shaders.has(look):
		var s := Shader.new()
		s.code = "#define LOOK_%s\n%s" % [look, TEXT.code]
		_shaders[look] = s
	return _shaders[look]


static func mesh(shape: String, r: float) -> Mesh:
	var key := "%s_%.3f" % [shape, r]
	if not _meshes.has(key):
		_meshes[key] = _build(shape, r)
	return _meshes[key]


## Расстояние от центра до поверхности в направлении d (1 — обычный шар).
static func _radius(shape: String, d: Vector3) -> float:
	match shape:
		"cube":
			var a := d.abs()
			return 0.76 / pow(pow(a.x, 6.0) + pow(a.y, 6.0) + pow(a.z, 6.0), 1.0 / 6.0)
		"facet":
			return _planes(d, _ico(), 0.965)
		"gem":
			return _planes(d, _gem(), 0.93)
		"heart":   # сердце лицом к камере: выемка сверху, острый низ, скруглено по толщине
			d = d.rotated(Vector3.RIGHT, -0.6)
			var a := absf(atan2(d.x, d.y))
			var k := 0.66 + 0.42 * smoothstep(0.0, 0.62, a) - 0.24 * smoothstep(0.95, 2.35, a) + 0.24 * smoothstep(2.5, 3.14, a)
			return lerpf(k, 0.84, pow(absf(d.z), 2.4))
		"gear":   # восемь зубьев, ось наклонена к камере
			d = d.rotated(Vector3.RIGHT, -0.6)
			var a := atan2(d.y, d.x)
			var side := 1.0 - smoothstep(0.42, 0.62, absf(d.z))
			return 0.84 + side * 0.24 * smoothstep(-0.18, 0.18, sin(a * 8.0))
		"rivet":
			var best := 0.0
			for q in _ico():
				best = maxf(best, d.dot(q))
			return 0.95 + 0.09 * smoothstep(0.972, 0.985, best)
		"crater":
			var v := 0.99
			for i in 9:
				var q := Vector3(sin(i * 2.4), cos(i * 1.7), sin(i * 4.1 + 1.0)).normalized()
				var x := d.dot(q)
				v -= 0.09 * smoothstep(0.90, 0.96, x) - 0.05 * smoothstep(0.86, 0.90, x) * (1.0 - smoothstep(0.90, 0.94, x))
			return v
		"lobes":
			var v := 0.0
			for q in _ico():
				v = maxf(v, _sphere_exit(d, q * 0.62, 0.42))
			return maxf(v, 0.8)
		"cluster":
			var v := 0.0
			for i in 14:
				var y := 1.0 - 2.0 * (i + 0.5) / 14.0
				var a := i * 2.39996
				v = maxf(v, _sphere_exit(d, Vector3(cos(a) * sqrt(1 - y * y), sin(a) * sqrt(1 - y * y), y) * 0.6, 0.42))
			return maxf(v, 0.7)
		"egg":
			return 1.0 / sqrt(d.x * d.x / 0.80 + d.y * d.y / (1.08 if d.y > 0.0 else 0.92) + d.z * d.z / 0.80)
		"flame":   # капля с мягким хвостом назад
			return 0.93 + 0.14 * pow(maxf(0.0, -d.y), 5.0) + 0.03 * sin(atan2(d.x, d.z) * 5.0) * maxf(0.0, -d.y)
		"skull":   # череп: широкий свод и узкая челюсть
			var jaw := smoothstep(0.1, 0.8, -d.y)
			return (1.0 - 0.12 * jaw) * (1.0 - 0.13 * jaw * absf(d.x)) * (1.0 - 0.06 * smoothstep(0.55, 0.95, absf(d.x)))
		"spiky":
			var best := 0.0
			for q in _ico():
				best = maxf(best, d.dot(q))
			return 0.88 + 0.22 * pow(smoothstep(0.80, 1.0, best), 1.4)
	return 1.0


static func _sphere_exit(d: Vector3, c: Vector3, r: float) -> float:
	var b := d.dot(c)
	var q := b * b - c.length_squared() + r * r
	return b + sqrt(q) if q > 0.0 else 0.0


static func _planes(d: Vector3, planes: Array[Vector3], h: float) -> float:
	var best := 0.001
	for q in planes:
		best = maxf(best, d.dot(q))
	return minf(1.06, h / best)


static var _ico_dirs: Array[Vector3] = []


## 12 направлений икосаэдра: грани додекаэдра, шипы, заклёпки.
static func _ico() -> Array[Vector3]:
	if _ico_dirs.is_empty():
		var g := (1.0 + sqrt(5.0)) * 0.5
		for a in [-1.0, 1.0]:
			for b in [-g, g]:
				_ico_dirs.append_array([Vector3(0, a, b).normalized(), Vector3(a, b, 0).normalized(), Vector3(b, 0, a).normalized()])
	return _ico_dirs


static var _gem_dirs: Array[Vector3] = []


## Огранка бриллианта, площадкой к камере (+Z и чуть назад).
static func _gem() -> Array[Vector3]:
	if _gem_dirs.is_empty():
		_gem_dirs.append(Vector3(0, 0, 1))
		_gem_dirs.append(Vector3(0, 0, -1))
		for i in 8:
			var a := TAU * i / 8.0
			_gem_dirs.append(Vector3(cos(a), sin(a), 0.75).normalized())
			_gem_dirs.append(Vector3(cos(a + PI / 8.0), sin(a + PI / 8.0), 0.12).normalized())
			_gem_dirs.append(Vector3(cos(a), sin(a), -0.8).normalized())
	return _gem_dirs


static func _build(shape: String, r: float) -> Mesh:
	var n := 56
	var m := 28
	var flat := shape in ["facet", "gem"]
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in m + 1:
		var th := PI * j / m
		for i in n + 1:
			var ph := TAU * i / n
			var d := Vector3(sin(th) * cos(ph), sin(th) * sin(ph), cos(th))
			v.append(d * _radius(shape, d) * r)
			if flat:   # нормаль грани, на которой лежит точка: рёбра острые
				var best := d
				var top := -1.0
				for q in (_ico() if shape == "facet" else _gem()):
					if d.dot(q) > top:
						top = d.dot(q)
						best = q
				nn.append(best)
			else:
				var e := 0.02
				var t1 := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
				var t2 := d.cross(t1)
				var a := (d + t1 * e).normalized()
				var b := (d - t1 * e).normalized()
				var c := (d + t2 * e).normalized()
				var f := (d - t2 * e).normalized()
				var x := (a * _radius(shape, a) - b * _radius(shape, b)).cross(c * _radius(shape, c) - f * _radius(shape, f))
				nn.append((x if x.dot(d) > 0.0 else -x).normalized())
	for j in m:
		for i in n:
			var a := j * (n + 1) + i
			var b := a + n + 1
			for k in [a, a + 1, b, a + 1, b + 1, b]:
				idx.append(k)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nn
	arr[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return out
