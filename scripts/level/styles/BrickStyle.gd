@tool
class_name BrickStyle
extends TrackStyle
## 5) Конструктор (в духе LEGO): пластиковые кирпичики с шипами-«пупырками»,
## опорная пластина на фоне, жёлтые конусы-ловушки, глянцевый шар-деталь.
## Название в игре — «Конструктор»: LEGO — товарный знак, его нельзя ставить в коммерческую игру.

const OUTLINE := Color(0.1, 0.1, 0.12, 0.85)
const BRICK := 64.0


func _init() -> void:
	id = "brick"
	title = "Конструктор"
	subtitle = "Фабрика: конвейеры и краны"
	font_path = "res://assets/fonts/Rubik.ttf"
	font_variable = true
	color_blue = Color("0a5bd6")
	color_red = Color("d01a12")
	color_neutral = Color("a3a9ae")
	color_hazard = Color("f7c613")
	ink = Color.WHITE
	sky_mode = 3
	sky_top = Color("2b3140")
	sky_bottom = Color("5a4a38")
	haze_a = Color("f7c613")
	haze_b = Color("3d4046")
	haze_strength = 0.0
	vignette = 0.3
	grid_color = Color(0, 0, 0, 0)
	additive_fx = false
	trail_alpha = 0.45
	ui_bg = Color(1, 1, 1, 0.95)
	ui_border = Color("2b2b33")
	ui_border_width = 3
	ui_radius = 14
	ui_text = Color("1d1d24")
	ui_title = Color("d01a12")
	ui_outline = Color(0, 0, 0, 0.0)
	ui_accent = Color("f7c613")
	music_path = "res://assets/audio/music/music_brick.ogg"


## Один пластиковый кирпич с фаской.
func _brick(ci, r: Rect2, c: Color) -> void:
	box(ci, r, c, 5, c.darkened(0.35), 2)
	ci.draw_line(r.position + Vector2(5, 3), Vector2(r.end.x - 5, r.position.y + 3), c.lightened(0.35), 2.0, true)
	ci.draw_line(Vector2(r.position.x + 3, r.position.y + 5), Vector2(r.position.x + 3, r.end.y - 5), c.lightened(0.25), 2.0, true)


## «Пупырка»-шип сбоку кирпича (вид сбоку — выступ).
func _stud(ci, p: Vector2, side: float, c: Color) -> void:
	# Простые прямоугольники вместо скруглённых StyleBox — в 5 раз меньше геометрии
	var r := Rect2(p.x if side > 0.0 else p.x - 7.0, p.y - 9.0, 7.0, 18.0)
	ci.draw_rect(r, c.darkened(0.4))
	ci.draw_rect(r.grow(-1.0), c.darkened(0.08))
	ci.draw_line(Vector2(r.position.x + 2, r.position.y + 3), Vector2(r.position.x + 2, r.end.y - 3), c.lightened(0.3), 1.5, true)


func draw_surface(ci, s: Vector2, rot: float, pole: int, energy: float, flash: float, t: float) -> void:
	var c := pole_color(pole)
	# Тень на пластину
	ci.draw_rect(Rect2(-s.x * 0.5 + 6, -s.y * 0.5 + 8, s.x, s.y), Color(0, 0, 0, 0.22))
	var n := maxi(1, int(roundf(s.y / BRICK)))
	var bh := s.y / n
	for i in n:
		var y := -s.y * 0.5 + i * bh
		_brick(ci, Rect2(-s.x * 0.5, y, s.x, bh), c)
		for side in [-1.0, 1.0]:
			for k in 2:
				_stud(ci, Vector2(side * s.x * 0.5, y + bh * (0.28 + 0.44 * k)), side, c)
	if pole == Magnetism.Pole.NEUTRAL:
		return
	var txt := Magnetism.pole_letter(pole)
	letters(ci, s, rot, 200.0, func(c2) -> void:
		text_center(c2, txt, Vector2(1, 2), 20, c.darkened(0.45), 800)
		text_center(c2, txt, Vector2.ZERO, 20, c.lightened(0.45), 800))


