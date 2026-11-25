class_name GameHUD
extends CanvasLayer
## UIManager игрового экрана.
## Верх: сердца HP (+щит), номер уровня и прогресс, монеты/сферы, пауза. Ниже: очки, комбо,
## активные бонусы с таймерами. Низ: индикатор полярности. Поверх: всплывающий текст,
## баннеры событий, вспышка урона, оттенки бонусов, монеты, летящие к счётчику.
## Экраны: пауза (Продолжить / Заново / Настройки / Выход), победа, поражение.

signal resume_requested
signal restart_requested
signal next_requested
signal home_requested
signal pause_requested
signal revive_requested

const TOP := 44.0

var root := Control.new()
var _hearts: Array[UIKit.Icon] = []
var _shield_icon: UIKit.Icon
var _level_label: Label
var _progress: ProgressFill
var _coin_icon: UIKit.Icon
var _coin_label: Label
var _orb_label: Label
var _score_label: Label
var _combo_label: Label
var _combo_bar: ProgressFill
var _bonus_row: HBoxContainer
var _bonus_icons := {}
var _indicator: PolarityIndicator
var _hint: Label
var _banner: Label
var _invert_label: Label
var _gravity_label: Label
var _flash := ColorRect.new()
var _tint := ColorRect.new()
var _fade := ColorRect.new()
var _pause_btn: Button
var _overlay: Control
var _ui_rects: Array[Control] = []
var _coins_shown := 0
var _score_shown := 0.0
var _score_target := 0
var _combo_t := 0.0
var _hint_tw: Tween
## Окно комбо (мир/событие может его менять) — для полоски таймера.
var combo_window := ComboManager.WINDOW
var _plate := TextureRect.new()
var _status_text := ""
var _tip: PanelContainer
var _tip_label: Label
var _tip_tw: Tween
var _title_tw: Tween


## Полоса прогресса.
class ProgressFill extends Control:
	var value := 0.0
	var color := Color.WHITE

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var st := TrackStyles.current()
		var rad := size.y * 0.5
		draw_rect(r, Color(st.ui_text, 0.15))
		var w := size.x * clampf(value, 0.0, 1.0)
		if w > 0.0:
			draw_rect(Rect2(0, 0, w, size.y), color)
			draw_texture_rect(Magnetism.glow_texture(), Rect2(w - 10, -8, 20, size.y + 16), false, Color(1, 1, 1, 0.8))
		rad = rad


