extends Control
## Экран выбора трассы: пять панорам и быстрый запуск последнего доступного уровня.
## Касание карточки — экран уровней этой трассы. Вверху: настройки, монеты, скины шара.

var _sky_mat: ShaderMaterial
var _title: Label
var _cards: Array[TrackCard] = []
var _fade: ColorRect
var _t := 0.0
var _daily: DailyCard
var _drag: UIKit.DragScroll


## Карточка стиля: панорама, название, прогресс и звёзды.
class TrackCard extends Button:
	var style: TrackStyle
	var index := 0
	var last_played := false
	var stars := Vector2i.ZERO
	var done := 0
	var total := 5
	var locked := false
	var lock_hint := ""

	func _init(st: TrackStyle, i: int) -> void:
		style = st
		index = i
		flat = true
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		custom_minimum_size = Vector2(640, 176)

		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().tween_property(self, "scale", Vector2(0.96, 0.96), 0.08))
		button_up.connect(func() -> void:
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK))

	func _draw() -> void:
		_paint(self)

	func _paint(ci) -> void:
		var st := style
		var r := Rect2(Vector2.ZERO, size)
		if ci is CanvasItem:
			UIKit.panorama(ci, r, index + 1)
		else:
			st.draw_preview(ci, r, 0)
		var x := size.x * 0.445
		var tf := st.font(900)
		if size.y < 150.0:
			_draw_compact(ci, st, r, x, tf)
			return
		if locked:
			_draw_locked(ci, st, r, x, tf)
			return
		var w := size.x - x - 20
		Loc.card(ci, size.x, st.font(800), Vector2(x, 36), Loc.t("MENU_WORLD_N", {"n": "%02d" % (index + 1)}), w, 19, st.ui_accent)
		Loc.card(ci, size.x, tf, Vector2(x, 83), st.title, w, 36, Color.WHITE)
		var step := size.x * 0.492 / maxf(total, 1)
		for i in total:
			ci.draw_rect(Rect2(Loc.mx(size.x, x + step * i, step - 4), 102, step - 4, 7), st.ui_accent if i < done else Color("374763"))
		Loc.card(ci, size.x, st.font(700), Vector2(x, 149), Loc.num("%d / %d" % [done, total]), 170, 23, Color("daebff"))
		UIKit.draw_icon(ci, "star", Rect2(Loc.mx(size.x, x + 178, 32), 122, 32, 32), Color("ffd34d"))
		Loc.card(ci, size.x, st.font(700), Vector2(x + 218, 149), Loc.num("%d / %d" % [stars.x, stars.y]), 110, 23, Color("ffe195"))
		_frame(ci)

	## Низкая карточка: название, полоса уровней и счёт в две строки — чтобы все пять миров были видны.
	func _draw_compact(ci, st: TrackStyle, r: Rect2, x: float, tf: Font) -> void:
		var h := size.y
		var w := size.x - x - 20
		var u := clampf(h / 110.0, 0.74, 1.2)
		if locked:
			ci.draw_rect(r, Color(0.02, 0.02, 0.05, 0.66))
			UIKit.draw_icon(ci, "lock", Rect2(Loc.mx(size.x, size.x - 66, 42), h * 0.5 - 21, 42, 42), Color(1, 1, 1, 0.9))
			Loc.card(ci, size.x, tf, Vector2(x, h * 0.44), st.title, w - 64, int(29 * u * st.font_size_scale), Color("cfdef0"))
			Loc.card(ci, size.x, Magnetism.font(600), Vector2(x, h * 0.8), lock_hint.replace("\n", " "), w - 56, 19, Color(1, 1, 1, 0.82))
			_frame(ci)
			return
		Loc.card(ci, size.x, tf, Vector2(x, h * 0.44), st.title, w, int(31 * u), Color.WHITE)
		var fs := int(22 * u)
		var y := h * 0.82
		var step := (w - 208.0 * u) / maxf(total, 1)
		for i in total:
			ci.draw_rect(Rect2(Loc.mx(size.x, x + step * i, step - 3), y - fs * 0.62, step - 3, 8), st.ui_accent if i < done else Color("374763"))
		var tx := x + w - 200.0 * u
		Loc.card(ci, size.x, st.font(700), Vector2(tx, y), Loc.num("%d/%d" % [done, total]), 78 * u, fs, Color("daebff"))
		UIKit.draw_icon(ci, "star", Rect2(Loc.mx(size.x, tx + 82 * u, 26 * u), y - fs * 0.95, 26 * u, 26 * u), Color("ffd34d"))
		Loc.card(ci, size.x, st.font(700), Vector2(tx + 114 * u, y), Loc.num("%d/%d" % [stars.x, stars.y]), 86 * u, fs, Color("ffe195"))
		_frame(ci)

	func _draw_locked(ci, st: TrackStyle, r: Rect2, x: float, tf: Font) -> void:
		var veil := StyleBoxFlat.new()
		veil.bg_color = Color(0.02, 0.02, 0.05, 0.72)
		veil.set_corner_radius_all(26)
		veil.anti_aliasing = true
		ci.draw_style_box(veil, r)
		var lc := Vector2(Loc.mx(size.x, size.x - 80), size.y * 0.5)
		ci.draw_circle(lc, 40, Color(1, 1, 1, 0.12), true, -1.0, true)
		UIKit.draw_icon(ci, "lock", Rect2(lc - Vector2(28, 28), Vector2(56, 56)), Color(1, 1, 1, 0.9))
		var w := size.x - x - 140
		Loc.card(ci, size.x, tf, Vector2(x, 72), st.title, w, int(34 * st.font_size_scale), Color("cfdef0"))
		var lines := lock_hint.split("\n")
		var hf := Magnetism.font(600)
		for i in lines.size():
			Loc.card(ci, size.x, hf, Vector2(x, 114 + i * 28), lines[i], w + 30, 21, Color(1, 1, 1, 0.82))
		Loc.card(ci, size.x, st.font(900), Vector2(size.x - 52, 50), "%d" % (index + 1), 40, 34, Color(1, 1, 1, 0.3))
		_frame(ci)

	## Нижнее затемнение карточки по форме скруглённого прямоугольника (без торчащих углов).
	func _frame(ci) -> void:
		var st := style
		var r := Rect2(Vector2.ZERO, size)
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.set_corner_radius_all(0)
		sb.set_border_width_all(3)
		sb.border_color = Color(1, 1, 1, 0.15) if locked else (Color(st.ui_accent, 0.9) if is_hovered() or last_played else Color(st.ui_border, 0.9 if st.ui_border_width > 2 else 0.55))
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
		custom_minimum_size = Vector2(640, 138)
		for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(sname, StyleBoxEmpty.new())
		button_down.connect(func() -> void:
			pivot_offset = size * 0.5
			create_tween().tween_property(self, "scale", Vector2(0.96, 0.96), 0.08))
		button_up.connect(func() -> void:
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK))

	func _process(delta: float) -> void:
		if not locked:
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
		bg.bg_color = Color(0.12, 0.08, 0.02, 0.92) if not locked else Color("101d35")
		bg.set_corner_radius_all(26)
		bg.anti_aliasing = true
		ci.draw_style_box(bg, r)
		# Мир дня — полоска его неба слева
		if st and not locked:
			st.box(ci, Rect2(Loc.mx(size.x, 0, 150), 0, 150, size.y), st.sky_top.lerp(st.sky_bottom, 0.4), 26)
			var c := Vector2(Loc.mx(size.x, 75), size.y * 0.5)
			var pulse := 1.0 + 0.06 * sin(_t * 3.0)
			ci.draw_circle(c, 46 * pulse, Color(gold, 0.18), true, -1.0, true)
			UIKit.draw_icon(ci, "check" if done else "flag", Rect2(c - Vector2(30, 30), Vector2(60, 60)),
					Color("29ffd1") if done else gold, 1.0, 0.3)
		var x := 172.0 if not locked else 32.0
		var f := Magnetism.font(900)
		Loc.card(ci, size.x, f, Vector2(x, 48), Loc.t("DAILY_TITLE"), size.x - x - 116, 32, gold if not locked else Color(1, 1, 1, 0.6))
		if locked:
			UIKit.draw_icon(ci, "lock", Rect2(Loc.mx(size.x, size.x - 92, 56), size.y * 0.5 - 28, 56, 56), Color(1, 1, 1, 0.8))
			Loc.card(ci, size.x, Magnetism.font(600), Vector2(x, 92), Loc.t("DAILY_LOCKED"), size.x - x - 110, 22, Color(1, 1, 1, 0.75))
		else:
			var world: String = st.title if st else ""
			Loc.card(ci, size.x, Magnetism.font(700), Vector2(x, 84), world + " · " + RunModes.goal_text(info),
					size.x - x - 24, 22, Color(1, 1, 1, 0.9))
			var line := Loc.t("DAILY_DONE") if done else Loc.t("DAILY_REWARD", {"n": RunModes.daily_reward(info)})
			var lf := Magnetism.font(800)
			var lfs := Loc.fit(lf, line, 24, size.x - x - 60)
			Loc.card(ci, size.x, lf, Vector2(x, 122), line, size.x - x - 60, lfs, Color("29ffd1") if done else gold)
			if not done:
				var lw := Loc.text_width(lf, line, lfs)
				UIKit.draw_icon(ci, "coin", Rect2(Loc.mx(size.x, x + lw + 8, 28), 100, 28, 28), Color("ffc535"))
			var streak := int(info.get("streak", 0))
			if streak > 0:
				UIKit.draw_icon(ci, "fire", Rect2(Loc.mx(size.x, size.x - 104, 30), 20, 30, 30), Color("ff8a3d"))
				Loc.card(ci, size.x, Magnetism.font(900), Vector2(size.x - 70, 45), str(streak), 60, 26, Color("ff8a3d"))
		var fr := StyleBoxFlat.new()
		fr.draw_center = false
		fr.set_corner_radius_all(26)
		fr.set_border_width_all(3)
		fr.border_color = Color(gold, 0.35 + 0.25 * (0.5 + 0.5 * sin(_t * 2.5))) if not locked else Color(1, 1, 1, 0.15)
		fr.anti_aliasing = true
		ci.draw_style_box(fr, r)


