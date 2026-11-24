@tool
class_name SciFiStyle
extends TrackStyle
## 2) Sci-Fi фэнтези: космос с туманностями и планетой, кристаллические пилоны
## с рунами, ловушки — кристаллы, шар — сфера с орбитами.


func _init() -> void:
	id = "scifi"
	title = "Sci-Fi Фэнтези"
	subtitle = "Кристаллы, руны и космос"
	font_path = "res://assets/fonts/RussoOne-Regular.ttf"
	font_variable = false
	color_blue = Color("3dd5ff")
	color_red = Color("ff4fb8")
	color_neutral = Color("6c5a9c")
	color_hazard = Color("a6ff4d")
	sky_mode = 0
	sky_top = Color(0.04, 0.01, 0.10)
	sky_bottom = Color(0.01, 0.04, 0.09)
	haze_a = Color(0.15, 0.75, 0.95)
	haze_b = Color(0.65, 0.20, 0.95)
	haze_strength = 0.32
	vignette = 0.65
	stars = 1.0
	planet = 1.0
	grid_color = Color(0, 0, 0, 0)
	dust_color = Color(0.85, 0.9, 1.0)
	ui_bg = Color(0.08, 0.03, 0.16, 0.75)
	ui_border = Color(0.6, 0.4, 1.0, 0.45)
	ui_radius = 10
	ui_title = Color("a6ff4d")
	ui_accent = Color("3dd5ff")
	music_path = "res://assets/audio/music/music_scifi.ogg"


func _hexes(ci: CanvasItem, s: Vector2, col: Color) -> void:
	var r := s.x * 0.32
	var dy := r * 1.732
	var y := -s.y * 0.5 + dy * 0.5
	var i := 0
	while y < s.y * 0.5:
		var cx := (r * 0.75) * (1 if i % 2 == 0 else -1) * 0.5
		var pts := PackedVector2Array()
		for k in 7:
			var a := PI / 3.0 * k
			pts.append(Vector2(cx, y) + Vector2(cos(a), sin(a)) * r)
		ci.draw_polyline(pts, col, 1.5, false)
		y += dy * 0.75
		i += 1


func draw_surface(ci: CanvasItem, s: Vector2, rot: float, pole: int, energy: float, flash: float, t: float) -> void:
	var c := pole_color(pole)
	var r := Rect2(-s * 0.5, s)
	# Тёмный кристалл: грани с градиентом
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
			PackedColorArray([c.darkened(0.7), c.darkened(0.85), c.darkened(0.7), c.darkened(0.9)]))
	ci.draw_rect(Rect2(-s.x * 0.12, -s.y * 0.5, s.x * 0.24, s.y), Color(c, 0.12 + 0.15 * energy))
	_hexes(ci, s, Color(c, 0.18 + 0.2 * energy))
	ci.draw_rect(r, Color(c.lightened(0.2), 0.7), false, 2.0)
	if pole == Magnetism.Pole.NEUTRAL:
		return
	# Руны: магический круг с буквой полюса
	var txt := Magnetism.pole_letter(pole)
	letters(ci, s, rot, 240.0, func(c2: CanvasItem) -> void:
		var rr := 15.0
		c2.draw_arc(Vector2.ZERO, rr, 0.0, TAU, 32, Color(c, 0.8), 1.5, true)
		var spin := t * (0.6 + energy)
		for k in 3:
			var a := spin + TAU / 3.0 * k
			c2.draw_line(Vector2(cos(a), sin(a)) * rr, Vector2(cos(a + 2.1), sin(a + 2.1)) * rr, Color(c, 0.5), 1.0, true)
		text_center(c2, txt, Vector2.ZERO, 15, c.lightened(0.5), 400))