## Индикатор полярности: капсула N | S с плавно скользящим «ползунком».
class PolarityIndicator extends Control:
	var pole: int = Magnetism.Pole.BLUE
	var inverted := false
	var _pos := 0.0
	var _bump := 0.0

	func set_pole(p: int, instant: bool = false) -> void:
		pole = p
		_bump = 1.0
		if instant:
			_pos = 0.0 if p == Magnetism.Pole.BLUE else 1.0

	func _process(delta: float) -> void:
		var want := 0.0 if pole == Magnetism.Pole.BLUE else 1.0
		_pos = lerpf(_pos, want, 1.0 - exp(-delta * 18.0))
		_bump = move_toward(_bump, 0.0, delta * 4.0)
		queue_redraw()

	func _draw() -> void:
		var h := size.y
		var w := size.x
		var rad := h * 0.5
		var cn := Stage3D.current.theme.c_n if Stage3D.current else Magnetism.pole_color(Magnetism.Pole.BLUE)
		var cs := Stage3D.current.theme.c_s if Stage3D.current else Magnetism.pole_color(Magnetism.Pole.RED)
		var col := cn.lerp(cs, _pos)
		var st := TrackStyles.current()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(st.ui_bg, maxf(st.ui_bg.a, 0.85))
		sb.set_corner_radius_all(int(rad))
		sb.border_color = Color("b45cff") if inverted else (st.ui_border if st.ui_border_width > 2 else Color(col, 0.55))
		sb.set_border_width_all(maxi(2, st.ui_border_width) + (2 if inverted else 0))
		sb.shadow_color = Color(col, 0.35)
		sb.shadow_size = int(10 + 10 * _bump)
		draw_style_box(sb, Rect2(0, 0, w, h))
		var knob_r := rad - 6.0
		var x := lerpf(rad, w - rad, _pos)
		draw_texture_rect(Magnetism.glow_texture(), Rect2(x - knob_r * 2.2, h * 0.5 - knob_r * 2.2, knob_r * 4.4, knob_r * 4.4), false, Color(col, 0.5))
		draw_circle(Vector2(x, h * 0.5), knob_r * (1.0 + 0.08 * _bump), col)
		draw_circle(Vector2(x, h * 0.5), knob_r * 0.55, col.lightened(0.6))
		var font := Magnetism.font(900)
		for i in 2:
			var p := Magnetism.Pole.BLUE if i == 0 else Magnetism.Pole.RED
			var cx := rad if i == 0 else w - rad
			var active := absf(_pos - i) < 0.5
			var txt := Magnetism.pole_letter(p)
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30)
			var tc := Color(0.04, 0.04, 0.1) if active else Color(cn if i == 0 else cs, 0.75)
			draw_string(font, Vector2(cx - ts.x * 0.5, h * 0.5 + 11), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, tc)
		var small := Magnetism.font(600)
		var label := "ИНВЕРСИЯ" if inverted else "ПОЛЯРНОСТЬ"
		var ls := small.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		draw_string(small, Vector2(w * 0.5 - ls.x * 0.5, h * 0.5 + 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
				Color("d9b3ff") if inverted else Color(st.ui_text, 0.45))


## Комикс-слово (поп-арт): звезда-взрыв с надписью, чёрная обводка, лёгкий наклон.
class ComicBurst extends Control:
	var text := "BOOM!"
	var fill := Color("ffe14d")
	var ink := Color(0.1, 0.06, 0.16)
	var font_size := 46
	var spikes := 14

	func _draw() -> void:
		var font := Magnetism.font(900)
		var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var rx := ts.x * 0.5 + 34.0
		var ry := ts.y * 0.5 + 30.0
		var c := size * 0.5
		var pts := PackedVector2Array()
		for i in spikes * 2:
			var a := TAU * i / (spikes * 2.0)
			var k := 1.0 if i % 2 == 0 else 0.72 + 0.08 * sin(i * 2.3)
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry) * k)
		var outline := pts.duplicate()
		outline.append(pts[0])
		draw_colored_polygon(pts, ink)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.9)
		draw_colored_polygon(inner, fill)
		draw_polyline(outline, ink, 5.0, true)
		var pos := c + Vector2(-ts.x * 0.5, font.get_ascent(font_size) * 0.5 - 4.0)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, ink)
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


