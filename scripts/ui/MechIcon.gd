class_name MechIcon
extends RefCounted
## Простые значки механик для списка уровней: одна форма, один цвет, читаются в 40 px.
## Какая механика впервые встречается на уровне — "level_new" в data/worlds/<мир>.json.


static func paint(ci, kind: String, r: Rect2, c: Color) -> void:
	var o := r.get_center()
	var s := minf(r.size.x, r.size.y) * 0.5
	var w := s * 0.17
	var soft := Color(c, c.a * 0.45)
	var line := func(a: Vector2, b: Vector2, col: Color = c, k: float = 1.0) -> void:
		ci.draw_line(o + a * s, o + b * s, col, w * k, true)
	var dot := func(p: Vector2, rad: float, col: Color = c) -> void:
		ci.draw_circle(o + p * s, rad * s, col, true, -1.0, true)
	var ring := func(p: Vector2, rad: float, col: Color = c, a: float = 0.0, b: float = TAU) -> void:
		ci.draw_arc(o + p * s, rad * s, a, b, 28, col, w, true)
	var box := func(p: Vector2, sz: Vector2, col: Color = c) -> void:
		ci.draw_rect(Rect2(o + p * s, sz * s), col)
	match kind:
		"mine":
			dot.call(Vector2.ZERO, 0.45)
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				line.call(d * 0.5, d * 0.88)
		"gate":
			for x in [-0.75, -0.25, 0.25, 0.75]:
				line.call(Vector2(x, -0.8), Vector2(x, 0.8))
			line.call(Vector2(-0.85, -0.3), Vector2(0.85, -0.3), soft)
			line.call(Vector2(-0.85, 0.3), Vector2(0.85, 0.3), soft)
		"laser":
			dot.call(Vector2.ZERO, 0.28)
			line.call(Vector2(-0.8, 0.55), Vector2(0.8, -0.55))
			ring.call(Vector2.ZERO, 0.82, soft, -0.3, 1.4)
			ring.call(Vector2.ZERO, 0.82, soft, PI - 0.3, PI + 1.4)
		"plaser":
			line.call(Vector2(-0.85, 0.0), Vector2(0.85, 0.0), c, 1.6)
			for x in [-0.88, 0.88]:
				line.call(Vector2(x, -0.55), Vector2(x, 0.55))
			dot.call(Vector2(0, 0), 0.32)
		"turret":
			dot.call(Vector2(0, 0.25), 0.42)
			line.call(Vector2(0, 0.2), Vector2(0, -0.85), c, 1.8)
			line.call(Vector2(-0.7, 0.75), Vector2(0.7, 0.75))
		"drone":
			box.call(Vector2(-0.35, -0.35), Vector2(0.7, 0.4))
			for x in [-0.7, 0.7]:
				line.call(Vector2(x - 0.28, -0.5), Vector2(x + 0.28, -0.5))
				line.call(Vector2(x, -0.45), Vector2(0, -0.15), soft)
			line.call(Vector2(0, 0.1), Vector2(0, 0.85), soft, 1.6)
		"heat":
			line.call(Vector2(-0.7, -0.85), Vector2(-0.7, 0.85), c, 1.8)
			for y in [-0.5, 0.0, 0.5]:
				line.call(Vector2(-0.35, y), Vector2(0.05, y - 0.14))
				line.call(Vector2(0.05, y - 0.14), Vector2(0.35, y + 0.1))
				line.call(Vector2(0.35, y + 0.1), Vector2(0.75, y - 0.04))
		"gravity":
			for x in [-0.45, 0.45]:
				line.call(Vector2(x, -0.8), Vector2(x, 0.65))
				line.call(Vector2(x, 0.7), Vector2(x - 0.3, 0.3))
				line.call(Vector2(x, 0.7), Vector2(x + 0.3, 0.3))
		"blades":
			dot.call(Vector2.ZERO, 0.2)
			for i in 3:
				var d := Vector2.from_angle(TAU * i / 3.0 - 0.5)
				line.call(d * 0.2, d * 0.88, c, 2.0)
			ring.call(Vector2.ZERO, 0.9, soft)
		"tunnel":
			for q in [0.9, 0.6, 0.3]:
				ring.call(Vector2.ZERO, q, c if q > 0.5 else soft)
		"trap":
			ring.call(Vector2(0, -0.1), 0.6, c, 0.0, PI)
			for x in [-0.6, 0.6]:
				line.call(Vector2(x, -0.1), Vector2(x, -0.75))
				line.call(Vector2(x, -0.55), Vector2(x, -0.85), soft, 1.7)
		"spike_wall":
			line.call(Vector2(-0.8, -0.85), Vector2(-0.8, 0.85), c, 1.6)
			for y in [-0.55, 0.0, 0.55]:
				ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-0.7, y - 0.27) * s, o + Vector2(0.75, y) * s, o + Vector2(-0.7, y + 0.27) * s]), c)
		"box":
			box.call(Vector2(-0.72, -0.72), Vector2(1.44, 1.44), soft)
			for q in [[Vector2(-0.72, -0.72), Vector2(0.72, -0.72)], [Vector2(-0.72, 0.72), Vector2(0.72, 0.72)],
					[Vector2(-0.72, -0.72), Vector2(-0.72, 0.72)], [Vector2(0.72, -0.72), Vector2(0.72, 0.72)], [Vector2(-0.72, 0.72), Vector2(0.72, -0.72)]]:
				line.call(q[0], q[1])
		"platform":
			box.call(Vector2(-0.5, -0.18), Vector2(1.0, 0.36))
			for q in [-1.0, 1.0]:
				line.call(Vector2(q * 0.9, 0), Vector2(q * 0.66, -0.26))
				line.call(Vector2(q * 0.9, 0), Vector2(q * 0.66, 0.26))
		"letter":
			line.call(Vector2(-0.42, 0.35), Vector2(-0.42, -0.85), c, 1.4)
			line.call(Vector2(-0.42, -0.85), Vector2(0.42, 0.35), c, 1.4)
			line.call(Vector2(0.42, 0.35), Vector2(0.42, -0.85), c, 1.4)
			line.call(Vector2(-0.7, 0.8), Vector2(0.7, 0.8), soft)
		"crusher":
			for q in [-1.0, 1.0]:
				box.call(Vector2(0.28 if q > 0.0 else -0.88, -0.6), Vector2(0.6, 1.2))
			line.call(Vector2(0, -0.8), Vector2(0, 0.8), soft)
		"pendulum":
			line.call(Vector2(-0.6, -0.85), Vector2(0.6, -0.85))
			line.call(Vector2(0, -0.85), Vector2(0.45, 0.35))
			dot.call(Vector2(0.5, 0.45), 0.34)
			ring.call(Vector2(0, -0.85), 1.45, soft, 1.9, 2.4)
		"scales":
			line.call(Vector2(0, -0.8), Vector2(0, 0.8))
			line.call(Vector2(-0.75, -0.3), Vector2(0.75, -0.7))
			line.call(Vector2(-0.35, 0.8), Vector2(0.35, 0.8))
			ring.call(Vector2(-0.68, 0.0), 0.3, c, 0.0, PI)
			ring.call(Vector2(0.68, -0.4), 0.3, c, 0.0, PI)
		"electric":
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(0.2, -0.95) * s, o + Vector2(-0.55, 0.12) * s, o + Vector2(-0.05, 0.12) * s]), c)
			ci.draw_colored_polygon(PackedVector2Array([o + Vector2(-0.2, 0.95) * s, o + Vector2(0.55, -0.12) * s, o + Vector2(0.05, -0.12) * s]), c)
			line.call(Vector2(-0.05, 0.08), Vector2(0.05, -0.08), c, 1.8)
		"conveyor":
			for y in [-0.55, 0.05, 0.65]:
				line.call(Vector2(-0.55, y), Vector2(0, y - 0.4), c, 1.3)
				line.call(Vector2(0.55, y), Vector2(0, y - 0.4), c, 1.3)
		"sorter":
			line.call(Vector2(-0.9, 0.6), Vector2(0.9, 0.6))
			box.call(Vector2(-0.8, -0.15), Vector2(0.62, 0.62))
			box.call(Vector2(0.18, -0.15), Vector2(0.62, 0.62), soft)
			line.call(Vector2(-0.49, -0.35), Vector2(-0.49, -0.9))
		_:
			ring.call(Vector2.ZERO, 0.7)
