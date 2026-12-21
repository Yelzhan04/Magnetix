extends Control
## Экран выбора трассы: пять стилей, у каждого живое превью в своём оформлении.
## Касание карточки — экран уровней этой трассы. Вверху: настройки, монеты, скины шара.

var _sky_mat: ShaderMaterial
var _title: Label
var _cards: Array[TrackCard] = []
var _fade: ColorRect
var _t := 0.0
var _daily: DailyCard
var _drag: UIKit.DragScroll


## Карточка стиля: фон стиля, анимированное превью (стены, шипы, шар), название.
class TrackCard extends Button:
	var style: TrackStyle
	var index := 0
	var last_played := false
	var stars := Vector2i.ZERO
	var done := 0
	var total := 5
	var locked := false
	var lock_hint := ""
	var _t := 0.0

	func _init(st: TrackStyle, i: int) -> void:
		style = st
		index = i
		flat = true
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		custom_minimum_size = Vector2(640, 176)
		_t = i * 1.3
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().tween_property(self, "scale", Vector2(0.96, 0.96), 0.08))
		button_up.connect(func() -> void:
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK))

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var st := style
		var r := Rect2(Vector2.ZERO, size)
		# Фон в цветах стиля (вертикальный градиент неба)
		st.box(ci, r, st.sky_top.lerp(st.sky_bottom, 0.35), 26)
		_bottom_fade(ci, st.sky_bottom, 26.0)
		# Превью слева
		var pv := Rect2(16, 10, 230, size.y - 20)
		st.draw_preview(ci, pv, _t)
		# Текст
		var x := 272.0
		var tf := st.font(800)
		var tfs := int(40 * st.font_size_scale)
		var title_col := st.ui_title
		var outline := 0 if st.ui_outline.a <= 0.0 and st.id != "popart" else 6
		var oc := Color(0, 0, 0, 0.6) if st.id != "popart" else Color(0.06, 0.04, 0.1)
		# Цифры прогресса и звёзд — цветом названия; на светлой карточке Поп-арта красный по
		# розовому почти не читался (v8): там название белое в толстой комикс-обводке, цифры тёмные
		var info_col := title_col
		if st.id == "popart":
			title_col = Color.WHITE
			outline = 10
			info_col = Color(0.08, 0.04, 0.14)
		if locked:
			_draw_locked(ci, st, r, x, tf)
			return
		if outline > 0:
			ci.draw_string_outline(tf, Vector2(x, 78), st.title, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20, tfs, outline, oc)
		ci.draw_string(tf, Vector2(x, 78), st.title, HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 20, tfs, title_col)
		# Прогресс мира: 5 делений (пройденные уровни) и звёзды — вместо длинного описания
		# 2.0: деления делят одну и ту же ширину полосы — влезает и 5, и 12 уровней
		var bar_w := 5.0 * 48.0 - 6.0
		var gap := 6.0 if total <= 8 else 4.0
		var seg_w := (bar_w - gap * (total - 1)) / maxf(1.0, total)
		for i in total:
			var rr := Rect2(x + i * (seg_w + gap), 102, seg_w, 12)
			st.box(ci, rr, Color(st.ui_accent, 0.95) if i < done else Color(0, 0, 0, 0.35), minf(6.0, seg_w * 0.5))
		ci.draw_string(st.font(800), Vector2(x + bar_w + 14, 116), "%d/%d" % [done, total],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(info_col, 0.9))
		if stars.y > 0:
			UIKit.draw_icon(ci, "star", Rect2(x, 126, 30, 30), Color("ffd34d"))
			if st.id == "popart":
				ci.draw_string_outline(st.font(800), Vector2(x + 36, 150), "%d/%d" % [stars.x, stars.y],
						HORIZONTAL_ALIGNMENT_LEFT, -1, 22, 4, Color(1, 1, 1, 0.7))
			ci.draw_string(st.font(800), Vector2(x + 36, 150), "%d/%d" % [stars.x, stars.y],
					HORIZONTAL_ALIGNMENT_LEFT, -1, 22, info_col)
		if last_played and not locked:
			st.box(ci, Rect2(x + 130, 128, 150, 28), Color(st.ui_accent, 0.9), 14)
			ci.draw_string(Magnetism.font(700), Vector2(x + 144, 149), "ПОСЛЕДНИЙ", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.05, 0.05, 0.1))
		# Номер мира
		ci.draw_string(st.font(900), Vector2(size.x - 52, 50), "%d" % (index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(info_col, 0.45))
		_frame(ci)

	## Закрытый мир: тёмная вуаль, большой замок, название и условие открытия в две строки.
	func _draw_locked(ci, st: TrackStyle, r: Rect2, x: float, tf: Font) -> void:
		var veil := StyleBoxFlat.new()
		veil.bg_color = Color(0.02, 0.02, 0.05, 0.72)
		veil.set_corner_radius_all(26)
		veil.anti_aliasing = true
		ci.draw_style_box(veil, r)
		var lc := Vector2(size.x - 80, size.y * 0.5)
		ci.draw_circle(lc, 40, Color(1, 1, 1, 0.12), true, -1.0, true)
		UIKit.draw_icon(ci, "lock", Rect2(lc - Vector2(28, 28), Vector2(56, 56)), Color(1, 1, 1, 0.9))
		var w := size.x - x - 140
		var fs := int(34 * st.font_size_scale)
		while fs > 22 and tf.get_string_size(st.title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
			fs -= 2
		ci.draw_string(tf, Vector2(x, 72), st.title, HORIZONTAL_ALIGNMENT_LEFT, w, fs, Color(1, 1, 1, 0.6))
		var lines := lock_hint.split("\n")
		var hf := Magnetism.font(600)
		for i in lines.size():
			var hs := 21
			while hs > 15 and hf.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x > w + 30:
				hs -= 1
			ci.draw_string(hf, Vector2(x, 114 + i * 28), lines[i], HORIZONTAL_ALIGNMENT_LEFT, w + 30, hs, Color(1, 1, 1, 0.82))
		ci.draw_string(st.font(900), Vector2(size.x - 52, 50), "%d" % (index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1, 1, 1, 0.3))
		_frame(ci)

	## Нижнее затемнение карточки по форме скруглённого прямоугольника (без торчащих углов).
	func _bottom_fade(ci, c: Color, rad: float) -> void:
		var w := size.x
		var h := size.y
		var pts := PackedVector2Array([Vector2(0, h * 0.5), Vector2(w, h * 0.5)])
		for k in 7:
			var a := PI * 0.5 * k / 6.0
			pts.append(Vector2(w - rad, h - rad) + Vector2(cos(a), sin(a)) * rad)
		for k in 7:
			var a := PI * 0.5 + PI * 0.5 * k / 6.0
			pts.append(Vector2(rad, h - rad) + Vector2(cos(a), sin(a)) * rad)
		var cols := PackedColorArray()
		for p in pts:
			cols.append(Color(c, 0.8 * clampf((p.y - h * 0.5) / (h * 0.5), 0.0, 1.0)))
		UIKit.fill_poly_grad(ci, pts, cols)

	func _frame(ci) -> void:
		var st := style
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(26)
		sb.set_border_width_all(3)
		sb.border_color = Color(1, 1, 1, 0.15) if locked else (Color(st.ui_accent, 0.9) if is_hovered() else Color(st.ui_border, 0.9 if st.ui_border_width > 2 else 0.55))
		sb.anti_aliasing = true
		ci.draw_style_box(sb, r)


## v8: «Задание дня» — карточка над мирами: мир дня, цель, награда, серия дней.
class DailyCard extends Button:
	var info: Dictionary = {}
	var locked := false
	var st: TrackStyle
	var _t := 0.0

	func _init() -> void:
		flat = true
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		custom_minimum_size = Vector2(640, 150)
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().tween_property(self, "scale", Vector2(0.96, 0.96), 0.08))
		button_up.connect(func() -> void:
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK))

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		_paint(self)


	## Рисунок на любом холсте: на экране (self) или в SVG (SvgPen, пак графики).
	func _paint(ci) -> void:
		var r := Rect2(Vector2.ZERO, size)
		var done := bool(info.get("done", false))
		var gold := Color("ffd34d")
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.12, 0.08, 0.02, 0.92) if not locked else Color(0.05, 0.05, 0.08, 0.85)
		bg.set_corner_radius_all(26)
		bg.anti_aliasing = true
		ci.draw_style_box(bg, r)
		# Мир дня — полоска его неба слева
		if st and not locked:
			st.box(ci, Rect2(0, 0, 150, size.y), st.sky_top.lerp(st.sky_bottom, 0.4), 26)
			var c := Vector2(75, size.y * 0.5)
			var pulse := 1.0 + 0.06 * sin(_t * 3.0)
			ci.draw_circle(c, 46 * pulse, Color(gold, 0.18), true, -1.0, true)
			UIKit.draw_icon(ci, "check" if done else "flag", Rect2(c - Vector2(30, 30), Vector2(60, 60)),
					Color("29ffd1") if done else gold, 1.0, 0.3)
		var x := 172.0 if not locked else 32.0
		var f := Magnetism.font(900)
		ci.draw_string(f, Vector2(x, 48), "ЗАДАНИЕ ДНЯ", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, gold if not locked else Color(1, 1, 1, 0.6))
		if locked:
			UIKit.draw_icon(ci, "lock", Rect2(size.x - 92, size.y * 0.5 - 28, 56, 56), Color(1, 1, 1, 0.8))
			ci.draw_string(Magnetism.font(600), Vector2(x, 92), "Откроется после первого уровня", HORIZONTAL_ALIGNMENT_LEFT,
					size.x - x - 110, 22, Color(1, 1, 1, 0.75))
		else:
			var world: String = st.title if st else ""
			ci.draw_string(Magnetism.font(700), Vector2(x, 84), world + " · " + RunModes.goal_text(info),
					HORIZONTAL_ALIGNMENT_LEFT, size.x - x - 24, 22, Color(1, 1, 1, 0.9))
			var line := "Выполнено! Завтра новое задание" if done else "Награда +%d" % RunModes.daily_reward(info)
			ci.draw_string(Magnetism.font(800), Vector2(x, 122), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
					Color("29ffd1") if done else gold)
			if not done:
				var lw := Magnetism.font(800).get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
				UIKit.draw_icon(ci, "coin", Rect2(x + lw + 8, 100, 28, 28), Color("ffc535"))
			var streak := int(info.get("streak", 0))
			if streak > 0:
				UIKit.draw_icon(ci, "fire", Rect2(size.x - 104, 20, 30, 30), Color("ff8a3d"))
				ci.draw_string(Magnetism.font(900), Vector2(size.x - 70, 45), str(streak), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("ff8a3d"))
		var fr := StyleBoxFlat.new()
		fr.draw_center = false
		fr.set_corner_radius_all(26)
		fr.set_border_width_all(3)
		fr.border_color = Color(gold, 0.35 + 0.25 * (0.5 + 0.5 * sin(_t * 2.5))) if not locked else Color(1, 1, 1, 0.15)
		fr.anti_aliasing = true
		ci.draw_style_box(fr, r)


