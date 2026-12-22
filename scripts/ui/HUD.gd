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
## v8: «Поделиться результатом» (картинку собирает Game через ShareCard).
signal share_requested

var _top := 44.0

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
## v8: путь в бесконечном забеге и цель задания дня (под полосой прогресса).
var _dist_label: Label
var _goal_label: Label
var _dist_shown := -1
var _combo_mult_shown := 1


## Полоса прогресса.
class ProgressFill extends Control:
	var value := 0.0:
		set(v):
			value = v
			queue_redraw()
	var color := Color.WHITE
	var from_right := false   # окна на арабском: полоса растёт справа налево

	func _draw() -> void:
		if from_right:
			draw_set_transform(Vector2(size.x, 0), 0.0, Vector2(-1, 1))
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var r := Rect2(Vector2.ZERO, size)
		var st := TrackStyles.current()
		var rad := size.y * 0.5
		st.box(ci, r, Color("293e59"), rad)
		var w := size.x * clampf(value, 0.0, 1.0)
		if w > 0.0:
			st.box(ci, Rect2(0, 0, w, size.y), color, minf(w * 0.5, rad))
			ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(w - 10, -8, 20, size.y + 16), false, Color(1, 1, 1, 0.8))



## Индикатор полярности: капсула N | S, активный полюс — крупный круг с буквой.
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
		if _bump <= 0 and absf(_pos - want) < 0.001:
			return
		_pos = lerpf(_pos, want, 1.0 - exp(-delta * 22.0))
		_bump = move_toward(_bump, 0.0, delta * 4.0)
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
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
		ci.draw_style_box(sb, Rect2(0, 0, w, h))
		var knob_r := rad + 5.0   # активный полюс крупнее капсулы: виден боковым зрением
		var x := lerpf(rad, w - rad, _pos)
		ci.draw_texture_rect(Magnetism.glow_texture(), Rect2(x - knob_r * 2.2, h * 0.5 - knob_r * 2.2, knob_r * 4.4, knob_r * 4.4), false, Color(col, 0.5))
		ci.draw_circle(Vector2(x, h * 0.5), knob_r * (1.0 + 0.08 * _bump), col, true, -1.0, true)
		ci.draw_circle(Vector2(x, h * 0.5), knob_r * 0.72, col.lightened(0.6), true, -1.0, true)
		var font := Magnetism.font(900)
		for i in 2:
			var p := Magnetism.Pole.BLUE if i == 0 else Magnetism.Pole.RED
			var cx := rad if i == 0 else w - rad
			var active := absf(_pos - i) < 0.5
			var txt := Magnetism.pole_letter(p)
			var fs := 48 if active else 28
			var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var tc := Color(0.04, 0.04, 0.1) if active else Color(cn if i == 0 else cs, 0.75)
			ci.draw_string(font, Vector2(cx - ts.x * 0.5, h * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)
		if not inverted:
			return
		var small := Magnetism.font(600)
		var label := Loc.t("HUD_INVERTED")
		var lfs := Loc.fit(small, label, 15, w - rad * 4.0, 9)
		var ls := small.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs)
		ci.draw_string(small, Vector2(w * 0.5 - ls.x * 0.5, h * 0.5 + 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs,
				Color("d9b3ff"))


## Комикс-слово (поп-арт): звезда-взрыв с надписью, чёрная обводка, лёгкий наклон.
class ComicBurst extends Control:
	var text := ""
	var fill := Color("ffe14d")
	var ink := Color(0.1, 0.06, 0.16)
	var font_size := 46
	var spikes := 14

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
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
		UIKit.fill_poly(ci, pts, ink)
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(c + (p - c) * 0.9)
		UIKit.fill_poly(ci, inner, fill)
		ci.draw_polyline(outline, ink, 5.0, true)
		var pos := c + Vector2(-ts.x * 0.5, font.get_ascent(font_size) * 0.5 - 4.0)
		ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, ink)
		ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


