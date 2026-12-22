@tool
class_name TrackStyle
extends RefCounted
## Визуальный стиль трассы. Геймплей одинаковый во всех стилях — меняется только вид:
## цвета, шрифт, фон, отрисовка стен/шипов/шара/финиша, оформление HUD и музыка.
## Наследники переопределяют draw_* методы. Правило читаемости: синий = N, красный = S
## во всех стилях, ловушки всегда контрастны фону.

var id := "classic"
## Название и подзаголовок мира на языке игры (locale/content.csv: WORLD_<id>, WORLD_<id>_SUB).
var title: String:
	get: return Loc.t("WORLD_" + id)
var subtitle: String:
	get: return Loc.t("WORLD_%s_SUB" % id)

# Шрифт
var font_path := "res://assets/fonts/Exo2.ttf"
var font_variable := true   # у вариативного шрифта есть ось насыщенности wght
var font_size_scale := 1.0
var kk_font_path := ""          # замена, если в шрифте мира нет казахских букв (вариативный шрифт)

# Цвета геймплея
var color_blue := Color("2ea8ff")
var color_red := Color("ff3b5c")
var color_neutral := Color("7d869c")
var color_hazard := Color("ffd23f")
var ink := Color(0.03, 0.04, 0.1)          # тёмный цвет букв/контуров

# Фон (шейдер shaders/background.gdshader)
var sky_mode := 0                           # 0 туманность, 1 поп-арт, 2 ар-деко, 3 конструктор
var sky_top := Color(0.05, 0.04, 0.14)
var sky_bottom := Color(0.02, 0.05, 0.10)
var haze_a := Color(0.10, 0.35, 0.90)
var haze_b := Color(0.85, 0.15, 0.45)
var haze_strength := 0.16
var vignette := 0.55
var stars := 0.0                            # яркость мерцающих звёзд в шейдере
var planet := 0.0                           # 1 = планета на горизонте

# Мир
var grid_color := Color(0.35, 0.55, 1.0, 0.05)
var grid_cell := 80.0
var dust_color := Color(0.6, 0.8, 1.0, 1.0)
var dust_alpha := 1.0
var additive_fx := true                     # неоновое свечение (false — плоские стили)
var trail_alpha := 0.55

# HUD
var ui_bg := Color(0.06, 0.08, 0.16, 0.72)
var ui_border := Color(1, 1, 1, 0.12)
var ui_border_width := 2
var ui_radius := 28
var ui_text := Color.WHITE
var ui_title := Color(1, 0.92, 0.55)
var ui_outline := Color(0, 0, 0, 0.55)
var ui_accent := Color(0.55, 0.85, 1.0)
## Цвет текста на главной (акцентной) кнопке с фоном из art/ (Figma: тёмный текст на золоте/голубом). Прозрачный — как ui_text.
var ui_accent_text := Color(0, 0, 0, 0)

# Музыка
var music_path := "res://assets/audio/music/music_classic.ogg"

var _fonts := {}
## Текущий базовый кадр рисования (поворот поверхности / позиция в превью).
var _frame := Transform2D.IDENTITY


func pole_color(p: int) -> Color:
	match p:
		Magnetism.Pole.BLUE:
			return color_blue
		Magnetism.Pole.RED:
			return color_red
	return color_neutral


## Язык сменился: собранные шрифты больше не нужны.
func forget_fonts() -> void:
	_fonts.clear()


## Шрифт мира для языка code (по умолчанию — язык игры). К нему добавляется шрифт письма
## языка (иероглифы, арабский): недостающие буквы берутся оттуда.
func font(weight: int = 700, code: String = "") -> Font:
	if code == "":
		code = Loc.lang()
	var key := "%s|%d" % [code, weight]
	if _fonts.has(key):
		return _fonts[key]
	var path := font_path
	var variable := font_variable
	if code == "kk" and kk_font_path != "":
		path = kk_font_path
		variable = true
	var base: Font = load(path)
	var extra := Loc.script_font(code)
	var f: Font = base
	if variable or weight >= 800 or extra != null:
		var fv := FontVariation.new()
		fv.base_font = base
		if variable:
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		elif weight >= 800:
			fv.variation_embolden = 0.6
		if extra != null:
			fv.fallbacks = [extra]
		f = fv
	_fonts[key] = f
	return f