func _ready() -> void:
	add_to_group(&"hud")
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var st := UIKit.st()

	_tint.color = Color(0, 0, 0, 0)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(_tint)

	# Затемнение под верхним HUD: на светлых трассах (поп-арт, фабрика) текст не теряется
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.02, 0.06, 1.0))
	g.set_color(1, Color(0.02, 0.02, 0.06, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 8
	gt.height = 64
	_plate.texture = gt
	_plate.stretch_mode = TextureRect.STRETCH_SCALE
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_plate.offset_bottom = 250
	_plate.modulate.a = 0.35
	root.add_child(_plate)

	# --- Левый верх: сердца и щит
	var hearts := HBoxContainer.new()
	hearts.position = Vector2(22, TOP)
	hearts.add_theme_constant_override("separation", 2)
	hearts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hearts)
	for i in 3:
		var h := UIKit.Icon.new("heart", Color("ff3b5c"), 34)
		hearts.add_child(h)
		_hearts.append(h)
	_shield_icon = UIKit.Icon.new("shield", Color("5ad7ff"), 34)
	_shield_icon.visible = false
	hearts.add_child(_shield_icon)

	# --- Центр верх: уровень и прогресс
	_level_label = UIKit.label("", 26, 800)
	_level_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_level_label.offset_left = -170
	_level_label.offset_right = 170
	_level_label.offset_top = TOP + 2
	_level_label.offset_bottom = TOP + 40
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_level_label)
	_progress = ProgressFill.new()
	_progress.color = st.ui_accent
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_progress.offset_left = -110
	_progress.offset_right = 110
	_progress.offset_top = TOP + 46
	_progress.offset_bottom = TOP + 54
	root.add_child(_progress)

	# --- Правый верх: пауза, монеты, сферы
	_pause_btn = UIKit.button("", 22)
	_pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_btn.offset_left = -22 - 66
	_pause_btn.offset_right = -22
	_pause_btn.offset_top = TOP - 4
	_pause_btn.offset_bottom = TOP + 62
	var pi := UIKit.Icon.new("pause", st.ui_text, 66)
	_pause_btn.add_child(pi)
	_pause_btn.pressed.connect(func() -> void: pause_requested.emit())
	root.add_child(_pause_btn)
	_ui_rects.append(_pause_btn)

	var coins := HBoxContainer.new()
	coins.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	coins.offset_left = -260
	coins.offset_right = -22
	coins.offset_top = TOP + 68
	coins.offset_bottom = TOP + 102
	coins.alignment = BoxContainer.ALIGNMENT_END
	coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(coins)
	_coin_label = UIKit.label("0", 26, 900, Color("ffd34d"))
	coins.add_child(_coin_label)
	_coin_icon = UIKit.Icon.new("coin", Color("ffc535"), 30)
	coins.add_child(_coin_icon)
	var orbs := HBoxContainer.new()
	orbs.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	orbs.offset_left = -260
	orbs.offset_right = -22
	orbs.offset_top = TOP + 104
	orbs.offset_bottom = TOP + 134
	orbs.alignment = BoxContainer.ALIGNMENT_END
	orbs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(orbs)
	_orb_label = UIKit.label("0", 22, 800, Color("d9b3ff"))
	orbs.add_child(_orb_label)
	orbs.add_child(UIKit.Icon.new("orb", Color("b45cff"), 26))

	# --- Очки и комбо
	_score_label = UIKit.label("0", 28, 900)
	_score_label.position = Vector2(24, TOP + 44)
	root.add_child(_score_label)
	_combo_label = UIKit.label("", 24, 900, Color("ffe14d"))
	_combo_label.position = Vector2(24, TOP + 80)
	_combo_label.pivot_offset = Vector2(0, 20)
	root.add_child(_combo_label)
	_combo_bar = ProgressFill.new()
	_combo_bar.color = Color("ffe14d")
	_combo_bar.position = Vector2(26, TOP + 114)
	_combo_bar.size = Vector2(120, 6)
	_combo_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_bar.visible = false
	root.add_child(_combo_bar)

	# --- Активные бонусы
	_bonus_row = HBoxContainer.new()
	_bonus_row.position = Vector2(22, TOP + 128)
	_bonus_row.add_theme_constant_override("separation", 8)
	_bonus_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bonus_row)

	# --- Баннеры и подсказки
	_banner = UIKit.label("", 46, 900, Color.WHITE)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -360
	_banner.offset_right = 360
	_banner.offset_top = 300
	_banner.offset_bottom = 370
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	_invert_label = _side_label("ПОЛЕ ПЕРЕВЁРНУТО", Color("d9b3ff"), -230)
	_gravity_label = _side_label("", Color("29ffd1"), -280)

	# Подсказка мира при первой встрече с механикой: плашка над индикатором полярности
	_tip = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.06, 0.82)
	sb.set_corner_radius_all(18)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.5)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	_tip.add_theme_stylebox_override("panel", sb)
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_label = UIKit.label("", 22, 700, Color.WHITE)
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.custom_minimum_size = Vector2(520, 0)
	_tip.add_child(_tip_label)
	_tip.modulate.a = 0.0
	root.add_child(_tip)

	_hint = UIKit.label("Нажми, чтобы сменить полярность", 26, 600)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -250
	_hint.offset_bottom = -200
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0
	root.add_child(_hint)
	_hint_tw = create_tween().set_loops(4)
	_hint_tw.tween_property(_hint, "modulate:a", 1.0, 0.6)
	_hint_tw.tween_property(_hint, "modulate:a", 0.55, 0.6)
	for l in [_coin_label, _orb_label, _score_label, _combo_label, _hint]:
		_ink(l)
	_ink(_level_label, 5)

	_indicator = PolarityIndicator.new()
	_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_indicator.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_indicator.offset_left = -150
	_indicator.offset_right = 150
	_indicator.offset_top = -150
	_indicator.offset_bottom = -78
	root.add_child(_indicator)

	for r in [_flash, _fade]:
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(r)
	_flash.color = Color(1, 0.1, 0.1, 1)
	_flash.modulate.a = 0.0
	_fade.color = Color(0.01, 0.015, 0.04, 1)
	_fade.modulate.a = 1.0
	create_tween().tween_property(_fade, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_OUT)