func draw_surface_overlay(ci, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	if pole == Magnetism.Pole.NEUTRAL:
		return
	var a := 0.1 * energy * (0.75 + 0.25 * sin(t * 6.0)) + 0.5 * flash
	ci.draw_rect(Rect2(-s * 0.5, s), Color(1, 1, 1, a))


func draw_surface_fx(ci, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	pass


func draw_spikes(ci, size: Vector2, spike_w: float, t: float) -> void:
	var c := color_hazard
	var n := maxi(1, roundi(size.x / spike_w))
	var w := size.x / n
	ci.draw_rect(Rect2(-size.x * 0.5 + 4, -4.0, size.x, 8.0), Color(0, 0, 0, 0.2))
	box(ci, Rect2(-size.x * 0.5, -7.0, size.x, 7.0), c.darkened(0.1), 2, c.darkened(0.45), 1)
	for i in n:
		var x0 := -size.x * 0.5 + i * w
		# Конус-деталь: трапеция + круглая шляпка
		var pts := PackedVector2Array([Vector2(x0 + 2, -7), Vector2(x0 + w * 0.36, -size.y + 5), Vector2(x0 + w * 0.64, -size.y + 5), Vector2(x0 + w - 2, -7)])
		UIKit.fill_poly_grad(ci, pts, PackedColorArray([c.darkened(0.2), c.lightened(0.15), c.lightened(0.05), c.darkened(0.35)]))
		pts.append(pts[0])
		ci.draw_polyline(pts, c.darkened(0.5), 1.5, true)
		box(ci, Rect2(x0 + w * 0.32, -size.y, w * 0.36, 6), c.lightened(0.1), 2, c.darkened(0.5), 1)


func draw_spikes_fx(ci, size: Vector2, spike_w: float, t: float) -> void:
	pass


func draw_ball(ci, r: float, c: Color, letter: String, t: float, xf: Transform2D) -> void:
	local(ci, Transform2D(0.0, Vector2(4, 6)))
	ci.draw_circle(Vector2.ZERO, r, Color(0, 0, 0, 0.25), true, -1.0, true)
	local(ci, xf)
	ci.draw_circle(Vector2.ZERO, r, c.darkened(0.3), true, -1.0, true)
	ci.draw_circle(Vector2(-1, -1), r - 3.0, c, true, -1.0, true)
	# Круглая «пупырка» по центру и глянец
	ci.draw_circle(Vector2(1, 2), r * 0.55, c.darkened(0.3), true, -1.0, true)
	ci.draw_circle(Vector2.ZERO, r * 0.55, c.lightened(0.08), true, -1.0, true)
	ci.draw_arc(Vector2.ZERO, r * 0.55, PI * 1.05, PI * 1.6, 10, Color(1, 1, 1, 0.6), 2.5, true)
	ci.draw_circle(Vector2(-r * 0.45, -r * 0.5), r * 0.14, Color(1, 1, 1, 0.75), true, -1.0, true)
	upright(ci, Vector2.ZERO)
	text_center(ci, letter, Vector2.ZERO, int(15 * r / 24.0), Color(1, 1, 1, 0.95), 900)
	restore(ci)


func draw_ball_fx(ci, r: float, c: Color, t: float) -> void:
	pass


func draw_switch_ring(ci, r: float, c: Color, e: float, fade: float) -> void:
	# Кольцо из маленьких «пупырок»
	var rr := r * (1.2 + 2.6 * e)
	for i in 12:
		var a := TAU * i / 12.0
		var p := Vector2(cos(a), sin(a)) * rr
		ci.draw_circle(p, 5.0 * fade + 1.0, Color(c, fade), true, -1.0, true)
		ci.draw_circle(p - Vector2(1, 1), 2.0 * fade, Color(1, 1, 1, fade * 0.7), true, -1.0, true)


func draw_field_mote(ci, p: Vector2, c: Color, a: float) -> void:
	ci.draw_circle(p, 4.0, Color(c, a), true, -1.0, true)
	ci.draw_circle(p - Vector2(1, 1), 1.5, Color(1, 1, 1, a), true, -1.0, true)


func draw_world_bg(ci, center: Vector2, half: Vector2, t: float) -> void:
	pass


func draw_finish(ci, size: Vector2, t: float) -> void:
	var cell := 40.0
	var origin := -size * 0.5
	for x in int(size.x / cell):
		var c := Color.WHITE if x % 2 == 0 else Color("1d1d24")
		var r := Rect2(origin + Vector2(x * cell, 0), Vector2(cell, size.y))
		box(ci, r, c, 4, c.darkened(0.4), 1)
		box(ci, Rect2(r.position + Vector2(10, -6), Vector2(20, 7)), c, 2, c.darkened(0.4), 1)
	text_center(ci, "ФИНИШ", Vector2(2, origin.y - 40), 40, Color(0, 0, 0, 0.3), 900)
	text_center(ci, "ФИНИШ", Vector2(0, origin.y - 42), 40, Color("f7c613"), 900, 6, Color("1d1d24"))


func draw_finish_fx(ci, size: Vector2, t: float) -> void:
	pass
