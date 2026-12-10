@tool
class_name ArtDecoStyle
extends TrackStyle
## 4) Ар-деко: чёрный лак и золото, веерные лучи солнца на фоне, ступенчатые орнаменты,
## полюса — инкрустация сапфиром и рубином, ловушки — серебряные стрелы.

const GOLD := Color("d9b45a")
const GOLD_DARK := Color("8a6a2a")
const BLACK := Color(0.04, 0.04, 0.05)


func _init() -> void:
	id = "artdeco"
	title = "Ар-деко"
	subtitle = "Золото, чёрный лак, лучи"
	# Figma-макет «Magnetix»: заголовки и текст — Exo 2 (Poiret One только в логотипе)
	font_path = "res://assets/fonts/Exo2.ttf"
	font_variable = true
	font_size_scale = 1.0
	ui_accent_text = Color("1a1206")
	color_blue = Color("2f6fe0")
	color_red = Color("d42a46")
	color_neutral = Color("3a3630")
	color_hazard = Color("eef0f6")
	ink = BLACK
	sky_mode = 2
	sky_top = Color(0.03, 0.05, 0.09)
	sky_bottom = Color(0.01, 0.01, 0.02)
	haze_a = GOLD
	haze_b = Color("2a4f7a")
	haze_strength = 0.2
	vignette = 0.7
	grid_color = Color(0, 0, 0, 0)
	dust_color = GOLD
	dust_alpha = 0.5
	ui_bg = Color(0.03, 0.03, 0.04, 0.92)
	ui_border = GOLD
	ui_border_width = 2
	ui_radius = 0
	ui_text = Color("f3e6c4")
	ui_title = GOLD
	ui_outline = Color(0, 0, 0, 0.0)
	ui_accent = GOLD
	music_path = "res://assets/audio/music/music_artdeco.ogg"


func draw_surface(ci, s: Vector2, rot: float, pole: int, energy: float, flash: float, t: float) -> void:
	var c := pole_color(pole)
	var r := Rect2(-s * 0.5, s)
	ci.draw_rect(r, BLACK)
	# Двойная золотая рамка
	ci.draw_rect(r, GOLD, false, 2.0)
	ci.draw_rect(r.grow(-5), GOLD_DARK, false, 1.0)
	# Ступенчатые шевроны
	var step := 90.0
	var y := -s.y * 0.5 + step * 0.5
	while y < s.y * 0.5:
		for k in 3:
			var w := s.x * 0.5 - 8.0 - k * 5.0
			ci.draw_polyline(PackedVector2Array([Vector2(-w, y + 8 + k * 6), Vector2(0, y + k * 6 - 4), Vector2(w, y + 8 + k * 6)]), Color(GOLD, 0.55 - k * 0.15), 1.5, true)
		y += step
	if pole == Magnetism.Pole.NEUTRAL:
		return
	# Инкрустация камнем полюса
	ci.draw_rect(Rect2(-4, -s.y * 0.5 + 10, 8, s.y - 20), c)
	ci.draw_rect(Rect2(-4, -s.y * 0.5 + 10, 3, s.y - 20), Color(1, 1, 1, 0.25))
	var txt := Magnetism.pole_letter(pole)
	letters(ci, s, rot, 260.0, func(c2) -> void:
		var d := 15.0
		UIKit.fill_poly(c2, PackedVector2Array([Vector2(0, -d), Vector2(d, 0), Vector2(0, d), Vector2(-d, 0)]), BLACK)
		c2.draw_polyline(PackedVector2Array([Vector2(0, -d), Vector2(d, 0), Vector2(0, d), Vector2(-d, 0), Vector2(0, -d)]), GOLD, 1.5, true)
		text_center(c2, txt, Vector2.ZERO, 16, GOLD.lightened(0.3), 800))


func draw_surface_overlay(ci, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	if pole == Magnetism.Pole.NEUTRAL:
		return
	ci.draw_rect(Rect2(-4, -s.y * 0.5 + 10, 8, s.y - 20), Color(1, 1, 1, 0.2 * energy + 0.5 * flash))


func draw_surface_fx(ci, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	if pole == Magnetism.Pole.NEUTRAL:
		return
	var c := pole_color(pole)
	# Мягкое сияние камня и золотой блик, скользящий по раме
	ci.draw_texture_rect(Magnetism.band_texture(), Rect2(-22, -s.y * 0.5, 44, s.y), false, Color(c, 0.18 + 0.35 * energy + 0.5 * flash))
	var y := fposmod(t * (120.0 + 200.0 * energy), s.y + 300.0) - s.y * 0.5 - 150.0
	ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(-s.x, y - 60, s.x * 2.0, 120), false, Color(GOLD, 0.25 + 0.3 * energy))


func draw_spikes(ci, size: Vector2, spike_w: float, t: float) -> void:
	var c := color_hazard
	var n := maxi(1, roundi(size.x / spike_w))
	var w := size.x / n
	ci.draw_rect(Rect2(-size.x * 0.5, -6.0, size.x, 6.0), GOLD)
	for i in n:
		var x0 := -size.x * 0.5 + i * w
		var cx := x0 + w * 0.5
		var h := size.y
		# Ступенчатый наконечник стрелы
		var pts := PackedVector2Array([
			Vector2(x0 + 2, -6), Vector2(x0 + 2, -h * 0.35), Vector2(x0 + w * 0.25, -h * 0.35),
			Vector2(cx, -h), Vector2(x0 + w * 0.75, -h * 0.35), Vector2(x0 + w - 2, -h * 0.35), Vector2(x0 + w - 2, -6)])
		UIKit.fill_poly(ci, pts, c.darkened(0.25))
		UIKit.fill_poly(ci, PackedVector2Array([Vector2(cx, -h), Vector2(x0 + w * 0.75, -h * 0.35), Vector2(x0 + w - 2, -h * 0.35), Vector2(x0 + w - 2, -6), Vector2(cx, -6)]), c)
		pts.append(pts[0])
		ci.draw_polyline(pts, GOLD_DARK, 1.0, true)


func draw_spikes_fx(ci, size: Vector2, spike_w: float, t: float) -> void:
	var n := maxi(1, roundi(size.x / spike_w))
	var w := size.x / n
	var i := int(fposmod(t * 6.0, float(n)))
	var tip := Vector2(-size.x * 0.5 + w * (i + 0.5), -size.y)
	ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(tip - Vector2(14, 14), Vector2(28, 28)), false, Color(1, 1, 1, 0.6))