func _ready() -> void:
	_top = maxf(36, UIKit.inset() + 12)
	add_to_group(&"hud")
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR   # игровые показатели не зеркалятся, окна — по языку
	add_child(root)
	Loc.bus.changed.connect(_on_language_changed)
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
	_plate.offset_bottom = _top + 230
	_plate.modulate.a = 0.35
	root.add_child(_plate)

	# --- Левый верх: сердца и щит
	var hearts := HBoxContainer.new()
	hearts.add_theme_constant_override("separation", 2)
	hearts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hearts)
	hearts.position = Vector2(22, _top)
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
	_level_label.offset_top = _top + 2
	_level_label.offset_bottom = _top + 40
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_level_label)
	_progress = ProgressFill.new()
	_progress.color = st.ui_accent
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_progress.offset_left = -110
	_progress.offset_right = 110
	_progress.offset_top = _top + 46
	_progress.offset_bottom = _top + 54
	root.add_child(_progress)
	# Бесконечный забег: метры крупно; рекорд или цель дня — строкой ниже
	_dist_label = UIKit.label("", 40, 900, Color.WHITE)
	_dist_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_dist_label.offset_left = -150
	_dist_label.offset_right = 150
	_dist_label.offset_top = _top + 34
	_dist_label.offset_bottom = _top + 84
	_dist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dist_label.visible = false
	root.add_child(_dist_label)
	_goal_label = UIKit.label("", 20, 800, Color("ffe14d"))
	_goal_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_goal_label.offset_left = -170
	_goal_label.offset_right = 170
	_goal_label.offset_top = _top + 58
	_goal_label.offset_bottom = _top + 86
	_goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal_label.visible = false
	root.add_child(_goal_label)

	# --- Правый верх: пауза, монеты, сферы
	_pause_btn = UIKit.button("", 22)
	_pause_btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_btn.offset_left = -22 - 82
	_pause_btn.offset_right = -22
	_pause_btn.offset_top = _top - 4
	_pause_btn.offset_bottom = _top + 78
	var pi := UIKit.Icon.new("pause", st.ui_text, 46)
	_pause_btn.add_child(pi)
	_pause_btn.pressed.connect(func() -> void: pause_requested.emit())
	root.add_child(_pause_btn)
	pi.position = Vector2(18, 18)
	_ui_rects.append(_pause_btn)

	var coins := HBoxContainer.new()
	coins.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	coins.offset_left = -260
	coins.offset_right = -22
	coins.offset_top = _top + 86
	coins.offset_bottom = _top + 120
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
	orbs.offset_top = _top + 122
	orbs.offset_bottom = _top + 152
	orbs.alignment = BoxContainer.ALIGNMENT_END
	orbs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(orbs)
	_orb_label = UIKit.label("0", 22, 800, Color("d9b3ff"))
	orbs.add_child(_orb_label)
	orbs.add_child(UIKit.Icon.new("orb", Color("b45cff"), 26))

	# --- Очки и комбо (v8: крупнее и ярче, со свечением)
	_score_label = UIKit.label("0", 46, 900, Color.WHITE)
	root.add_child(_score_label)
	_score_label.position = Vector2(22, _top + 36)
	_combo_label = UIKit.label("", 34, 900, Color("ffe14d"))
	_combo_label.pivot_offset = Vector2(0, 24)
	root.add_child(_combo_label)
	_combo_label.position = Vector2(22, _top + 92)
	_combo_bar = ProgressFill.new()
	_combo_bar.color = Color("ffe14d")
	_combo_bar.size = Vector2(180, 8)
	_combo_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_combo_bar.visible = false
	root.add_child(_combo_bar)
	_combo_bar.position = Vector2(24, _top + 140)

	# --- Активные бонусы
	_bonus_row = HBoxContainer.new()
	_bonus_row.add_theme_constant_override("separation", 8)
	_bonus_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_bonus_row)
	_bonus_row.position = Vector2(22, _top + 158)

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
	_invert_label = _side_label(Loc.t("HUD_FIELD_FLIPPED"), Color("d9b3ff"), -230)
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

	_hint = UIKit.label(Loc.t("HUD_HINT_TAP"), 26, 600)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -250
	_hint.offset_bottom = -200
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.modulate.a = 0.0
	root.add_child(_hint)
	_hint_tw = create_tween().set_loops(4)
	_hint_tw.tween_property(_hint, "modulate:a", 1.0, 0.6)
	_hint_tw.tween_property(_hint, "modulate:a", 0.55, 0.6)
	for l in [_coin_label, _orb_label, _score_label, _combo_label, _hint, _dist_label, _goal_label]:
		_ink(l)
	_glow(_score_label, Color(0.45, 0.75, 1.0, 0.55))
	_glow(_combo_label, Color(1.0, 0.85, 0.2, 0.5))
	_glow(_dist_label, Color(0.45, 0.75, 1.0, 0.5))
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


