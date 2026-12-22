class_name CosmeticFx
extends RefCounted
## Косметические эффекты шара: след, удар, переключение полярности, победа. Предмет — словарь
## из Catalog (fx — вид эффекта, c1_c/c2_c — цвета). Только картинка: ни физики, ни правил.
## Эффекты нарочно короткие и не крупнее обычных, чтобы не закрывать препятствия.


## Во сколько раз след этого вида длиннее обычного.
static func trail_length(it: Dictionary) -> float:
	match str(it.get("fx", "")):
		"comet":
			return 1.8
		"helix", "aurora", "royal":
			return 1.3
	return 1.1


## Нитка следа в точке i: [смещение вбок (в долях ширины), полуширина, цвет, видна ли].
static func _strand(fx: String, s: int, k: float, ts: float, c1: Color, c2: Color) -> Array:
	match fx:
		"dashes":
			return [0.6 if s == 0 else -0.6, 0.22, c1 if s == 0 else c2, posmod(int(ts * 16.0) + s, 2) == 0]
		"helix":
			var o := sin(ts * 17.0 + PI * s)
			return [o * 1.3, 0.16 + 0.14 * k, c1 if s == 0 else c2, true]
		"zigzag":
			var z := pingpong(ts * 14.0, 1.0) * 2.0 - 1.0
			return [z * 0.9, 0.75 if s == 0 else 0.4, c2 if s == 0 else c1, true]
		"royal":
			return [0.0, 1.25 if s == 0 else 0.32, Color(c1, 0.6) if s == 0 else c2, true]
		"chain":
			var link := posmod(int(ts * 20.0), 2) == 0
			return [0.0, (0.75 if link else 0.22) if s == 0 else (0.34 if link else 0.0), c2 if s == 0 else c1, true]
		"aurora":
			var col: Color = [c1, c1.lerp(c2, 0.5), c2][s]
			return [float(s - 1) * 0.95 + sin(ts * 6.0 + s * 2.1) * 0.55, 0.42, Color(col, 0.7), true]
		"comet":
			return [0.0, 1.6 * k if s == 0 else 0.6, Color(c2, 0.75) if s == 0 else c1, true]
	return [0.0, 1.0, c2.lerp(c1, k), true]   # ribbon


static func _strands(fx: String) -> int:
	return 3 if fx == "aurora" else (1 if fx == "ribbon" else 2)


## Построить след в mesh по точкам pts (старые — первыми) и времени их появления.
static func trail(mesh: ImmediateMesh, mat: Material, pts: Array[Vector3], times: Array[float], width: float,
		up: Vector3, it: Dictionary, alpha: float) -> void:
	var n := pts.size()
	var fx := str(it.get("fx", "ribbon"))
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	var sides: Array[Vector3] = []
	for i in n:
		var d := pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)]
		var side := d.cross(up)
		sides.append(side.normalized() if side.length_squared() > 1e-8 else Vector3.RIGHT)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	var any := false
	for s in _strands(fx):
		var pa := Vector3.ZERO
		var pb := Vector3.ZERO
		var pc := Color()
		var has := false
		for i in n:
			var k := float(i) / float(n - 1)
			var q := _strand(fx, s, k, times[i], c1, c2)
			var w: float = width * float(q[1]) * (0.15 + 0.85 * k)
			var centre := pts[i] + sides[i] * (width * float(q[0]) * (0.35 + 0.65 * (1.0 - k * 0.4)))
			var a := centre + sides[i] * w
			var b := centre - sides[i] * w
			var col: Color = q[2]
			col.a *= alpha * k * k * 1.3
			var visible: bool = q[3]
			if has and visible:
				for v in [[pa, pc], [pb, pc], [b, col], [pa, pc], [b, col], [a, col]]:
					mesh.surface_set_color(v[1])
					mesh.surface_add_vertex(v[0])
				any = true
			pa = a
			pb = b
			pc = col
			has = visible
	if not any:   # пустую поверхность движок не принимает
		for i in 3:
			mesh.surface_set_color(Color(0, 0, 0, 0))
			mesh.surface_add_vertex(pts[n - 1])
	mesh.surface_end()


static func _chunks(at: Vector3, color: Color, mesh: Mesh, amount: int, speed: float, life: float = 0.6) -> void:
	var p := Vfx.burst(at, color, amount, speed, life, 0.08, 180.0, Vector3.UP, Vector3(0, 0, -7.0), false, mesh)
	if p:
		p.material_override = VfxPool.shard_mat(color)
		p.angular_velocity_min = -480.0
		p.angular_velocity_max = 480.0
		p.particle_flag_rotate_y = true


static func _coins(at: Vector3, color: Color, amount: int, speed: float, life: float = 0.6) -> void:
	_chunks(at, color, Vfx._theme().cyl_mesh(0.055, 0.055, 0.016, 10), amount, speed, life)


static func _gears(at: Vector3, color: Color, amount: int, speed: float, life: float = 0.6) -> void:
	_chunks(at, color, Vfx._theme().torus_mesh(0.022, 0.055, 6), amount, speed, life)


static func _stars(at: Vector3, color: Color, amount: int, speed: float, life: float = 0.6) -> void:
	_chunks(at, color, Vfx._theme().crystal_mesh(0.05, 0.12), amount, speed, life)