## Тёмная обводка текста HUD — читается на любом фоне (в т.ч. на жёлтом поп-арте).
func _ink(l: Label, px: int = 8) -> void:
	l.add_theme_constant_override("outline_size", px)
	l.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.07, 0.8))


func _side_label(text: String, c: Color, y: float) -> Label:
	var l := UIKit.label(text, 24, 800, c)
	_ink(l)
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = y
	l.offset_bottom = y + 34
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.visible = false
	root.add_child(l)
	return l


## Касание по кнопке HUD не должно переключать полярность.
func blocks_point(p: Vector2) -> bool:
	if _overlay and is_instance_valid(_overlay):
		return true
	for c in _ui_rects:
		if c.is_visible_in_tree() and c.get_global_rect().grow(8.0).has_point(p):
			return true
	return false


# --- Обновления ---------------------------------------------------------------------

func set_level(num: int, title: String) -> void:
	var text := "УРОВЕНЬ %d · %s" % [num, title] if title != "" else "УРОВЕНЬ %d" % num
	_level_label.text = text
	# Длинное название — уменьшаем шрифт, чтобы не залезть на кнопку паузы
	var font := _level_label.get_theme_font("font")
	var fs := 26
	while fs > 16 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * UIKit.st().font_size_scale)).x > 330.0:
		fs -= 1
	_level_label.add_theme_font_size_override("font_size", int(fs * UIKit.st().font_size_scale))
	_level_label.clip_text = true
	# Название — только 2 с на старте, потом остаётся одна полоса прогресса
	_level_label.modulate.a = 1.0
	if _title_tw and _title_tw.is_valid():
		_title_tw.kill()
	_title_tw = create_tween()
	_title_tw.tween_interval(2.0)
	_title_tw.tween_property(_level_label, "modulate:a", 0.0, 0.4)


## Затемнение под верхним HUD (0..1) — у каждого мира своё (WorldConfig.hud_plate).
func set_plate(alpha: float) -> void:
	_plate.modulate.a = alpha


## Строка состояния над индикатором: зона гравитации, конвейер, время, объявления событий.
func set_status(text: String, c: Color = Color("29ffd1")) -> void:
	if text == _status_text:
		return
	_status_text = text
	_gravity_label.visible = text != ""
	_gravity_label.text = text
	_gravity_label.add_theme_color_override("font_color", c)


## Подсказка мира (первая встреча с механикой).
func tip(text: String, c: Color) -> void:
	_tip_label.text = text
	(_tip.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(c, 0.85)
	_tip.reset_size()
	var vs := get_viewport().get_visible_rect().size
	_tip.position = Vector2((vs.x - _tip.size.x) * 0.5, vs.y - 380.0)
	if _tip_tw and _tip_tw.is_valid():
		_tip_tw.kill()
	_tip.modulate.a = 0.0
	_tip_tw = create_tween()
	_tip_tw.tween_property(_tip, "modulate:a", 1.0, 0.2)
	_tip_tw.tween_interval(2.6)
	_tip_tw.tween_property(_tip, "modulate:a", 0.0, 0.4)


## Комикс-слово в точке экрана (поп-арт).
func comic(text: String, screen_at: Vector2, fill: Color = Color("ffe14d"), size: int = 44, hold: float = 0.35) -> void:
	var b := ComicBurst.new()
	b.text = text
	b.fill = fill
	b.font_size = size
	var font := Magnetism.font(900)
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	b.size = Vector2(ts.x + 90.0, ts.y + 80.0)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vw := get_viewport().get_visible_rect().size.x
	var cx := clampf(screen_at.x, b.size.x * 0.5 + 8.0, vw - b.size.x * 0.5 - 8.0)
	b.position = Vector2(cx, screen_at.y) - b.size * 0.5
	b.pivot_offset = b.size * 0.5
	b.rotation = randf_range(-0.18, 0.18)
	b.scale = Vector2(0.2, 0.2)
	root.add_child(b)
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(1.15, 1.15), 0.1).set_trans(Tween.TRANS_BACK)
	tw.tween_property(b, "scale", Vector2.ONE, 0.08)
	tw.tween_interval(hold)
	tw.tween_property(b, "modulate:a", 0.0, 0.2)
	tw.tween_callback(b.queue_free)