func draw_surface_overlay(ci: CanvasItem, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	if pole == Magnetism.Pole.NEUTRAL:
		return
	var c := pole_color(pole)
	ci.draw_rect(Rect2(-s.x * 0.12, -s.y * 0.5, s.x * 0.24, s.y), Color(c, 0.2 * energy))
	ci.draw_rect(Rect2(-s * 0.5, s), Color(c, 0.06 * energy + 0.3 * flash))


func draw_surface_fx(ci: CanvasItem, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	if pole == Magnetism.Pole.NEUTRAL:
		return
	var c := pole_color(pole)
	var band := Magnetism.band_texture()
	var k := 0.3 + 0.5 * energy + 0.6 * flash
	for side in [-1.0, 1.0]:
		var x: float = side * s.x * 0.5
		ci.draw_texture_rect(band, Rect2(x - 30, -s.y * 0.5, 60, s.y), false, Color(c, k * 0.5))
	# Парящие вверх искры-руны
	var g := Magnetism.glow_texture()
	var n := int(s.y / 70.0)
	for i in n:
		var h := hash01(i * 31 + int(s.y))
		var y := fposmod(h * s.y - t * (40.0 + 80.0 * energy) * (0.6 + h), s.y) - s.y * 0.5
		var x := (h - 0.5) * s.x * 1.6
		var a := (0.25 + 0.5 * energy) * (0.5 + 0.5 * sin(t * 3.0 + h * 20.0))
		ci.draw_texture_rect(g, Rect2(Vector2(x, y) - Vector2(6, 6), Vector2(12, 12)), false, Color(c.lightened(0.4), a))


func draw_spikes(ci: CanvasItem, size: Vector2, spike_w: float, t: float) -> void:
	var c := color_hazard
	var n := maxi(1, roundi(size.x / spike_w))
	var w := size.x / n
	for i in n:
		var h := hash01(i + 17)
		var x0 := -size.x * 0.5 + i * w
		var tip := Vector2(x0 + w * (0.35 + 0.3 * h), -size.y * (0.75 + 0.35 * h))
		var l := Vector2(x0 + 1, 0)
		var r := Vector2(x0 + w - 1, 0)
		var m := Vector2(x0 + w * 0.5, -size.y * 0.25)
		ci.draw_polygon(PackedVector2Array([l, tip, m]), PackedColorArray([c.darkened(0.7), c.lightened(0.3), c.darkened(0.4)]))
		ci.draw_polygon(PackedVector2Array([m, tip, r]), PackedColorArray([c.darkened(0.2), Color.WHITE, c.darkened(0.5)]))
		ci.draw_polyline(PackedVector2Array([l, tip, r]), Color(c.lightened(0.4), 0.9), 1.5, true)
	ci.draw_rect(Rect2(-size.x * 0.5, -3.0, size.x, 6.0), c.darkened(0.7))


func draw_ball(ci: CanvasItem, r: float, c: Color, letter: String, t: float, xf: Transform2D) -> void:
	local(ci, xf)
	ci.draw_circle(Vector2.ZERO, r, c.darkened(0.75))
	ci.draw_circle(Vector2.ZERO, r * 0.7, c.darkened(0.3))
	ci.draw_circle(Vector2(-r * 0.15, -r * 0.2), r * 0.35, c.lightened(0.6))
	ci.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, c.lightened(0.5), 2.5, true)
	# Орбиты-кольца с лунами
	for k in 2:
		var tilt := 0.35 if k == 0 else -0.6
		var a := t * (2.2 if k == 0 else -1.6)
		var pts := PackedVector2Array()
		for j in 33:
			var q := TAU * j / 32.0
			pts.append(Vector2(cos(q) * r * 1.55, sin(q) * r * 0.5).rotated(tilt))
		ci.draw_polyline(pts, Color(c.lightened(0.3), 0.55), 1.5, true)
		var moon := Vector2(cos(a) * r * 1.55, sin(a) * r * 0.5).rotated(tilt)
		ci.draw_circle(moon, 3.5, Color.WHITE)
	upright(ci, Vector2.ZERO)
	text_center(ci, letter, Vector2.ZERO, int(18 * r / 24.0), Color.WHITE, 400)
	restore(ci)


func draw_ball_fx(ci: CanvasItem, r: float, c: Color, t: float) -> void:
	var g := Magnetism.glow_texture()
	var glow := r * (4.6 + 0.6 * sin(t * 4.0))
	ci.draw_texture_rect(g, Rect2(-glow, -glow, glow * 2.0, glow * 2.0), false, Color(c, 0.5))
	ci.draw_texture_rect(g, Rect2(-r * 1.3, -r * 1.3, r * 2.6, r * 2.6), false, Color(c.lightened(0.6), 0.5))


func draw_world_bg(ci: CanvasItem, center: Vector2, half: Vector2, t: float) -> void:
	# Мелкие звёзды рисует шейдер фона; здесь только крупные, с параллаксом
	draw_dust(ci, center, half, 0.45, 0.9, 1.8, 200.0, t, 0.6)
	draw_dust(ci, center, half, 0.8, 0.5, 2.6, 260.0, t, 0.3)


func draw_finish(ci: CanvasItem, size: Vector2, t: float) -> void:
	# Портал: линия с ромбами-рунами
	var c := color_hazard
	ci.draw_rect(Rect2(-size * 0.5, size), Color(0.05, 0.02, 0.12, 0.8))
	var n := int(size.x / 40.0)
	for i in n:
		var x := -size.x * 0.5 + (i + 0.5) * size.x / n
		var s := 10.0 + 4.0 * sin(t * 4.0 + i)
		ci.draw_colored_polygon(PackedVector2Array([Vector2(x, -s), Vector2(x + s, 0), Vector2(x, s), Vector2(x - s, 0)]), Color(c, 0.85))
	ci.draw_rect(Rect2(-size * 0.5, size), c, false, 2.0)
	text_center(ci, "ПОРТАЛ", Vector2(0, -size.y * 0.5 - 34), 36, c.lightened(0.3), 400)


func draw_finish_fx(ci: CanvasItem, size: Vector2, t: float) -> void:
	var h := 320.0
	local(ci, Transform2D(PI * 0.5, Vector2(0, -size.y * 0.5 - h * 0.4)))
	ci.draw_texture_rect(Magnetism.band_texture(), Rect2(-h * 0.5, -size.x * 0.5, h, size.x), false, Color(color_hazard, 0.18 + 0.08 * sin(t * 3.0)))
	restore(ci)