func draw_ball(ci, r: float, c: Color, letter: String, t: float, xf: Transform2D) -> void:
	local(ci, xf)
	ci.draw_circle(Vector2.ZERO, r + 3.0, GOLD, true, -1.0, true)
	ci.draw_circle(Vector2.ZERO, r, c.darkened(0.35), true, -1.0, true)
	# Огранка: восьмиугольник с гранями
	var pts := PackedVector2Array()
	for i in 9:
		var a := TAU * i / 8.0 + PI / 8.0
		pts.append(Vector2(cos(a), sin(a)) * r * 0.62)
	UIKit.fill_poly(ci, pts, c)
	for i in 8:
		var a := TAU * i / 8.0 + PI / 8.0
		var p := Vector2(cos(a), sin(a))
		ci.draw_line(p * r * 0.62, p * r * 0.98, Color(c.lightened(0.4), 0.6), 1.0, true)
	ci.draw_polyline(pts, c.lightened(0.5), 1.0, true)
	ci.draw_circle(Vector2(-r * 0.25, -r * 0.3), r * 0.12, Color(1, 1, 1, 0.8), true, -1.0, true)
	ci.draw_arc(Vector2.ZERO, r + 3.0, 0.0, TAU, 48, GOLD_DARK, 1.0, true)
	upright(ci, Vector2.ZERO)
	text_center(ci, letter, Vector2.ZERO, int(17 * r / 24.0), Color("f3e6c4"), 800)
	restore(ci)


func draw_ball_fx(ci, r: float, c: Color, t: float) -> void:
	var g := Magnetism.glow_texture()
	ci.draw_texture_rect(g, Rect2(-r * 3.2, -r * 3.2, r * 6.4, r * 6.4), false, Color(c, 0.35))
	# Искра-звёздочка на грани
	var a := t * 1.5
	var p := Vector2(cos(a), sin(a)) * r * 0.8
	var k := 0.5 + 0.5 * sin(t * 7.0)
	ci.draw_line(p - Vector2(8, 0) * k, p + Vector2(8, 0) * k, Color(1, 1, 1, 0.8), 1.5, true)
	ci.draw_line(p - Vector2(0, 8) * k, p + Vector2(0, 8) * k, Color(1, 1, 1, 0.8), 1.5, true)


func draw_switch_ring(ci, r: float, c: Color, e: float, fade: float) -> void:
	var rr := r * (1.2 + 3.0 * e)
	var pts := PackedVector2Array()
	for i in 9:
		var a := TAU * i / 8.0 + PI / 8.0
		pts.append(Vector2(cos(a), sin(a)) * rr)
	ci.draw_polyline(pts, Color(GOLD, fade), 3.0 * fade + 1.0, true)


func draw_world_bg(ci, center: Vector2, half: Vector2, t: float) -> void:
	# Тонкая золотая ромбическая решётка
	var cell := 120.0
	var col := Color(GOLD, 0.06)
	var y0 := floorf((center.y - half.y) / cell) * cell
	var x0 := center.x - half.x
	var y := y0
	while y < center.y + half.y + cell:
		ci.draw_line(Vector2(x0, y), Vector2(x0 + half.x * 2.0, y - half.x * 2.0), col, 1.0, true)
		ci.draw_line(Vector2(x0, y - half.x * 2.0), Vector2(x0 + half.x * 2.0, y), col, 1.0, true)
		y += cell
	draw_dust(ci, center, half, 0.5, 0.35, 1.5, 180.0, t, 0.7)


func draw_finish(ci, size: Vector2, t: float) -> void:
	var cell := 20.0
	var origin := -size * 0.5
	for y in maxi(1, int(size.y / cell)):
		for x in int(size.x / cell):
			ci.draw_rect(Rect2(origin + Vector2(x * cell, y * cell), Vector2(cell, cell)), GOLD if (x + y) % 2 == 0 else BLACK)
	ci.draw_rect(Rect2(origin, size), GOLD, false, 2.0)
	# Веер над линией
	var c := Vector2(0, origin.y - 6)
	for i in 9:
		var a := PI + PI * (i + 0.5) / 9.0
		ci.draw_line(c + Vector2(cos(a), sin(a)) * 30.0, c + Vector2(cos(a), sin(a)) * 110.0, Color(GOLD, 0.5), 2.0, true)
	ci.draw_arc(c, 30.0, PI, TAU, 24, GOLD, 2.0, true)
	text_center(ci, "ФИНИШ", Vector2(0, origin.y - 140), 42, GOLD, 800)


func draw_finish_fx(ci, size: Vector2, t: float) -> void:
	var x := fmod(t * 300.0, size.x + 200.0) - size.x * 0.5 - 100.0
	ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(x - 70, -40, 140, 80), false, Color(GOLD, 0.45))