## Мягкое цветное свечение вокруг текста (тень без сдвига с широкой обводкой).
func _glow(l: Label, c: Color) -> void:
	l.add_theme_color_override("font_shadow_color", c)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.add_theme_constant_override("shadow_outline_size", 18)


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
	set_title(Loc.t("HUD_LEVEL", {"n": num, "title": title}) if title != "" else Loc.t("HUD_LEVEL_SHORT", {"n": num}))


## Бесконечный забег: вместо полосы прогресса — метры и рекорд.
func set_endless(best_m: int) -> void:
	_progress.visible = false
	_dist_label.visible = true
	_goal_label.visible = best_m > 0
	_goal_label.offset_top = _top + 86
	_goal_label.offset_bottom = _top + 112
	_goal_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_goal_label.text = Loc.t("HUD_RECORD_M", {"n": best_m})
	set_distance(0)


func set_distance(m: int) -> void:
	if m == _dist_shown:
		return
	_dist_shown = m
	_dist_label.text = Loc.t("HUD_METERS", {"n": m})


## Новый рекорд по ходу забега: строка рекорда загорается.
func endless_record() -> void:
	_goal_label.visible = true
	_goal_label.text = Loc.t("HUD_NEW_RECORD")
	_goal_label.add_theme_color_override("font_color", Color("29ffd1"))
	_goal_label.pivot_offset = Vector2(170, 13)
	_goal_label.scale = Vector2(1.4, 1.4)
	create_tween().tween_property(_goal_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)


## Задание дня: цель и её прогресс под полосой прогресса. done — цель уже выполнена.
func set_goal(text: String, done: bool = false) -> void:
	_goal_label.visible = text != ""
	if _goal_label.text == text:
		return
	_goal_label.text = text
	_goal_label.add_theme_color_override("font_color", Color("29ffd1") if done else Color("ffe14d"))


func set_title(text: String) -> void:
	_level_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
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
	_plate.modulate.a = maxf(0.68, alpha)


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
	root.move_child(_tip, -1)   # поверх окна итогов («картинка сохранена»)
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
	root.add_child(b)   # до position: вне дерева направление письма ещё не известно
	b.position = Vector2(cx, screen_at.y) - b.size * 0.5
	b.pivot_offset = b.size * 0.5
	b.rotation = randf_range(-0.18, 0.18)
	b.scale = Vector2(0.2, 0.2)
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2(1.15, 1.15), 0.1).set_trans(Tween.TRANS_BACK)
	tw.tween_property(b, "scale", Vector2.ONE, 0.08)
	tw.tween_interval(hold)
	tw.tween_property(b, "modulate:a", 0.0, 0.2)
	tw.tween_callback(b.queue_free)


## Панель «CRASH!» на 0.2 с при уроне (поп-арт): комикс-кадр во весь экран.
func crash_panel() -> void:
	var vs := get_viewport().get_visible_rect().size
	comic(Loc.t("WORD_crash"), Vector2(vs.x * 0.5, vs.y * 0.42), Color("ff2e4d"), 72, 0.12)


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
	_indicator.queue_redraw()
	_invert_label.visible = on


