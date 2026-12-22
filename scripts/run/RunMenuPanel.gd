class_name RunMenuPanel
extends Control
## INFINITE RUN: экран запуска. За ним в это время идёт живой показ забега (RunGame), поэтому
## «Старт» начинает игру сразу, без новой загрузки.

signal start_pressed(weekly: bool)
signal back_pressed


## Последние забеги столбиками: видно, растёт ли результат.
class Runs extends Control:
	var list: Array = []

	func _init(l: Array) -> void:
		list = l
		custom_minimum_size = Vector2(0, 118)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var top := 1.0
		for r in list:
			top = maxf(top, float(r["m"]))
		var f := Magnetism.font(700)
		var n := SaveManager.INFINITE_LAST
		var step := size.x / n
		for i in list.size():
			var m := int(list[i]["m"])
			var h := 8.0 + 70.0 * float(m) / top
			var last := i == list.size() - 1
			var x := Loc.mx(size.x, step * i + 6.0, step - 12.0)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color("ffd34d") if float(m) >= top else (Color("36d5ff") if last else Color("36d5ff", 0.45))
			sb.corner_radius_top_left = 8
			sb.corner_radius_top_right = 8
			sb.anti_aliasing = true
			draw_style_box(sb, Rect2(x, 90.0 - h, step - 12.0, h))
			var text := str(m)
			var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
			draw_string(f, Vector2(x + (step - 12.0 - w) * 0.5, 112), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.85))


