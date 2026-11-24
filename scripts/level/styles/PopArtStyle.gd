@tool
class_name PopArtStyle
extends TrackStyle
## 3) Поп-арт + аниме: светлый фон с растровыми точками и линиями скорости,
## плоские яркие цвета, жирный чёрный контур, блики «как в аниме».

const OUTLINE := Color(0.06, 0.04, 0.1)


func _init() -> void:
	id = "popart"
	title = "Поп-арт + Аниме"
	subtitle = "Комикс, точки, линии скорости"
	font_path = "res://assets/fonts/Pangolin-Regular.ttf"
	font_variable = false
	font_size_scale = 1.1
	color_blue = Color("1f6bff")
	color_red = Color("ff2e4d")
	color_neutral = Color("e9e4f2")
	color_hazard = Color("1b1030")
	ink = OUTLINE
	sky_mode = 1
	sky_top = Color("d6a047")
	sky_bottom = Color("ff8fc8")
	haze_a = Color(1, 1, 1)
	haze_b = Color("ff5fa2")
	haze_strength = 0.35
	vignette = 0.25
	grid_color = Color(0, 0, 0, 0)
	additive_fx = false
	trail_alpha = 0.85
	ui_bg = Color(1, 1, 1, 0.95)
	ui_border = OUTLINE
	ui_border_width = 4
	ui_radius = 18
	ui_text = OUTLINE
	ui_title = Color("ff2e4d")
	ui_outline = Color(1, 1, 1, 0.0)
	ui_accent = Color("1f6bff")
	music_path = "res://assets/audio/music/music_popart.ogg"


func _halftone(ci: CanvasItem, r: Rect2, col: Color, step: float) -> void:
	var y := r.position.y + step * 0.5
	var row := 0
	while y < r.end.y:
		var x := r.position.x + step * (0.5 if row % 2 == 0 else 1.0)
		var k := (y - r.position.y) / r.size.y
		while x < r.end.x:
			ci.draw_circle(Vector2(x, y), step * (0.18 + 0.12 * sin(k * PI * 4.0)), col)
			x += step
		y += step * 0.86
		row += 1


func draw_surface(ci: CanvasItem, s: Vector2, rot: float, pole: int, energy: float, flash: float, t: float) -> void:
	var c := pole_color(pole)
	var r := Rect2(-s * 0.5, s)
	ci.draw_rect(r, c)
	_halftone(ci, r.grow(-4), c.darkened(0.3) if pole != Magnetism.Pole.NEUTRAL else Color(0, 0, 0, 0.12), 12.0)
	# Блик-полоса
	ci.draw_rect(Rect2(-s.x * 0.5 + 6, -s.y * 0.5 + 6, 5, s.y - 12), Color(1, 1, 1, 0.75))
	ci.draw_rect(r, OUTLINE, false, 5.0)
	if pole == Magnetism.Pole.NEUTRAL:
		return
	var txt := Magnetism.pole_letter(pole)
	letters(ci, s, rot, 200.0, func(c2: CanvasItem) -> void:
		text_center(c2, txt, Vector2.ZERO, 26, Color.WHITE, 400, 8, OUTLINE))