func set_gravity(dir: int) -> void:
	_gravity_label.visible = dir != 0
	_gravity_label.text = (Loc.t("STATUS_GRAV_LEFT") if dir < 0 else Loc.t("STATUS_GRAV_RIGHT")) if dir != 0 else ""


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
	create_tween().tween_property(_coin_icon, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_orbs(n: int) -> void:
	_orb_label.text = str(n)


func set_score(s: int) -> void:
	_score_target = s


func set_combo(count: int, mult: int) -> void:
	if count <= 1:
		_combo_label.text = ""
		_combo_bar.visible = false
		_combo_mult_shown = 1
		return
	_combo_label.text = Loc.t("HUD_COMBO", {"n": count}) + (("  x%d" % mult) if mult > 1 else "")
	# Цвет растёт с множителем: x1 светло-жёлтый → x2 жёлтый → x3 оранжевый → x5 розовый → x7+ бирюзовый
	var c := Color("fff3a8")
	if mult >= 7:
		c = Color("29ffd1")
	elif mult >= 5:
		c = Color("ff5fa2")
	elif mult >= 3:
		c = Color("ff9d3d")
	elif mult >= 2:
		c = Color("ffe14d")
	_combo_label.add_theme_color_override("font_color", c)
	_combo_label.add_theme_color_override("font_shadow_color", Color(c, 0.55))
	_combo_bar.color = c
	var punch := 1.25 if mult > _combo_mult_shown else 1.14
	_combo_mult_shown = mult
	_combo_label.scale = Vector2(punch, punch)
	create_tween().tween_property(_combo_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK)
	_combo_bar.visible = true
	_combo_t = combo_window


## Монета/предмет летит из точки мира к счётчику.
func fly_to_counter(screen_from: Vector2, kind: String) -> void:
	var c := Color("ffc535") if kind == "coin" else (Color("b45cff") if kind == "orb" else Color("6ffcff"))
	var icon := UIKit.Icon.new(kind, c, 30)
	root.add_child(icon)
	icon.position = screen_from - Vector2(15, 15)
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
	var l := UIKit.label(text, mini(size, 34), 900, c)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	# Ширина по тексту; центр не ближе 20 px к краю экрана
	var w := l.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x + 24.0
	var vw := get_viewport().get_visible_rect().size.x
	var cx := clampf(screen_at.x, w * 0.5 + 20.0, vw - w * 0.5 - 20.0)
	l.size = Vector2(w, 40)
	root.add_child(l)
	var y := screen_at.y - 30.0
	for other in get_tree().get_nodes_in_group("hud_rewards"):
		if absf(other.position.x + other.size.x * 0.5 - cx) < (other.size.x + w) * 0.5:
			if absf(other.position.y - y) < 54.0:
				y = other.position.y - 58.0
	l.position = Vector2(cx - w * 0.5, maxf(y, _top + 180))
	l.add_to_group("hud_rewards")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.pivot_offset = Vector2(w * 0.5, 20)
	l.scale = Vector2(0.6, 0.6)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", l.position.y - 74, 0.7).set_ease(Tween.EASE_OUT)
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
	tw.parallel().tween_property(_banner, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.35)


func bonus_started(kind: String, duration: float, c: Color) -> void:
	if duration <= 0.0:
		return
	if not _bonus_icons.has(kind):
		var ik := kind
		var ic := UIKit.Icon.new(ik, c, 68.0 if ik != kind else 54.0)   # у значка в оправе поля под свечение
		_bonus_row.add_child(ic)
		_bonus_icons[kind] = {"icon": ic, "dur": duration}
		ic.pivot_offset = ic.size * 0.5
		ic.scale = Vector2(0.2, 0.2)
		create_tween().tween_property(ic, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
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
	get_tree().call_group(&"gameplay_hints", &"hide")
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_overlay.layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	root.add_child(_overlay)
	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.028, 0.085, dim + 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(bg)
	var v := UIKit.center_panel(_overlay, 580, false)
	var pc := v.get_parent() as Control
	pc.pivot_offset = Vector2(290, 300)
	pc.scale = Vector2(0.91, 0.91)
	pc.modulate.a = 0.0
	var tw := pc.create_tween().set_parallel()
	tw.tween_property(pc, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pc, "modulate:a", 1.0, 0.18)
	AudioManager.play("ui_open", -6.0)
	return v


## Уход с уровня начат: кнопки экрана больше не нажимаются (без двойных переходов).
func lock_buttons() -> void:
	if _overlay and is_instance_valid(_overlay):
		_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		for b in _overlay.find_children("*", "BaseButton", true, false):
			(b as BaseButton).disabled = true
	if _pause_btn:
		_pause_btn.disabled = true


var _in_pause := false


func close_overlay() -> void:
	_in_pause = false
	if _overlay and is_instance_valid(_overlay):
		_overlay.queue_free()
		get_tree().call_group(&"gameplay_hints", &"show")
	_overlay = null


func is_overlay_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)


func _title(v: VBoxContainer, text: String, c: Color, size: int = 56) -> Label:
	var l := UIKit.label(text, size, 900, c)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(l)
	v.add_child(l)
	return l


func _btn(v: Container, text: String, sig: Signal, accent: bool = false, h: float = 86.0, icon: String = "") -> Button:
	var b := UIKit.button(text, 28 if v is HBoxContainer else 32, accent)
	if icon != "":
		b.icon = UIKit.glyph(icon)
		b.add_theme_constant_override("icon_max_width", 32 if v is HBoxContainer else 40)
	b.custom_minimum_size = Vector2(0, h)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func() -> void: sig.emit())
	v.add_child(b)
	return b


