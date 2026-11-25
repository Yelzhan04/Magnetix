extends CanvasLayer
## Autoload «Loading»: экран загрузки перед каждым уровнем в оформлении его мира.
## Раньше, пока уровень собирался, на экране висел застывший кадр меню.
##  1. GameManager вызывает cover(): экран плавно закрывает всё (0.16 с) и успевает
##     нарисоваться, и только потом меняется сцена;
##  2. Game собирает уровень по шагам и двигает полосу через set_progress();
##  3. finish() убирает экран (не раньше чем через MIN_SHOW, чтобы он не мелькал).
## Пока экран виден, касания до игры не доходят.

const FADE_IN := 0.16
const FADE_OUT := 0.3
## Меньше этого экран не показывается, с (иначе на быстром ПК он мелькает). [ДОГАДКА]
const MIN_SHOW := 0.6
## Быстрый вариант для «Ещё раз»: тот же уровень, без названия мира и подсказки.
const MIN_SHOW_QUICK := 0.25

const TIPS := [
	"Тапни в любом месте экрана, и шар сменит полярность",
	"Шар тянется к стене своего цвета, а от другой отталкивается",
	"Пролети рядом с шипами и не коснись: это риск-бонус",
	"Собери монеты цепочкой без пропусков, и награда вырастет",
	"Щит спасает от одного удара, магнит сам собирает монеты",
	"Замедление времени даёт пару секунд подумать",
	"Серия без ошибок поднимает множитель очков",
	"Стена мигает перед тем, как сменить цвет: успей переключиться",
]

var _root: Control
var _art: _Art
var _active := false
var _shown_ms := 0
var _quick := false
var _tween: Tween
var _tip_i := 0


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	_art = _Art.new()
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_art)
	_tip_i = randi() % TIPS.size()
	visible = false


func is_active() -> bool:
	return _active


## Закрыть экран загрузкой. Ждать (await) — тогда сцену можно менять сразу после.
## quick = перезапуск того же уровня: короче и без подсказки.
func cover(style: TrackStyle, world_title: String, level_line: String, quick: bool = false) -> void:
	if _tween:
		_tween.kill()
	_quick = quick
	_art.setup(style, world_title, level_line, "" if quick else TIPS[_tip_i % TIPS.size()])
	_tip_i += 1
	_art.progress = 0.0
	_art.target = 0.08
	_art.label = "Загрузка"
	if not _active:
		_root.modulate.a = 0.0
	_active = true
	visible = true
	_shown_ms = Time.get_ticks_msec()
	_tween = create_tween()
	_tween.set_ignore_time_scale(true)
	_tween.tween_property(_root, "modulate:a", 1.0, FADE_IN * (1.0 - _root.modulate.a))
	await _tween.finished
	# Кадр с полностью закрытым экраном должен успеть уйти на экран
	await get_tree().process_frame
	await get_tree().process_frame


## Доля 0..1 и подпись шага («Строим трассу»…).
func set_progress(v: float, label: String = "") -> void:
	if not _active:
		return
	_art.target = maxf(_art.target, clampf(v, 0.0, 1.0))
	if label != "":
		_art.label = label


## Убрать экран: полоса доезжает до конца, потом плавное исчезновение.
func finish() -> void:
	if not _active:
		return
	_art.target = 1.0
	_art.label = "Поехали!"
	var min_ms := int((MIN_SHOW_QUICK if _quick else MIN_SHOW) * 1000.0)
	var left := float(min_ms - (Time.get_ticks_msec() - _shown_ms)) / 1000.0
	await get_tree().create_timer(maxf(0.12, left), true, false, true).timeout
	if not _active:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.set_ignore_time_scale(true)
	_tween.tween_property(_root, "modulate:a", 0.0, FADE_OUT)
	_tween.tween_callback(func() -> void:
		_active = false
		visible = false)


## Мгновенно скрыть (ошибка загрузки, выход в меню).
func hide_now() -> void:
	if _tween:
		_tween.kill()
	_active = false
	visible = false


