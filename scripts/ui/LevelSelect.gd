extends Control
## Выбор уровня выбранной трассы (у каждой из пяти трасс свои уровни).
## Карточка: номер, название, звёзды, лучший счёт. Следующий уровень открывается после
## прохождения предыдущего. Внизу — переход к скинам.

var style: TrackStyle
var _fade: ColorRect
var _drag: UIKit.DragScroll


## Карточка уровня.
class LevelCard extends Button:
	const KIND := ["Знакомство", "Новая механика", "Механика и препятствия", "Сложные сочетания", "Испытание"]

	## Подпись уровня по номеру (12 уровней в мире): 1 — знакомство, 2–3 — новые механики,
	## 4–6 — механики с препятствиями, 7–9 — сложные сочетания, 10–12 — испытания.
	static func _kind(n: int) -> String:
		if n <= 1:
			return KIND[0]
		if n <= 3:
			return KIND[1]
		if n <= 6:
			return KIND[2]
		if n <= 9:
			return KIND[3]
		return KIND[4]
	var num := 1
	var title := ""
	var stars := 0
	var best := 0
	var locked := false
	var st: TrackStyle

	func _init(s: TrackStyle, n: int, t: String, stars_got: int, best_score: int, is_locked: bool) -> void:
		st = s
		num = n
		title = t
		stars = stars_got
		best = best_score
		locked = is_locked
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 128)
		disabled = locked
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().tween_property(self, "scale", Vector2(0.97, 0.97), 0.07))
		button_up.connect(func() -> void:
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK))

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var r := Rect2(Vector2.ZERO, size)
		var sb := UIKit.panel_style(st.ui_accent if (is_hovered() and not locked) else st.ui_border, 28)
		sb.bg_color = Color(st.ui_bg, 0.92 if not locked else 0.6)
		ci.draw_style_box(sb, r)
		# Номер в круге
		var c := Vector2(72, size.y * 0.5)
		ci.draw_circle(c, 44, Color(st.ui_accent, 0.25 if not locked else 0.08), true, -1.0, true)
		ci.draw_arc(c, 44, 0, TAU, 40, Color(st.ui_accent, 0.9 if not locked else 0.3), 4.0, true)
		var f := st.font(900)
		if locked:
			UIKit.draw_icon(ci, "lock", Rect2(c - Vector2(26, 26), Vector2(52, 52)), Color(st.ui_text, 0.6))
		else:
			var ns := str(num)
			var fs := int(46 * st.font_size_scale)
			var tsz := f.get_string_size(ns, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			ci.draw_string(f, c + Vector2(-tsz.x * 0.5, fs * 0.36), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, st.ui_title)
		var x := 140.0
		var text_col := Color(st.ui_text, 1.0 if not locked else 0.45)
		ci.draw_string(st.font(800), Vector2(x, 54), title, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20, int(32 * st.font_size_scale), text_col)
		for i in 3:
			UIKit.draw_icon(ci, "star" if i < stars else "star_empty", Rect2(x + i * 42, 70, 36, 36), Color("ffd34d") if not locked else Color(st.ui_text, 0.25))
		var sub: String = "Пройди уровень %d" % (num - 1) if locked else ("Рекорд: %d" % best if best > 0 else _kind(num))
		ci.draw_string(st.font(600), Vector2(x + 140, 98), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 160, int(22 * st.font_size_scale), Color(text_col, 0.7))


## v8: «Бесконечный забег» этого мира — после списка уровней. Открывается после уровня 1.
class EndlessCard extends Button:
	var st: TrackStyle
	var best := 0
	var locked := false
	var _t := 0.0

	func _init(s: TrackStyle, best_m: int, is_locked: bool) -> void:
		st = s
		best = best_m
		locked = is_locked
		flat = true
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 128)
		disabled = locked
		clip_contents = true   # бегущие полосы не вылезают за карточку
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().tween_property(self, "scale", Vector2(0.97, 0.97), 0.07))
		button_up.connect(func() -> void:
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK))

	func _process(delta: float) -> void:
		_t += delta
		if not locked:
			queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var r := Rect2(Vector2.ZERO, size)
		var sb := UIKit.panel_style(st.ui_accent if not locked else st.ui_border, 28)
		sb.bg_color = Color(st.ui_bg.darkened(0.2), 0.95 if not locked else 0.6)
		sb.set_border_width_all(3)
		ci.draw_style_box(sb, r)
		# Бегущие полосы — «дорога без конца»
		if not locked:
			for i in 6:
				var y := fmod(_t * 160.0 + i * 40.0, size.y + 40.0) - 10.0
				var a := 0.22 * (1.0 - absf(y - size.y * 0.5) / (size.y * 0.6))
				ci.draw_line(Vector2(30, size.y - y), Vector2(114, size.y - y - 20), Color(st.ui_accent, maxf(0.0, a)), 6.0, true)
		var c := Vector2(72, size.y * 0.5)
		ci.draw_circle(c, 44, Color(st.ui_accent, 0.25 if not locked else 0.08), true, -1.0, true)
		UIKit.draw_icon(ci, "lock" if locked else "bolt", Rect2(c - Vector2(28, 28), Vector2(56, 56)),
				Color(st.ui_text, 0.6) if locked else st.ui_title)
		var x := 140.0
		var text_col := Color(st.ui_text, 1.0 if not locked else 0.45)
		ci.draw_string(st.font(900), Vector2(x, 54), "БЕСКОНЕЧНЫЙ ЗАБЕГ", HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20,
				int(30 * st.font_size_scale), st.ui_title if not locked else text_col)
		var sub := "Пройди уровень 1" if locked else ("Рекорд: %d м" % best if best > 0 else "Беги, пока есть сердца. Монеты сохраняются")
		ci.draw_string(st.font(600), Vector2(x, 96), sub, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20, int(22 * st.font_size_scale), Color(text_col, 0.8))


