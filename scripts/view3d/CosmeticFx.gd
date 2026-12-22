class_name CosmeticFx
extends RefCounted
## Косметические эффекты шара: след, удар, переключение полярности, победа. Предмет — словарь
## из Catalog (fx — вид эффекта, c1_c/c2_c — цвета). Только картинка: ни физики, ни правил.
## Эффекты нарочно короткие и не крупнее обычных, чтобы не закрывать препятствия.


## Во сколько раз след этого вида длиннее обычного.
static func trail_length(it: Dictionary) -> float:
	if it.has("len"):
		return float(it["len"])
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
		# Ленты новых следов (catalog.json → rib)
		"thin":
			return [0.0, 0.22, Color(c2.lerp(c1, k), 0.8), true]
		"thin2":
			return [0.75 if s == 0 else -0.75, 0.10, Color(c1, 0.7), true]
		"steps":   # лесенка из двух уровней
			var q := posmod(int(ts * 18.0), 2) * 2.0 - 1.0
			return [q * 0.35 * (1.0 if s == 0 else -1.0), 0.24, c1 if s == 0 else c2, true]
		"storm":   # ломаная, меняется рывками
			var j := sin(ts * 91.0 + s * 40.0) * 0.6 + sin(ts * 47.0 + s * 9.0) * 0.5
			return [j * (1.0 if s < 2 else 0.4), [0.16, 0.13, 0.55][s], [c1, c2, Color(c2, 0.35)][s], true]
		"dust":
			return [sin(ts * 5.0 + s * PI) * 0.5, 0.7, Color(c1 if s == 0 else c2, 0.28), true]
		"cone":
			return [0.0, 1.25 * k * k if s == 0 else 0.45 * k, Color(c2, 0.8) if s == 0 else c1, true]
		"mist":
			return [sin(ts * 7.0 + s * 2.0) * 0.45, 0.95 + 0.25 * sin(ts * 11.0 + s * 3.0), Color(c1 if s == 0 else c2, 0.26), true]
		"rift":   # тёмный разлом со светящимися краями
			var j := sin(ts * 33.0) * 0.14 + sin(ts * 71.0) * 0.10
			if s == 0:
				return [j, 0.85, Color(0.03, 0.0, 0.07, 0.95), true]
			return [j + (0.85 if s == 1 else -0.85), 0.12, c1 if s == 1 else c2, true]
		"rainbow":
			return [(s - 2.5) * 0.4 + sin(ts * 5.0) * 0.18, 0.21, Color.from_hsv(s / 6.5, 0.72, 1.0), true]
		"scribble":   # каракули фломастером
			return [sin(ts * 23.0 + s * 1.3) * (0.9 - 0.25 * s), 0.14, [c1, c2][s], true]
		"split":   # белый луч распадается на цвета
			var f := (1.0 - k) * 1.5
			return [(s - 1.5) * f * 0.55, 0.18, Color.WHITE.lerp(Color.from_hsv([0.95, 0.13, 0.42, 0.62][s], 0.65, 1.0), minf(1.0, f)), true]
		"beads":
			var u := fposmod(ts * 22.0, 1.0)
			return [0.0, 0.52 * sin(PI * u), c1 if posmod(int(ts * 22.0), 3) else c2, true]
		"smoke":
			return [sin(ts * 6.0 + s * 2.4) * 0.5, (1.35 - 0.8 * k) * (0.8 + 0.2 * sin(ts * 15.0 + s)), Color(c1 if s == 0 else c2, 0.34), true]
		"rails":   # два рельса и шпалы
			if s == 2:
				return [0.0, 0.95, Color(c2, 0.8), fposmod(ts * 17.0, 1.0) < 0.34]
			return [0.7 if s == 0 else -0.7, 0.09, c1, true]
		"chainline":
			return [0.0, 0.16, c2, fposmod(ts * 26.0, 1.0) < 0.6]
		"staff":   # нотный стан
			return [(s - 2) * 0.36 + sin(ts * 5.0) * 0.25, 0.035, Color(c2, 0.75), true]
		"dragon":   # тело дракона: изгибается, чешуя полосами, светлое брюхо
			var w := sin(ts * 9.0) * 0.55 * (1.0 - k)
			if s == 0:
				return [w, 0.9 * (0.86 + 0.14 * sin(ts * 70.0)), c1, true]
			if s == 1:
				return [w, 0.42, c2, fposmod(ts * 24.0, 1.0) < 0.62]
			return [w + (0.95 if s == 2 else -0.95), 0.22 * fposmod(ts * 12.0, 1.0), c2, true]
	return [0.0, 1.0, c2.lerp(c1, k), true]   # ribbon


const STRANDS := {"aurora": 3, "ribbon": 1, "none": 0, "thin": 1, "storm": 3, "rift": 3, "rainbow": 6, "split": 4, "beads": 1,
	"rails": 3, "chainline": 1, "staff": 5, "dragon": 4}


static func _strands(fx: String) -> int:
	return int(STRANDS.get(fx, 2))