func fx_material() -> Material:
	return Magnetism.additive() if additive_fx else null


# --- Помощники ----------------------------------------------------------------

## Задать базовый кадр: все draw_* рисуют относительно него.
func set_frame(ci, xf: Transform2D) -> void:
	_frame = xf
	ci.draw_set_transform_matrix(xf)


## Локальное преобразование внутри кадра.
func local(ci, xf: Transform2D) -> void:
	ci.draw_set_transform_matrix(_frame * xf)


## Перейти в точку p кадра, но без поворота (для «прямого» текста).
func upright(ci, p: Vector2) -> void:
	ci.draw_set_transform_matrix(Transform2D(0.0, _frame.get_scale(), 0.0, _frame * p))


func restore(ci) -> void:
	ci.draw_set_transform_matrix(_frame)


func text_center(ci, txt: String, pos: Vector2, fs: int, col: Color, weight: int = 800,
		outline: int = 0, outline_col: Color = Color.BLACK) -> void:
	var f := font(weight)
	fs = int(fs * font_size_scale)
	var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var p := pos + Vector2(-ts.x * 0.5, fs * 0.36)
	if outline > 0:
		ci.draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, outline_col)
	ci.draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


var _box_cache := {}


func box(ci, r: Rect2, bg: Color, radius: int = 0, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> void:
	# StyleBox кэшируется: раньше создавался новый на каждый кирпичик в каждом кадре
	var key := [bg, radius, border, bw]
	var sb: StyleBoxFlat = _box_cache.get(key)
	if sb == null:
		sb = StyleBoxFlat.new()
		sb.bg_color = bg
		sb.set_corner_radius_all(radius)
		sb.anti_aliasing = true
		if bw > 0:
			sb.border_color = border
			sb.set_border_width_all(bw)
		_box_cache[key] = sb
	ci.draw_style_box(sb, r)


## Детерминированный «случайный» 0..1 по целому числу.
func hash01(n: int) -> float:
	var x := sin(float(n) * 12.9898 + 78.233) * 43758.5453
	return x - floorf(x)


## Буквы полюса вдоль длинной стороны (кадр уже «вертикальный»; rot — поворот кадра).
func letters(ci, s: Vector2, rot: float, every: float, draw_one: Callable) -> void:
	var count := maxi(1, int(s.y / every))
	for i in count:
		upright(ci, Vector2(0, ((i + 0.5) / count - 0.5) * s.y))
		draw_one.call(ci)
	restore(ci)


# --- Хуки отрисовки (по умолчанию — классический неон) --------------------------
# Кадр поверхности: длинная сторона по Y, центр в (0,0), s — размер в этом кадре.

func draw_surface(ci, s: Vector2, rot: float, pole: int, energy: float, flash: float, t: float) -> void:
	var c := pole_color(pole)
	var r := Rect2(-s * 0.5, s)
	ci.draw_rect(r, c.darkened(0.86))
	ci.draw_rect(Rect2(r.position + Vector2(s.x * 0.18, 0), Vector2(s.x * 0.64, s.y)), c.darkened(0.78))
	var y := -s.y * 0.5 + 56.0
	while y < s.y * 0.5 - 4.0:
		ci.draw_line(Vector2(-s.x * 0.5 + 6, y), Vector2(s.x * 0.5 - 6, y), Color(c, 0.18), 2.0, true)
		y += 56.0
	if pole == Magnetism.Pole.NEUTRAL:
		y = -s.y * 0.5 + 13.0
		while y < s.y * 0.5:
			ci.draw_line(Vector2(-s.x * 0.5 + 5, y + 6), Vector2(s.x * 0.5 - 5, y - 6), Color(c, 0.28), 2.0, true)
			y += 26.0
		ci.draw_rect(r, Color(c, 0.6), false, 2.0)
		return
	ci.draw_line(Vector2(-s.x * 0.5, -s.y * 0.5), Vector2(-s.x * 0.5, s.y * 0.5), c.lightened(0.15), 3.0, true)
	ci.draw_line(Vector2(s.x * 0.5, -s.y * 0.5), Vector2(s.x * 0.5, s.y * 0.5), c.lightened(0.15), 3.0, true)
	var txt := Magnetism.pole_letter(pole)
	letters(ci, s, rot, 220.0, func(c2) -> void:
		text_center(c2, txt, Vector2.ZERO, 20, Color(c.lightened(0.3), 0.8), 800))


## Лёгкий динамический слой поверх статичной стены: подсветка цели и вспышка.
## Перерисовывается каждый кадр, пока стена активна, поэтому — только простые фигуры.
func draw_surface_overlay(ci, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	pass


func draw_surface_fx(ci, s: Vector2, pole: int, energy: float, flash: float, t: float) -> void:
	if pole == Magnetism.Pole.NEUTRAL:
		return
	var c := pole_color(pole)
	var band := Magnetism.band_texture()
	var k := 0.35 + 0.45 * energy + 0.6 * flash
	var glow_w := 46.0 + 26.0 * energy
	for side in [-1.0, 1.0]:
		var x: float = side * s.x * 0.5
		ci.draw_texture_rect(band, Rect2(x - glow_w * 0.5, -s.y * 0.5, glow_w, s.y), false, Color(c, k * 0.55))
		ci.draw_line(Vector2(x, -s.y * 0.5), Vector2(x, s.y * 0.5), Color(c, 0.35 + 0.4 * energy), 2.0, true)
	flow_dashes(ci, s, c.lightened(0.5), 0.35 + 0.55 * energy, 4.0, 34.0 + 20.0 * energy, 150.0, 160.0 * (1.0 + 1.5 * energy), t)
	if flash > 0.0:
		ci.draw_rect(Rect2(-s * 0.5, s), Color(c, 0.25 * flash))


## Бегущие по кромкам огоньки.
func flow_dashes(ci, s: Vector2, col: Color, a: float, width: float, dash: float, gap: float, speed: float, t: float) -> void:
	var off := fmod(t * speed, gap)
	for side in [-1.0, 1.0]:
		var x: float = side * s.x * 0.5
		var y := -s.y * 0.5 - gap + (gap - off if side < 0.0 else off)
		while y < s.y * 0.5:
			var y0 := maxf(y, -s.y * 0.5)
			var y1 := minf(y + dash, s.y * 0.5)
			if y1 > y0:
				ci.draw_line(Vector2(x, y0), Vector2(x, y1), Color(col, a), width, true)
			y += gap


## Шипы: начало координат — середина основания, острия в -Y.
func draw_spikes(ci, size: Vector2, spike_w: float, t: float) -> void:
	var c := color_hazard
	var n := maxi(1, roundi(size.x / spike_w))
	var w := size.x / n
	ci.draw_rect(Rect2(-size.x * 0.5, -5.0, size.x, 8.0), c.darkened(0.6))
	for i in n:
		var x0 := -size.x * 0.5 + i * w
		var l := Vector2(x0 + 1.5, 0)
		var tip := Vector2(x0 + w * 0.5, -size.y)
		var r := Vector2(x0 + w - 1.5, 0)
		var m := Vector2(x0 + w * 0.5, 0)
		UIKit.fill_poly_grad(ci, PackedVector2Array([l, tip, m]), PackedColorArray([c.darkened(0.75), c.lightened(0.2), c.darkened(0.55)]))
		UIKit.fill_poly_grad(ci, PackedVector2Array([m, tip, r]), PackedColorArray([c.darkened(0.35), Color.WHITE, c.darkened(0.15)]))
	ci.draw_line(Vector2(-size.x * 0.5, 0), Vector2(size.x * 0.5, 0), c, 3.0, true)


func draw_spikes_fx(ci, size: Vector2, spike_w: float, t: float) -> void:
	var c := color_hazard
	var pulse := 0.75 + 0.25 * sin(t * 5.0)
	local(ci, Transform2D(PI * 0.5, Vector2(0, -size.y * 0.4)))
	ci.draw_texture_rect(Magnetism.band_texture(), Rect2(-size.y * 1.1, -size.x * 0.5, size.y * 2.2, size.x), false, Color(1.0, 0.55, 0.15, 0.35 * pulse))
	restore(ci)
	var n := maxi(1, roundi(size.x / spike_w))
	var w := size.x / n
	var g := Magnetism.glow_texture()
	for i in n:
		var tip := Vector2(-size.x * 0.5 + w * (i + 0.5), -size.y)
		ci.draw_texture_rect(g, Rect2(tip - Vector2(10, 10), Vector2(20, 20)), false, Color(c, 0.5 * pulse))


## Шар. xf — растяжение/сплющивание, pulse 0..1 — импульс переключения.
func draw_ball(ci, r: float, c: Color, letter: String, t: float, xf: Transform2D) -> void:
	local(ci, xf)
	# v9: свой рисунок шара из art/…/characters/ball_N.svg / ball_S.svg (карточки миров, загрузка)
	var art := ArtPack.texture("characters/ball_%s.svg" % ("S" if letter == "S" else "N"))
	if art:
		ArtPack.draw_fit(ci, art, Rect2(-r * 1.45, -r * 1.45, r * 2.9, r * 2.9))
		restore(ci)
		return
	ci.draw_circle(Vector2.ZERO, r, c.darkened(0.15), true, -1.0, true)
	ci.draw_circle(Vector2(-r * 0.12, -r * 0.12), r * 0.78, c, true, -1.0, true)
	ci.draw_circle(Vector2.ZERO, r * 0.5, c.lightened(0.65), true, -1.0, true)
	var spin := t * 5.0
	for i in 3:
		var a0 := spin + i * TAU / 3.0
		ci.draw_arc(Vector2.ZERO, r * 0.86, a0, a0 + 1.2, 12, Color(1, 1, 1, 0.55), 2.5, true)
	ci.draw_arc(Vector2.ZERO, r, 0.0, TAU, 48, c.lightened(0.4), 2.0, true)
	upright(ci, Vector2.ZERO)
	text_center(ci, letter, Vector2.ZERO, int(22 * r / 24.0), ink, 900)
	restore(ci)


func draw_ball_fx(ci, r: float, c: Color, t: float) -> void:
	var g := Magnetism.glow_texture()
	var glow := r * (4.2 + 0.4 * sin(t * 6.0))
	ci.draw_texture_rect(g, Rect2(-glow, -glow, glow * 2.0, glow * 2.0), false, Color(c, 0.55))
	ci.draw_texture_rect(g, Rect2(-r * 1.6, -r * 1.6, r * 3.2, r * 3.2), false, Color(c.lightened(0.5), 0.6))


## Ударная волна при переключении (e — 0..1 прогресс).
func draw_switch_ring(ci, r: float, c: Color, e: float, fade: float) -> void:
	ci.draw_arc(Vector2.ZERO, r * (1.1 + 3.2 * e), 0.0, TAU, 64, Color(c, fade), 6.0 * fade + 1.0, true)


## Искра поля, бегущая к притягивающей стене.
func draw_field_mote(ci, p: Vector2, c: Color, a: float) -> void:
	ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(p - Vector2(7, 7), Vector2(14, 14)), false, Color(c, a))


## Сетка, пыль и прочее мировое оформление позади трассы.
func draw_world_bg(ci, center: Vector2, half: Vector2, t: float) -> void:
	draw_grid(ci, center, half)
	for layer in [[0.35, 0.35, 1.4, 140.0], [0.7, 0.6, 2.4, 190.0]]:
		draw_dust(ci, center, half, layer[0], layer[1] * dust_alpha, layer[2], layer[3], t, 0.0)


func draw_grid(ci, center: Vector2, half: Vector2) -> void:
	if grid_color.a <= 0.0:
		return
	var cell := grid_cell
	var x := floorf((center.x - half.x) / cell) * cell
	while x < center.x + half.x:
		ci.draw_line(Vector2(x, center.y - half.y), Vector2(x, center.y + half.y), grid_color, 1.0, true)
		x += cell
	var y := floorf((center.y - half.y) / cell) * cell
	while y < center.y + half.y:
		ci.draw_line(Vector2(center.x - half.x, y), Vector2(center.x + half.x, y), grid_color, 1.0, true)
		y += cell


## Пыль/звёзды с параллаксом. twinkle > 0 — мерцание.
func draw_dust(ci, center: Vector2, half: Vector2, parallax: float, alpha: float, size: float,
		grid: float, t: float, twinkle: float) -> void:
	var v := center * parallax
	for gy in range(int(floorf((v.y - half.y) / grid)), int(ceilf((v.y + half.y) / grid)) + 1):
		for gx in range(int(floorf((v.x - half.x) / grid)), int(ceilf((v.x + half.x) / grid)) + 1):
			var h := hash01(gx * 7919 + gy * 104729)
			var p := Vector2((gx + fmod(h * 13.1, 1.0)) * grid, (gy + fmod(h * 71.7, 1.0)) * grid)
			var world := center + (p - v)
			var a := alpha * (0.4 + 0.6 * fmod(h * 5.3, 1.0))
			if twinkle > 0.0:
				a *= 1.0 - twinkle * (0.5 + 0.5 * sin(t * (1.5 + h * 3.0) + h * 40.0))
			ci.draw_circle(world, size * (0.6 + fmod(h * 3.7, 1.0)), Color(dust_color, a), true, -1.0, true)


func draw_finish(ci, size: Vector2, t: float) -> void:
	var cell := 20.0
	var origin := -size * 0.5
	for y in maxi(1, int(size.y / cell)):
		for x in int(size.x / cell):
			var col := Color(1, 1, 1, 0.9) if (x + y) % 2 == 0 else Color(0.1, 0.1, 0.2, 0.6)
			ci.draw_rect(Rect2(origin + Vector2(x * cell, y * cell), Vector2(cell, cell)), col)
	text_center(ci, Loc.t("SIGN_FINISH"), Vector2(0, origin.y - 34), 40, Color(1, 1, 1, 0.95), 800)


func draw_finish_fx(ci, size: Vector2, t: float) -> void:
	var h := 260.0
	local(ci, Transform2D(PI * 0.5, Vector2(0, -size.y * 0.5 - h * 0.5)))
	ci.draw_texture_rect(Magnetism.band_texture(), Rect2(-h * 0.5, -size.x * 0.5, h, size.x), false, Color(0.5, 0.8, 1.0, 0.12 + 0.05 * sin(t * 3.0)))
	restore(ci)
	var x := fmod(t * 420.0, size.x + 200.0) - size.x * 0.5 - 100.0
	ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(x - 90, -60, 180, 120), false, Color(1, 1, 1, 0.35))