## Панель «CRASH!» на 0.2 с при уроне (поп-арт): комикс-кадр во весь экран.
func crash_panel() -> void:
	var vs := get_viewport().get_visible_rect().size
	comic("CRASH!", Vector2(vs.x * 0.5, vs.y * 0.42), Color("ff2e4d"), 72, 0.12)


## Растровая вспышка комикса (x7 / x10 в поп-арте).
func halftone_flash(c: Color) -> void:
	_flash.color = c
	_flash.modulate.a = 0.28
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.35)


func set_progress(v: float) -> void:
	_progress.value = v
	_progress.queue_redraw()


func set_pole(p: int, instant: bool = false) -> void:
	_indicator.set_pole(p, instant)


func set_inverted(on: bool) -> void:
	_indicator.inverted = on
	_invert_label.visible = on


func set_gravity(dir: int) -> void:
	_gravity_label.visible = dir != 0
	_gravity_label.text = ("<< ГРАВИТАЦИЯ ВЛЕВО" if dir < 0 else "ГРАВИТАЦИЯ ВПРАВО >>") if dir != 0 else ""


func hide_hint() -> void:
	if _hint_tw and _hint_tw.is_valid():
		_hint_tw.kill()
	if _hint.modulate.a > 0.0:
		create_tween().tween_property(_hint, "modulate:a", 0.0, 0.25)


func set_hp(hp: int, max_hp: int, animate: bool = true) -> void:
	for i in _hearts.size():
		var h := _hearts[i]
		h.visible = i < max_hp
		var full := i < hp
		if not full and h.kind == "heart" and animate:
			_shatter_heart(h)
		h.kind = "heart" if full else "heart_empty"
		h.queue_redraw()
	if animate and hp < max_hp:
		AudioManager.play("heart_break", -6.0)


func heal_fx(hp: int) -> void:
	if hp - 1 < _hearts.size() and hp >= 1:
		var h := _hearts[hp - 1]
		h.pivot_offset = h.size * 0.5
		h.scale = Vector2(1.6, 1.6)
		create_tween().tween_property(h, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK)


func _shatter_heart(h: Control) -> void:
	# Осколки сердца разлетаются
	var c := h.get_global_rect().get_center()
	for i in 6:
		var piece := UIKit.Icon.new("heart", Color("ff3b5c"), 16)
		piece.position = c - Vector2(8, 8)
		root.add_child(piece)
		var dir := Vector2.from_angle(TAU * i / 6.0 + randf() * 0.5)
		var tw := piece.create_tween().set_parallel()
		tw.tween_property(piece, "position", piece.position + dir * randf_range(40, 80) + Vector2(0, 40), 0.55).set_ease(Tween.EASE_OUT)
		tw.tween_property(piece, "modulate:a", 0.0, 0.55)
		tw.tween_property(piece, "rotation", randf_range(-3, 3), 0.55)
		tw.chain().tween_callback(piece.queue_free)
	h.pivot_offset = h.size * 0.5
	h.scale = Vector2(1.3, 1.3)
	create_tween().tween_property(h, "scale", Vector2.ONE, 0.3)


func set_shield(on: bool) -> void:
	_shield_icon.visible = on
	if on:
		_shield_icon.pivot_offset = _shield_icon.size * 0.5
		_shield_icon.scale = Vector2(1.6, 1.6)
		create_tween().tween_property(_shield_icon, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)


func damage_flash() -> void:
	_flash.color = Color(1, 0.08, 0.08, 1)
	_flash.modulate.a = 0.45
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.45)


func white_flash(a: float = 0.5) -> void:
	_flash.color = Color(1, 1, 1, 1)
	_flash.modulate.a = a
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.4)


## Оттенок экрана (замедление — синий, фаза — фиолетовый). a = 0 — выключить.
func set_tint(c: Color) -> void:
	create_tween().tween_property(_tint, "color", c, 0.3)


func set_coins(n: int) -> void:
	_coins_shown = n
	_coin_label.text = str(n)


func bump_coins(n: int) -> void:
	set_coins(n)
	_coin_icon.pivot_offset = _coin_icon.size * 0.5
	_coin_icon.scale = Vector2(1.35, 1.35)
	create_tween().tween_property(_coin_icon, "scale", Vector2.ONE, 0.15)


func set_orbs(n: int) -> void:
	_orb_label.text = str(n)


func set_score(s: int) -> void:
	_score_target = s