func draw_surface_overlay(ci: CanvasItem, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	if flash > 0.0:
		ci.draw_rect(Rect2(-s * 0.5, s).grow(-3), Color(1, 1, 1, 0.8 * flash))
	# «Линии действия», когда стена тянет шар
	if energy > 0.05:
		var n := int(s.y / 60.0)
		for i in n:
			var y := -s.y * 0.5 + (i + 0.5) * s.y / n
			var flick := 0.5 + 0.5 * sin(t * 25.0 + i * 1.7)
			for side in [-1.0, 1.0]:
				var x0: float = side * (s.x * 0.5 + 8.0)
				ci.draw_line(Vector2(x0, y), Vector2(x0 + side * 18.0 * flick * energy, y - 6.0), OUTLINE, 3.0)


func draw_surface_fx(ci: CanvasItem, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	pass


func draw_spikes(ci: CanvasItem, size: Vector2, spike_w: float, t: float) -> void:
	var n := maxi(1, roundi(size.x / spike_w))
	var w := size.x / n
	var bounce := 1.0
	for i in n:
		var x0 := -size.x * 0.5 + i * w
		var pts := PackedVector2Array([Vector2(x0 + 1, 0), Vector2(x0 + w * 0.5, -size.y * bounce), Vector2(x0 + w - 1, 0)])
		ci.draw_colored_polygon(pts, color_hazard)
		ci.draw_line(Vector2(x0 + w * 0.5 - 2, -size.y * 0.7), Vector2(x0 + w * 0.3, -size.y * 0.15), Color(1, 1, 1, 0.9), 3.0)
		pts.append(pts[0])
		ci.draw_polyline(pts, Color("ff2e4d"), 2.5, true)
	ci.draw_line(Vector2(-size.x * 0.5, 0), Vector2(size.x * 0.5, 0), OUTLINE, 5.0)


func draw_spikes_fx(ci: CanvasItem, size: Vector2, spike_w: float, t: float) -> void:
	pass


func draw_ball(ci: CanvasItem, r: float, c: Color, letter: String, t: float, xf: Transform2D) -> void:
	local(ci, xf)
	ci.draw_circle(Vector2.ZERO, r + 4.0, OUTLINE)
	ci.draw_circle(Vector2.ZERO, r, c)
	ci.draw_circle(Vector2(r * 0.15, r * 0.2), r * 0.7, c.darkened(0.18))
	# Аниме-блик: большой овал + маленькая точка
	local(ci, xf * Transform2D(-0.6, Vector2(1.0, 0.55), 0.0, Vector2(-r * 0.38, -r * 0.42)))
	ci.draw_circle(Vector2.ZERO, r * 0.32, Color.WHITE)
	local(ci, xf)
	ci.draw_circle(Vector2(r * 0.45, -r * 0.05), r * 0.1, Color.WHITE)
	upright(ci, Vector2(0, r * 0.12))
	text_center(ci, letter, Vector2.ZERO, int(20 * r / 24.0), Color.WHITE, 400, 6, OUTLINE)
	restore(ci)


func draw_ball_fx(ci: CanvasItem, r: float, c: Color, t: float) -> void:
	# Комикс-«взрывные» лучи вокруг шара
	var n := 10
	for i in n:
		var a := TAU * i / n + t * 0.8
		var l := r * (1.6 + 0.25 * sin(t * 12.0 + i))
		ci.draw_line(Vector2(cos(a), sin(a)) * r * 1.3, Vector2(cos(a), sin(a)) * l, Color(OUTLINE, 0.35), 3.0)


func draw_switch_ring(ci: CanvasItem, r: float, c: Color, e: float, fade: float) -> void:
	var rr := r * (1.1 + 3.0 * e)
	var pts := PackedVector2Array()
	for i in 25:
		var a := TAU * i / 24.0
		pts.append(Vector2(cos(a), sin(a)) * rr * (1.0 if i % 2 == 0 else 0.82))
	ci.draw_polyline(pts, Color(OUTLINE, fade), 5.0 * fade + 1.0, true)
	ci.draw_polyline(pts, Color(c, fade), 2.5 * fade + 0.5, true)


func draw_field_mote(ci: CanvasItem, p: Vector2, c: Color, a: float) -> void:
	ci.draw_circle(p, 5.0, Color(OUTLINE, a))
	ci.draw_circle(p, 3.0, Color(Color.WHITE, a))


func draw_world_bg(ci: CanvasItem, center: Vector2, half: Vector2, t: float) -> void:
	# Аниме-линии скорости, проносящиеся мимо
	var v := center * 1.0
	var grid := 120.0
	for gy in range(int(floorf((v.y - half.y) / grid)), int(ceilf((v.y + half.y) / grid)) + 1):
		for k in 3:
			var h := hash01(gy * 13 + k * 101)
			var x := center.x - half.x + h * half.x * 2.0
			var y := gy * grid + hash01(gy * 7 + k) * grid
			var l := 80.0 + 160.0 * hash01(gy + k * 3)
			ci.draw_line(Vector2(x, y), Vector2(x, y + l), Color(1, 1, 1, 0.55), 2.0 + 3.0 * h)


func draw_finish(ci: CanvasItem, size: Vector2, t: float) -> void:
	var cell := 20.0
	var origin := -size * 0.5
	for y in maxi(1, int(size.y / cell)):
		for x in int(size.x / cell):
			ci.draw_rect(Rect2(origin + Vector2(x * cell, y * cell), Vector2(cell, cell)), OUTLINE if (x + y) % 2 == 0 else Color.WHITE)
	ci.draw_rect(Rect2(origin, size), OUTLINE, false, 4.0)
	# Плашка-«взрыв» с надписью
	var c := Vector2(0, origin.y - 50)
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * 120.0, sin(a) * 44.0) * (1.0 if i % 2 == 0 else 0.75))
	ci.draw_colored_polygon(pts, Color("ffe14d"))
	pts.append(pts[0])
	ci.draw_polyline(pts, OUTLINE, 4.0, true)
	text_center(ci, "ФИНИШ!", c, 34, Color("ff2e4d"), 400, 6, OUTLINE)


func draw_finish_fx(ci: CanvasItem, size: Vector2, t: float) -> void:
	pass