func show_pause() -> void:
	var v := _open_overlay(0.55)
	_title(v, Loc.t("PAUSE_TITLE"), UIKit.st().ui_title)
	_btn(v, Loc.t("BTN_CONTINUE"), resume_requested, true, 86, "play")
	_btn(v, Loc.t("BTN_RESTART"), restart_requested, false, 86, "restart")
	var s := UIKit.button(Loc.t("SET_TITLE"), 32)
	s.custom_minimum_size = Vector2(0, 86)
	s.pressed.connect(func() -> void: _overlay.add_child(SettingsPanel.new()))
	v.add_child(s)
	_btn(v, Loc.t("BTN_EXIT_MENU"), home_requested, false, 86, "home")
	_in_pause = true


## Язык сменили на паузе: подписи экрана и окно паузы перестраиваются, выбор языка остаётся открыт.
func _on_language_changed() -> void:
	UIKit.refont(root)
	_invert_label.text = Loc.t("HUD_FIELD_FLIPPED")
	_hint.text = Loc.t("HUD_HINT_TAP")
	_dist_shown = -1
	if is_overlay_open() and _in_pause:
		show_pause()
		SettingsPanel.show_with_language(_overlay)


func _stats(v: VBoxContainer, rows: Array) -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 24)
	g.add_theme_constant_override("v_separation", 4)
	for r in rows:
		var a := UIKit.label(str(r[0]), 24, 600, Color(UIKit.st().ui_text, 0.75))
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIKit.fit_text(a)
		g.add_child(a)
		var b := UIKit.label(str(r[1]), 26, 900)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		g.add_child(b)
	v.add_child(g)


## Новые достижения забега: плашка с иконкой и наградой, по очереди «выпрыгивают».
func _achievement_rows(v: VBoxContainer, delay: float) -> void:
	QuestsPanel.done_rows(v)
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
		var t := UIKit.label(Achievements.title(a), 24, 900, Color("ffd34d"))
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UIKit.fit_text(t)
		h.add_child(t)
		h.add_child(UIKit.label(Loc.num("+%d" % int(a.get("reward", 0))), 24, 900, Color.WHITE))
		h.add_child(UIKit.Icon.new("coin", Color("ffc535"), 30))
		v.add_child(row)
		row.modulate.a = 0.0
		var d := delay + i * 0.35
		row.create_tween().tween_property(row, "modulate:a", 1.0, 0.25).set_delay(d)
		var rtw := row.create_tween()
		rtw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		rtw.tween_interval(d)
		rtw.tween_callback(func() -> void: AudioManager.play("star", -3.0, 1.3))