func set_combo(count: int, mult: int) -> void:
	if count <= 1:
		_combo_label.text = ""
		_combo_bar.visible = false
		return
	_combo_label.text = "КОМБО %d%s" % [count, ("  x%d" % mult) if mult > 1 else ""]
	_combo_label.scale = Vector2(1.18, 1.18)
	create_tween().tween_property(_combo_label, "scale", Vector2.ONE, 0.12)
	_combo_bar.visible = true
	_combo_t = combo_window


## Монета/предмет летит из точки мира к счётчику.
func fly_to_counter(screen_from: Vector2, kind: String) -> void:
	var c := Color("ffc535") if kind == "coin" else (Color("b45cff") if kind == "orb" else Color("6ffcff"))
	var icon := UIKit.Icon.new(kind, c, 30)
	icon.position = screen_from - Vector2(15, 15)
	root.add_child(icon)
	var target := (_coin_icon.get_global_rect().get_center() if kind == "coin" else _orb_label.get_global_rect().get_center()) - Vector2(15, 15)
	var mid := icon.position.lerp(target, 0.5) + Vector2(randf_range(-60, 60), 40)
	var tw := icon.create_tween()
	tw.tween_method(func(k: float) -> void:
		var a := icon.position.lerp(mid, k)
		icon.position = a.lerp(mid.lerp(target, k), k)
		icon.scale = Vector2.ONE * lerpf(1.2, 0.7, k), 0.0, 1.0, 0.45).set_ease(Tween.EASE_IN)
	tw.tween_callback(icon.queue_free)


## Всплывающий текст в точке экрана.
func popup(text: String, c: Color, screen_at: Vector2, size: int = 30) -> void:
	var l := UIKit.label(text, size, 900, c)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	# Ширина по тексту; центр не ближе 20 px к краю экрана
	var w := l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x + 24.0
	var vw := get_viewport().get_visible_rect().size.x
	var cx := clampf(screen_at.x, w * 0.5 + 20.0, vw - w * 0.5 - 20.0)
	l.size = Vector2(w, 40)
	l.position = Vector2(cx - w * 0.5, screen_at.y - 30.0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.pivot_offset = Vector2(w * 0.5, 20)
	root.add_child(l)
	l.scale = Vector2(0.6, 0.6)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.1, 1.1), 0.12).set_trans(Tween.TRANS_BACK)
	tw.parallel().tween_property(l, "position:y", l.position.y - 90, 0.9).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.3)
	tw.tween_callback(l.queue_free)


## Большой баннер (события, Perfect Run).
func banner(text: String, c: Color, hold: float = 1.3) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", c)
	# Длинный заголовок («ГРАВИТАЦИОННЫЙ КОЛЛАПС») уменьшаем, чтобы влез в экран с полями
	var font := _banner.get_theme_font("font")
	var fs := 46
	while fs > 22 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * UIKit.st().font_size_scale)).x > 640.0:
		fs -= 2
	_banner.add_theme_font_size_override("font_size", int(fs * UIKit.st().font_size_scale))
	_banner.pivot_offset = Vector2(360, 35)
	_banner.scale = Vector2(0.5, 0.5)
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(_banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(hold)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.35)


func bonus_started(kind: String, duration: float, c: Color) -> void:
	if duration <= 0.0:
		return
	if not _bonus_icons.has(kind):
		var ic := UIKit.Icon.new(kind, c, 54)
		_bonus_row.add_child(ic)
		_bonus_icons[kind] = {"icon": ic, "dur": duration}
		ic.pivot_offset = ic.size * 0.5
		ic.scale = Vector2(0.2, 0.2)
		create_tween().tween_property(ic, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	else:
		_bonus_icons[kind]["dur"] = duration


func bonus_ended(kind: String) -> void:
	if _bonus_icons.has(kind):
		var ic: Control = _bonus_icons[kind]["icon"]
		_bonus_icons.erase(kind)
		var tw := ic.create_tween()
		tw.tween_property(ic, "scale", Vector2(0.1, 0.1), 0.15)
		tw.tween_callback(ic.queue_free)


func update_bonus_timers(pm: PowerUpManager) -> void:
	for k in _bonus_icons:
		var e: Dictionary = _bonus_icons[k]
		var ic: UIKit.Icon = e["icon"]
		ic.fill = clampf(pm.time_left(k) / float(e["dur"]), 0.0, 1.0)
		ic.glow = 0.25 if ic.fill > 0.25 else (0.5 if fmod(Time.get_ticks_msec() / 1000.0, 0.3) < 0.15 else 0.0)
		ic.queue_redraw()


func _process(delta: float) -> void:
	# Прозрачные полноэкранные слои не рисуем совсем (на экране 2x каждый — лишний миллион пикселей)
	_flash.visible = _flash.modulate.a > 0.003
	_fade.visible = _fade.modulate.a > 0.003
	_tint.visible = _tint.color.a > 0.003
	if _score_shown < _score_target:
		_score_shown = minf(float(_score_target), _score_shown + maxf(delta * 600.0, (_score_target - _score_shown) * delta * 8.0))
		_score_label.text = str(int(_score_shown))
	if _combo_bar.visible:
		_combo_t = maxf(0.0, _combo_t - delta)
		_combo_bar.value = _combo_t / combo_window
		_combo_bar.queue_redraw()


func fade_out(duration: float = 0.25) -> Tween:
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, duration)
	return tw