## INFINITE RUN: отдельный режим. Кадр забега справа, название и рекорд слева.
class RunCard extends Button:
	const ART := preload("res://art/run/run_card.png")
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
		var dark := Color("0b1436")
		draw_rect(Rect2(Vector2.ZERO, size), dark)
		var w := size.y * ART.get_width() / ART.get_height()
		var x := Loc.mx(size.x, size.x - w, w)
		draw_texture_rect(ART, Rect2(x, 0, w, size.y), false)
		var clear := Color(dark, 0.0)   # кадр плавно уходит в фон под текстом
		var rtl := Loc.is_rtl()
		var a := x + w if rtl else x
		var b := a + (-150.0 if rtl else 150.0)
		draw_polygon(PackedVector2Array([Vector2(a, 0), Vector2(b, 0), Vector2(b, size.y), Vector2(a, size.y)]),
				PackedColorArray([dark, clear, clear, dark]))
		var tw := size.x - w + 30.0
		var best := int(SaveManager.infinite()["best_m"])
		Loc.card(self, size.x, preload("res://assets/fonts/RussoOne-Regular.ttf"), Vector2(24, 62), "INFINITE RUN", tw - 20.0, 40, Color.WHITE)
		Loc.card(self, size.x, Magnetism.font(700), Vector2(24, 95), Loc.t("RUN_SUB"), tw - 20.0, 21, Color("a9dcff"))
		var line := Loc.t("ENDLESS_BEST", {"n": best}) if best > 0 else Loc.t("RUN_START")
		Loc.card(self, size.x, Magnetism.font(900), Vector2(24, 130), line, tw - 20.0, 24, Color("ffd34d"))
		var k := 0.5 + 0.5 * sin(_t * 2.5)
		var fr := StyleBoxFlat.new()
		fr.draw_center = false
		fr.set_border_width_all(3)
		fr.border_color = Color("36d5ff").lerp(Color("ff3d7a"), k)
		draw_style_box(fr, Rect2(Vector2.ZERO, size))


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
	box.offset_top = maxf(28, UIKit.inset() + 8)
	box.offset_bottom = -maxf(24, UIKit.inset(true))
	box.add_theme_constant_override("separation", 12)
	add_child(box)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	box.add_child(top)
	var gear := UIKit.icon_button("gear", 84)
	gear.pressed.connect(func() -> void: add_child(SettingsPanel.new()))
	top.add_child(gear)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var coins := UIKit.CoinCounter.new(30)
	coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(coins)
	var ach := UIKit.icon_button("crown", 84)
	ach.pressed.connect(func() -> void:
		AudioManager.play("ui_open", -6.0)
		add_child(AchievementsPanel.new()))
	top.add_child(ach)
	if "--qa-achievements" in OS.get_cmdline_user_args():   # QA-снимок панели достижений
		add_child.call_deferred(AchievementsPanel.new())
	var skins := UIKit.icon_button("ball", 84)
	skins.pressed.connect(GameManager.open_skins)
	top.add_child(skins)
	if Skins.can_buy_any():   # монет хватает на скин — точка на кнопке
		UIKit.add_badge(skins)

	_title = UIKit.label("MAGNETIXX", 76, 900)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", preload("res://assets/fonts/RussoOne-Regular.ttf"))
	_title.add_theme_color_override("font_shadow_color", Color("2160aa"))
	_title.add_theme_constant_override("shadow_offset_y", 6)
	box.add_child(_title)
	var hero := Control.new()
	# Невысокий экран: главные карточки ниже, чтобы хватило места мирам
	var low := get_viewport_rect().size.y < 1400.0
	hero.custom_minimum_size.y = 150 if low else 166
	hero.draw.connect(func() -> void: UIKit.panorama(hero, Rect2(Vector2.ZERO, hero.size), 0))
	box.add_child(hero)
	var sid_now := GameManager.style_id
	if not GameManager.is_world_unlocked(sid_now) or GameManager.level_count(sid_now) == 0:
		sid_now = "classic"
	var idx := 0
	while idx + 1 < GameManager.level_count(sid_now) and GameManager.is_unlocked(sid_now, idx + 1):
		idx += 1
	var play := UIKit.button(Loc.t("MENU_PLAY"), 40, true)
	play.icon = UIKit.glyph("play")
	play.add_theme_constant_override("icon_max_width", 44)
	play.pressed.connect(GameManager.play_level.bind(sid_now, idx))
	UIKit.fit_text(play, 20)
	hero.add_child(play)
	# отступы, а не position: в арабском Godot отразит их сам, когда узнает ширину
	play.anchor_left = 0.45
	play.anchor_right = 0.94
	play.offset_top = 12 if low else 18
	play.offset_bottom = 94 if low else 102
	var target := UIKit.label("%s  ·  %s" % [TrackStyles.by_id(sid_now).title, Loc.num("%02d" % (idx + 1))], 22)
	target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.fit_text(target)
	hero.add_child(target)
	target.anchor_left = 0.44
	target.anchor_right = 0.95
	target.offset_top = 104 if low else 114
	target.offset_bottom = 138 if low else 148
	var run := RunCard.new()
	run.name = "RunCard"
	if low:
		run.custom_minimum_size.y = 138
	run.pressed.connect(func() -> void:
		AudioManager.play("ui_tap")
		GameManager.play_infinite())
	box.add_child(run)
	box.add_child(_reward_row())
	var sub := UIKit.label(Loc.upper(Loc.t("MENU_PICK_WORLD")), 24, 800, Color("a5bcd8"))
	box.add_child(sub)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	box.add_child(scroll)
	_drag = UIKit.drag_scroll(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)

	var daily := DailyCard.new()
	daily.locked = not RunModes.daily_unlocked()
	if not daily.locked:
		daily.info = RunModes.daily_info()
		daily.st = TrackStyles.by_id(str(daily.info.get("style", "classic")))
	daily.pressed.connect(_on_daily_pressed.bind(daily))
	box.add_child(daily)
	_daily = daily

	# Все пять миров помещаются без прокрутки: высота карточки — по свободному месту.
	scroll.resized.connect(func() -> void:
		var n := _cards.size()
		var sep := 8.0 if scroll.size.y < 560.0 else 12.0
		list.add_theme_constant_override("separation", int(sep))
		for c in _cards:
			c.custom_minimum_size.y = clampf(floorf((scroll.size.y - sep * (n - 1)) / n), 78.0, 176.0)
			c.queue_redraw())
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
			card.lock_hint = Loc.t("WORLD_LOCK_HINT", {"n": GameManager.WORLD_UNLOCK_LEVELS, "world": styles[i - 1].title})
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
	SettingsPanel.follow_language(self)
	if WelcomePanel.needed():
		add_child(WelcomePanel.new())