## Удар о стену или препятствие. k — сила 0..1.
static func hit(at: Vector3, dir: Vector3, it: Dictionary, k: float) -> void:
	if Vfx._theme() == null:
		return
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	var n := 6 + int(9.0 * k)
	match str(it.get("fx", "")):
		"rings":
			Vfx.shock(at, c1, 0.9 + 0.5 * k, 0.35, 1.8)
			Vfx.shock(at, c2, 0.5 + 0.4 * k, 0.28, 1.6)
		"warp":
			Vfx.shock(at, c1, 1.4, 0.32, 1.7, true)
			Vfx.burst(at, c2, n, 2.6, 0.3, 0.06, 90.0, dir, Vector3.ZERO, false)
		"pow":
			_stars(at, c1, n, 3.4, 0.45)
			Vfx.burst(at, c2, n, 2.6, 0.3, 0.08, 80.0, dir, Vector3.ZERO, false)
		"coins":
			_coins(at, c1, n, 3.0, 0.5)
			Vfx.burst(at, c2, 6, 2.0, 0.35, 0.05, 90.0, dir)
		"gears":
			_gears(at, c1, n - 2, 3.0, 0.5)
			_chunks(at, c2, Vfx._theme().box_mesh(Vector3(0.05, 0.05, 0.05)), 5, 2.6, 0.45)
		_:
			Vfx.burst(at, c1, n + 6, 3.8, 0.3, 0.05, 75.0, dir)
			Vfx.burst(at, c2, 5, 2.0, 0.25, 0.07, 75.0, dir)


## Переключение полярности. pole — цвет нового полюса: он остаётся в эффекте, чтобы смена
## читалась так же ясно, как с обычным видом.
static func switch(at: Vector3, it: Dictionary, pole: Color, node: Node) -> void:
	if Vfx._theme() == null:
		return
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	Vfx.shock(at, pole, 1.0, 0.3, 1.3)
	match str(it.get("fx", "")):
		"grid":
			for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0)]:
				Vfx.burst(at, c1, 5, 3.6, 0.25, 0.06, 2.0, d, Vector3.ZERO, false)
		"wormhole":
			Vfx.shock(at, c1, 1.6, 0.4, 2.0, true)
			_later(node, 0.16, func() -> void: Vfx.shock(at, c2, 1.1, 0.35, 1.7))
		"bang":
			_stars(at, c1, 9, 3.2, 0.4)
			Vfx.shock(at, c2, 1.2, 0.25, 1.8)
		"crown":
			Vfx.burst(at + Vector3(0, 0, 0.15), c1, 16, 2.4, 0.45, 0.07, 55.0, Vector3(0, 0, 1), Vector3(0, 0, -3.0))
			Vfx.shock(at, c2, 0.8, 0.4, 1.8)
		"steam":
			Vfx.burst(at, Color(c2, 0.55), 14, 1.4, 0.55, 0.17)
			Vfx.burst(at, c1, 7, 3.4, 0.3, 0.05)
		_:
			for i in 3:
				var r := 0.8 + 0.3 * i
				_later(node, 0.07 * i, func() -> void: Vfx.shock(at, c1.lerp(c2, i * 0.4), r, 0.3, 1.2))


static func _later(node: Node, t: float, fn: Callable) -> void:
	if t <= 0.0:
		fn.call()
		return
	var tw := node.create_tween()   # живёт не дольше узла
	tw.tween_interval(t)
	tw.tween_callback(fn)


## Победа: уровень пройден или новый рекорд.
static func win(at: Vector3, it: Dictionary, node: Node) -> void:
	if Vfx._theme() == null:
		return
	var c1: Color = it["c1_c"]
	var c2: Color = it["c2_c"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 6:
		var off := Vector3(rng.randf_range(-1.1, 1.1), rng.randf_range(-0.5, 0.9), rng.randf_range(0.3, 1.5))
		var col := c1 if i % 2 == 0 else c2
		var p := at + off
		var fn: Callable
		match str(it.get("fx", "")):
			"lasers":
				fn = func() -> void:
					Vfx.burst(at, col, 14, 8.0, 0.5, 0.07, 3.0, Vector3(off.x * 0.6, 0.2, 1.0).normalized(), Vector3.ZERO, false)
					Vfx.shock(at, col, 1.6 + 0.2 * i, 0.45)
			"vortex":
				fn = func() -> void:
					var a := i * 1.4
					var q := at + Vector3(cos(a) * 0.7, sin(a) * 0.45, i * 0.28)
					Vfx.shock(q, col, 1.3, 0.55, 1.8, true)
					Vfx.burst(q, col, 16, 2.0, 0.7, 0.08)
			"starburst":
				fn = func() -> void:
					_stars(p, col, 18, 4.5, 0.9)
					Vfx.shock(p, Color.WHITE, 0.9, 0.3, 1.6)
			"goldrain":
				fn = func() -> void:
					_coins(at + Vector3(off.x, off.y, 2.2), c1, 14, 1.6, 1.3)
					Vfx.burst(at + Vector3(off.x, off.y, 1.8), c2, 10, 1.0, 1.1, 0.06, 180.0, Vector3.UP, Vector3(0, 0, -2.0))
			"overload":
				fn = func() -> void:
					_gears(p, c2, 10, 4.0, 0.8)
					Vfx.burst(p, c1, 18, 5.0, 0.45, 0.06)
					Vfx.flash(p, c1, 4.0, 3.0, 0.25)
			"fireworks":
				fn = func() -> void:
					var q := at + Vector3(off.x * 1.3, off.y, off.z + 0.8)
					Vfx.burst(q, col, 34, 3.6, 0.9, 0.08, 180.0, Vector3.UP, Vector3(0, 0, -2.2))
					Vfx.flash(q, col, 5.0, 4.0, 0.3)
					AudioManager.play("star", -10.0, 0.8 + 0.08 * i)
			_:
				fn = func() -> void:
					Vfx.confetti(at + Vector3(-1.4 if i % 2 == 0 else 1.4, 0, 0.3), 30)
		_later(node, 0.17 * i, fn)