## Рисунок экрана: небо и сетка мира, две стены с шаром, название, полоса, подсказка.
class _Art extends Control:
	var style: TrackStyle
	var world_title := ""
	var level_line := ""
	var tip := ""
	var label := ""
	var progress := 0.0
	var target := 0.0
	var _t := 0.0
	var _scroll := 0.0

	func setup(s: TrackStyle, wt: String, ll: String, tp: String) -> void:
		style = s
		world_title = wt
		level_line = ll
		tip = tp
		_t = 0.0

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_t += delta
		_scroll += delta * 260.0
		# Плавное движение полосы; пока шаг идёт, она сама чуть ползёт вперёд
		target = minf(maxf(target, progress + delta * 0.05), maxf(target, 0.97 if target < 1.0 else 1.0))
		progress = move_toward(progress, target, delta * maxf(0.6, (target - progress) * 6.0))
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		if style == null:
			return
		var sz := size
		var c := sz * 0.5
		# Небо: вертикальный градиент цветов мира и два мягких пятна дымки
		var top := style.sky_top
		var bot := style.sky_bottom
		UIKit.fill_poly_grad(ci, PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0), sz, Vector2(0, sz.y)]),
			PackedColorArray([top, top, bot, bot]))
		var g := Magnetism.glow_texture()
		var ha := Color(style.haze_a, clampf(style.haze_strength * 2.6, 0.18, 0.55))
		var hb := Color(style.haze_b, clampf(style.haze_strength * 2.2, 0.15, 0.5))
		var wob := sin(_t * 0.9) * 30.0
		ci.draw_texture_rect(g, Rect2(Vector2(-260 + wob, sz.y * 0.18) , Vector2(760, 760)), false, ha)
		ci.draw_texture_rect(g, Rect2(Vector2(sz.x - 520 - wob, sz.y * 0.5), Vector2(780, 780)), false, hb)
		# Сетка мира едет вниз, как трасса
		var grid_c := Vector2(c.x, c.y - fmod(_scroll, style.grid_cell))
		style.draw_grid(ci, grid_c, sz * 0.5 + Vector2(0, style.grid_cell))
		style.draw_dust(ci, Vector2(c.x, c.y - _scroll * 0.6), sz * 0.5, 0.35, 0.5 * style.dust_alpha, 1.6, 150.0, _t, 0.4)

		# Эмблема: синяя и красная стены, шар перелетает от одной к другой
		var ey := sz.y * 0.36
		var half_w := 150.0
		var wall_h := 300.0
		var ph := fmod(_t / 1.5, 1.0)
		var k := smoothstep(0.08, 0.42, ph) - smoothstep(0.58, 0.92, ph)   # 0 у синей, 1 у красной
		var to_red := ph >= 0.25 and ph < 0.75
		style.set_frame(ci, Transform2D(0.0, Vector2.ONE, 0.0, Vector2(c.x - half_w, ey)))
		style.draw_surface(ci, Vector2(34, wall_h), 0.0, Magnetism.Pole.BLUE, 1.0 - k, 0.0, _t)
		style.set_frame(ci, Transform2D(0.0, Vector2.ONE, 0.0, Vector2(c.x + half_w, ey)))
		style.draw_surface(ci, Vector2(34, wall_h), 0.0, Magnetism.Pole.RED, k, 0.0, _t)
		style.set_frame(ci, Transform2D.IDENTITY)
		var bx := lerpf(c.x - half_w + 48.0, c.x + half_w - 48.0, k)
		var by := ey + sin(_t * 2.2) * 10.0
		var pole: int = Magnetism.Pole.RED if to_red else Magnetism.Pole.BLUE
		var bc := style.pole_color(pole)
		# След от шара
		for i in 6:
			var kk := clampf(k + (0.05 * (i + 1)) * (-1.0 if to_red else 1.0), 0.0, 1.0)
			var tx := lerpf(c.x - half_w + 48.0, c.x + half_w - 48.0, kk)
			ci.draw_circle(Vector2(tx, by + i * 4.0), 26.0 - i * 3.5, Color(bc, 0.16 - i * 0.022), true, -1.0, true)
		if style.additive_fx:
			ci.draw_texture_rect(g, Rect2(Vector2(bx, by) - Vector2(110, 110), Vector2(220, 220)), false, Color(bc, 0.5))
		style.draw_ball(ci, 34.0, bc, Magnetism.pole_letter(pole), _t, Transform2D(0.0, Vector2(bx, by)))
		style.restore(ci)

		# Подписи
		var f := style.font(900)
		var fs := int(64 * style.font_size_scale)
		_text_c(ci, world_title.to_upper(), Vector2(c.x, sz.y * 0.56), fs, style.ui_title, f, 10)
		_text_c(ci, level_line, Vector2(c.x, sz.y * 0.56 + 70), int(32 * style.font_size_scale), Color(style.ui_text, 0.92), style.font(700), 6)

		# Полоса загрузки в цветах полюсов
		var bw := minf(sz.x - 140.0, 480.0)
		var br := Rect2(Vector2(c.x - bw * 0.5, sz.y * 0.69), Vector2(bw, 20))
		style.box(ci, br.grow(4), Color(0, 0, 0, 0.35), 14, Color(style.ui_border, 0.6), 2)
		var fw := maxf(20.0, bw * progress)
		var n := 24
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in n + 1:
			var x := br.position.x + fw * float(i) / n
			var col := style.color_red.lerp(style.color_blue, float(i) / n)
			pts.append(Vector2(x, br.position.y))
			cols.append(col)
		for i in range(n, -1, -1):
			var x := br.position.x + fw * float(i) / n
			pts.append(Vector2(x, br.end.y))
			cols.append(style.color_red.lerp(style.color_blue, float(i) / n))
		UIKit.fill_poly_grad(ci, pts, cols)
		# Блик, бегущий по заполненной части
		var sx := br.position.x + fmod(_t * 380.0, fw + 120.0) - 60.0
		if sx > br.position.x and sx < br.position.x + fw:
			ci.draw_rect(Rect2(Vector2(sx - 14, br.position.y + 3), Vector2(28, br.size.y - 6)), Color(1, 1, 1, 0.35))
		var pct := "%d%%" % int(round(progress * 100.0))
		_text_c(ci, pct, Vector2(br.position.x, br.end.y + 40), int(30 * style.font_size_scale), style.ui_text, style.font(800), 6, false)
		var lf := style.font(600)
		var lfs := int(24 * style.font_size_scale)
		var lw := lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
		_text_c(ci, label, Vector2(br.end.x - lw * 0.5, br.end.y + 40), lfs, Color(style.ui_text, 0.75), lf, 5)

		# Подсказка
		if tip != "":
			var tf := style.font(600)
			var tfs := int(27 * style.font_size_scale)
			var tw := sz.x - 120.0
			var lines := _wrap(tip, tf, tfs, tw)
			var ty := sz.y * 0.84
			var box_h := lines.size() * (tfs + 10) + 34
			style.box(ci, Rect2(Vector2(c.x - tw * 0.5 - 24, ty - 26), Vector2(tw + 48, box_h)), Color(style.ui_bg, 0.8), 22, style.ui_border, style.ui_border_width)
			for i in lines.size():
				_text_c(ci, lines[i], Vector2(c.x, ty + i * (tfs + 10) + tfs * 0.35), tfs, style.ui_text, tf, 4)

	func _text_c(ci, s: String, p: Vector2, fs: int, col: Color, f: Font, outline: int, center: bool = true) -> void:
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(p.x - w * 0.5, p.y) if center else p
		if style.ui_outline.a > 0.0 and outline > 0:
			ci.draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, style.ui_outline)
		ci.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _wrap(s: String, f: Font, fs: int, w: float) -> PackedStringArray:
		var out := PackedStringArray()
		var line := ""
		for word in s.split(" "):
			var t := word if line == "" else line + " " + word
			if f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w and line != "":
				out.append(line)
				line = word
			else:
				line = t
		if line != "":
			out.append(line)
		return out