func _ready() -> void:
	BootTrace.mark("menu_ready")
	GameManager.notify_web_ready()
	# Меню всегда в классическом оформлении; карточки — каждая в своём
	TrackStyles.set_current("classic")
	AudioManager.play_music(TrackStyles.current().music_path)
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var sky := ColorRect.new()
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = preload("res://shaders/background.gdshader")
	sky.material = _sky_mat
	Background.configure_sky(_sky_mat, TrackStyles.current())
	add_child(sky)

	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = 40
	box.offset_bottom = -30
	box.add_theme_constant_override("separation", 16)
	add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	box.add_child(top)
	var gear := UIKit.icon_button("gear", 76)
	gear.pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	top.add_child(gear)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var coins := UIKit.CoinCounter.new(30)
	coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(coins)
	var ach := UIKit.icon_button("crown", 76)
	ach.pressed.connect(func() -> void:
		AudioManager.play("ui_open", -6.0)
		add_child(AchievementsPanel.new()))
	top.add_child(ach)
	if "--qa-achievements" in OS.get_cmdline_user_args():   # QA-снимок панели достижений
		add_child.call_deferred(AchievementsPanel.new())
	var skins := UIKit.icon_button("ball", 76)
	skins.pressed.connect(GameManager.open_skins)
	top.add_child(skins)
	if Skins.can_buy_any():   # монет хватает на скин — точка на кнопке
		UIKit.add_badge(skins)

	_title = Label.new()
	_title.text = "MAGNETIX"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", Magnetism.font(900))
	_title.add_theme_font_size_override("font_size", 78)
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.add_theme_constant_override("outline_size", 14)
	_title.add_theme_color_override("font_outline_color", Color(0.18, 0.4, 1.0, 0.55))
	box.add_child(_title)
	var logo_art := ArtPack.texture("logo.svg")   # v9: свой логотип из art/common/logo.svg
	if logo_art:
		_title.text = " "
		var lr := TextureRect.new()
		lr.texture = logo_art
		lr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_title.add_child(lr)

	var sub := Label.new()
	sub.text = "Выбери трассу"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", Magnetism.font(600))
	sub.add_theme_font_size_override("font_size", 30)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	box.add_child(scroll)
	_drag = UIKit.drag_scroll(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 18)
	scroll.add_child(list)

	var daily := DailyCard.new()
	daily.locked = not RunModes.daily_unlocked()
	if not daily.locked:
		daily.info = RunModes.daily_info()
		daily.st = TrackStyles.by_id(str(daily.info.get("style", "classic")))
	daily.pressed.connect(_on_daily_pressed.bind(daily))
	list.add_child(daily)
	_daily = daily

	var styles := TrackStyles.all()
	for i in styles.size():
		var card := TrackCard.new(styles[i], i)
		var sid := styles[i].id
		card.last_played = sid == GameManager.style_id
		card.stars = GameManager.style_stars(sid)
		card.done = GameManager.style_completed(sid)
		card.total = GameManager.level_count(sid)
		card.locked = not GameManager.is_world_unlocked(sid)
		if card.locked and i > 0:
			card.lock_hint = "Пройди %d уровня\nмира «%s»" % [GameManager.WORLD_UNLOCK_LEVELS, styles[i - 1].title]
		card.pressed.connect(_on_card_pressed.bind(sid, card))
		list.add_child(card)
		_cards.append(card)
		# Карточки выезжают по очереди
		card.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.08 * i)
		tw.tween_property(card, "modulate:a", 1.0, 0.3)

	_fade = ColorRect.new()
	_fade.color = Color(0.01, 0.015, 0.04)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.modulate.a = 0.0
	add_child(_fade)