## Фигуры вдоль пути (catalog.json → spr): каждая рождается в своей точке пути и живёт, пока
## туда дотягивается след. Место и поворот зависят только от номера фигуры — ничего не дрожит.
static func _sprites(mesh: ImmediateMesh, spr: Dictionary, pts: Array[Vector3], times: Array[float], sides: Array[Vector3],
		width: float, up: Vector3, view: Basis, c1: Color, c2: Color, alpha: float) -> bool:
	var n := pts.size()
	var now := times[n - 1]
	var span := maxf(0.05, now - times[0])
	var rate := float(spr["rate"])
	var shapes: Array = spr["s"]
	var move := str(spr["move"])
	var i := 0
	var any := false
	for j in range(ceili(times[0] * rate), floori(now * rate) + 1):
		var tj := j / rate
		while i < n - 2 and times[i + 1] < tj:
			i += 1
		var f := clampf((tj - times[i]) / maxf(1e-4, times[i + 1] - times[i]), 0.0, 1.0)
		var u := (now - tj) / span            # возраст 0..1
		if u > 1.0:
			continue
		var h1 := fposmod(sin(j * 12.9898) * 43758.5, 1.0) * 2.0 - 1.0
		var h2 := fposmod(sin(j * 78.233) * 12543.1, 1.0) * 2.0 - 1.0
		var side := sides[i]
		var spread := float(spr["spread"]) * width
		var p := pts[i].lerp(pts[i + 1], f)
		var turn := h2 * PI
		var squeeze := 1.0
		var grow := 1.0
		match move:
			"drift":
				p += (side * h1 + up * h2 * 0.6) * spread * (0.35 + 0.65 * u)
			"flutter":
				p += side * (h1 * spread * (0.4 + 0.6 * u) + sin(now * 6.0 + j) * width * 0.22) + up * h2 * spread * 0.4
				squeeze = 0.35 + 0.65 * absf(sin(now * 5.0 + j * 1.7))
			"fall":
				p += side * h1 * spread * (0.3 + u) - up * width * 1.1 * u * u
			"rise":
				p += side * h1 * spread * 0.8 + up * width * 1.3 * u
				turn = h2 * 0.4
			"orbit":
				p += (side * cos(tj * 16.0) + up * sin(tj * 16.0)) * spread * (0.4 + 0.5 * u)
			"inward":
				p += (side * h1 + up * h2) * spread * 1.6 * (1.0 - u)
			"column":   # строки кода: два столбца по сетке
				p += side * (float(posmod(j, 3)) - 1.0) * spread * 0.62
				turn = 0.0
			"steps":
				p += side * (1.0 if j % 2 else -1.0) * spread * 0.6
				turn = 0.0
			"flap":
				p += side * (h1 * spread + sin(now * 3.0 + j) * width * 0.35) + up * (0.3 + 0.5 * absf(h2)) * width
				turn = h2 * 0.6
				squeeze = 0.25 + 0.75 * absf(sin(now * 13.0 + j * 2.1))
			"bob":
				p += side * h1 * spread + up * width * (0.4 + 0.3 * sin(now * 6.0 + j))
				turn = 0.25 * sin(now * 4.0 + j)
		grow = smoothstep(0.0, 0.18, u + 0.05) * (1.0 - 0.45 * u)
		if u < 0.10 and move != "steps":   # у самого шара фигур нет: он всегда виден целиком
			continue
		if spr.get("align", false):   # вдоль пути
			var d := pts[mini(i + 1, n - 1)] - pts[i]
			turn = atan2(-d.dot(view.x), d.dot(view.y))
		turn += deg_to_rad(float(spr.get("spin", 0.0))) * (now - tj) * (1.0 if j % 2 else -1.0)
		var a := c1
		var b := c2
		if spr.get("hue", false):
			a = Color.from_hsv(fposmod(j * 0.137, 1.0), 0.5, 1.0)
		var size := float(spr["size"]) * width * grow * (0.85 + 0.25 * absf(h1))
		var fade := minf(1.0, (1.0 - u) * 1.8) * minf(1.0, alpha + 0.2)
		var ca := cos(turn) * size
		var sa := sin(turn) * size
		var bx := (view.x * ca + view.y * sa) * squeeze
		var by := view.y * ca - view.x * sa
		var tr := FxShapes.tris(str(shapes[posmod(j, shapes.size())]))
		var v: PackedVector2Array = tr[0]
		var tints: PackedInt32Array = tr[1]
		var cols := [Color(a, fade), Color(b, fade), Color(1, 1, 1, fade), Color(0.05, 0.04, 0.12, fade)]
		for q in v.size():
			mesh.surface_set_color(cols[tints[q]])
			mesh.surface_add_vertex(p + bx * v[q].x + by * v[q].y)
		any = true
	return any


## Построить след в mesh по точкам pts (старые — первыми) и времени их появления.
static func trail(mesh: ImmediateMesh, mat: Material, pts: Array[Vector3], times: Array[float], width: float,
		up: Vector3, it: Dictionary, alpha: float, view: Basis = Basis.IDENTITY) -> void:
	var n := pts.size()
	var fx := str(it.get("rib", it.get("fx", "ribbon")))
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
	if it.has("spr") and _sprites(mesh, it["spr"], pts, times, sides, width, up, view, c1, c2, alpha):
		any = true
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
static func hit(at: Vector3, dir: Vector3, it: Dictionary, k: float, node: Node) -> void:
	if Vfx._theme() == null:
		return
	if it.has("steps"):
		FxRecipe.play(it, at, dir, k, Color.WHITE, node)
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
	if it.has("steps"):
		FxRecipe.play(it, at, Vector3.UP, 1.0, pole, node)
		return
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
	if it.has("steps"):
		FxRecipe.play(it, at, Vector3.BACK, 1.0, c1, node)
		return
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