func _process(delta: float) -> void:
	_t += delta
	_title.scale = Vector2.ONE * (1.0 + 0.015 * sin(_t * 2.0))
	_title.pivot_offset = _title.size * 0.5


## Кнопки под забегом: подарок дня, задания, профиль; точка — есть что забрать.
func _reward_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Rewards"
	row.add_theme_constant_override("separation", 12)
	var args := OS.get_cmdline_user_args()
	for kind in ["gift", "quests", "profile"]:
		var b := UIKit.button(Loc.t({"gift": "GIFT_BTN", "quests": "QUEST_TITLE", "profile": "PROFILE_TITLE"}[kind]), 24)
		b.custom_minimum_size = Vector2(0, 68)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dot := UIKit.Badge.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.size = Vector2(20, 20)
		b.add_child(dot)
		var update := func() -> void:
			match kind:
				"gift": dot.visible = bool(DailyRewards.state()["claimable"])
				"quests": dot.visible = Quests.claimable() or Quests.chest_ready()
				_: dot.visible = false
		b.resized.connect(func() -> void: dot.position = Vector2(b.size.x - 18, -4))
		var open := func() -> void:
			var panel: Control = {"gift": DailyRewardsPanel, "quests": QuestsPanel, "profile": ProfilePanel}[kind].new()
			panel.connect("closed", update)
			add_child(panel)
		b.pressed.connect(func() -> void:
			AudioManager.play("ui_open", -6.0)
			open.call())
		update.call()
		row.add_child(b)
		if ("--qa-panel=" + kind) in args:
			open.call_deferred()
	return row


func _on_daily_pressed(card: DailyCard) -> void:
	# This action is pinned outside the scroll container.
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