## Карточка на экране выбора: маленькое превью стиля (рисуется в rect).
func draw_preview(ci, rect: Rect2, t: float) -> void:
	var cy := rect.get_center().y
	var h := rect.size.y * 1.3
	set_frame(ci, Transform2D(0.0, Vector2(0.8, 0.8), 0.0, Vector2(rect.position.x + 22, cy)))
	draw_surface(ci, Vector2(40, h), 0.0, Magnetism.Pole.BLUE, 1.0, 0.0, t)
	set_frame(ci, Transform2D(0.0, Vector2(0.8, 0.8), 0.0, Vector2(rect.end.x - 22, cy)))
	draw_surface(ci, Vector2(40, h), 0.0, Magnetism.Pole.RED, 0.0, 0.0, t)
	set_frame(ci, Transform2D(-PI * 0.5, Vector2(0.75, 0.75), 0.0, Vector2(rect.end.x - 38, cy + 6)))
	draw_spikes(ci, Vector2(80, 30), 26.0, t)
	set_frame(ci, Transform2D(0.0, Vector2.ONE, 0.0, Vector2(rect.position.x + rect.size.x * 0.42, cy - 4)))
	draw_ball(ci, 18.0, color_blue, "N", t, Transform2D.IDENTITY)
	set_frame(ci, Transform2D.IDENTITY)