## Карточка «Испытание недели»: мир, лучший результат, медали и сколько дней осталось.
class WeekCard extends Button:
	const MEDAL_R := 17.0

	func _init(go: Callable) -> void:
		name = "Weekly"
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 116)
		for n in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.20, 0.09, 0.30, 0.92) if n != "pressed" else Color(0.28, 0.14, 0.40, 0.95)
			sb.border_color = Color("ff8a1f")
			sb.set_border_width_all(3)
			sb.set_corner_radius_all(22)
			sb.anti_aliasing = true
			add_theme_stylebox_override(n, sb)
		pressed.connect(go)

	func _draw() -> void:
		var s := WeeklyRun.state()
		var f := UIKit.st().font(900)
		var f7 := UIKit.st().font(700)
		var got := WeeklyRun.medal(int(s["best_m"]))
		var room := size.x - 230.0
		Loc.card(self, size.x, f, Vector2(24, 42), Loc.t("WEEKLY_TITLE"), room, 30, Color.WHITE)
		var world: String = TrackStyles.IDS[int(WeeklyRun.rules(int(s["week"]))["world"])]
		Loc.card(self, size.x, f7, Vector2(24, 71), Loc.t("WEEKLY_SAME", {"world": Loc.t("WORLD_" + world)}), room, 19, Color(1, 1, 1, 0.8))
		var line := Loc.t("WEEKLY_BEST", {"n": int(s["best_m"])}) if int(s["runs"]) > 0 else Loc.t("WEEKLY_NONE")
		Loc.card(self, size.x, f7, Vector2(24, 98), line + "  ·  " + Loc.t("WEEKLY_DAYS", {"n": WeeklyRun.days_left()}), room, 19, Color("ffb066"))
		for i in 3:
			var c := Vector2(Loc.mx(size.x, size.x - 190.0 + i * 60.0, MEDAL_R * 2.0) + MEDAL_R, 46)
			var col: Color = WeeklyRun.MEDAL_COLORS[i]
			draw_circle(c, MEDAL_R, col if i < got else Color(col, 0.18), true, -1.0, true)
			draw_arc(c, MEDAL_R + 3.0, 0, TAU, 28, Color(col, 1.0 if i < got else 0.5), 2.5, true)
			if i < got:
				UIKit.draw_icon(self, "check", Rect2(c - Vector2(11, 11), Vector2(22, 22)), Color(0.1, 0.05, 0.1))
			var t := Loc.num(str(WeeklyRun.MEDALS[i]))
			draw_string(f7, c + Vector2(-f7.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x * 0.5, 44), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1, 0.85))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	layout_direction = Control.LAYOUT_DIRECTION_RTL if Loc.is_rtl() else Control.LAYOUT_DIRECTION_LTR
	var shade := TextureRect.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.16, 0.34, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.01, 0.02, 0.07, 0.92), Color(0.01, 0.02, 0.07, 0.35), Color(0.01, 0.02, 0.07, 0.0),
			Color(0.01, 0.02, 0.07, 0.72), Color(0.01, 0.02, 0.07, 0.96)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_to = Vector2(0, 1)
	tex.width = 8
	tex.height = 256
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 36
	box.offset_right = -36
	box.offset_top = maxf(28, UIKit.inset() + 8)
	box.offset_bottom = -maxf(28, UIKit.inset(true) + 8)
	box.add_theme_constant_override("separation", 12)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	UIKit.top_bar(box, "", func() -> void: back_pressed.emit())
	var title := UIKit.label("INFINITE RUN", 68, 900, Color.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", preload("res://assets/fonts/RussoOne-Regular.ttf"))
	title.add_theme_color_override("font_shadow_color", Color("2160aa"))
	title.add_theme_constant_override("shadow_offset_y", 6)
	box.add_child(title)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(gap)

	var d := UIKit.label(Loc.t("RUN_DESC"), 25, 600, Color("dcebff"))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var dp := PanelContainer.new()
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.03, 0.05, 0.15, 0.82)
	dsb.set_corner_radius_all(20)
	dsb.anti_aliasing = true
	dsb.set_content_margin_all(14)
	dp.add_theme_stylebox_override("panel", dsb)
	dp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dp.add_child(d)
	box.add_child(dp)

	var rec := SaveManager.infinite()
	var best := HBoxContainer.new()
	best.add_theme_constant_override("separation", 12)
	box.add_child(best)
	_tile(best, "crown", Loc.t("RUN_BEST"), Loc.t("HUD_METERS", {"n": int(rec["best_m"])}), Color("ffd34d"), 44)
	_tile(best, "star", Loc.t("RUN_BEST_SCORE"), str(int(rec["best_score"])), Color("36d5ff"), 44)
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 12)
	box.add_child(more)
	_tile(more, "coin", Loc.t("RUN_COINS_ALL"), str(int(rec["coins"])), Color("ffc535"), 30)
	_tile(more, "speed", Loc.t("RUN_TOP_SPEED"), Loc.t("RUN_KMH", {"n": int(float(rec["max_speed"]) * 3.6)}), Color("ff8a1f"), 30)
	_tile(more, "restart", Loc.t("RUN_COUNT"), str(int(rec["runs"])), Color("b45cff"), 30)

	var last: Array = rec["last"]
	var head := UIKit.label(Loc.t("RUN_LAST") if not last.is_empty() else Loc.t("RUN_NONE"), 22, 700, Color("a5bcd8"))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(head)
	if not last.is_empty():
		box.add_child(Runs.new(last))

	box.add_child(WeekCard.new(func() -> void: start_pressed.emit(true)))
	var start := UIKit.button(Loc.t("RUN_START"), 46, true)
	start.icon = UIKit.glyph("play")
	start.add_theme_constant_override("icon_max_width", 50)
	start.custom_minimum_size = Vector2(0, 112)
	start.pressed.connect(func() -> void: start_pressed.emit(false))
	UIKit.fit_text(start, 20)
	box.add_child(start)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


func _tile(parent: Container, icon: String, name_text: String, value: String, col: Color, fs: int) -> void:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.09, 0.22, 0.88)
	sb.border_color = Color(col, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(20)
	sb.anti_aliasing = true
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = 1.0
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 6)
	v.add_child(h)
	h.add_child(UIKit.Icon.new(icon, col, 26))
	var a := UIKit.label(name_text, 20, 700, Color(1, 1, 1, 0.75))
	a.custom_minimum_size.x = 0
	h.add_child(a)
	var limit := 230.0 if fs > 36 else 128.0
	a.add_theme_font_size_override("font_size", Loc.fit(a.get_theme_font("font"), name_text, 20, limit, 11))
	var b := UIKit.label(value, fs, 900, Color.WHITE)
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_font_size_override("font_size", Loc.fit(b.get_theme_font("font"), value, fs, limit + 34.0, 14))
	v.add_child(b)


## Таблица «название — значение» (итоги забега).
static func stats(v: Container, rows: Array) -> void:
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