func _ready() -> void:
	GameManager.notify_web_ready()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	style = TrackStyles.current()
	AudioManager.play_music(style.music_path)
	UIKit.menu_background(self)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 32
	box.offset_right = -32
	box.offset_top = 56
	box.offset_bottom = -40
	box.add_theme_constant_override("separation", 22)
	add_child(box)
	UIKit.top_bar(box, style.title, _back)

	var sid := GameManager.style_id
	var got := GameManager.style_stars(sid)
	var stars_row := HBoxContainer.new()
	stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stars_row.add_theme_constant_override("separation", 8)
	stars_row.add_child(UIKit.Icon.new("star", Color("ffd34d"), 40))
	stars_row.add_child(UIKit.label("%d / %d" % [got.x, got.y], 32, 900, UIKit.gold_text()))
	box.add_child(stars_row)
	var sub := UIKit.label(style.subtitle, 24, 500, Color(style.ui_text, 0.8))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_drag = UIKit.drag_scroll(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 14)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var levels := GameManager.levels_of(sid)
	for i in levels.size():
		var info: Dictionary = levels[i]
		var rec := SaveManager.level_record(info["id"])
		var card := LevelCard.new(style, i + 1, str(info["title"]), int(rec.get("stars", 0)), int(rec.get("best_score", 0)),
				not GameManager.is_unlocked(sid, i))
		card.pressed.connect(_play.bind(i))
		list.add_child(card)
		card.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.08 * i)
		tw.tween_property(card, "modulate:a", 1.0, 0.25)
	if not levels.is_empty():
		var first_done := bool(SaveManager.level_record(levels[0]["id"]).get("completed", false))
		var ec := EndlessCard.new(style, SaveManager.endless_best(sid), not first_done)
		ec.pressed.connect(_play_endless)
		list.add_child(ec)
		ec.modulate.a = 0.0
		create_tween().tween_property(ec, "modulate:a", 1.0, 0.25).set_delay(0.08 * levels.size())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var skins := UIKit.button("СКИНЫ ШАРА", 30)
	skins.custom_minimum_size = Vector2(0, 90)
	skins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skins.pressed.connect(GameManager.open_skins)
	row.add_child(skins)
	if Skins.can_buy_any():
		skins.text = "СКИНЫ ШАРА  •  МОЖНО КУПИТЬ"
		skins.add_theme_font_size_override("font_size", int(24 * style.font_size_scale))
	var settings := UIKit.icon_button("gear", 90)
	settings.pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	row.add_child(settings)

	_fade = ColorRect.new()
	_fade.color = Color(0.01, 0.015, 0.04)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)
	create_tween().tween_property(_fade, "modulate:a", 0.0, 0.25)


## Уже уходим с экрана (нажата карточка или «назад»): двойные нажатия игнорируются.
var _leaving := false


func _play(i: int) -> void:
	if _drag.moved:
		return
	if _leaving:
		return
	_leaving = true
	AudioManager.play("switch_n", -6.0)
	move_child(_fade, -1)
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.2)
	await tw.finished
	GameManager.play_level(GameManager.style_id, i)


func _play_endless() -> void:
	if _drag.moved:
		return
	if _leaving:
		return
	_leaving = true
	AudioManager.play("switch_n", -6.0)
	move_child(_fade, -1)
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.2)
	await tw.finished
	GameManager.play_endless(GameManager.style_id)


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	GameManager.go_to_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		_back()