# --- Экраны --------------------------------------------------------------------------

func _open_overlay(dim: float = 0.6) -> VBoxContainer:
	close_overlay()
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, dim)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(bg)
	var v := UIKit.center_panel(_overlay, 580)
	var pc := v.get_parent() as Control
	pc.pivot_offset = Vector2(290, 300)
	pc.scale = Vector2(0.85, 0.85)
	pc.modulate.a = 0.0
	var tw := pc.create_tween().set_parallel()
	tw.tween_property(pc, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	tw.tween_property(pc, "modulate:a", 1.0, 0.18)
	AudioManager.play("ui_open", -6.0)
	return v


func close_overlay() -> void:
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null


func is_overlay_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)


func _title(v: VBoxContainer, text: String, c: Color, size: int = 56) -> Label:
	var l := UIKit.label(text, size, 900, c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	return l


func _btn(v: Container, text: String, sig: Signal, accent: bool = false, h: float = 86.0) -> Button:
	var b := UIKit.button(text, 32, accent)
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: sig.emit())
	v.add_child(b)
	return b


func show_pause() -> void:
	var v := _open_overlay(0.55)
	_title(v, "ПАУЗА", UIKit.st().ui_title)
	_btn(v, "ПРОДОЛЖИТЬ", resume_requested, true)
	_btn(v, "ЗАНОВО", restart_requested)
	var s := UIKit.button("НАСТРОЙКИ", 32)
	s.custom_minimum_size = Vector2(0, 86)
	s.pressed.connect(func() -> void: _overlay.add_child(SettingsPanel.new()))
	v.add_child(s)
	_btn(v, "ВЫЙТИ В МЕНЮ", home_requested)


func _stats(v: VBoxContainer, rows: Array) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 4)
	for r in rows:
		var a := UIKit.label(str(r[0]), 24, 600, Color(UIKit.st().ui_text, 0.75))
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(a)
		var b := UIKit.label(str(r[1]), 26, 900)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(b)
	v.add_child(g)


## Новые достижения забега: плашка с иконкой и наградой, по очереди «выпрыгивают».
func _achievement_rows(v: VBoxContainer, delay: float) -> void:
	var list := SaveManager.take_new_achievements()
	for i in list.size():
		var a: Dictionary = list[i]
		var row := PanelContainer.new()
		var sb := UIKit.panel_style(Color("ffd34d"), 18)
		sb.bg_color = Color(0.1, 0.08, 0.02, 0.9)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		row.add_theme_stylebox_override("panel", sb)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		row.add_child(h)
		h.add_child(UIKit.Icon.new(str(a.get("icon", "star")), Color("ffd34d"), 40))
		var t := UIKit.label("%s" % a.get("title", ""), 24, 900, Color("ffd34d"))
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		h.add_child(UIKit.label("+%d" % int(a.get("reward", 0)), 24, 900, Color.WHITE))
		h.add_child(UIKit.Icon.new("coin", Color("ffc535"), 30))
		v.add_child(row)
		row.modulate.a = 0.0
		var d := delay + i * 0.35
		row.create_tween().tween_property(row, "modulate:a", 1.0, 0.25).set_delay(d)
		get_tree().create_timer(d, true, false, true).timeout.connect(func() -> void: AudioManager.play("star", -3.0, 1.3))


