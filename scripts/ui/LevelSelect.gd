extends Control
## Выбор уровня выбранной трассы (у каждой из пяти трасс свои уровни).
## Карточка: номер, название, звёзды, лучший счёт. Следующий уровень открывается после
## прохождения предыдущего. Внизу — переход к скинам.

var style: TrackStyle
var _fade: ColorRect
var _drag: UIKit.DragScroll


## Карточка уровня.
class LevelCard extends Button:
	## Подпись уровня по номеру (12 уровней в мире): 1 — знакомство, 2–3 — новые механики,
	## 4–6 — механики с препятствиями, 7–9 — сложные сочетания, 10–12 — испытания.
	static func _kind(n: int) -> String:
		if n <= 1:
			return Loc.t("LVL_KIND_1")
		if n <= 3:
			return Loc.t("LVL_KIND_2")
		if n <= 6:
			return Loc.t("LVL_KIND_3")
		if n <= 9:
			return Loc.t("LVL_KIND_4")
		return Loc.t("LVL_KIND_5")
	var num := 1
	var title := ""
	var current := false
	var stars := 0
	var best := 0
	var locked := false
	var st: TrackStyle
	var fresh := ""   # механика, которая впервые встречается на этом уровне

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
		var sb := UIKit.panel_style(st.ui_accent if (current or (is_hovered() and not locked)) else st.ui_border, 28)
		sb.bg_color = st.ui_bg.lerp(st.ui_accent, 0.16) if current else Color(st.ui_bg, 0.94 if not locked else 0.72)
		if current:
			sb.shadow_size = 8
			sb.shadow_color = Color(st.ui_accent, 0.22)
		ci.draw_style_box(sb, r)
		# Номер в круге
		var c := Vector2(Loc.mx(size.x, 72), size.y * 0.5)
		ci.draw_circle(c, 44, Color(st.ui_accent, 0.25 if not locked else 0.08), true, -1.0, true)
		ci.draw_arc(c, 44, 0, TAU, 40, Color(st.ui_accent, 0.9 if not locked else 0.3), 4.0, true)
		var f := st.font(900)
		if locked:
			UIKit.draw_icon(ci, "lock", Rect2(c - Vector2(26, 26), Vector2(52, 52)), Color(st.ui_text, 0.6))
		else:
			var ns := "%02d" % num
			var fs := int(46 * st.font_size_scale)
			var tsz := f.get_string_size(ns, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			ci.draw_string(f, c + Vector2(-tsz.x * 0.5, fs * 0.36), ns, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, st.ui_title)
		var x := 132.0
		var text_col := Color(st.ui_text, 1.0 if not locked else 0.45)
		var heading := ("%02d   " % num if locked else "") + title
		var chip := 84.0 if fresh != "" else 0.0
		Loc.card(ci, size.x, st.font(800), Vector2(x, 54), heading, size.x - x - 20 - chip, int(32 * st.font_size_scale), text_col)
		for i in 3:
			UIKit.draw_icon(ci, "star" if i < stars else "star_empty", Rect2(Loc.mx(size.x, x + i * 42, 36), 70, 36, 36), Color("ffd34d") if not locked else Color(st.ui_text, 0.25))
		var sub: String = Loc.t("LVL_LOCKED", {"n": num - 1}) if locked else (Loc.t("LVL_BEST", {"n": best}) if best > 0 else (Loc.t("MECH_" + fresh) if fresh != "" else _kind(num)))
		if fresh != "":
			var cc := Vector2(Loc.mx(size.x, size.x - 56), size.y * 0.5)
			ci.draw_circle(cc, 34, Color(st.ui_accent, 0.16 if not locked else 0.07), true, -1.0, true)
			MechIcon.paint(ci, fresh, Rect2(cc - Vector2(21, 21), Vector2(42, 42)), Color(st.ui_accent if not locked else st.ui_text, 1.0 if not locked else 0.55))
		Loc.card(ci, size.x, st.font(600), Vector2(x + 140, 98), sub, size.x - x - 160 - chip, int(22 * st.font_size_scale), Color(text_col, 0.7))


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
				ci.draw_line(Vector2(Loc.mx(size.x, 30), size.y - y), Vector2(Loc.mx(size.x, 114), size.y - y - 20), Color(st.ui_accent, maxf(0.0, a)), 6.0, true)
		var c := Vector2(Loc.mx(size.x, 72), size.y * 0.5)
		ci.draw_circle(c, 44, Color(st.ui_accent, 0.25 if not locked else 0.08), true, -1.0, true)
		UIKit.draw_icon(ci, "lock" if locked else "bolt", Rect2(c - Vector2(28, 28), Vector2(56, 56)),
				Color(st.ui_text, 0.6) if locked else st.ui_title)
		var x := 132.0
		var text_col := Color(st.ui_text, 1.0 if not locked else 0.45)
		Loc.card(ci, size.x, st.font(900), Vector2(x, 54), Loc.t("ENDLESS_TITLE"), size.x - x - 20,
				int(30 * st.font_size_scale), st.ui_title if not locked else text_col)
		var sub := Loc.t("LVL_LOCKED", {"n": 1}) if locked else (Loc.t("ENDLESS_BEST", {"n": best}) if best > 0 else Loc.t("ENDLESS_SUB"))
		Loc.card(ci, size.x, st.font(600), Vector2(x, 96), sub, size.x - x - 20, int(22 * st.font_size_scale), Color(text_col, 0.8))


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
	box.offset_top = maxf(36, UIKit.inset() + 8)
	box.offset_bottom = -maxf(32, UIKit.inset(true))
	box.add_theme_constant_override("separation", 22)
	add_child(box)
	UIKit.top_bar(box, style.title, _back)

	var sid := GameManager.style_id
	var got := GameManager.style_stars(sid)
	var header := Control.new()
	header.custom_minimum_size.y = 160
	header.draw.connect(func() -> void:
		UIKit.panorama(header, Rect2(Vector2.ZERO, header.size), TrackStyles.IDS.find(sid) + 1))
	box.add_child(header)
	# Подписи — на затемнённой половине панорамы: справа (в арабском Godot отразит якоря сам)
	var info_box := VBoxContainer.new()
	info_box.alignment = BoxContainer.ALIGNMENT_CENTER
	info_box.add_theme_constant_override("separation", 6)
	header.add_child(info_box)
	info_box.anchor_left = 0.46
	info_box.anchor_right = 1.0
	info_box.anchor_bottom = 1.0
	info_box.offset_right = -20
	var stars_row := HBoxContainer.new()
	stars_row.add_theme_constant_override("separation", 12)
	stars_row.add_child(UIKit.Icon.new("star", Color.WHITE, 48))
	stars_row.add_child(UIKit.label(Loc.num("%d / %d" % [got.x, got.y]), 36, 900, UIKit.gold_text()))
	info_box.add_child(stars_row)
	var sub := UIKit.label(style.subtitle, 21, 600)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_box.add_child(sub)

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
	var news := WorldConfig.for_style(sid).level_new
	var now: LevelCard = null
	for i in levels.size():
		var info: Dictionary = levels[i]
		var rec := SaveManager.level_record(info["id"])
		var card := LevelCard.new(style, i + 1, GameManager.level_title(info), int(rec.get("stars", 0)), int(rec.get("best_score", 0)),
				not GameManager.is_unlocked(sid, i))
		card.fresh = news[i] if i < news.size() else ""
		card.current = not card.locked and not bool(rec.get("completed", false))
		if card.current:
			now = card
		card.modulate.a = 0
		card.create_tween().tween_property(card, "modulate:a", 1.0, 0.22).set_delay(mini(i, 5) * 0.035)
		card.pressed.connect(_play.bind(i))
		list.add_child(card)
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
	var skins := UIKit.button(Loc.t("SHOP_TITLE"), 30)
	skins.custom_minimum_size = Vector2(0, 90)
	skins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skins.pressed.connect(GameManager.open_skins)
	row.add_child(skins)
	if Skins.can_buy_any():
		skins.text = Loc.t("SKINS_CAN_BUY")
	var settings := UIKit.icon_button("gear", 90)
	settings.pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	row.add_child(settings)

	_fade = ColorRect.new()
	_fade.color = Color(0.01, 0.015, 0.04)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)
	SettingsPanel.follow_language(self)
	if now:
		_approach(scroll, now)
	create_tween().tween_property(_fade, "modulate:a", 0.0, 0.25)


## Короткий подъезд списка к текущему уровню. Касание пальцем сразу отдаёт список игроку.
func _approach(scroll: ScrollContainer, card: Control) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(card) or not is_inside_tree():
		return
	var to := maxf(0.0, card.position.y - (scroll.size.y - card.size.y) * 0.35)
	if to < 40.0:
		return
	scroll.scroll_vertical = int(maxf(0.0, to - 420.0))
	if Stage3D.reduce_motion:
		scroll.scroll_vertical = int(to)
		return
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void:
		if not _drag.held():
			scroll.scroll_vertical = int(v)
		else:
			tw.kill(), float(scroll.scroll_vertical), to, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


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