## Победа: звёзды, Perfect Run, монеты и «Дальше» сразу; бонусы, цель и статистика — под «Подробнее».
func show_victory(res: Dictionary, has_next: bool) -> void:
	var v := _open_overlay(0.5)
	_title(v, Loc.t("WIN_TITLE"), Color("ffd34d"), 62)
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
			# Твин на самой звезде: закрыли экран раньше («Дальше» до того, как зажглись звёзды) —
			# твин исчезает вместе с ней (таймер дерева вызвал бы функцию с удалённой звездой)
			var stw := s.create_tween()
			stw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			stw.tween_interval(delay)
			stw.tween_callback(func() -> void:
				s.kind = "star"
				s.glow = 0.4
				s.pivot_offset = s.size * 0.5
				s.scale = Vector2(1.25, 1.25)
				s.create_tween().tween_property(s, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				s.queue_redraw()
				AudioManager.play("star", -4.0, 1.0 + i * 0.12))
	if res.get("perfect", false):
		var p := _title(v, Loc.t("WIN_PERFECT"), Color("29ffd1"), 34)
		p.modulate.a = 0.0
		p.create_tween().tween_property(p, "modulate:a", 1.0, 0.4).set_delay(1.2)
	var coins := HBoxContainer.new()
	coins.alignment = BoxContainer.ALIGNMENT_CENTER
	coins.add_child(UIKit.label(Loc.num("+%d" % (int(res.get("coins", 0)) + int(res.get("bonus_coins", 0)))), 40, 900, Color("ffd34d")))
	coins.add_child(UIKit.Icon.new("coin", Color("ffc535"), 44))
	v.add_child(coins)
	var run_coins := int(res.get("coins", 0))
	if run_coins > 0:   # кнопка есть, только когда подключена рекламная сеть
		var offer := Ads.offer_button("double_coins", Loc.t("AD_DOUBLE", {"n": run_coins}),
				func() -> void: SaveManager.earn(run_coins, "ad_double"), GameManager.run_token + "|double")
		if offer:
			v.add_child(offer)
	if res.has("daily"):
		_daily_rows(v, res)
	var from := v.get_child_count()
	_achievement_rows(v, 1.4)
	var news := v.get_children().slice(from)
	var more := _details(v)
	_skin_goal(more)
	# Бонусы победы: первое прохождение, новые звёзды, рекорд
	var bon: Dictionary = res.get("bonuses", {})
	var parts: Array[String] = []
	if bon.has("first_clear"):
		parts.append(Loc.t("WIN_FIRST_CLEAR", {"n": int(bon["first_clear"])}))
	if bon.has("stars_up"):
		parts.append(Loc.t("WIN_NEW_STARS", {"n": int(bon["stars_up"])}))
	if bon.has("record"):
		parts.append(Loc.t("WIN_NEW_RECORD", {"n": int(bon["record"])}))
	if not parts.is_empty():
		var bl := UIKit.label(" • ".join(parts), 22, 800, Color("29ffd1"))
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		more.add_child(bl)
	_stats(more, [
		[Loc.t("STAT_SCORE"), res.get("score", 0)],
		[Loc.t("STAT_RUN_COINS"), res.get("coins", 0)],
		[Loc.t("STAT_ORBS"), Loc.num("%d / %d" % [res.get("orbs", 0), res.get("crystals", 0)])],
		[Loc.t("STAT_HP_LOST"), res.get("hp_lost", 0)],
		[Loc.t("STAT_MAX_COMBO"), res.get("max_combo", 0)],
		[Loc.t("STAT_NEAR"), res.get("near_misses", 0)],
		[Loc.t("STAT_TIME"), Loc.t("HUD_SECONDS", {"n": "%.1f" % float(res.get("time", 0.0))})],
	])
	if has_next:
		_btn(v, Loc.t("BTN_NEXT_LEVEL"), next_requested, true, 100, "speed")
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_btn(h, Loc.t("BTN_AGAIN"), restart_requested, not has_next, 80, "restart")
	_share_btn(h, 80)
	_btn(h, Loc.t("BTN_MENU"), home_requested, false, 80, "home")
	_details_btn(v, more, news)


## Свёрнутая часть окна: открывается кнопкой «Подробнее».
func _details(v: VBoxContainer) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Details"
	box.add_theme_constant_override("separation", 10)
	box.visible = false
	v.add_child(box)
	return box


## news — строки достижений: если вместе с подробностями окно не влезает в экран, они уступают место.
func _details_btn(v: VBoxContainer, box: VBoxContainer, news: Array[Node]) -> void:
	var b := UIKit.button(Loc.t("BTN_DETAILS"), 24)
	b.name = "More"
	b.custom_minimum_size = Vector2(0, 66)
	UIKit.fit_text(b)
	b.pressed.connect(func() -> void:
		AudioManager.play("ui_tap", -6.0)
		b.visible = false
		box.visible = true
		box.modulate.a = 0.0
		_make_room.call_deferred(v, news)
		var tw := box.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(box, "modulate:a", 1.0, 0.2))
	v.add_child(b)


func _make_room(v: VBoxContainer, news: Array[Node]) -> void:
	await get_tree().process_frame   # высота известна после раскладки
	if is_instance_valid(v) and (v.get_parent() as Control).size.y > root.size.y - 40.0:
		for n in news:
			(n as CanvasItem).visible = false


## Как пройти препятствие, которое остановило шар: подсказка его механики.
const TIP_KEYS := {
	"spikes": "TIP_spikes", "lightning": "TIP_lightning", "laser_rush": "TIP_laser_rush", "wall_hit": "TIP_wall_hit",
	"platform_hit": "HINT_platform", "magnetic_trap": "HINT_trap", "wrong_gate": "HINT_pgate", "brick_wall": "HINT_dwall",
	"overload": "HINT_panel", "clock_trap": "HINT_clock_panel", "rhythm_gate": "HINT_mgate", "energy_gate": "HINT_gate",
}


static func tip_text(reason: String) -> String:
	var key: String = TIP_KEYS.get(reason, "HINT_" + reason)
	return Loc.t(key) if Loc.has(key) else ""


## Сколько трассы осталось: полоса пройденного и надпись.
func _left_bar(v: VBoxContainer, progress: float) -> void:
	var left := clampi(ceili((1.0 - progress) * 100.0), 1, 100)
	var bar := ProgressFill.new()
	bar.name = "LeftBar"
	bar.color = UIKit.st().ui_accent
	bar.from_right = Loc.is_rtl()
	bar.custom_minimum_size = Vector2(0, 22)
	v.add_child(bar)
	bar.create_tween().tween_property(bar, "value", 1.0 - left / 100.0, 0.6).set_delay(0.2) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var l := UIKit.label(Loc.t("LOSE_LEFT", {"n": left}), 34, 900)
	l.name = "Left"
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)