## Победа: звёзды, Perfect Run, монеты, бонусы, достижения, статистика, «Дальше» / «Ещё раз» / «Меню».
func show_victory(res: Dictionary, has_next: bool) -> void:
	var v := _open_overlay(0.5)
	_title(v, "ПОБЕДА!", Color("ffd34d"), 62)
	var stars := HBoxContainer.new()
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	stars.add_theme_constant_override("separation", 10)
	v.add_child(stars)
	var n := int(res.get("stars", 1))
	for i in 3:
		var s := UIKit.Icon.new("star_empty", Color("ffd34d"), 84)
		stars.add_child(s)
		if i < n:
			var delay := 0.35 + i * 0.28
			get_tree().create_timer(delay, true, false, true).timeout.connect(func() -> void:
				s.kind = "star"
				s.glow = 0.4
				s.pivot_offset = s.size * 0.5
				s.scale = Vector2(1.8, 1.8)
				s.create_tween().tween_property(s, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)
				s.queue_redraw()
				AudioManager.play("star", -4.0, 1.0 + i * 0.12))
	if res.get("perfect", false):
		var p := _title(v, "PERFECT RUN", Color("29ffd1"), 34)
		p.modulate.a = 0.0
		p.create_tween().tween_property(p, "modulate:a", 1.0, 0.4).set_delay(1.2)
	var coins := HBoxContainer.new()
	coins.alignment = BoxContainer.ALIGNMENT_CENTER
	coins.add_child(UIKit.label("+%d" % (int(res.get("coins", 0)) + int(res.get("bonus_coins", 0))), 40, 900, Color("ffd34d")))
	coins.add_child(UIKit.Icon.new("coin", Color("ffc535"), 44))
	v.add_child(coins)
	# Бонусы победы: первое прохождение, новые звёзды, рекорд
	var bon: Dictionary = res.get("bonuses", {})
	var parts: Array[String] = []
	if bon.has("first_clear"):
		parts.append("первое прохождение +%d" % int(bon["first_clear"]))
	if bon.has("stars_up"):
		parts.append("новые звёзды +%d" % int(bon["stars_up"]))
	if bon.has("record"):
		parts.append("новый рекорд +%d" % int(bon["record"]))
	if not parts.is_empty():
		var bl := UIKit.label(" • ".join(parts), 22, 800, Color("29ffd1"))
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(bl)
		bl.modulate.a = 0.0
		bl.create_tween().tween_property(bl, "modulate:a", 1.0, 0.3).set_delay(1.0)
	_stats(v, [
		["Очки", res.get("score", 0)],
		["Монеты за забег", res.get("coins", 0)],
		["Энергосферы / кристаллы", "%d / %d" % [res.get("orbs", 0), res.get("crystals", 0)]],
		["Потеряно HP", res.get("hp_lost", 0)],
		["Макс. комбо", res.get("max_combo", 0)],
		["Near Miss", res.get("near_misses", 0)],
		["Время", "%.1f с" % float(res.get("time", 0.0))],
	])
	_achievement_rows(v, 1.4)
	if has_next:
		_btn(v, "СЛЕДУЮЩИЙ УРОВЕНЬ", next_requested, true)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_btn(h, "ЕЩЁ РАЗ", restart_requested, not has_next, 80)
	_btn(h, "МЕНЮ", home_requested, false, 80)


## Поражение: причина, статистика, «Заново», «Меню»; «Продолжить за рекламу» — только если
## рекламный модуль подключён и ролик готов.
func show_game_over(reason: String, res: Dictionary, can_revive: bool) -> void:
	var v := _open_overlay(0.6)
	_title(v, "ПОРАЖЕНИЕ", Color("ff3b5c"), 58)
	var r := UIKit.label(reason, 30, 700)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(r)
	_stats(v, [
		["Пройдено", "%d%%" % roundi(float(res.get("progress", 0.0)) * 100.0)],
		["Очки", res.get("score", 0)],
		["Монеты (не сохранены)", res.get("coins", 0)],
		["Макс. комбо", res.get("max_combo", 0)],
	])
	_achievement_rows(v, 0.5)
	if can_revive:
		_btn(v, "ПРОДОЛЖИТЬ ЗА РЕКЛАМУ", revive_requested, true)
	_btn(v, "ЗАНОВО", restart_requested, not can_revive)
	_btn(v, "МЕНЮ", home_requested)