func _process(delta: float) -> void:
	_t += delta
	_title.scale = Vector2.ONE * (1.0 + 0.015 * sin(_t * 2.0))
	_title.pivot_offset = _title.size * 0.5


func _on_daily_pressed(card: DailyCard) -> void:
	if _drag.moved:
		return
	if card.locked:
		AudioManager.play("combo_break", -6.0)
		var tw0 := card.create_tween()
		var x0 := card.position.x
		for k in 4:
			tw0.tween_property(card, "position:x", x0 + (12.0 if k % 2 == 0 else -12.0), 0.05)
		tw0.tween_property(card, "position:x", x0, 0.05)
		return
	AudioManager.play("ui_tap")
	for c in _cards:
		c.disabled = true
	card.disabled = true
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.25)
	await tw.finished
	GameManager.play_daily()


func _on_card_pressed(id: String, card: TrackCard) -> void:
	if _drag.moved:   # палец прокручивал список, а не нажимал карточку
		return
	if card.locked:
		# Закрытый мир: покачать карточку и напомнить условие
		AudioManager.play("combo_break", -6.0)
		var tw0 := card.create_tween()
		var x0 := card.position.x
		for k in 4:
			tw0.tween_property(card, "position:x", x0 + (12.0 if k % 2 == 0 else -12.0), 0.05)
		tw0.tween_property(card, "position:x", x0, 0.05)
		return
	AudioManager.play("ui_tap")
	AudioManager.play("switch_n", -6.0)
	for c in _cards:
		c.disabled = true
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, 0.25)
	await tw.finished
	GameManager.play_style(id)