## Поражение: причина, сколько осталось, совет, статистика, «Заново», «Меню»; «Продолжить за рекламу» — только если
## рекламный модуль подключён и ролик готов.
func show_game_over(reason: String, res: Dictionary, can_revive: bool) -> void:
	var v := _open_overlay(0.6)
	_title(v, Loc.t("LOSE_TITLE"), Color("ff3b5c"), 58)
	var r := UIKit.label(reason_text(reason), 30, 700)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(r)
	_left_bar(v, float(res.get("progress", 0.0)))
	var tip_line := tip_text(reason)
	if tip_line != "":
		var row := PanelContainer.new()
		var sb := UIKit.panel_style(Color("ffd34d"), 18)
		sb.set_content_margin_all(14)
		row.add_theme_stylebox_override("panel", sb)
		var tl := UIKit.label(tip_line, 25, 700)
		tl.name = "Tip"
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(tl)
		v.add_child(row)
	if res.has("daily"):
		_daily_rows(v, res)
	_stats(v, [
		[Loc.t("STAT_SCORE"), res.get("score", 0)],
		[Loc.t("STAT_COINS_LOST"), res.get("coins", 0)],
		[Loc.t("STAT_MAX_COMBO"), res.get("max_combo", 0)],
	])
	_achievement_rows(v, 0.5)
	if can_revive:
		_btn(v, Loc.t("BTN_REVIVE_AD"), revive_requested, true)
	_btn(v, Loc.t("BTN_RESTART"), restart_requested, not can_revive, 86, "restart")
	_btn(v, Loc.t("BTN_MENU"), home_requested, false, 86, "home")


## Задание дня на экране итогов: цель (выполнена или нет), награда и серия дней.
func _daily_rows(v: VBoxContainer, res: Dictionary) -> void:
	var ok := bool(res.get("goal_ok", false))
	var goal := UIKit.label(Loc.t("GOAL_DONE_LINE" if ok else "GOAL_LINE", {"goal": str(res.get("goal_text", ""))}), 24, 800,
			Color("1fd8a8") if ok else Color(UIKit.st().ui_text, 0.85))
	goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(goal)
	var reward := int(res.get("daily_reward", 0))
	if reward > 0:
		var r := UIKit.label(Loc.t("DAILY_REWARD_STREAK", {"n": reward, "days": int(res.get("streak", 1))}),
				24, 900, Color("ffd34d"))
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(r)
		r.modulate.a = 0.0
		r.create_tween().tween_property(r, "modulate:a", 1.0, 0.3).set_delay(0.9)
	elif ok:
		var r2 := UIKit.label(Loc.t("DAILY_ALREADY"), 20, 700, Color(UIKit.st().ui_text, 0.75))
		r2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(r2)


## Причина гибели словами: препятствие сообщает короткое имя («laser»), текст — REASON_laser.
static func reason_text(reason: String) -> String:
	var key := "REASON_" + reason
	return Loc.t(key) if Loc.has(key) else Loc.t(reason)


## Бесконечный забег окончен: метры крупно, рекорд, монеты (сохраняются всегда), статистика.
func show_endless_over(reason: String, res: Dictionary) -> void:
	var v := _open_overlay(0.6)
	_title(v, Loc.t("RUN_OVER_TITLE"), Color("ff3b5c"), 52)
	var r := UIKit.label(reason_text(reason), 26, 700, Color(UIKit.st().ui_text, 0.8))
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(r)
	var m := _title(v, Loc.t("HUD_METERS", {"n": int(res.get("meters", 0))}), UIKit.st().ui_title, 84)
	m.pivot_offset = Vector2(270, 50)
	m.scale = Vector2(0.6, 0.6)
	m.create_tween().tween_property(m, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_delay(0.2)
	if bool(res.get("record", false)):
		var rec := _title(v, Loc.t("HUD_NEW_RECORD"), Color("1fd8a8"), 36)
		rec.modulate.a = 0.0
		rec.create_tween().tween_property(rec, "modulate:a", 1.0, 0.3).set_delay(0.6)
		get_tree().create_timer(0.6, true, false, true).timeout.connect(func() -> void: AudioManager.play("star", -3.0, 1.2))
	else:
		var b := UIKit.label(Loc.t("RUN_WORLD_BEST", {"n": int(res.get("best_m", 0))}), 24, 700, Color(UIKit.st().ui_text, 0.75))
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(b)
	var coins := HBoxContainer.new()
	coins.alignment = BoxContainer.ALIGNMENT_CENTER
	coins.add_child(UIKit.label(Loc.num("+%d" % (int(res.get("coins", 0)) + int(res.get("bonus_coins", 0)))), 40, 900, Color("ffd34d")))
	coins.add_child(UIKit.Icon.new("coin", Color("ffc535"), 44))
	v.add_child(coins)
	_skin_goal(v)
	_stats(v, [
		[Loc.t("STAT_SCORE"), res.get("score", 0)],
		[Loc.t("STAT_RUN_COINS"), res.get("coins", 0)],
		[Loc.t("STAT_METERS_BONUS"), res.get("bonus_coins", 0)],
		[Loc.t("STAT_MAX_COMBO"), res.get("max_combo", 0)],
		[Loc.t("STAT_NEAR"), res.get("near_misses", 0)],
		[Loc.t("STAT_TIME"), Loc.t("HUD_SECONDS", {"n": "%.1f" % float(res.get("time", 0.0))})],
	])
	_achievement_rows(v, 0.8)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_btn(h, Loc.t("BTN_AGAIN"), restart_requested, true, 86, "restart")
	_share_btn(h, 86)
	_btn(h, Loc.t("BTN_MENU"), home_requested, false, 86, "home")


## Зачем монеты: «до скина X осталось N» или «хватает на новый скин» (v8).
func _skin_goal(v: VBoxContainer) -> void:
	var g := Skins.next_goal()
	if g.is_empty():
		return
	var text := Loc.t("GOAL_SKIN_READY" if int(g["need"]) == 0 else "GOAL_SKIN_NEED", {
			"name": Skins.title(g["skin"]), "n": int(g["need"])})
	var l := UIKit.label(text, 21, 800, Color("1fd8a8") if int(g["need"]) == 0 else Color(UIKit.st().ui_text, 0.8))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)


## Кнопка «Поделиться» (значок): картинка с результатом.
func _share_btn(parent: Container, h: float) -> Button:
	var b := UIKit.button("", 24)
	b.custom_minimum_size = Vector2(h, h)
	var ic := ShareIcon.new()
	ic.color = UIKit.st().ui_text
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(ic)
	b.pressed.connect(func() -> void:
		b.disabled = true
		share_requested.emit()
		var btw := b.create_tween()
		btw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		btw.tween_interval(1.5)
		btw.tween_callback(func() -> void: b.disabled = false))
	parent.add_child(b)
	return b


## Значок «поделиться»: три точки, соединённые линиями.
class ShareIcon extends Control:
	var color := Color.WHITE

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var s := minf(size.x, size.y)
		var c := size * 0.5
		var a := c + Vector2(s * 0.17, -s * 0.2)
		var b := c + Vector2(-s * 0.19, 0)
		var d := c + Vector2(s * 0.17, s * 0.2)
		ci.draw_line(a, b, color, s * 0.05, true)
		ci.draw_line(b, d, color, s * 0.05, true)
		for p in [a, b, d]:
			ci.draw_circle(p, s * 0.085, color, true, -1.0, true)
